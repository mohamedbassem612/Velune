#pragma once
// Port of ShadeTube's Library views (src/app/LibrarySort.{h,cpp}): the sort orders and their fallbacks, pinned items
// first, folders, the "search in library" filter and the record of when each collection was last played.
//
// Sort keys (every tab keeps pinned items first, in their own order; Velune pins what the user bookmarked):
//   Recents  recentsTime() newest first; items without one follow in their source order.
//   Added    the added / created time newest first; undated items follow in source order.
//   Alpha    the name in the UI locale's collation (case-insensitive, digits as numbers).
//   Creator  (playlists: the owner) / (albums: the first artist, then the release date); items without one go last,
//            ties by name.
// Equal keys keep the source order, so every sort is stable and deterministic.
// Folders: under Recents and Added a folder sits where its first playlist in that order would be (empty folders last);
// under Alpha and Creator folders come first (after the pinned items), alphabetically.
// Filter: every item under the listed folder (any depth, folders included) whose name (or, a little lower, name +
// creator) the query fuzzy-matches (shade::fuzzyScore: accent / case / Turkish I-i insensitive); best match first,
// ties in the sort's order. One or two letters only match at word starts.
#include <QCollator>
#include <QHash>
#include <QJsonArray>
#include <QList>
#include <QLocale>
#include <QSet>
#include <QString>
#include <QStringView>

#include <functional>
#include <optional>
#include <vector>

namespace velune::shade::libview {

enum class Tab { Playlists, Albums, Artists }; // History keeps its own order (newest first) and has no sort
enum class Sort { Recents, Added, Alpha, Creator };
enum class View { Grid, List };

// Settings values (keyed by tabId).
QString tabId(Tab t);  // "playlists" | "albums" | "artists"
QString sortId(Sort s); // "recents" | "added" | "alpha" | "creator"
QString viewId(View v); // "grid" | "list"
std::optional<Sort> parseSort(QStringView id);
std::optional<View> parseView(QStringView id);
// The orders a tab offers, in menu order.
QList<Sort> sortsFor(Tab t);
// A stored sort for the tab; unknown or not offered there (Creator on Artists) -> Recents.
Sort sortFor(Tab t, QStringView id);
View viewFor(QStringView id); // unknown -> Grid

struct Item {
    enum class Kind { Playlist, Album, Artist, Folder, Song };
    Kind kind = Kind::Playlist;
    QString id;       // playlist / album / artist id; folders: the group id
    QString name;
    QString creator;  // playlist owner / album artist ("" = none)
    QString folder;   // folder it is in ("" = top level; an unknown folder counts as the top level). Folders: their parent.
    QString released; // albums: "1997-06-14" / "1997" (Creator: oldest first within an artist)
    qint64 recent = 0; // Recents time (recentsTime()), 0 = unknown
    qint64 added = 0;  // added to the library / created, 0 = unknown
    bool pinned = false; // stays on top in every sort
};

// What is known about when an item was last played / added.
struct Signals {
    qint64 playedHere = 0;   // played in Velune: its collection context (Recents) or, for albums / artists / songs, the
                             // newest listen of one of their songs in the listening history (PlayRecency)
    qint64 playedRemote = 0; // played on another device of the account (unused by Velune: kept for parity)
    qint64 added = 0;        // added to the library / created
    bool remoteItem = false;  // an item of a remote library snapshot
    bool remoteTimes = false; // the snapshot carries played times at all
};
// The Recents time: the latest of played here, played elsewhere and added. A remote item of a snapshot without played
// times counts only its plays here: its added date says nothing about when it was last played on other devices.
qint64 recentsTime(const Signals &s);

struct Row {
    quint32 item = 0; // index into Model::items()
    int depth = 0;    // nesting below the listed folder (expanded folders; always 0 when filtering)
};

struct Query {
    Sort sort = Sort::Recents;
    QString filter;                                   // as typed ("" / blanks = no filter)
    QString root;                                     // folder whose contents are listed ("" = everything)
    std::function<bool(const QString &folderId)> expanded; // folders followed by their contents; null = none
};

// The items of one tab, prepared for ordering. Folded names and collation keys are made on first use (a filter, an
// alphabetical sort) and kept.
class Model {
  public:
    Model() = default;
    explicit Model(std::vector<Item> items, QLocale locale = QLocale());
    const std::vector<Item> &items() const {
        return items_;
    }
    size_t size() const {
        return items_.size();
    }
    std::vector<Row> order(const Query &q) const;

  private:
    struct Key {
        int group = -1; // -1: not computed yet (folder keys)
        qint64 t = 0;
        quint32 source = 0;
        quint32 item = 0;
    };
    Key keyOf(quint32 i, Sort s) const;
    void sortLevel(std::vector<quint32> &level, Sort s, std::vector<Key> &folderKeys) const;
    void emitLevel(const QString &folder, int depth, const Query &q, std::vector<Key> &folderKeys,
              std::vector<Row> &out) const;
    void prepareText() const;
    void prepareCollation() const;
    const std::vector<quint32> &childrenOf(const QString &folder) const;
    bool isFolder(quint32 i) const {
        return items_[i].kind == Item::Kind::Folder;
    }

    std::vector<Item> items_;
    QLocale locale_;
    QHash<QString, quint32> folders_;                    // folder id -> item
    QHash<QString, std::vector<quint32>> children_;      // effective parent ("" = top) -> items
    mutable bool textReady_ = false, collationReady_ = false;
    mutable std::vector<QString> foldedName_, foldedAll_; // shade::fold of name / name + creator
    mutable std::vector<QCollatorSortKey> nameKey_, creatorKey_;
    mutable std::vector<char> emitted_; // order(): items already listed
};

// Fuzzy score of `query` (folded) against an item's folded name / name + creator (-1 = no match / below the
// threshold). Exposed for tests.
int filterScore(QStringView foldedQuery, QStringView foldedName, QStringView foldedAll);

// ---- When each collection was last played in Velune ------------------------------------------------------------------
// The player context of a library collection ("playlist:<id>", "album:<id>", "artist:<id>", "liked") -> the time (ms
// since the epoch) a song of it last started there. library-recents.json: {"v":1,"recent":[[context, time], ...]},
// newest first, at most kMax (the oldest are dropped).
class Recents {
  public:
    static constexpr size_t kMax = 2000;
    static bool tracked(QStringView context);
    // False when `context` is not a library collection or `at` is not newer than what is known.
    bool record(const QString &context, qint64 at);
    qint64 at(const QString &context) const;
    size_t size() const {
        return size_t(at_.size());
    }
    // The `n` most recently played contexts with their times, newest first (equal times: by context).
    QList<std::pair<QString, qint64>> newest(size_t n) const;
    QByteArray toJson() const;
    static Recents fromJson(const QByteArray &text); // tolerant: broken rows are skipped, garbage gives an empty record
    bool save(const QString &file) const;            // write-then-rename
    static Recents load(const QString &file);

  private:
    void trim();
    QHash<QString, qint64> at_;
};

// The newest listen of each song, album and artist in the listening history (Velune's history events: id, album{id},
// artistRefs[{id,name}], timestamp). For collections the Recents record doesn't know: played song by song, or before it
// existed.
class PlayRecency {
  public:
    void build(const QJsonArray &history);
    qint64 song(const QString &id) const;
    qint64 album(const QString &id) const;
    qint64 artist(const QString &id, const QString &name) const;
    bool empty() const {
        return songs_.isEmpty();
    }

  private:
    QHash<QString, qint64> songs_, albums_, artists_;
};

} // namespace velune::shade::libview
