#pragma once

#include <QJsonArray>
#include <QString>

namespace velune {

// Applies the library's presentation rules without changing the source objects.
//
// - bookmarked entries first
// - optional fuzzy filtering on title and artist
// - optional recent-play ordering from the supplied listening history
//
// When recent ordering is disabled the incoming entries order is preserved.
class LibrarySort {
  public:
    static QJsonArray apply(const QJsonArray &entries, const QJsonArray &history, const QString &query = {},
                            bool sortByRecents = false, bool descending = true);
};

} // namespace velune
