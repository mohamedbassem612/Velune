#pragma once
#include <QMap>
#include <QObject>
#include <QSet>
#include <QTimer>
#include <QUdpSocket>
namespace velune {
struct Device {
    QString name, host, id;
    quint16 port = 0;
    bool operator==(const Device &) const = default;
};
class Discovery : public QObject {
    Q_OBJECT
  public:
    explicit Discovery(QObject *parent = nullptr);
    ~Discovery() override;
    QList<Device> devices() const;
    void refresh();
    void ingest(const QByteArray &packet);
    void advertise(QString identity, quint16 port, QString name);
  signals:
    void changed();

  private:
    QUdpSocket udp, unicast;
    QTimer timer, receiveTimer;
    QSet<int> multicastInterfaces;
    struct Record {
        QString target, name, id;
        quint16 port = 0;
        int protocol = 0;
        qint64 seen = 0;
    };
    QMap<QString, Record> records;
    QMap<QString, QString> addresses;
    QList<Device> publishedDevices;
    QString localId, localName, localInstance;
    quint16 localPort = 0;
    void announce(quint32 ttl = 120);
    void query(const QString &name, quint16 type);
    bool readDatagrams(QUdpSocket &socket);
    void notifyDevicesChanged();
};
} // namespace velune
