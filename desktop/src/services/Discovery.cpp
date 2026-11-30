#include "Discovery.h"
#include "ConnectClient.h"
#include <QDateTime>
#include <QNetworkInterface>
#include <QRegularExpression>
namespace velune {
namespace {
const QHostAddress mdnsGroup("224.0.0.251");
constexpr quint16 unicastQueryId = 1;
bool lanInterface(const QNetworkInterface &iface) {
    return iface.flags().testFlag(QNetworkInterface::IsUp) &&
           !iface.flags().testFlag(QNetworkInterface::IsLoopBack) &&
           iface.flags().testFlag(QNetworkInterface::CanMulticast);
}
quint16 number(const QByteArray &p, int o) {
    return o + 2 <= p.size() ? (quint8(p[o]) << 8) | quint8(p[o + 1]) : 0;
}
QString dnsName(const QByteArray &p, int &offset, bool canonical = true) {
    QStringList labels;
    int pos = offset, depth = 0;
    bool jumped = false;
    while (pos < p.size() && ++depth < 128) {
        int n = quint8(p[pos++]);
        if (!n) {
            if (!jumped)
                offset = pos;
            return canonical ? labels.join('.').toLower() : labels.join('.');
        }
        if ((n & 0xc0) == 0xc0) {
            if (pos >= p.size())
                return {};
            int target = ((n & 0x3f) << 8) | quint8(p[pos++]);
            if (!jumped)
                offset = pos;
            jumped = true;
            pos = target;
            continue;
        }
        if (n > 63 || pos + n > p.size())
            return {};
        labels << QString::fromUtf8(p.mid(pos, n));
        pos += n;
    }
    return {};
}
void add16(QByteArray &p, quint16 n) {
    p.append(char(n >> 8));
    p.append(char(n & 255));
}
void add32(QByteArray &p, quint32 n) {
    add16(p, quint16(n >> 16));
    add16(p, quint16(n));
}
QByteArray encodedName(const QString &name) {
    QByteArray p;
    for (const auto &part : name.split('.')) {
        auto b = part.toUtf8();
        if (b.size() > 63)
            return {};
        p.append(char(b.size()));
        p += b;
    }
    p.append('\0');
    return p;
}
void record(QByteArray &p, QString name, quint16 type, const QByteArray &data, quint32 ttl,
            bool unique = true) {
    p += encodedName(name);
    add16(p, type);
    add16(p, unique ? 0x8001 : 1);
    add32(p, ttl);
    add16(p, quint16(data.size()));
    p += data;
}
} // namespace
Discovery::Discovery(QObject *parent) : QObject(parent) {
    udp.bind(QHostAddress::AnyIPv4, 5353, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint);
    udp.setSocketOption(QAbstractSocket::MulticastTtlOption, 255);
    unicast.bind(QHostAddress::AnyIPv4, quint16(0));
    unicast.setSocketOption(QAbstractSocket::MulticastTtlOption, 255);
    receiveTimer.setSingleShot(true);
    connect(&receiveTimer, &QTimer::timeout, this, [this] {
        const bool moreMulticast = readDatagrams(udp);
        const bool moreUnicast = readDatagrams(unicast);
        if (moreMulticast || moreUnicast)
            receiveTimer.start();
    });
    for (auto *socket : {&udp, &unicast})
        connect(socket, &QUdpSocket::readyRead, this, [this, socket] {
            if (!receiveTimer.isActive() && socket->hasPendingDatagrams())
                receiveTimer.start();
        });
    timer.setInterval(5000);
    connect(&timer, &QTimer::timeout, this, &Discovery::refresh);
    timer.start();
    QTimer::singleShot(0, this, &Discovery::refresh);
}
bool Discovery::readDatagrams(QUdpSocket &socket) {
    // Let Qt process window events even when the LAN keeps the receive queue full.
    for (int remaining = 32; remaining > 0 && socket.hasPendingDatagrams(); --remaining) {
        const auto size = socket.pendingDatagramSize();
        if (size < 0)
            return false;
        QByteArray p(int(size), 0);
        QHostAddress source;
        quint16 port = 0;
        if (socket.readDatagram(p.data(), p.size(), &source, &port) < 0)
            return false;
        if (!ConnectClient::localAddress(source))
            continue;
        if (&socket == &unicast &&
            (port != 5353 || number(p, 0) != unicastQueryId || !(number(p, 2) & 0x8000)))
            continue;
        ingest(p);
    }
    return socket.hasPendingDatagrams();
}
void Discovery::query(const QString &name, quint16 type) {
    const auto encoded = encodedName(name);
    if (name.isEmpty() || encoded.isEmpty())
        return;
    QByteArray p(12, 0);
    p[5] = 1;
    p += encoded;
    add16(p, type);
    add16(p, 1);
    // An ephemeral source port also lets responders return a legacy unicast reply directly.
    auto direct = p;
    direct[1] = char(unicastQueryId);
    for (const auto &iface : QNetworkInterface::allInterfaces()) {
        if (!lanInterface(iface))
            continue;
        if (multicastInterfaces.contains(iface.index())) {
            udp.setMulticastInterface(iface);
            udp.writeDatagram(p, mdnsGroup, 5353);
        }
        unicast.setMulticastInterface(iface);
        unicast.writeDatagram(direct, mdnsGroup, 5353);
    }
}
Discovery::~Discovery() {
    announce(0);
}
void Discovery::refresh() {
    QSet<int> active;
    for (const auto &iface : QNetworkInterface::allInterfaces()) {
        if (lanInterface(iface) &&
            (multicastInterfaces.contains(iface.index()) || udp.joinMulticastGroup(mdnsGroup, iface)))
            active.insert(iface.index());
    }
    for (int index : multicastInterfaces - active)
        udp.leaveMulticastGroup(mdnsGroup, QNetworkInterface::interfaceFromIndex(index));
    multicastInterfaces = active;
    announce();
    query("_velune-player._tcp.local", 12);
    auto now = QDateTime::currentMSecsSinceEpoch();
    QSet<QString> missingAddresses;
    for (auto it = records.begin(); it != records.end();) {
        if (now - it->seen > 20000) {
            it = records.erase(it);
            continue;
        }
        // Follow up once per refresh, after the rest of each answer has been read.
        if (!it->port || it->target.isEmpty())
            query(it.key(), 33);
        if (!it->protocol || it->id.isEmpty())
            query(it.key(), 16);
        if (!it->target.isEmpty() && !addresses.contains(it->target))
            missingAddresses.insert(it->target);
        ++it;
    }
    for (const auto &target : missingAddresses)
        query(target, 1);
    notifyDevicesChanged();
}
QList<Device> Discovery::devices() const {
    QList<Device> result;
    for (const auto &r : records) {
        const auto h = addresses.value(r.target);
        if (r.protocol == 4 && r.id.size() == 64 && r.id != localId && r.port > 0 &&
            ConnectClient::localAddress(QHostAddress(h)))
            result.append({r.name, h, r.id, r.port});
    }
    return result;
}
void Discovery::notifyDevicesChanged() {
    auto current = devices();
    if (current != publishedDevices) {
        publishedDevices = std::move(current);
        emit changed();
    }
}
void Discovery::ingest(const QByteArray &p) {
    if (p.size() < 12)
        return;
    int offset = 12;
    int questions = number(p, 4), count = number(p, 6) + number(p, 8) + number(p, 10);
    if (questions > 128 || count > 512)
        return;
    const bool response = number(p, 2) & 0x8000;
    bool requested = false;
    for (int i = 0; i < questions; ++i) {
        const auto question = dnsName(p, offset);
        offset += 4;
        if (question.isEmpty() || offset > p.size())
            return;
        requested |= question == "_velune-player._tcp.local" ||
                     question == "velune-" + localId.left(16) + ".local" || question == localInstance.toLower();
    }
    if (!response) {
        if (localPort && requested)
            announce();
        return;
    }
    for (int i = 0; i < count; ++i) {
        auto name = dnsName(p, offset);
        if (name.isEmpty() || offset + 10 > p.size())
            return;
        auto type = number(p, offset), len = number(p, offset + 8);
        const bool goodbye = number(p, offset + 4) == 0 && number(p, offset + 6) == 0;
        offset += 10;
        int end = offset + len;
        if (end > p.size())
            return;
        int at = offset;
        const auto ownInstance = localInstance.toLower();
        if (type == 12 && name == "_velune-player._tcp.local") {
            auto instance = dnsName(p, at, false);
            const auto key = instance.toLower();
            if (goodbye)
                records.remove(key);
            else if (!key.isEmpty() && key != ownInstance) {
                auto &r = records[key];
                if (r.name.isEmpty())
                    r.name = instance.section("._velune-player", 0, 0);
                r.seen = QDateTime::currentMSecsSinceEpoch();
            }
        } else if ((type == 33 || type == 16) && name != ownInstance &&
                   name.endsWith("._velune-player._tcp.local")) {
            if (goodbye) {
                records.remove(name);
                offset = end;
                continue;
            }
            auto &r = records[name];
            r.seen = QDateTime::currentMSecsSinceEpoch();
            if (type == 33 && len >= 6) {
                r.port = number(p, offset + 4);
                at = offset + 6;
                r.target = dnsName(p, at);
            }
            if (type == 16)
                while (at < end) {
                    int l = quint8(p[at++]);
                    if (at + l > end)
                        return;
                    auto txt = p.mid(at, l);
                    at += l;
                    auto eq = txt.indexOf('=');
                    if (eq < 0)
                        continue;
                    auto k = txt.left(eq), v = txt.mid(eq + 1);
                    if (k == "id")
                        r.id = QString::fromUtf8(v);
                    if (k == "protocol")
                        r.protocol = v.toInt();
                    if (k == "name")
                        r.name = QString::fromUtf8(v);
                }
        } else if (type == 1 && len == 4) {
            const auto address = QString("%1.%2.%3.%4")
                                  .arg(quint8(p[offset]))
                                  .arg(quint8(p[offset + 1]))
                                  .arg(quint8(p[offset + 2]))
                                  .arg(quint8(p[offset + 3]));
            if (!goodbye)
                addresses[name] = address;
            else if (addresses.value(name) == address)
                addresses.remove(name);
        }
        offset = end;
    }
    notifyDevicesChanged();
}
void Discovery::advertise(QString identity, quint16 port, QString name) {
    if (localPort && (identity != localId || port != localPort))
        announce(0);
    localId = identity;
    localPort = port;
    localName = name.replace('.', '-').left(40);
    const auto label = localName.isEmpty()
                           ? QString("Desktop")
                           : QString(localName).replace(QRegularExpression("[^A-Za-z0-9_-]"), "-").left(32);
    localInstance = "Velune-" + label + '-' + localId.left(8) + "._velune-player._tcp.local";
    announce();
}
void Discovery::announce(quint32 ttl) {
    if (localId.size() != 64 || !localPort)
        return;
    const auto target = "velune-" + localId.left(16) + ".local";
    // The fingerprint suffix avoids service-name collisions on multi-device LANs.
    const auto instance = localInstance;
    const auto service = QString("_velune-player._tcp.local");
    for (const auto &iface : QNetworkInterface::allInterfaces()) {
        if (!lanInterface(iface))
            continue;
        for (const auto &entry : iface.addressEntries()) {
            const auto address = entry.ip();
            if (address.protocol() != QAbstractSocket::IPv4Protocol || !ConnectClient::localAddress(address))
                continue;
            QByteArray packet(12, 0);
            packet[2] = char(0x84);
            packet[7] = 4;
            record(packet, service, 12, encodedName(instance), ttl, false);
            QByteArray srv(4, 0);
            add16(srv, localPort);
            srv += encodedName(target);
            record(packet, instance, 33, srv, ttl);
            QByteArray txt;
            for (const auto &value : {QByteArray("id=") + localId.toUtf8(), QByteArray("protocol=4"),
                                      QByteArray("name=") + localName.toUtf8(), QByteArray("renderer=1")}) {
                txt.append(char(value.size()));
                txt += value;
            }
            record(packet, instance, 16, txt, ttl);
            QByteArray ip;
            add32(ip, address.toIPv4Address());
            record(packet, target, 1, ip, ttl);
            udp.setMulticastInterface(iface);
            udp.writeDatagram(packet, mdnsGroup, 5353);
        }
    }
}
} // namespace velune
