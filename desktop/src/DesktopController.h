#pragma once
#include "shade/ShadeLibrary.h"
#include "shade/ShadeSearch.h"
#include "DesktopUpdater.h"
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
    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY updateChanged)
    Q_PROPERTY(bool checkingForUpdates READ checkingForUpdates NOTIFY updateChanged)
    Q_PROPERTY(QString updateStatus READ updateStatus NOTIFY updateChanged)
  public:
    DesktopController(Library *, MusicService *, ConnectClient *, Discovery *, QObject *parent = nullptr);
    QVariantMap state() const {
        return view.toVariantMap();
    }
    qreal playbackPosition() const;
    Q_INVOKABLE void action(QString name, QVariantMap args = {});
    Q_INVOKABLE QString artwork(QVariantMap track) const;
    bool updateAvailable() const { return updater.updateAvailable(); }
    bool checkingForUpdates() const { return updater.checking(); }
    QString updateStatus() const { return updater.status(); }
    Q_INVOKABLE void checkForUpdates() { updater.checkForUpdates(); }
    Q_INVOKABLE void installUpdate() { updater.installUpdate(); }

  signals:
    void changed();
    void updateChanged();
    void playbackPositionChanged();
    void notification(QString text);
    void downloadFolderRequired();
    void restorePreviewReady();

  private:
    Library *library;
    MusicService *music;
    ConnectClient *connectClient;
    Discovery *discovery;
    shade::RecentSearches recentSearches;
    BackupService *backup;
    DesktopUpdater updater;
    QJsonObject view;
    qreal playbackBasePosition = 0;
    QElapsedTimer remotePosition;
    QTimer progressTimer, catalogRefreshTimer;
    QString section = "songs", scope = "all", sort = "added", query, filter = "songs", source = "online";
    bool descending = true;
    QJsonArray display;
    QString libraryQuery;
    shade::libview::Recents libraryRecents;
    QString libraryRecentsFile;
    QString openedContext; // player context of the collection page being shown ("playlist:<id>", "album:<id>", ...)
    void refreshLibrary();
    void refreshRecentSearches();
    void recordRecentSearchItem(const QJsonObject &item);
    void recordPlayContext(const QString &context);
    QString playContext(const QJsonObject &item, const QJsonArray &items) const;
    bool openLink(const QString &text);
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
    void updateGroupedSearchView(const QJsonObject &state);
    void runGroupedSearch();
    QJsonObject groupedTopResult;
    QJsonArray groupedDisplaySongs, groupedDisplayArtists, groupedDisplayAlbums, groupedDisplayPlaylists;
    QString groupedFilter = "all", groupedVisibleKind;
    void open(QJsonObject);
    QList<Track> tracks(QJsonArray) const;
};
} // namespace velune
