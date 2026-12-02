#include "ConnectMesh.h"
#include "ConnectClient.h"
#include <QDateTime>
#include <QDebug>
#include <QJsonDocument>
#include <QSysInfo>
namespace velune {
ConnectMesh::ConnectMesh(QString identity, QSslConfiguration config, QObject *parent)
    : QObject(parent), id(identity), tls(config) {
    tick.setInterval(5000);
    connect(&tick, &QTimer::timeout, this, [this] {
        const auto keys = links.keys();
        for (const auto &peer : keys) {
            if (QDateTime::currentMSecsSinceEpoch() - links[peer].received > 16000)
                close(peer);
            else if (links[peer].ready)
                write(peer, {{"type", probing ? "status" : "ping"}});
        }
        refresh();
    });
}
void ConnectMesh::update(QString sessionId, QJsonArray members) {
    if (session != sessionId) {
        clear();
        session = sessionId;
    }
    endpoints = members;
    if (!session.isEmpty()) {
        if (!tick.isActive())
            tick.start();
        refresh();
    }
}
void ConnectMesh::probe(QJsonArray members) {
    probing = true;
    update("presence", members);
}
void ConnectMesh::invite(QJsonObject endpoint, QJsonObject request) {
    clear();
    invitation = request;
    open(endpoint);
}
void ConnectMesh::clear() {
    invitation = {};
    tick.stop();
    endpoints = {};
    session.clear();
    for (const auto &peer : links.keys())
        close(peer);
}
QStringList ConnectMesh::peers() const {
    QStringList result;
    for (auto it = links.cbegin(); it != links.cend(); ++it)
        if (it->ready)
            result.append(it.key());
    return result;
}
bool ConnectMesh::send(QString peer, QJsonObject message) {
    if (!links.contains(peer) || !links[peer].ready)
        return false;
    write(peer, message);
    return true;
}
void ConnectMesh::refresh() {
    QSet<QString> desired;
    for (auto value : endpoints) {
        const auto endpoint = value.toObject();
        const auto peer = endpoint["id"].toString();
        const auto port = endpoint["port"].toInt();
        // One deterministic dialer per pair. Main coordinator links are excluded by the caller.
        if ((!probing && endpoint["meshVersion"].toInt() != 1) || peer.size() != 64 ||
            peer == id || (!probing && id >= peer) || port <= 0 || port > 65535 ||
            !ConnectClient::localAddress(QHostAddress(endpoint["host"].toString())))
            continue;
        desired.insert(peer);
        if (!links.contains(peer) && links.size() < 8)
            open(endpoint);
    }
    for (const auto &peer : links.keys())
        if (!desired.contains(peer))
            close(peer);
}
void ConnectMesh::open(QJsonObject endpoint) {
    const auto peer = endpoint["id"].toString();
    auto socket = new QSslSocket(this);
    Link link{socket};
    link.received = QDateTime::currentMSecsSinceEpoch();
    links.insert(peer, link);
    socket->setSslConfiguration(tls);
    socket->setPeerVerifyMode(QSslSocket::VerifyPeer);
    socket->setReadBufferSize(12 * 1024 * 1024 + 65536);
    connect(socket, &QSslSocket::sslErrors, this, [this, peer, socket](const QList<QSslError> &errors) {
        const auto cert = socket->peerCertificate();
        const auto now = QDateTime::currentDateTimeUtc();
        bool valid = QString::fromLatin1(ConnectClient::fingerprint(cert)) == peer &&
                     cert.effectiveDate() <= now && cert.expiryDate() > now &&
                     ConnectClient::localAddress(socket->peerAddress());
        // Trust comes from the pinned public key; backend-specific chain errors are only logged.
        if (valid) {
            socket->ignoreSslErrors(errors);
        } else {
            qWarning() << "Connect mesh TLS identity check failed for" << peer << "address"
                       << socket->peerAddress().toString();
            for (const auto &error : errors)
                qWarning() << "Connect mesh TLS error:" << int(error.error()) << error.errorString();
            close(peer);
        }
    });
    connect(socket, &QSslSocket::encrypted, this, [this, peer, socket] {
        if (QString::fromLatin1(ConnectClient::fingerprint(socket->peerCertificate())) != peer ||
            !ConnectClient::localAddress(socket->peerAddress())) {
            close(peer);
            return;
        }
        write(peer, {{"type", "identity"}, {"id", id}, {"name", QSysInfo::machineHostName().left(100)}, {"protocol", 4}});
    });
    connect(socket, &QSslSocket::readyRead, this, [this, peer] { read(peer); });
    connect(socket, &QSslSocket::disconnected, this, [this, peer] { close(peer); });
    connect(socket, &QSslSocket::errorOccurred, this, [this, peer](QAbstractSocket::SocketError) { close(peer); });
    socket->connectToHostEncrypted(endpoint["host"].toString(), quint16(endpoint["port"].toInt()));
}
void ConnectMesh::write(QString peer, QJsonObject message) {
    auto it = links.find(peer);
    if (it == links.end() || !it->socket->isEncrypted())
        return;
    message["seq"] = double(++it->outgoing);
    const auto bytes = QJsonDocument(message).toJson(QJsonDocument::Compact);
    if (bytes.size() > 12 * 1024 * 1024 || it->socket->bytesToWrite() > 24 * 1024 * 1024) {
        close(peer);
        return;
    }
    it->socket->write(bytes + '\n');
}
void ConnectMesh::read(QString peer) {
    if (!links.contains(peer))
        return;
    links[peer].buffer += links[peer].socket->readAll();
    while (links.contains(peer)) {
        auto &link = links[peer];
        QJsonObject message;
        QString error;
        if (!ConnectClient::decodeFrame(link.buffer, link.incoming, message, error)) {
            if (!error.isEmpty())
                close(peer);
            return;
        }
        link.received = QDateTime::currentMSecsSinceEpoch();
        const auto type = message["type"].toString();
        if (!link.identified) {
            if (type != "identity" || message["protocol"].toInt() != 4 || message["id"].toString() != peer) {
                close(peer);
                return;
            }
            link.identified = true;
            if (!invitation.isEmpty())
                write(peer, invitation);
            else if (probing)
                write(peer, {{"type", "status"}});
            else
                write(peer, {{"type", "mesh"}, {"sessionId", session}});
        } else if (!invitation.isEmpty()) {
            emit this->message(peer, message);
            close(peer);
        } else if (probing) {
            if (type != "presence" || message["deviceId"].toString() != peer) {
                close(peer);
                return;
            }
            link.ready = true;
            emit presence(peer, message);
        } else if (!link.ready) {
            if (type != "meshReady" || message["sessionId"].toString() != session) {
                close(peer);
                return;
            }
            link.ready = true;
        } else if (type == "ping")
            write(peer, {{"type", "pong"}});
        else if (type == "mediaRequest" || type == "mediaReply" || type == "mediaCancel")
            emit this->message(peer, message);
    }
}
void ConnectMesh::close(QString peer) {
    if (!links.contains(peer))
        return;
    auto socket = links.take(peer).socket;
    socket->disconnect(this);
    socket->abort();
    socket->deleteLater();
    emit lost(peer);
}
} // namespace velune
