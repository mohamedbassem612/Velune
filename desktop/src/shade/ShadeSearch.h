#pragma once
// Port of the logic behind ShadeTube's Search page (src/app/BrowseModel.{h,cpp}, the YouTube part of src/app/Links.cpp).
//
//  * Recent searches: what the user searched for (a query sent with Enter) and what they opened from the results
//    (artists, albums, songs, playlists), newest first, in recent-searches.json.
//  * The top result of a search: the result whose name matches the query best.
//  * Pasted links: a YouTube / YouTube Music link opens instead of being searched for.
#include <QJsonArray>
#include <QJsonObject>
#include <QList>
#include <QString>
#include <QStringList>
#include <QStringView>

namespace velune::shade {

// ---- Recent searches ----------------------------------------------------------------------------------------------

struct RecentItem {
    QString kind;       // "query", "artist", "album", "song", "playlist" or another result kind's id
    QString id;         // catalog id; "" for a query
    QString title;      // the query, or the item's name
    QString subtitle;   // an album's / song's artists ("" for artists and queries)
    QString thumbnail;  // artwork url
    QJsonObject item;   // the result as the search returned it: what opens / plays when it is picked again
    bool isQuery() const {
        return kind == QLatin1String("query");
    }
    QJsonObject toJson() const; // the view's shape: kind, id, title, subtitle, thumbnail, item, isQuery
    static RecentItem fromResult(const QJsonObject &result);
};

// recent-searches.json: {"v": 2, "items": [{"k": kind, "id", "t": title, "s": subtitle, "img": url, "item": {...}}]}.
// Version 1 ({"queries": ["..."]}) is read as queries. At most kMax, newest first; an item is the same as another of its
// kind with the same id, a query the same as one that differs only in case (Turkish dotted I = I) or spacing. Read on
// first use, rewritten (write-then-rename) on every change. Not thread-safe (UI thread).
class RecentSearches {
  public:
    static constexpr int kMax = 12;
    explicit RecentSearches(QString file) : file_(std::move(file)) {}

    const QList<RecentItem> &items();
    bool fileExists() const;
    void record(RecentItem item);             // to the front (an equal item moves there)
    void recordQuery(const QString &query);   // blank queries are ignored
    bool remove(const RecentItem &item);      // false when it was not there
    bool removeQuery(const QString &query);
    void clear();
    QJsonArray toJson();

    // Trimmed, inner whitespace runs collapsed, at most 120 characters (a pasted paragraph is not a query).
    static QString normalizeQuery(const QString &s);
    static bool sameQuery(QString a, QString b);
    static bool same(const RecentItem &a, const RecentItem &b);

  private:
    void load();
    void save() const;
    QString file_;
    QList<RecentItem> items_;
    bool loaded_ = false;
};

// ---- Top result ---------------------------------------------------------------------------------------------------

struct TopCandidate {
    QString kind;  // "artist", "song", "album", ...
    int index = 0; // into that kind's list (its rank there)
    QString name;
    QString id;    // artists: their id (matched against the top songs' artists)
};

// The candidate whose name matches `query` best, as an index into `candidates` (-1 when there are none). Pass the
// candidates in kind priority order (artists, songs, albums, ...). Scores (both sides folded: case, accents, Turkish
// i / dotless i): the name equals the query 100, starts with it 70, holds every query word 45, is the start of a longer
// query 30; an artist that sings one of the top songs (`songArtistIds`) +35 (the query is about that artist), an artist
// +6, a song +3, minus its rank in its list. Nothing matching: the first candidate.
int pickTopResult(const QString &query, const QList<TopCandidate> &candidates, const QStringList &songArtistIds);

// ---- Links --------------------------------------------------------------------------------------------------------

enum class LinkKind {
    None,            // not a link of a known service: search for the text as usual
    YouTubeVideo,    // youtube.com/watch?v=, /shorts/, /embed/, /live/, /v/, youtu.be/<11-char id>
    YouTubePlaylist, // youtube.com / music.youtube.com /playlist?list=<id>
    YtmAlbum,        // music.youtube.com/browse/MPREb_...: an album (id = the browse id)
    YtmArtist,       // music.youtube.com/channel/UC...: an artist (id = the channel id)
    Unsupported,     // a known service's link Velune can't open (Spotify, Deezer, Apple Music, TIDAL, MusicBrainz,
                     // YouTube channels...): the caller says so instead of searching for a URL
};

struct Link {
    LinkKind kind = LinkKind::None;
    QString id;
    explicit operator bool() const {
        return kind != LinkKind::None;
    }
};

// The whole trimmed text must be the link; scheme and "www." optional, query and fragment ignored.
Link parseLink(const QString &text);
bool isVideoId(QStringView s);    // 11 characters of [A-Za-z0-9_-]
bool isPlaylistId(QStringView s); // 12..64 characters of [A-Za-z0-9_-] (PL..., OLAK5uy_..., RD...)

} // namespace velune::shade
