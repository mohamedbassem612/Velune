#pragma once
#include "services/BackupService.h"
#include "services/Discovery.h"
#include "services/MusicService.h"
#include <QElapsedTimer>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QVariantMap>
namespace velune {
class DesktopController : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap state READ state NOTIFY changed)
    Q_PROPERTY(qreal playbackPosition READ playbackPosition NOTIFY playbackPositionChanged)
  public:
    DesktopController(Library *, MusicService *, ConnectClient *, Discovery *, QObject *parent = nullptr);
    QVariantMap state() const {
        return view.toVariantMap();
    }
    qreal playbackPosition() const;
    Q_INVOKABLE void action(QString name, QVariantMap args = {});
    Q_INVOKABLE QString artwork(QVariantMap track) const;
  signals:
    void changed();
    void playbackPositionChanged();
    void notification(QString text);
    void downloadFolderRequired();
    void restorePreviewReady();

  private:
    Library *library;
    MusicService *music;
    ConnectClient *connectClient;
    Discovery *discovery;
    BackupService *backup;
    QJsonObject view;
    qreal playbackBasePosition = 0;
    QElapsedTimer remotePosition;
    QTimer progressTimer, catalogRefreshTimer;
    QString section = "songs", scope = "all", sort = "added", query, filter = "songs", source = "online";
    bool descending = true;
    QJsonArray display;
    QJsonArray decorate(QJsonArray) const;
    QJsonObject downloadsView() const;
    void refreshAccount();
    void refreshCatalog();
    void refreshConnections();
    void updatePlaybackView(const QJsonObject &state);
    QNetworkAccessManager lyricsNetwork;
    QNetworkReply *lyricsReply = nullptr;
    void loadLyrics();
    void search();
    void open(QJsonObject);
    QList<Track> tracks(QJsonArray) const;
};
} // namespace velune
