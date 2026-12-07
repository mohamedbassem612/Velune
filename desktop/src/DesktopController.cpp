#include "DesktopController.h"
#include <optional>
#include "LibrarySort.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QFileInfo>
#include <QFontDatabase>
#include <QUrl>
#include <QUrlQuery>
#include <QRegularExpression>
#include <QJsonDocument>
#include <limits>
#include <QUuid>
namespace velune {
void DesktopController::loadLyrics() {
    const auto track = Track::fromWire(music->playback()["song"].toObject());
    if (lyricsReply) {
        lyricsReply->disconnect(this);
        lyricsReply->abort();
        lyricsReply->deleteLater();
        lyricsReply = nullptr;
    }
    const auto cached = music->connectedLyrics(track.id);
    view["lyrics"] = cached;
    static const QRegularExpression timestamp(QStringLiteral(R"((?:^|\n)\s*\[\d+:[0-5]\d(?:[.:]\d{1,3})?\])"));
    if (cached.contains(timestamp) || track.id.isEmpty() || track.title.isEmpty() || track.artist.isEmpty()) {
        emit changed();
        return;
    }
    QUrl url("https://lrclib.net/api/search");
    QUrlQuery query;
    query.addQueryItem("track_name", track.title);
    query.addQueryItem("artist_name", track.artist);
    url.setQuery(query);
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", "Velune Desktop/0.3.0");
    request.setTransferTimeout(15000);
    lyricsReply = lyricsNetwork.get(request);
    connect(lyricsReply, &QNetworkReply::finished, this, [this, track, cached] {
        auto *reply = lyricsReply;
        lyricsReply = nullptr;
        reply->deleteLater();
        QString lyrics;
        int best = std::numeric_limits<int>::max();
        const bool failed = reply->error() != QNetworkReply::NoError;
        if (!failed) {
            const auto matches = QJsonDocument::fromJson(reply->readAll()).array();
            for (const auto &value : matches) {
                const auto item = value.toObject();
                auto text = item["syncedLyrics"].toString();
                if (text.isEmpty())
                    text = item["plainLyrics"].toString();
                const int distance = qAbs(item["duration"].toInt() - track.duration);
                if (!text.isEmpty() && (distance < best || (distance == best && !lyrics.contains(timestamp) && text.contains(timestamp)))) {
                    best = distance;
                    lyrics = text;
                }
            }
        }
        if (!lyrics.isEmpty())
            music->cacheLyrics(track.id, lyrics);
        if (music->playback()["song"].toObject()["id"].toString() == track.id) {
            view["lyrics"] = lyrics.isEmpty() && !cached.isEmpty() ? cached : failed ? QStringLiteral("Could not load lyrics. Open Lyrics to retry.") : lyrics;
            emit changed();
        }
    });
    if (cached.isEmpty())
        view["lyrics"] = "Loading lyrics…";
    emit changed();
}
DesktopController::DesktopController(Library *l, MusicService *m, ConnectClient *c, Discovery *d, QObject *p)
    : QObject(p), library(l), music(m), connectClient(c), discovery(d),
      recentSearches(l->directory() + "/recent-searches.json") {
    backup = new BackupService(l->directory(), this);
    connect(&updater, &DesktopUpdater::changed,
        this, &DesktopController::updateChanged);
connect(&updater, &DesktopUpdater::restartRequested,
        this, [] {
            QCoreApplication::exit(43);
        });
    catalogRefreshTimer.setSingleShot(true);
    connect(&catalogRefreshTimer, &QTimer::timeout, this, &DesktopController::refreshCatalog);
    const auto scheduleCatalogRefresh = [this] {
        if (!catalogRefreshTimer.isActive())
            catalogRefreshTimer.start();
    };
    connect(l, &Library::error, this, &DesktopController::notification);
    connect(m->libraryCatalog(), &LibraryCatalog::changed, this, scheduleCatalogRefresh);
    connect(m->libraryCatalog(), &LibraryCatalog::busyChanged, this, [this](bool busy) {
        view["refreshing"] = busy;
        emit changed();
    });
    const auto updateAccount = [this] {
        refreshAccount();
        emit changed();
    };
    connect(m, &MusicService::authenticationChanged, this, updateAccount);
    connect(m, &MusicService::loginPendingChanged, this, updateAccount);
    connect(m, &MusicService::playbackChanged, this, [this](QJsonObject state, bool positionOnly) {
        if (positionOnly) {
            playbackBasePosition = state["position"].toDouble();
            emit playbackPositionChanged();
            return;
        }
        if (connectClient->connected() && !connectClient->rendersLocally() && state["playing"].toBool() &&
            state["playbackState"].toInt(3) == 3) {
            remotePosition.restart();
            if (!progressTimer.isActive())
                progressTimer.start();
        } else {
            remotePosition.invalidate();
            progressTimer.stop();
        }
        updatePlaybackView(state);
        emit changed();
        emit playbackPositionChanged();
    });
    progressTimer.setInterval(150);
    connect(&progressTimer, &QTimer::timeout, this, [this] {
        if (!connectClient->connected() || !remotePosition.isValid() || remotePosition.elapsed() >= 2000)
            progressTimer.stop();
        emit playbackPositionChanged();
    });
    connect(m, &MusicService::message, this, &DesktopController::notification);
    connect(m->downloads(), &DownloadService::changed, this, [this, scheduleCatalogRefresh] {
        const auto downloads = downloadsView();
        if (downloads["items"] != view["downloads"].toObject()["items"])
            scheduleCatalogRefresh();
        view["downloads"] = downloads;
        emit changed();
    });
    connect(m->cacheStorage(), &CacheStorage::changed, this, [this, scheduleCatalogRefresh] {
        const auto cache = music->cacheStorage()->state();
        if (cache == view["cache"].toObject())
            return;
        view["cache"] = cache;
        scheduleCatalogRefresh();
    });
    connect(backup, &BackupService::message, this, &DesktopController::notification);
    connect(backup, &BackupService::previewReady, this, [this] {
        view["restorePreview"] = backup->preview();
        emit changed();
        emit restorePreviewReady();
    });
    connect(m->downloads(), &DownloadService::folderRequired, this,
            &DesktopController::downloadFolderRequired);
    connect(c, &ConnectClient::error, this, &DesktopController::notification);
    const auto updateConnections = [this] {
        refreshConnections();
        emit changed();
        emit playbackPositionChanged();
    };
    connect(c, &ConnectClient::statusChanged, this, [this, updateConnections](QString text) {
        view["connection"] = text;
        updateConnections();
    });
    connect(c, &ConnectClient::stateChanged, this, updateConnections);
    connect(c, &ConnectClient::presenceChanged, this, updateConnections);
    connect(d, &Discovery::changed, this, updateConnections);
    connect(m->searchSystem(), &SearchEngine::pageReady, this, [this](QJsonObject page, bool) {
        auto items = page["items"].toArray();
        if (items.isEmpty())
            for (auto group : page["groups"].toArray())
                for (auto item : group.toObject()["items"].toArray())
                    items.append(item);
        display = items;
        view["results"] = decorate(display);
        view["continuation"] = page["continuation"];
        emit changed();
    });
    connect(m->searchSystem(), &SearchEngine::busyChanged, this, [this](bool busy) {
        view["searchBusy"] = busy;
        emit changed();
    });
    connect(m->searchSystem(), &SearchEngine::settingsChanged, this, scheduleCatalogRefresh);
    connect(m->searchSystem(), &SearchEngine::historyChanged, this, [this] {
        view["history"] = QJsonArray::fromStringList(music->searchSystem()->history());
        emit changed();
    });
    connect(m, &MusicService::suggestionsReady, this, [this](QJsonObject suggestions) {
        view["suggestions"] = suggestions;
        emit changed();
    });
    connect(m, &MusicService::results, this, [this](QList<Track> list) {
        display = {};
        for (auto t : list)
            display.append(t.wire());
        view["results"] = decorate(display);
        emit changed();
    });
    connect(m, &MusicService::collectionLoaded, this, [this](QString token, QList<Track> list) {
        if (view["collectionId"] != token)
            return;
        QJsonArray items;
        for (auto track : list)
            items.append(track.wire());
        view["collection"] = decorate(items);
        view["collectionBusy"] = false;
        emit changed();
    });
connect(music, &MusicService::homeShelvesReady, this,
        [this](QJsonArray shelves) {
            QJsonArray decoratedShelves;
            for (const auto &value : shelves) {
                auto shelf = value.toObject();
                shelf["items"] = decorate(shelf["items"].toArray());
                decoratedShelves.append(shelf);
            }
            view["homeShelves"] = decoratedShelves;
            emit changed();
        });
connect(music, &MusicService::newReleasesReady, this,
        [this](QJsonArray releases) {
            QJsonArray decoratedReleases;
            for (const auto &value : releases) {
                auto shelf = value.toObject();
                shelf["items"] = decorate(shelf["items"].toArray());
                decoratedReleases.append(shelf);
            }
            view["newReleases"] = decoratedReleases;
            emit changed();
        });
connect(music, &MusicService::groupedSearchChanged, this,
        [this](QJsonObject state) { updateGroupedSearchView(state); });
connect(music, &MusicService::artistPageReady, this,
        [this](QString browseId, QJsonObject page) {
            // Ignore results belonging to an artist that is no longer open.
            if (view["artistId"].toString() != browseId)
                return;
            if (page.isEmpty()) {
                view["artistPageBusy"] = false;
                view["artistPageError"] = true;
                emit changed();
                return;
            }
            // Decorate the four named artist sections.
            for (const auto *key : {
                     "popularSongs",
                     "albums",
                     "singles",
                     "relatedArtists"
                 }) {
                page[key] = decorate(page[key].toArray());
            }
            // Also decorate the generic sections while preserving their titles.
            QJsonArray sections;
            for (const auto &value : page["sections"].toArray()) {
                auto section = value.toObject();
                section["items"] = decorate(section["items"].toArray());
                sections.append(section);
            }
            page["sections"] = sections;
            view["artistPage"] = page;
            view["artistSections"] = sections;
            view["artistPageBusy"] = false;
            view["artistPageError"] = false;
            emit changed();
        });
    connect(music, &MusicService::moodsReady, this,
            [this](QJsonArray moods) {
                view["moods"] = moods;
                emit changed();
            });
    connect(music, &MusicService::moodCategoryReady, this,
            [this](QString title, QJsonArray shelves) {
                QJsonArray decoratedShelves;
                for (const auto &value : shelves) {
                    auto shelf = value.toObject();
                    shelf["items"] = decorate(shelf["items"].toArray());
                    decoratedShelves.append(shelf);
                }
                view["moodCategory"] = QJsonObject{
                    {"title", title},
                    {"shelves", decoratedShelves}
                };
                emit changed();
            });
    connect(m, &MusicService::collectionFailed, this, [this](QString, QString reason) {
        view["collectionBusy"] = false;
        emit changed();
        emit notification(reason);
    });
    view["refreshing"] = music->libraryCatalog()->busy();
    view["cache"] = music->cacheStorage()->state();
    view["systemFont"] = QFontDatabase::systemFont(QFontDatabase::GeneralFont).family();
    view["version"] = QCoreApplication::applicationVersion();
    view["history"] = QJsonArray::fromStringList(music->searchSystem()->history());
    libraryRecentsFile = l->directory() + "/library-recents.json";
    libraryRecents = shade::libview::Recents::load(libraryRecentsFile);
    // First run of the new recent searches: carry over the queries the old history kept (newest first there).
    if (!recentSearches.fileExists()) {
        const auto old = music->searchSystem()->history();
        for (int i = old.size() - 1; i >= 0; --i)
            recentSearches.recordQuery(old[i]);
    }
    view["recentSearches"] = recentSearches.toJson();
    refreshAccount();
    refreshConnections();
    refreshCatalog();
}
QString DesktopController::artwork(QVariantMap map) const {
    auto id = map["id"].toString();
    const auto downloadedCover = music->downloads()->cover(id);
    if (!downloadedCover.isEmpty())
        return QUrl::fromLocalFile(downloadedCover).toString();
    auto local = music->connectedCover(id);
    if (!local.isEmpty())
        return QUrl::fromLocalFile(local).toString();
    QUrl url(map["thumbnail"].toString());
    auto host = url.host().toLower();
    if (url.scheme() == "https" && url.userInfo().isEmpty() && url.port(443) == 443 &&
        (host == "i.ytimg.com" || host == "yt3.ggpht.com" || host.endsWith(".googleusercontent.com") ||
         host.endsWith(".ggpht.com")))
        return url.toString();
    return {};
}
QJsonArray DesktopController::decorate(QJsonArray entries) const {
    QJsonArray result;
    for (auto v : entries) {
        auto o = v.toObject();
        o["artwork"] = artwork(o.toVariantMap());
        o["artist"] = Track::fromWire(o).artist;
        o["liked"] = library->liked(o["id"].toString());
        o["downloaded"] = music->downloads()->contains(o["id"].toString());
        result.append(o);
    }
    return result;
}
QList<Track> DesktopController::tracks(QJsonArray items) const {
    QList<Track> list;
    for (auto v : items) {
        auto o = v.toObject();
        if (o["kind"].toString("song") == "song" && !o["id"].toString().isEmpty())
            list.append(Track::fromWire(o));
    }
    return list;
}
QJsonObject DesktopController::downloadsView() const {
    auto downloads = music->downloads()->state();
    downloads["items"] = decorate(downloads["items"].toArray());
    return downloads;
}
void DesktopController::refreshAccount() {
    view["account"] = music->accountName();
    view["email"] = music->accountEmail();
    view["loggedIn"] = music->loggedIn();
    view["loginPending"] = music->loginPending();
}
namespace {
// The Library tab a catalog section is (ShadeTube keeps one sort and one view per tab); History has none.
std::optional<shade::libview::Tab> libraryTab(const QString &section) {
    using shade::libview::Tab;
    if (section == "playlists")
        return Tab::Playlists;
    if (section == "albums")
        return Tab::Albums;
    if (section == "artists")
        return Tab::Artists;
    return std::nullopt;
}
} // namespace

void DesktopController::refreshLibrary() {
    auto catalog = music->libraryCatalog();
    const auto settings = music->searchSystem()->settings();
    // Recents / Added / Alpha / Creator are ShadeTube's sorts (LibrarySort); the catalog only supplies the entries.
    static const QStringList shadeSorts{"recents", "added", "alpha", "creator", "name", "artist"};
    const bool shadeSort = shadeSorts.contains(sort) && section != "history";
    const QString catalogSort = shadeSort ? "added" : sort;
    const auto entries = catalog->entries(section, scope, catalogSort, descending, settings);
    QJsonArray history;
    if (sort == "recents")
        history = catalog->entries("history", "all", "added", true, settings);
    // History keeps its own order (newest first); only the filter applies.
    const auto decorated = decorate(entries);
    view["library"] = LibrarySort::apply(decorated, history, libraryQuery, shadeSort ? sort : QString("source"),
                                         descending, &libraryRecents);
    view["libraryTotal"] = decorated.size();
    // "name" / "artist" are the earlier ids of Alphabetical / Creator.
    view["librarySort"] = sort == "name" ? QString("alpha") : sort == "artist" ? QString("creator") : sort;
    const auto tab = libraryTab(section);
    view["libraryTab"] = tab ? shade::libview::tabId(*tab) : QString();
    view["libraryView"] = tab ? shade::libview::viewId(shade::libview::viewFor(
                                    catalog->preferences()["libraryViews"].toObject()[shade::libview::tabId(*tab)].toString()))
                              : QString("list");
}
void DesktopController::refreshRecentSearches() {
    view["recentSearches"] = recentSearches.toJson();
    emit changed();
}
void DesktopController::recordRecentSearchItem(const QJsonObject &item) {
    const auto kind = item["kind"].toString("song");
    if (kind != "artist" && kind != "album" && kind != "song" && kind != "playlist")
        return;
    recentSearches.record(shade::RecentItem::fromResult(item));
    refreshRecentSearches();
}
void DesktopController::recordPlayContext(const QString &context) {
    if (context.isEmpty())
        return;
    if (!libraryRecents.record(context, QDateTime::currentMSecsSinceEpoch()))
        return;
    libraryRecents.save(libraryRecentsFile);
    if (sort == "recents") {
        refreshLibrary();
        emit changed();
    }
}
// The library collection a play request belongs to: the collection itself, or the page that is open when the played
// songs are that page's.
QString DesktopController::playContext(const QJsonObject &item, const QJsonArray &items) const {
    const auto kind = item["kind"].toString();
    const auto id = item["id"].toString();
    if ((kind == "playlist" || kind == "album" || kind == "artist") && !id.isEmpty())
        return kind + ":" + (kind == "artist" ? item["browseId"].toString(id) : id);
    if (kind == "auto" && id == "auto:liked")
        return "liked";
    if (!item.isEmpty() || items.isEmpty() || openedContext.isEmpty())
        return {};
    const auto first = items.first().toObject()["id"].toString();
    if (first.isEmpty())
        return {};
    const auto contains = [&first](const QJsonArray &songs) {
        for (const auto &value : songs)
            if (value.toObject()["id"].toString() == first)
                return true;
        return false;
    };
    if (contains(view["collection"].toArray()))
        return openedContext;
    const auto page = view["artistPage"].toObject();
    if (contains(page["popularSongs"].toArray()))
        return openedContext;
    for (const auto &section : page["sections"].toArray())
        if (contains(section.toObject()["items"].toArray()))
            return openedContext;
    return {};
}
bool DesktopController::openLink(const QString &text) {
    const auto link = shade::parseLink(text);
    if (!link)
        return false;
    switch (link.kind) {
    case shade::LinkKind::YouTubeVideo: {
        Track track;
        track.id = link.id;
        track.title = "YouTube video";
        track.musicVideo = true;
        music->play({track});
        break;
    }
    case shade::LinkKind::YouTubePlaylist:
        music->playBrowse({}, link.id);
        break;
    case shade::LinkKind::YtmAlbum:
        open(QJsonObject{{"kind", "album"}, {"id", link.id}, {"title", "Album"}});
        break;
    case shade::LinkKind::YtmArtist:
        open(QJsonObject{{"kind", "artist"}, {"id", link.id}, {"browseId", link.id}, {"title", "Artist"}});
        break;
    default:
        emit notification("Velune opens YouTube and YouTube Music links. Paste one of those, or search by name.");
        break;
    }
    return true;
}
void DesktopController::refreshCatalog() {
    auto catalog = music->libraryCatalog();
    refreshLibrary();
    auto home = catalog->entries("songs", "all", "added", true);
    while (home.size() > 9)
        home.removeLast();
    view["home"] = decorate(home);
    if (!view.contains("moods")) { view["moods"] = QJsonArray{}; view["moodCategory"] = QJsonObject{}; music->loadMoods(); }
    view["homeShelves"] = QJsonArray{};
    view["newReleases"] = QJsonArray{};
    view["concerts"] = QJsonArray{};
    view["upcoming"] = QJsonArray{};
    music->loadHomeShelves();
    music->loadNewReleases();
    auto recent = catalog->entries("history", "all", "added", true);
    while (recent.size() > 100)
        recent.removeLast();
    view["recentlyPlayed"] = decorate(recent);
    view["playlists"] = decorate(catalog->entries("playlists", "all", "added", true));
    view["stats"] = catalog->statistics();
    view["downloads"] = downloadsView();
    view["results"] = decorate(display);
    view["collection"] = decorate(view["collection"].toArray());
    view["settings"] = music->searchSystem()->settings();
    view["preferences"] = catalog->preferences();
    updatePlaybackView(music->playback());
    emit changed();
    emit playbackPositionChanged();
}
void DesktopController::refreshConnections() {
    const auto outputs = connectClient->peerInfo();
    view["renderer"] = connectClient->rendererName();
    view["connected"] = connectClient->connected();
    view["hasTarget"] = connectClient->hasTarget();
    view["local"] = !connectClient->hasTarget() || connectClient->rendersLocally();
    view["identity"] = connectClient->identity();
    QJsonArray devices;
    QSet<QString> connectedIds;
    for (auto output : outputs) {
        auto device = output.toObject();
        connectedIds.insert(device["id"].toString());
        device["connected"] = true;
        devices.append(device);
    }
    QJsonArray probeEndpoints;
    for (auto device : discovery->devices()) {
        if (connectedIds.contains(device.id))
            continue;
        const auto presence = connectClient->devicePresence(device.id);
        const bool hasPlayback = presence["hasQueue"].toBool();
        const bool playbackHere = hasPlayback && presence["rendererId"].toString() == device.id;
        devices.append(QJsonObject{
            {"id", device.id}, {"host", device.host}, {"port", device.port}, {"name", device.name},
            {"hasPlayback", hasPlayback}, {"playbackHere", playbackHere},
            {"playingHere", playbackHere && presence["playing"].toBool()}});
        probeEndpoints.append(QJsonObject{{"id", device.id}, {"host", device.host}, {"port", device.port}});
    }
    view["devices"] = devices;
    connectClient->probeDevices(probeEndpoints);
}
void DesktopController::updatePlaybackView(const QJsonObject &state) {
    playbackBasePosition = state["position"].toDouble();
    view["playback"] = state;
    auto song = state["song"].toObject();
    song["artwork"] = artwork(song.toVariantMap());
    song["artist"] = Track::fromWire(song).artist;
    song["liked"] = library->liked(song["id"].toString());
    view["song"] = song;
}
qreal DesktopController::playbackPosition() const {
    const auto state = view["playback"].toObject();
    const auto position = playbackBasePosition;
    if (remotePosition.isValid() && connectClient->connected() && !connectClient->rendersLocally()) {
        const auto advance = qBound(qint64(0), remotePosition.elapsed(), qint64(2000)) * state["speed"].toDouble(1);
        const auto duration = state["duration"].toDouble();
        return duration > 0 ? qMin(position + advance, duration) : position + advance;
    }
    return position;
}
void DesktopController::updateGroupedSearchView(const QJsonObject &state)
{
    // Local side of the hybrid search: same query as the online grouped search.
    const auto localPage = SearchEngine::localPage(query, "all", music->localSearchItems());
    QHash<QString, QJsonArray> localByKind;
    for (const auto &value : localPage["groups"].toArray()) {
        const auto group = value.toObject();
        const auto title = group["title"].toString();
        const auto items = group["items"].toArray();
        if (title == "Songs") localByKind.insert("songs", items);
        else if (title == "Artists") localByKind.insert("artists", items);
        else if (title == "Albums") localByKind.insert("albums", items);
        else if (title == "Playlists") localByKind.insert("playlists", items);
    }
    const auto mergeItems = [](const QJsonArray &online, const QJsonArray &local) {
        QJsonArray merged;
        QSet<QString> seen;
        const auto appendUnique = [&merged, &seen](const QJsonArray &items) {
            for (const auto &value : items) {
                const auto item = value.toObject();
                const auto id = item["id"].toString();
                if (!id.isEmpty() && seen.contains(id)) continue;
                if (!id.isEmpty()) seen.insert(id);
                merged.append(item);
            }
        };
        appendUnique(online);
        appendUnique(local);
        return merged;
    };
    groupedTopResult = state["top"].toObject();
    groupedDisplaySongs = decorate(mergeItems(state["songs"].toArray(), localByKind.value("songs")));
    groupedDisplayArtists = decorate(mergeItems(state["artists"].toArray(), localByKind.value("artists")));
    groupedDisplayAlbums = decorate(mergeItems(state["albums"].toArray(), localByKind.value("albums")));
    groupedDisplayPlaylists = decorate(mergeItems(state["playlists"].toArray(), localByKind.value("playlists")));
    view["groupedTop"] = groupedTopResult;
    view["groupedSongs"] = groupedDisplaySongs;
    view["groupedArtists"] = groupedDisplayArtists;
    view["groupedAlbums"] = groupedDisplayAlbums;
    view["groupedPlaylists"] = groupedDisplayPlaylists;
    view["groupedSongsContinuation"] = state["songsContinuation"];
    view["groupedArtistsContinuation"] = state["artistsContinuation"];
    view["groupedAlbumsContinuation"] = state["albumsContinuation"];
    view["groupedPlaylistsContinuation"] = state["playlistsContinuation"];
    view["groupedSongsBusy"] = state["songsBusy"];
    view["groupedArtistsBusy"] = state["artistsBusy"];
    view["groupedAlbumsBusy"] = state["albumsBusy"];
    view["groupedPlaylistsBusy"] = state["playlistsBusy"];
    view["groupedSearchBusy"] = state["busy"];
    emit changed();
}
void DesktopController::runGroupedSearch()
{
    music->cancelGroupedSearch();
    music->cancelSearch();
    music->searchGrouped(query);
}
void DesktopController::open(QJsonObject item) {
    auto kind = item["kind"].toString("song");
    if (kind == "song") {
        music->play({Track::fromWire(item)});
        return;
    }
    if (kind == "artist") {
        const auto artistId = item["browseId"].toString(item["id"].toString());
        if (artistId.isEmpty())
            return;
        openedContext = "artist:" + artistId;
        view["artistId"] = artistId;
        view["artistTitle"] = item["title"];
        view["artistPage"] = QJsonObject{};
        view["artistSections"] = QJsonArray{};
        view["artistPageBusy"] = true;
        view["artistPageError"] = false;
        music->browseArtist(artistId);
        emit changed();
        return;
    }
    openedContext = playContext(item, {});
    view["collectionTitle"] = item["title"];
    view["collectionId"] = item["id"];
    view["collectionBusy"] = false;
    auto local = item["localTracks"].toArray();
    if (local.isEmpty())
        local = item["songs"].toArray();
    view["collection"] = decorate(local);
    if (local.isEmpty()) {
        view["collectionBusy"] = true;
        music->browseCollection(item["id"].toString(), Track::fromWire(item), kind == "artist");
    }
    emit changed();
}
void DesktopController::action(QString name, QVariantMap args) {
    auto a = QJsonObject::fromVariantMap(args);
    auto item = a["item"].toObject();
    if (name == "login")
        music->login();
    else if (name == "logout")
        music->logout();
    else if (name == "import") {
        QStringList paths;
        for (auto v : a["urls"].toArray()) {
            auto url = QUrl(v.toString());
            if (url.isLocalFile())
                paths.append(url.toLocalFile());
        }
        music->importAudio(paths);
    } else if (name == "downloadFolder") {
        const auto url = QUrl(a["url"].toString());
        if (url.isLocalFile() && music->downloads()->setFolder(url.toLocalFile()))
            music->downloads()->enqueue(tracks(a["items"].toArray()));
    } else if (name == "downloadScan")
        music->downloads()->scan();
    else if (name == "download") {
        auto items = a["items"].toArray();
        if (items.isEmpty() && !item.isEmpty())
            items.append(item);
        music->downloads()->enqueue(tracks(items));
    } else if (name == "cacheRefresh")
        music->cacheStorage()->refresh();
    else if (name == "cacheLimits")
        music->cacheStorage()->setLimits(a["audioMiB"].toInt(), a["imageMiB"].toInt());
    else if (name == "cacheClear")
        music->clearCache(a["kind"].toString());
    else if (name == "backupExport") {
        const QUrl url(a["url"].toString());
        music->checkpoint();
        if (url.isLocalFile() && library->checkpoint())
            backup->exportTo(url.toLocalFile());
    } else if (name == "backupInspect") {
        const QUrl url(a["url"].toString());
        if (url.isLocalFile())
            backup->inspect(url.toLocalFile());
    } else if (name == "backupRestore") {
        if (!music->canRestoreBackup()) {
            emit notification(
                "Finish or cancel downloads and disconnect active device transfers before restoring.");
        } else if (backup->stageRestore())
            QCoreApplication::exit(42);
    } else if (name == "downloadCancel")
        music->downloads()->cancel(a["id"].toString());
    else if (name == "refresh")
        music->refreshCatalog({"songs", "albums", "artists", "playlists"});
    else if (name == "library") {
        section = a["section"].toString(section);
        scope = a["scope"].toString(scope);
        descending = a["descending"].toBool(descending);
        auto catalog = music->libraryCatalog();
        if (const auto tab = libraryTab(section)) {
            // ShadeTube's Library: one sort per tab (Recents unless chosen), remembered; Artists have no Creator order.
            const QString id = shade::libview::tabId(*tab);
            auto sorts = catalog->preferences()["librarySorts"].toObject();
            if (a.contains("sort") && shade::libview::parseSort(a["sort"].toString())) {
                sorts[id] = shade::libview::sortId(shade::libview::sortFor(*tab, a["sort"].toString()));
                catalog->setPreferences(QJsonObject{{"librarySorts", sorts}});
            }
            sort = shade::libview::sortId(shade::libview::sortFor(*tab, sorts[id].toString()));
        } else {
            sort = a["sort"].toString(sort);
        }
        refreshLibrary();
        emit changed();
    } else if (name == "libraryView") {
        // Grid / list of the tab shown, remembered per tab.
        if (const auto tab = libraryTab(a["section"].toString(section))) {
            const QString id = shade::libview::tabId(*tab);
            auto views = music->libraryCatalog()->preferences()["libraryViews"].toObject();
            views[id] = shade::libview::viewId(shade::libview::viewFor(a["view"].toString()));
            music->libraryCatalog()->setPreferences(QJsonObject{{"libraryViews", views}});
            refreshLibrary();
            emit changed();
        }
    } else if (name == "libraryQuery") {
        libraryQuery = a["query"].toString();
        refreshLibrary();
        emit changed();
    } else if (name == "search") {
        query = a["query"].toString(query);
        if (a["submit"].toBool()) {
            // A pasted YouTube / YouTube Music link opens instead of being searched for.
            if (openLink(query))
                return;
            recentSearches.recordQuery(query);
            refreshRecentSearches();
        }
        groupedFilter = "all";
        groupedVisibleKind.clear();
        view["groupedFilter"] = groupedFilter;
        view["groupedVisibleKind"] = QString{};
        runGroupedSearch();
    } else if (name == "suggest")
        music->suggest(a["query"].toString());
    else if (name == "moodCategory") {
        const auto title = a["title"].toString();
        const auto params = a["params"].toString();
        if (title.isEmpty() || params.isEmpty())
            return;
        view["moodCategory"] = QJsonObject{
            {"title", title},
            {"shelves", QJsonArray{}}
        };
        emit changed();
        music->loadMoodCategory(title, params);
    }
    else if (name == "moodCategoryClose") {
        music->cancelMoodCategory();
        view["moodCategory"] = QJsonObject{};
        emit changed();
    }
    else if (name == "groupedFilter") {
        groupedFilter = a["filter"].toString("all");
        if (groupedFilter == "all" || groupedFilter == "songs" || groupedFilter == "artists" || groupedFilter == "albums" || groupedFilter == "playlists") {
            groupedVisibleKind = groupedFilter == "all" ? QString{} : groupedFilter;
            view["groupedFilter"] = groupedFilter;
            view["groupedVisibleKind"] = groupedVisibleKind;
            emit changed();
        }
    }
    else if (name == "groupedShowAll") {
        const auto kind = a["kind"].toString();
        if (kind == "songs" || kind == "artists" || kind == "albums" || kind == "playlists") {
            groupedVisibleKind = kind;
            view["groupedVisibleKind"] = kind;
            emit changed();
        }
    }
    else if (name == "groupedShowSections") {
        groupedVisibleKind.clear();
        view["groupedVisibleKind"] = QString{};
        emit changed();
    }
    else if (name == "groupedMore") {
        const auto kind = a["kind"].toString();
        music->searchGroupedMore(kind);
    }
    else if (name == "more")
        music->searchSystem()->loadMore();
    else if (name == "historyRemove") {
        music->searchSystem()->removeHistory(a["query"].toString());
        if (recentSearches.removeQuery(a["query"].toString()))
            refreshRecentSearches();
    } else if (name == "recentSearchRemove") {
        shade::RecentItem recent = shade::RecentItem::fromResult(item);
        recent.kind = a["kind"].toString(recent.kind);
        recent.id = a["id"].toString(recent.id);
        recent.title = a["title"].toString(recent.title);
        if (recentSearches.remove(recent)) {
            if (recent.isQuery())
                music->searchSystem()->removeHistory(recent.title);
            refreshRecentSearches();
        }
    } else if (name == "historyClear") {
        music->searchSystem()->clearHistory();
        recentSearches.clear();
        refreshRecentSearches();
    }
    else if (name == "listeningHistoryClear")
        music->libraryCatalog()->clearListeningHistory();
    else if (name == "explore")
        music->explore();
    else if (name == "open") {
        if (a["fromSearch"].toBool())
            recordRecentSearchItem(item);
        open(item);
    }
    else if (name == "play") {
        auto items = a["items"].toArray();
        auto list = tracks(items);
        if (list.isEmpty()) {
            if (!item.isEmpty())
                open(item);
            else
                emit notification("Choose a song first.");
        } else {
            music->play(list, qBound(0, a["index"].toInt(), int(list.size()) - 1));
            recordPlayContext(playContext(item, items));
        }
    } else if (name == "radio")
        music->radio(Track::fromWire(item));
    else if (name == "like") {
        auto id = item["id"].toString();
        if (!id.isEmpty())
            library->setLiked(Track::fromWire(item), !library->liked(id));
    } else if (name == "bookmark")
        music->libraryCatalog()->bookmark(item, !music->libraryCatalog()->bookmarked(item["id"].toString()));
    else if (name == "command")
        music->command(a);
    else if (name == "seek")
        music->seek(qint64(a["position"].toDouble()));
    else if (name == "volume")
        music->volume(a["value"].toInt());
    else if (name == "settings")
        music->searchSystem()->setSettings(a);
    else if (name == "preferences")
        music->libraryCatalog()->setPreferences(a);
    else if (name == "tags")
        music->libraryCatalog()->setTags(a["id"].toString(), a["tags"].toVariant().toStringList());
    else if (name == "playlistOrder")
        music->libraryCatalog()->setPlaylistOrder(a["ids"].toVariant().toStringList());
    else if (name == "playlistDelete")
        library->removePlaylist(a["id"].toString());
    else if (name == "playlistSave") {
        auto id = a["id"].toString();
        auto list = tracks(a["items"].toArray());
        library->putPlaylist(id, a["title"].toString().trimmed().left(200), list);
    } else if (name == "playlistAdd") {
        for (auto v : library->snapshot()["playlists"].toArray()) {
            auto playlist = v.toObject();
            if (playlist["id"] != a["id"])
                continue;
            auto songs = playlist["songs"].toArray();
            songs.append(item);
            library->putPlaylist(a["id"].toString(), playlist["name"].toString(), tracks(songs));
            break;
        }
    } else if (name == "connect" || name == "takePlayback") {
        auto id = a["id"].toString();
        for (auto device : discovery->devices())
            if (device.id == id) {
                const bool takeHere = name == "takePlayback";
                connectClient->attach(device.host, device.port, device.id, true,
                                      takeHere ? connectClient->identity() : device.id, takeHere);
                break;
            }
    } else if (name == "output")
        connectClient->chooseOutput(a["id"].toString());
    else if (name == "local") {
        if (connectClient->connected()) {
            connectClient->chooseThisComputer();
            return;
        }
        QList<Device> sources;
        QSet<QString> renderers;
        for (auto device : discovery->devices()) {
            const auto presence = connectClient->devicePresence(device.id);
            if (!presence["hasQueue"].toBool())
                continue;
            const auto renderer = presence["rendererId"].toString();
            if (!renderers.contains(renderer)) {
                renderers.insert(renderer);
                sources.append(device);
            }
        }
        if (sources.size() == 1) {
            const auto device = sources.first();
            connectClient->attach(device.host, device.port, device.id, true, connectClient->identity(), true);
        } else if (sources.size() > 1)
            emit notification("Choose the device whose playback you want to transfer.");
        else
            connectClient->chooseThisComputer();
    }
    else if (name == "disconnect")
        connectClient->detach();
    else if (name == "discover")
        discovery->refresh();
    else if (name == "lyrics") {
        loadLyrics();
    } else if (name == "pause" || name == "resume" || name == "next" || name == "previous" || name == "stop")
        music->action(name);
}
} // namespace velune
