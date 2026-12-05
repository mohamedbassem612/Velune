#pragma once

#include "shade/ShadeLibrary.h"

#include <QJsonArray>
#include <QString>

namespace velune {

// Applies the library's presentation rules without changing the source objects. This is the Velune side of
// ShadeTube's Library view model (shade/ShadeLibrary.h, a port of ShadeTube's app/LibrarySort):
//
// - bookmarked entries (and the automatic Liked / Offline / Top / Cached lists) first, in their own order
// - sort "recents": the latest of when it was last played (the Recents record of played collections, the listening
//   history for songs, albums and artists) and when it was added, newest first
// - sort "added": the added / created time, newest first
// - sort "alpha" (also "name"): the title in the locale's collation, case-insensitive, digits as numbers
// - sort "creator" (also "artist"): the artist, then the release year, entries without one last
// - any other sort ("playTime", "duration", ...) keeps the incoming order
// - optional fuzzy filtering on title and artist, best match first (ShadeTube's matcher: accents, case, Turkish I)
//
// `descending == false` reverses everything but the pinned entries (there is no filter then).
class LibrarySort {
  public:
    static QJsonArray apply(const QJsonArray &entries, const QJsonArray &history, const QString &query,
                            const QString &sort, bool descending = true,
                            const shade::libview::Recents *recents = nullptr);
    // The earlier two-state form: recents (true) or the incoming order (false).
    static QJsonArray apply(const QJsonArray &entries, const QJsonArray &history, const QString &query = {},
                            bool sortByRecents = false, bool descending = true);
};

} // namespace velune
