#include "ConnectClient.h"
#include "ConnectHost.h"
#include "ConnectMesh.h"
#include "ConnectMediaProvider.h"
#include "ConnectSession.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDebug>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QSysInfo>
#include <QUuid>
#include <algorithm>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/rsa.h>
#include <openssl/x509.h>
namespace velune {
bool ConnectClient::mediaBusy() const { return !mediaCalls.isEmpty() || (provider && provider->busy()); }
static constexpr int MaxFrame = 12 * 1024 * 1024;
static QString uuid() {
    return QUuid::createUuid().toString(QUuid::WithoutBraces);
}
QByteArray ConnectClient::fingerprint(const QSslCertificate &cert) {
    auto der = cert.toDer();
    auto ptr = reinterpret_cast<const unsigned char *>(der.constData());
    X509 *x = d2i_X509(nullptr, &ptr, der.size());
    if (!x)
        return {};
    EVP_PKEY *pub = X509_get_pubkey(x);
    unsigned char *out = nullptr;
    int size = pub ? i2d_PUBKEY(pub, &out) : 0;
    QByteArray hash = size > 0 ? QCryptographicHash::hash(QByteArray(reinterpret_cast<char *>(out), size),
                                                          QCryptographicHash::Sha256)
                                     .toHex()
                               : QByteArray();
    OPENSSL_free(out);
    EVP_PKEY_free(pub);
    X509_free(x);
    return hash;
}
bool ConnectClient::createIdentity() {
    auto dir = library->directory() + "/connect";
    QDir().mkpath(dir);
    QFile::setPermissions(dir, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    QFile c(dir + "/identity.pem"), k(dir + "/identity-key.pem");
    if (c.exists() && k.exists()) {
        if (!c.open(QIODevice::ReadOnly) || !k.open(QIODevice::ReadOnly))
            return false;
        certificate = QSslCertificate(c.readAll());
        key = QSslKey(k.readAll(), QSsl::Rsa);
    } else {
        EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new_id(EVP_PKEY_RSA, nullptr);
        EVP_PKEY *pkey = nullptr;
        if (!ctx)
            return false;
        if (EVP_PKEY_keygen_init(ctx) <= 0 || EVP_PKEY_CTX_set_rsa_keygen_bits(ctx, 2048) <= 0 ||
            EVP_PKEY_keygen(ctx, &pkey) <= 0) {
            EVP_PKEY_CTX_free(ctx);
            return false;
        }
        EVP_PKEY_CTX_free(ctx);
        X509 *x = X509_new();
        X509_set_version(x, 2);
        ASN1_INTEGER_set(X509_get_serialNumber(x), QRandomGenerator::global()->bounded(1, 2147483647));
        X509_gmtime_adj(X509_get_notBefore(x), -3600);
        X509_gmtime_adj(X509_get_notAfter(x), 315360000L);
        X509_set_pubkey(x, pkey);
        X509_NAME *n = X509_get_subject_name(x);
        X509_NAME_add_entry_by_txt(n, "CN", MBSTRING_ASC,
                                   reinterpret_cast<const unsigned char *>("Velune Desktop"), -1, -1, 0);
        X509_set_issuer_name(x, n);
        if (!X509_sign(x, pkey, EVP_sha256())) {
            X509_free(x);
            EVP_PKEY_free(pkey);
            return false;
        }
        BIO *cb = BIO_new(BIO_s_mem()), *kb = BIO_new(BIO_s_mem());
        PEM_write_bio_X509(cb, x);
        PEM_write_bio_PrivateKey(kb, pkey, nullptr, nullptr, 0, nullptr, nullptr);
        char *raw = nullptr;
        long len = BIO_get_mem_data(cb, &raw);
        QByteArray cp(raw, len);
        len = BIO_get_mem_data(kb, &raw);
        QByteArray kp(raw, len);
        BIO_free(cb);
        BIO_free(kb);
        X509_free(x);
        EVP_PKEY_free(pkey);
        for (auto item : {qMakePair(dir + "/identity.pem", cp), qMakePair(dir + "/identity-key.pem", kp)}) {
            QSaveFile file(item.first);
            if (!file.open(QIODevice::WriteOnly))
                return false;
            file.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
            if (file.write(item.second) != item.second.size() || !file.commit())
                return false;
        }
        certificate = QSslCertificate(cp);
        key = QSslKey(kp, QSsl::Rsa);
    }
    localId = QString::fromLatin1(fingerprint(certificate));
    return !certificate.isNull() && !key.isNull() && !localId.isEmpty();
}
ConnectClient::ConnectClient(Library *l, QObject *parent) : QObject(parent), library(l) {
    provider = new ConnectMediaProvider(l, this);
    createIdentity();
    heartbeat.setInterval(5000);
    watchdog.setInterval(16000);
    watchdog.setSingleShot(true);
    retry.setSingleShot(true);
    connect(&heartbeat, &QTimer::timeout, this, [this] {
        send({{"type", "ping"}});
        publishLibrary(true);
    });
    connect(&watchdog, &QTimer::timeout, this, [this] { fail("Velune Connect timed out."); });
    connect(&retry, &QTimer::timeout, this, &ConnectClient::open);
    connect(l, &Library::changed, this, [this] { publishLibrary(); });
    auto tls = QSslConfiguration::defaultConfiguration();
    tls.setProtocol(QSsl::TlsV1_2OrLater);
    tls.setLocalCertificate(certificate);
    tls.setPrivateKey(key);
    hostServer = new ConnectHost(l, localId, tls, this);
    mesh = new ConnectMesh(localId, tls, this);
    invitations = new ConnectMesh(localId, tls, this);
    invitationDeadline.setSingleShot(true);
    connect(&invitationDeadline, &QTimer::timeout, this, [this] {
        cancelInvitation();
        emit error("Device did not join the playback session.");
    });
    connect(invitations, &ConnectMesh::message, this, [this](QString peer, QJsonObject reply) {
        if (peer == invitedOutput && reply["type"].toString() != "joining") {
            cancelInvitation();
            emit error("Device is busy.");
        }
    });
    connect(this, &ConnectClient::statusChanged, this, &ConnectClient::transferAfterJoin, Qt::QueuedConnection);
    connect(hostServer, &ConnectHost::invitation, this,
            [this](QString host, quint16 port, QString peer, QString session) {
        attach(host, port, peer, false, {}, true, session);
    });
    probes = new ConnectMesh(localId, tls, this);
    connect(probes, &ConnectMesh::presence, this, [this](QString peer, QJsonObject summary) {
        summary.remove("seq");
        presenceSeen[peer] = QDateTime::currentMSecsSinceEpoch();
        if (presence.value(peer) != summary) {
            presence[peer] = summary;
            emit presenceChanged();
        }
    });
    connect(probes, &ConnectMesh::lost, this, [this](QString peer) {
        presenceSeen.remove(peer);
        if (presence.remove(peer))
            emit presenceChanged();
    });
    connect(mesh, &ConnectMesh::lost, this, &ConnectClient::cancelPeerMedia);
    connect(mesh, &ConnectMesh::lost, provider, &ConnectMediaProvider::disconnectPeer);
    connect(mesh, &ConnectMesh::message, this, [this](QString peer, QJsonObject message) {
        if (message["type"].toString() == "mediaReply")
            mediaResponse(peer, message);
        else
            provider->serve(peer, message, [this, peer](QJsonObject reply) { mesh->send(peer, reply); });
    });
    connect(hostServer, &ConnectHost::changed, this, [this](QJsonObject s) {
        if (!hosting())
            return;
        state = s;
        publishPresence();
        emit stateChanged(state);
        emit statusChanged(rendererName());
    });
    connect(hostServer, &ConnectHost::availabilityChanged, this, [this] {
        emit serverChanged();
        if (explicitDisconnect) {
            if (hosting())
                state = hostServer->playback();
            emit statusChanged("This computer");
            emit stateChanged(hosting() ? state : QJsonObject{});
        }
    });
    connect(hostServer, &ConnectHost::error, this, &ConnectClient::error);
    connect(hostServer, &ConnectHost::prepareRequested, this, &ConnectClient::prepareRequested);
    connect(hostServer, &ConnectHost::releaseRequested, this, &ConnectClient::releaseRequested);
    connect(hostServer, &ConnectHost::abortRequested, this, &ConnectClient::abortRequested);
    connect(hostServer, &ConnectHost::commandRequested, this, &ConnectClient::commandRequested);
    connect(hostServer, &ConnectHost::mediaReply, this, &ConnectClient::mediaResponse);
    connect(hostServer, &ConnectHost::peerLost, this, &ConnectClient::cancelPeerMedia);
    connect(hostServer, &ConnectHost::peerLost, provider, &ConnectMediaProvider::disconnectPeer);
    connect(hostServer, &ConnectHost::mediaRequest, this, [this](QString peer, QJsonObject m) {
        provider->serve(peer, m, [this, peer](QJsonObject r) { hostServer->sendMedia(peer, r); });
    });
}
bool ConnectClient::hosting() const {
    return explicitDisconnect && hostServer && hostServer->active();
}
bool ConnectClient::connected() const {
    return hosting() || (authorized && sessionReady);
}
bool ConnectClient::hasTarget() const {
    return hosting() || !explicitDisconnect;
}
bool ConnectClient::rendersLocally() const {
    return connected() && state["rendererId"].toString() == localId;
}
bool ConnectClient::canControlVolume() const {
    return !connected() || rendersLocally() ||
           state["deviceVolume"].toObject()["remoteControllable"].toBool(true);
}
quint16 ConnectClient::listeningPort() const {
    return hostServer ? hostServer->port() : 0;
}
bool ConnectClient::localAddress(const QHostAddress &a) {
    if (a.isLoopback() || a.isLinkLocal())
        return true;
    if (a.protocol() == QAbstractSocket::IPv4Protocol) {
        auto n = a.toIPv4Address();
        return (n >> 24) == 10 || (n >> 20) == 0xac1 || (n >> 16) == 0xc0a8;
    }
    auto v = a.toIPv6Address();
    return a.protocol() == QAbstractSocket::IPv6Protocol && (v[0] & 0xfe) == 0xfc;
}
ConnectClient::~ConnectClient() {
    // Closing the app preserves the coordinator checkpoint; an explicit detach clears it.
    explicitDisconnect = true;
    retry.stop();
    heartbeat.stop();
    watchdog.stop();
    if (socket) {
        socket->disconnect(this);
        socket->abort();
    }
    provider->disconnectPeer("upstream");
    mesh->clear();
    probes->clear();
    hostServer->disconnect(this);
    hostServer->setEnabled(false);
}
void ConnectClient::cancelInvitation() {
    invitedOutput.clear();
    invitationDeadline.stop();
    invitations->clear();
}
void ConnectClient::transferAfterJoin() {
    if (invitedOutput.isEmpty())
        return;
    if (!connected() || state["sessionId"].toString() != invitedSession || state["epoch"].toDouble() != invitedEpoch) {
        cancelInvitation();
        return;
    }
    for (const auto member : peerInfo()) {
        if (member.toObject()["id"].toString() == invitedOutput) {
            const auto output = invitedOutput;
            cancelInvitation();
            chooseOutput(output);
            return;
        }
    }
}
void ConnectClient::attach(QString h, quint16 p, QString id, bool movePlayback,
                           QString outputId, bool preservePlayback, QString sessionToJoin) {
    cancelInvitation();
    if (id.size() != 64 || !localAddress(QHostAddress(h)) || p == 0) {
        emit error("Select a valid local Velune device.");
        return;
    }
    if (connected()) {
        const auto members = peerInfo();
        if (id == localId || std::any_of(members.begin(), members.end(), [&id](const QJsonValue &v) {
                return v.toObject()["id"].toString() == id;
            })) {
            if (movePlayback)
                chooseOutput(outputId.isEmpty() ? id : outputId);
            return;
        }
    }
    if (connected() && movePlayback && !preservePlayback) {
        invitedOutput = id;
        invitedSession = state["sessionId"].toString();
        invitedEpoch = state["epoch"].toDouble();
        invitationDeadline.start(20000);
        invitations->invite({{"id", id}, {"host", h}, {"port", p}},
                            {{"type", "invite"}, {"sessionId", invitedSession}, {"listeningPort", listeningPort()}});
        return;
    }
    if (!explicitDisconnect && expected == id && host == h && port == p) {
        if (connected()) {
            if (movePlayback)
                chooseOutput(expected);
        } else {
            initialSelection = movePlayback;
            selectionTarget = outputId.isEmpty() ? id : outputId;
            preserveSelection = preservePlayback;
            redirectPath = {localId, id};
            retry.stop();
            open();
        }
        return;
    }
    if (sessionToJoin.isEmpty())
        detach();
    requiredSession = sessionToJoin;
    host = h;
    port = p;
    expected = id;
    explicitDisconnect = false;
    initialSelection = movePlayback;
    selectionTarget = outputId.isEmpty() ? id : outputId;
    preserveSelection = preservePlayback;
    redirectPath = {localId, id};
    hostServer->setCoordinator({{"id", expected}, {"host", host}, {"port", port}});
    emit serverChanged();
    attempts = 0;
    open();
}
void ConnectClient::detach() {
    cancelInvitation();
    requiredSession.clear();
    if (!preparation.isEmpty()) {
        emit abortRequested(preparation);
        preparation.clear();
    }
    cancelPeerMedia(expected);
    mesh->clear();
    if (hostServer)
        hostServer->disengage();
    explicitDisconnect = true;
    retry.stop();
    heartbeat.stop();
    watchdog.stop();
    authorized = false;
    sessionReady = false;
    state = {};
    outputs = {};
    selectionTarget.clear();
    redirectPath.clear();
    lastRendererId.clear();
    lastRendererName.clear();
    if (socket) {
        socket->disconnect(this);
        socket->abort();
        socket->deleteLater();
        socket = nullptr;
    }
    provider->disconnectPeer("upstream");
    for (auto t : pendingCommands)
        t->deleteLater();
    pendingCommands.clear();
    rendererCommands.clear();
    rendererCommandOrder.clear();
    if (hostServer)
        hostServer->setEnabled(true);
    emit serverChanged();
    emit statusChanged("This computer");
    emit stateChanged({});
}
void ConnectClient::open() {
    if (explicitDisconnect)
        return;
    if (localId.isEmpty()) {
        emit error("Could not load a Connect TLS identity.");
        return;
    }
    if (socket) {
        socket->disconnect(this);
        socket->abort();
        socket->deleteLater();
    }
    socket = new QSslSocket(this);
    outgoing = incoming = 0;
    buffer.clear();
    authorized = false;
    sessionReady = false;
    rendererSequence = 0;
    librarySyncEnabled = true;
    publishedLibrary = {};
    libraryExchange.clear();
    socket->setProtocol(QSsl::TlsV1_2OrLater);
    socket->setReadBufferSize(MaxFrame + 65536);
    socket->setLocalCertificate(certificate);
    socket->setPrivateKey(key);
    socket->setPeerVerifyMode(QSslSocket::VerifyPeer);
    connect(socket, &QSslSocket::sslErrors, this, [this](const QList<QSslError> &errors) {
        const auto cert = socket->peerCertificate();
        auto now = QDateTime::currentDateTimeUtc();
        bool valid = QString::fromLatin1(fingerprint(cert)) == expected && cert.effectiveDate() <= now &&
                     cert.expiryDate() > now && localAddress(socket->peerAddress());
        // The pinned public key is the trust anchor. Chain error codes differ between TLS backends
        // (Schannel on Windows, OpenSSL elsewhere), so they are logged but do not decide the result.
        if (valid) {
            socket->ignoreSslErrors(errors);
        } else {
            qWarning() << "Connect TLS identity check failed: expected" << expected << "got"
                       << QString::fromLatin1(fingerprint(cert)) << "address" << socket->peerAddress().toString();
            for (const auto &e : errors)
                qWarning() << "Connect TLS error:" << int(e.error()) << e.errorString();
            fail("The device TLS identity did not match discovery.");
        }
    });
    connect(socket, &QSslSocket::encrypted, this, [this] {
        if (QString::fromLatin1(fingerprint(socket->peerCertificate())) != expected ||
            !localAddress(socket->peerAddress())) {
            fail("Invalid Connect identity.");
            return;
        }
        send({{"type", "identity"},
              {"id", localId},
              {"name", QSysInfo::machineHostName().left(100)},
              {"mediaVersion", 1},
              {"assetVersion", 1},
              {"protocol", 4}});
    });
    connect(socket, &QSslSocket::readyRead, this, &ConnectClient::read);
    connect(socket, &QSslSocket::disconnected, this, [this] { fail("Device disconnected. Reconnecting…"); });
    connect(socket, &QSslSocket::errorOccurred, this,
            [this](QAbstractSocket::SocketError) { fail(socket->errorString()); });
    emit statusChanged("Connecting…");
    watchdog.start(10000);
    socket->connectToHostEncrypted(host, port);
}
void ConnectClient::fail(const QString &message) {
    if (!socket || retry.isActive() || explicitDisconnect)
        return;
    if (!requiredSession.isEmpty()) {
        detach();
        emit error(message);
        return;
    }
    heartbeat.stop();
    watchdog.stop();
    authorized = false;
    sessionReady = false;
    initialSelection = false;
    if (!preparation.isEmpty()) {
        emit abortRequested(preparation);
        preparation.clear();
    }
    cancelPeerMedia(expected);
    retry.start(1000);
    socket->abort();
    provider->disconnectPeer("upstream");
    for (auto t : pendingCommands)
        t->deleteLater();
    pendingCommands.clear();
    publishPresence();
    emit statusChanged("Device offline");
    emit error(message);
    retry.start(qMin(30000, 1000 * (1 << qMin(attempts++, 5))) + QRandomGenerator::global()->bounded(400));
}
void ConnectClient::send(QJsonObject m) {
    if (!socket || !socket->isEncrypted())
        return;
    m["seq"] = double(outgoing + 1);
    auto bytes = QJsonDocument(m).toJson(QJsonDocument::Compact);
    if (bytes.size() > MaxFrame) {
        emit error("Connect message is too large.");
        return;
    }
    if (socket->bytesToWrite() > 2 * MaxFrame) {
        fail("Connect output exceeded its buffer limit.");
        return;
    }
    ++outgoing;
    socket->write(bytes + '\n');
}
void ConnectClient::publishLibrary(bool retryPending) {
    if (!authorized || !sessionReady || !librarySyncEnabled)
        return;
    const auto snapshot = library->snapshot();
    if (snapshot == publishedLibrary && (!retryPending || libraryExchange.isEmpty()))
        return;
    if (snapshot != publishedLibrary || libraryExchange.isEmpty())
        libraryExchange = uuid();
    publishedLibrary = snapshot;
    send({{"type", "library"}, {"exchangeId", libraryExchange}, {"snapshot", snapshot}});
}
bool ConnectClient::decodeFrame(QByteArray &buf, qint64 &seq, QJsonObject &m, QString &err) {
    auto end = buf.indexOf('\n');
    if (end < 0) {
        if (buf.size() > MaxFrame)
            err = "Connect frame exceeds size limit.";
        return false;
    }
    if (end > MaxFrame) {
        err = "Connect frame exceeds size limit.";
        return false;
    }
    QJsonParseError parse;
    auto doc = QJsonDocument::fromJson(buf.left(end), &parse);
    buf.remove(0, end + 1);
    if (parse.error != QJsonParseError::NoError || !doc.isObject()) {
        err = "Invalid Connect JSON.";
        return false;
    }
    m = doc.object();
    if (m["seq"].toDouble() != double(seq + 1)) {
        err = "Invalid Connect sequence.";
        return false;
    }
    ++seq;
    return true;
}
void ConnectClient::read() {
    buffer += socket->readAll();
    while (true) {
        QJsonObject m;
        QString e;
        if (!decodeFrame(buffer, incoming, m, e)) {
            if (!e.isEmpty())
                fail(e);
            break;
        }
        watchdog.start();
        receive(m);
        if (!socket || retry.isActive())
            break;
    }
}
void ConnectClient::receive(QJsonObject m) {
    QString type = m["type"].toString();
    if (!authorized) {
        if (type != "identity" || m["protocol"].toInt() != 4 || m["id"].toString() != expected) {
            fail("Incompatible Connect handshake.");
            return;
        }
        peerMediaVersion = m["mediaVersion"].toInt();
        peerAssetVersion = m["assetVersion"].toInt();
        authorized = true;
        name = m["name"].toString().left(100);
        attempts = 0;
        auto initial = lastLocalState;
        if (!normalizeSession(initial))
            initial = {{"queue", QJsonArray{}}, {"order", QJsonArray{}}, {"index", -1}};
        QJsonObject hello{{"type", "connect"},
              {"deviceType", "desktop"},
              {"listeningPort", listeningPort()},
              {"meshVersion", 1},
              {"transferTarget", selectionTarget},
              {"preservePlayback", preserveSelection},
              {"startPlayback", initialSelection},
              {"mediaVersion", 1},
              {"assetVersion", 1},
              {"state", initial}};
        if (!requiredSession.isEmpty())
            hello["requiredSession"] = requiredSession;
        send(hello);
        heartbeat.start();
        return;
    }
    if (type == "redirect") {
        const auto endpoint = m["coordinator"].toObject();
        const auto nextId = endpoint["id"].toString();
        const auto nextHost = endpoint["host"].toString();
        const auto nextPort = endpoint["port"].toInt();
        if (sessionReady || nextId.size() != 64 || redirectPath.contains(nextId) || redirectPath.size() >= 5 ||
            !localAddress(QHostAddress(nextHost)) || nextPort <= 0 || nextPort > 65535) {
            initialSelection = false;
            fail("Invalid or cyclic Connect session route.");
            return;
        }
        redirectPath.insert(nextId);
        host = nextHost;
        port = quint16(nextPort);
        expected = nextId;
        hostServer->setCoordinator(endpoint);
        // A redirect is the only reply that can safely preserve the pending selection.
        heartbeat.stop();
        watchdog.stop();
        retry.stop();
        socket->disconnect(this);
        // Defer replacing the socket until read() has finished consuming the current frame.
        QTimer::singleShot(0, this, [this, nextId] {
            if (!explicitDisconnect && expected == nextId)
                open();
        });
        return;
    }
    if (type == "state") {
        if (m["hostId"].toString() != expected) {
            fail("Invalid coordinator.");
            return;
        }
        auto s = m["state"].toObject();
        if (s["sessionId"].toString().isEmpty())
            return;
        if (!requiredSession.isEmpty() && s["sessionId"].toString() != requiredSession) {
            fail("Invited session is no longer available.");
            return;
        }
        const bool syncEnabled = m["librarySync"].toBool(true);
        if (!syncEnabled && librarySyncEnabled) {
            publishedLibrary = {};
            libraryExchange.clear();
        }
        librarySyncEnabled = syncEnabled;
        QJsonArray devices;
        QSet<QString> seen{localId, expected};
        for (auto v : m["devices"].toArray()) {
            const auto device = v.toObject();
            const auto id = device["id"].toString();
            const auto label = device["name"].toString().left(100);
            if (id.size() == 64 && !label.isEmpty() && !seen.contains(id)) {
                seen.insert(id);
                devices.append(QJsonObject{{"id", id}, {"name", label},
                                           {"host", device["host"]}, {"port", device["port"]},
                                           {"meshVersion", device["meshVersion"]}});
                if (devices.size() == 32)
                    break;
            }
        }
        const bool outputsChanged = outputs != devices;
        if (state["sessionId"] == s["sessionId"] && !state.isEmpty() && sessionReady &&
            (s["revision"].toDouble() <= state["revision"].toDouble() ||
             s["epoch"].toDouble() < state["epoch"].toDouble())) {
            if (outputsChanged && s["revision"] == state["revision"] && s["epoch"] == state["epoch"]) {
                outputs = devices;
                hostServer->setMeshSession(state["sessionId"].toString(), devices);
                mesh->update(state["sessionId"].toString(), devices);
                emit statusChanged(rendererName());
            }
            return;
        }
        if (s.contains("queue") && s["queue"].toArray().size() > 20000) {
            fail("Queue exceeds limit.");
            return;
        }
        if (!s.contains("queue") && state["sessionId"] != s["sessionId"]) {
            fail("Missing queue on new session.");
            return;
        }
        if (!s.contains("queue"))
            s["queue"] = state["queue"];
        if (!s.contains("order"))
            s["order"] = state["order"];
        if (!normalizeSession(s, state)) {
            fail("Invalid Connect session.");
            return;
        }
        if (!preparation.isEmpty() && s["rendererId"].toString() == localId &&
            (s["sessionId"] != state["sessionId"] || s["epoch"].toDouble() > state["epoch"].toDouble()))
            preparation.clear();
        requiredSession.clear();
        state = s;
        outputs = devices;
        sessionReady = true;
        hostServer->setMeshSession(state["sessionId"].toString(), devices);
        mesh->update(state["sessionId"].toString(), devices);
        initialSelection = false; // A reconnect must never replay an earlier transfer request.
        publishPresence();
        const auto renderer = s["rendererId"].toString();
        if (lastRendererId != renderer)
            lastRendererName.clear();
        lastRendererId = renderer;
        const auto label = rendererName();
        if (label != "Connected device")
            lastRendererName = label;
        emit stateChanged(state);
        emit statusChanged(label);
        publishLibrary();
    } else if (type == "ping")
        send({{"type", "pong"}});
    else if (type == "ack") {
        auto id = m["commandId"].toString();
        auto t = pendingCommands.take(id);
        if (t)
            t->deleteLater();
        if (!m["ok"].toBool())
            emit error("The device rejected that command.");
    } else if (type == "library") {
        if (library->merge(m["snapshot"].toObject()))
            send({{"type", "libraryAck"}, {"exchangeId", m["exchangeId"]}});
        else
            emit error("Unsupported library snapshot.");
    } else if (type == "libraryAck") {
        if (m["exchangeId"].toString() == libraryExchange)
            libraryExchange.clear();
    } else if (type == "mediaReply")
        mediaResponse(expected, m);
    else if (type == "mediaRequest")
        media(m);
    else if (type == "mediaCancel")
        provider->serve("upstream", m, [this](QJsonObject r) { send(r); });
    else if (type == "prepare" && sessionEnvelope(m, state)) {
        auto snapshot = m["state"].toObject();
        const auto id = m["transferId"].toString();
        if (preparation.isEmpty() && !id.isEmpty() && id.size() <= 128 && normalizeSession(snapshot)) {
            preparation = id;
            emit prepareRequested(id, snapshot);
        }
    } else if (type == "release" && sessionEnvelope(m, state) && rendersLocally())
        emit releaseRequested(m["transferId"].toString());
    else if (type == "abort" && sessionEnvelope(m, state) && m["transferId"].toString() == preparation) {
        emit abortRequested(preparation);
        preparation.clear();
    } else if (type == "command") {
        const auto id = m["commandId"].toString();
        const bool valid = sessionEnvelope(m, state) && rendersLocally() && preparation.isEmpty() &&
                           !id.isEmpty() && id.size() <= 128;
        if (valid && !rendererCommands.contains(id)) {
            rendererCommands.insert(id);
            rendererCommandOrder.append(id);
            if (rendererCommandOrder.size() > 512)
                rendererCommands.remove(rendererCommandOrder.takeFirst());
            emit commandRequested(m["command"].toObject());
        }
        send({{"type", "ack"}, {"commandId", id}, {"ok", valid}});
    } else if (type == "transferFailed" && sessionEnvelope(m, state)) {
        if (m["pauseSource"].toBool() && rendersLocally())
            emit commandRequested({{"name", "pause"}});
        emit error("Playback transfer failed. Reconnect and resume if playback is paused.");
    }
}
void ConnectClient::command(QJsonObject c) {
    if (c["name"].toString() == "deviceVolume" && !canControlVolume()) {
        emit error("Adjust this device's volume on the device itself.");
        return;
    }
    if (!connected()) {
        emit error("Connect a device first.");
        return;
    }
    if (hosting()) {
        hostServer->command(c);
        return;
    }
    auto id = uuid();
    send({{"type", "command"},
          {"sessionId", state["sessionId"]},
          {"epoch", state["epoch"]},
          {"commandId", id},
          {"command", c}});
    auto t = new QTimer(this);
    t->setSingleShot(true);
    pendingCommands[id] = t;
    connect(t, &QTimer::timeout, this, [this, id] {
        auto timer = pendingCommands.take(id);
        if (timer)
            timer->deleteLater();
        emit error("The device did not acknowledge the command.");
    });
    t->start(8000);
}
void ConnectClient::play(const QList<Track> &tracks, int index) {
    QJsonArray a;
    for (const auto &t : tracks)
        a.append(t.wire());
    command({{"name", "replace"},
             {"queue", a},
             {"index", index},
             {"position", 0},
             {"playing", true},
             {"queueTitle", "Velune Desktop"}});
}
void ConnectClient::chooseThisComputer() {
    if (!connected()) {
        detach();
        hostServer->setEnabled(true);
        emit serverChanged();
        return;
    }
    chooseOutput(localId);
}
void ConnectClient::chooseOutput(const QString &id) {
    if (!connected() || id == state["rendererId"].toString())
        return;
    const auto peers = peerInfo();
    if (id != localId && std::none_of(peers.begin(), peers.end(), [&id](const QJsonValue &peer) {
            return peer.toObject()["id"].toString() == id;
        }))
        return;
    if (hosting())
        hostServer->transfer(id);
    else
        send({{"type", "transfer"},
              {"sessionId", state["sessionId"]},
              {"epoch", state["epoch"]},
              {"target", id}});
}
void ConnectClient::rememberLocalPlayback(QJsonObject snapshot) {
    lastLocalState = snapshot;
    publishPresence();
    if (explicitDisconnect && !hosting())
        hostServer->localState(snapshot);
}
void ConnectClient::publishRendererState(QJsonObject snapshot) {
    if (hosting())
        hostServer->localState(snapshot);
    else if (rendersLocally() && preparation.isEmpty()) {
        snapshot["sessionId"] = state["sessionId"];
        snapshot["epoch"] = state["epoch"];
        snapshot["rendererId"] = localId;
        send({{"type", "rendererState"},
              {"rendererSequence", double(++rendererSequence)},
              {"state", snapshot}});
    }
}
void ConnectClient::prepared(QString transaction, bool ok) {
    if (hosting()) {
        hostServer->prepared(transaction, ok);
        return;
    }
    if (transaction != preparation)
        return;
    send({{"type", ok ? "ready" : "failed"},
          {"sessionId", state["sessionId"]},
          {"epoch", state["epoch"]},
          {"transferId", transaction}});
    if (!ok)
        preparation.clear();
}
void ConnectClient::released(QString transaction, QJsonObject snapshot) {
    if (hosting()) {
        hostServer->released(transaction, snapshot);
        return;
    }
    send({{"type", "released"},
          {"sessionId", state["sessionId"]},
          {"epoch", state["epoch"]},
          {"transferId", transaction},
          {"state", snapshot}});
}
QJsonArray ConnectClient::peerInfo() const {
    if (hosting())
        return hostServer->peerInfo();
    if (connected()) {
        QJsonArray result{QJsonObject{{"id", expected}, {"name", name}, {"renderer", state["rendererId"] == expected}}};
        for (auto v : outputs) {
            auto device = v.toObject();
            device["renderer"] = state["rendererId"] == device["id"];
            result.append(device);
        }
        return result;
    }
    return {};
}
QString ConnectClient::rendererName() const {
    const auto renderer = state["rendererId"].toString();
    if (renderer == localId || !hasTarget())
        return "This computer";
    for (auto v : peerInfo())
        if (v.toObject()["renderer"].toBool())
            return v.toObject()["name"].toString();
    return renderer == lastRendererId && !lastRendererName.isEmpty() ? lastRendererName : "Connected device";
}
void ConnectClient::probeDevices(QJsonArray members) {
    probes->probe(members);
}
QJsonObject ConnectClient::devicePresence(QString id) const {
    return QDateTime::currentMSecsSinceEpoch() - presenceSeen.value(id) <= 16000 ? presence.value(id) : QJsonObject{};
}
void ConnectClient::publishPresence() {
    const auto snapshot = hasTarget() ? state : lastLocalState;
    hostServer->setPresence({{"rendererId", snapshot["rendererId"].toString(localId)},
                            {"sessionId", snapshot["sessionId"]},
                            {"playing", (!hasTarget() || connected()) && snapshot["playing"].toBool()},
                            {"hasQueue", !snapshot["queue"].toArray().isEmpty()}});
}
QStringList ConnectClient::meshPeers() const {
    auto result = mesh->peers();
    result.append(hostServer->meshPeers());
    result.removeDuplicates();
    return result;
}
QStringList ConnectClient::mediaProviders(bool assets) const {
    auto result = hostServer->providers(assets);
    result.append(mesh->peers());
    if (!hosting() && connected() && (assets ? peerAssetVersion : peerMediaVersion) == 1)
        result.prepend(expected);
    result.removeDuplicates();
    return result;
}
void ConnectClient::sendPeerMedia(QString peer, QJsonObject message) {
    if (!hosting() && connected() && peer == expected)
        send(message);
    else if (!mesh->send(peer, message))
        hostServer->sendMedia(peer, message);
}
QString ConnectClient::requestMedia(QString provider, QJsonObject request,
                                    std::function<void(QJsonObject)> done) {
    const auto id = uuid();
    auto timer = new QTimer(this);
    timer->setSingleShot(true);
    mediaCalls[id] = {provider, timer, std::move(done)};
    connect(timer, &QTimer::timeout, this, [this, id] {
        if (!mediaCalls.contains(id))
            return;
        const auto call = mediaCalls.take(id);
        call.timer->deleteLater();
        sendPeerMedia(call.provider, {{"type", "mediaCancel"}, {"requestId", id}});
        call.done({{"ok", false}, {"error", "Media request timed out."}});
    });
    timer->start(request["operation"].toString() == "open" || request["operation"].toString() == "read"
                     ? 120000
                     : 30000);
    request["type"] = "mediaRequest";
    request["requestId"] = id;
    if (mediaProviders().contains(provider) || mediaProviders(true).contains(provider))
        sendPeerMedia(provider, request);
    else
        QTimer::singleShot(
            0, this, [this, id, provider] { mediaResponse(provider, {{"requestId", id}, {"ok", false}}); });
    return id;
}
void ConnectClient::cancelMedia(QString id) {
    if (!mediaCalls.contains(id))
        return;
    const auto call = mediaCalls.take(id);
    call.timer->stop();
    call.timer->deleteLater();
    sendPeerMedia(call.provider, {{"type", "mediaCancel"}, {"requestId", id}});
}
void ConnectClient::mediaResponse(QString provider, QJsonObject reply) {
    const auto id = reply["requestId"].toString();
    if (!mediaCalls.contains(id) || mediaCalls[id].provider != provider)
        return;
    const auto call = mediaCalls.take(id);
    call.timer->stop();
    call.timer->deleteLater();
    call.done(reply);
}
void ConnectClient::cancelPeerMedia(QString provider) {
    const auto ids = mediaCalls.keys();
    for (const auto &id : ids)
        if (mediaCalls.contains(id) && mediaCalls[id].provider == provider)
            mediaResponse(provider,
                          {{"requestId", id}, {"ok", false}, {"error", "Media device disconnected."}});
}
void ConnectClient::setProviderCookies(std::function<QByteArray()> fn) {
    provider->setCookies(std::move(fn));
}
void ConnectClient::media(const QJsonObject &m) {
    provider->serve("upstream", m, [this](QJsonObject reply) { send(reply); });
}
} // namespace velune
