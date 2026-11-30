#pragma once
#include <QJsonArray>
#include <QJsonObject>
#include <QMap>
#include <QObject>
#include <QSslConfiguration>
#include <QSslSocket>
#include <QTimer>
namespace velune {
// Auxiliary peer links carry media directly; session ownership stays serialized by the coordinator.
class ConnectMesh : public QObject {
    Q_OBJECT
  public:
    ConnectMesh(QString identity, QSslConfiguration, QObject *parent);
    void update(QString sessionId, QJsonArray members);
    void clear();
    void invite(QJsonObject endpoint, QJsonObject request);
    void probe(QJsonArray members);
    QStringList peers() const;
    bool send(QString peer, QJsonObject message);
  signals:
    void message(QString peer, QJsonObject);
    void lost(QString peer);
    void presence(QString peer, QJsonObject);
  private:
    struct Link {
        QSslSocket *socket;
        QByteArray buffer;
        qint64 incoming = 0, outgoing = 0;
        bool identified = false, ready = false;
        qint64 received = 0;
    };
    QString id, session;
    QJsonObject invitation;
    bool probing = false;
    QSslConfiguration tls;
    QJsonArray endpoints;
    QMap<QString, Link> links;
    QTimer tick;
    void refresh();
    void open(QJsonObject);
    void close(QString);
    void read(QString);
    void write(QString, QJsonObject);
};
} // namespace velune
