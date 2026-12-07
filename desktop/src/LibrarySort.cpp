#include "LibrarySort.h"

#include <QJsonObject>
#include <QJsonValue>

#include <algorithm>
#include <optional>

namespace velune {
namespace {

namespace lv = shade::libview;

QString creatorOf(const QJsonObject &entry) {
    const QString kind = entry.value("kind").toString();
    if (kind == QLatin1String("artist") || kind == QLatin1String("auto"))
        return {}; // artists have no creator
    QString artist = entry.value("artist").toString();
    if (artist.isEmpty()) {
        QStringList names;
        for (const QJsonValue &value : entry.value("artists").toArray()) {
            const QString name = value.isString() ? value.toString() : value.toObject().value("name").toString();
            if (!name.isEmpty())
                names << name;
        }
        artist = names.join(QStringLiteral(", "));
    }
    return artist;
}

lv::Item::Kind kindOf(const QString &kind) {
    if (kind == QLatin1String("album"))
        return lv::Item::Kind::Album;
    if (kind == QLatin1String("artist"))
        return lv::Item::Kind::Artist;
    if (kind == QLatin1String("playlist") || kind == QLatin1String("auto"))
        return lv::Item::Kind::Playlist;
    return lv::Item::Kind::Song;
}

// The player context of a collection ("playlist:<id>", "album:<id>", "artist:<id>", "liked"), "" for the others.
QString contextOf(const QJsonObject &entry) {
    const QString kind = entry.value("kind").toString();
    const QString id = entry.value("id").toString();
    if (kind == QLatin1String("auto"))
        return id == QLatin1String("auto:liked") ? QStringLiteral("liked") : QString();
    if (id.isEmpty())
        return {};
    if (kind == QLatin1String("playlist") || kind == QLatin1String("album") || kind == QLatin1String("artist"))
        return kind + QLatin1Char(':') + id;
    return {};
}

} // namespace

QJsonArray LibrarySort::apply(const QJsonArray &entries, const QJsonArray &history, const QString &query,
                              const QString &sort, bool descending, const lv::Recents *recents) {
    std::optional<lv::Sort> mode;
    if (sort == QLatin1String("recents"))
        mode = lv::Sort::Recents;
    else if (sort == QLatin1String("added"))
        mode = lv::Sort::Added;
    else if (sort == QLatin1String("alpha") || sort == QLatin1String("name"))
        mode = lv::Sort::Alpha;
    else if (sort == QLatin1String("creator") || sort == QLatin1String("artist"))
        mode = lv::Sort::Creator;

    lv::PlayRecency played;
    if (mode == lv::Sort::Recents)
        played.build(history);

    std::vector<lv::Item> items;
    items.reserve(size_t(entries.size()));
    for (const QJsonValue &value : entries) {
        const QJsonObject entry = value.toObject();
        const QString kind = entry.value("kind").toString();
        lv::Item item;
        item.kind = kindOf(kind);
        item.id = entry.value("id").toString();
        item.name = entry.value("title").toString();
        item.creator = creatorOf(entry);
        if (entry.value("year").toInt() > 0)
            item.released = QString::number(entry.value("year").toInt());
        else
            item.released = entry.value("releaseDate").toString();
        // Bookmarked entries and the automatic lists (Liked Songs, Offline, Top, Cached) stay on top in every sort.
        item.pinned = entry.value("bookmarked").toBool() || kind == QLatin1String("auto");
        if (mode == lv::Sort::Added || mode == lv::Sort::Recents)
            item.added = qint64(entry.value("added").toDouble());
        if (mode == lv::Sort::Recents) {
            lv::Signals times;
            times.added = item.added;
            const QString context = contextOf(entry);
            qint64 playedHere = (recents && !context.isEmpty()) ? recents->at(context) : 0;
            if (kind == QLatin1String("album"))
                playedHere = std::max(playedHere, played.album(item.id));
            else if (kind == QLatin1String("artist"))
                playedHere = std::max(playedHere, played.artist(item.id, item.name));
            else if (kind == QLatin1String("song") || kind.isEmpty())
                playedHere = std::max(playedHere, played.song(item.id));
            times.playedHere = playedHere;
            item.recent = lv::recentsTime(times);
        }
        items.push_back(std::move(item));
    }

    // An unknown sort keeps the incoming order: no times, so everything is "undated" and follows its source position.
    const lv::Model model(std::move(items));
    lv::Query q;
    q.sort = mode.value_or(lv::Sort::Recents);
    q.filter = query;
    std::vector<lv::Row> rows = model.order(q);

    if (!descending && query.trimmed().isEmpty()) {
        const auto firstUnpinned = std::stable_partition(
            rows.begin(), rows.end(), [&](const lv::Row &r) { return model.items()[r.item].pinned; });
        std::reverse(firstUnpinned, rows.end());
    }

    // The list's right-hand column: when it was last played / added, for those sorts (only real epoch times: some
    // entries count versions instead).
    constexpr qint64 kEpochMs = 100000000000LL;
    QJsonArray result;
    for (const lv::Row &row : rows) {
        QJsonObject entry = entries.at(qsizetype(row.item)).toObject();
        const lv::Item &item = model.items()[row.item];
        const qint64 time = mode == lv::Sort::Recents ? item.recent : mode == lv::Sort::Added ? item.added : 0;
        if (time > kEpochMs)
            entry["metaTime"] = double(time);
        result.append(entry);
    }
    return result;
}

} // namespace velune
