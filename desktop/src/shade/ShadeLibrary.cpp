#include "ShadeLibrary.h"
#include "ShadeText.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QSaveFile>

#include <algorithm>

namespace velune::shade::libview {
namespace {

constexpr int kMaxDepth = 32; // folder nesting followed (a broken chain must not loop)

QString trimmed(const QString &s) {
    return s.trimmed();
}

qint64 timestampMs(const QJsonValue &value) {
    if (value.isDouble())
        return qint64(value.toDouble());
    const QString text = value.toString();
    QDateTime result = QDateTime::fromString(text, Qt::ISODateWithMs);
    if (!result.isValid())
        result = QDateTime::fromString(text, Qt::ISODate);
    return result.isValid() ? result.toMSecsSinceEpoch() : 0;
}

} // namespace

// ---- Settings values ---------------------------------------------------------------------------------------------

QString tabId(Tab t) {
    switch (t) {
    case Tab::Albums:
        return QStringLiteral("albums");
    case Tab::Artists:
        return QStringLiteral("artists");
    default:
        return QStringLiteral("playlists");
    }
}

QString sortId(Sort s) {
    switch (s) {
    case Sort::Added:
        return QStringLiteral("added");
    case Sort::Alpha:
        return QStringLiteral("alpha");
    case Sort::Creator:
        return QStringLiteral("creator");
    default:
        return QStringLiteral("recents");
    }
}

QString viewId(View v) {
    return v == View::List ? QStringLiteral("list") : QStringLiteral("grid");
}

std::optional<Sort> parseSort(QStringView id) {
    for (Sort s : {Sort::Recents, Sort::Added, Sort::Alpha, Sort::Creator})
        if (id == sortId(s))
            return s;
    return std::nullopt;
}

std::optional<View> parseView(QStringView id) {
    if (id == u"list")
        return View::List;
    if (id == u"grid")
        return View::Grid;
    return std::nullopt;
}

QList<Sort> sortsFor(Tab t) {
    if (t == Tab::Artists)
        return {Sort::Recents, Sort::Added, Sort::Alpha};
    return {Sort::Recents, Sort::Added, Sort::Alpha, Sort::Creator};
}

Sort sortFor(Tab t, QStringView id) {
    const auto s = parseSort(id);
    if (!s)
        return Sort::Recents;
    return sortsFor(t).contains(*s) ? *s : Sort::Recents;
}

View viewFor(QStringView id) {
    return parseView(id).value_or(View::Grid);
}

qint64 recentsTime(const Signals &s) {
    if (s.remoteItem && !s.remoteTimes)
        return s.playedHere;
    return std::max({s.playedHere, s.playedRemote, s.added});
}

// ---- Model -------------------------------------------------------------------------------------------------------

// Where an item goes at its level. Recents / Added: group 0 pinned (source order), 1 dated (newest first), 2 undated
// (source order), 3 empty folders. Alpha / Creator: 0 pinned, 1 folders, 2 the rest (by the item's collation keys).
Model::Model(std::vector<Item> items, QLocale locale) : items_(std::move(items)), locale_(std::move(locale)) {
    // The "C" locale (a bare environment without LANG) collates by code point: no case folding, no digits as numbers.
    // English collation gives the order every other locale's users expect from "Mix 2" before "Mix 10".
    if (locale_.language() == QLocale::C)
        locale_ = QLocale(QLocale::English, QLocale::UnitedStates);
    for (quint32 i = 0; i < items_.size(); ++i)
        if (isFolder(i) && !items_[i].id.isEmpty() && !folders_.contains(items_[i].id))
            folders_.insert(items_[i].id, i);
    for (quint32 i = 0; i < items_.size(); ++i) {
        const QString &parent = items_[i].folder;
        const bool known = !parent.isEmpty() && folders_.contains(parent) && !(isFolder(i) && parent == items_[i].id);
        children_[known ? parent : QString()].push_back(i);
    }
}

const std::vector<quint32> &Model::childrenOf(const QString &folder) const {
    static const std::vector<quint32> none;
    const auto it = children_.constFind(folder);
    return it == children_.constEnd() ? none : it.value();
}

void Model::prepareText() const {
    if (textReady_)
        return;
    textReady_ = true;
    foldedName_.assign(items_.size(), QString());
    foldedAll_.assign(items_.size(), QString());
    for (size_t i = 0; i < items_.size(); ++i) {
        foldedName_[i] = fold(items_[i].name);
        if (!items_[i].creator.isEmpty())
            foldedAll_[i] = foldedName_[i] + QLatin1Char(' ') + fold(items_[i].creator);
    }
}

void Model::prepareCollation() const {
    if (collationReady_)
        return;
    collationReady_ = true;
    QCollator collator(locale_);
    collator.setCaseSensitivity(Qt::CaseInsensitive); // case doesn't count, accents do
    collator.setNumericMode(true);                    // "Mix 2" before "Mix 10"
    nameKey_.clear();
    creatorKey_.clear();
    nameKey_.reserve(items_.size());
    creatorKey_.reserve(items_.size());
    for (const Item &it : items_) {
        nameKey_.push_back(collator.sortKey(it.name));
        creatorKey_.push_back(collator.sortKey(it.creator));
    }
}

Model::Key Model::keyOf(quint32 i, Sort s) const {
    const Item &it = items_[i];
    Key k;
    k.item = k.source = i;
    if (it.pinned) {
        k.group = 0;
        return k;
    }
    if (s == Sort::Alpha || s == Sort::Creator) {
        k.group = isFolder(i) ? 1 : 2;
        return k;
    }
    const qint64 t = s == Sort::Added ? it.added : it.recent;
    k.group = t > 0 ? 1 : 2;
    k.t = t;
    return k;
}

void Model::sortLevel(std::vector<quint32> &level, Sort s, std::vector<Key> &folderKeys) const {
    const bool byTime = s == Sort::Recents || s == Sort::Added;
    // A folder under Recents / Added: the key of its first playlist in that order (pins inside don't lift it), its
    // contents at any depth; none -> after everything at its level.
    std::function<Key(quint32, int)> folderKey = [&](quint32 f, int depth) -> Key {
        if (folderKeys[f].group >= 0)
            return folderKeys[f];
        Key best;
        best.group = 3;
        best.item = best.source = f;
        if (depth < kMaxDepth)
            for (quint32 c : childrenOf(items_[f].id)) {
                Key k;
                if (isFolder(c)) {
                    k = folderKey(c, depth + 1);
                    if (k.group == 3)
                        continue;
                } else {
                    const qint64 t = s == Sort::Added ? items_[c].added : items_[c].recent;
                    k.group = t > 0 ? 1 : 2;
                    k.t = t;
                    k.source = c;
                }
                if (k.group < best.group ||
                    (k.group == best.group && (k.t > best.t || (k.t == best.t && k.source < best.source)))) {
                    best.group = k.group;
                    best.t = k.t;
                    best.source = k.source;
                    best.item = f;
                }
            }
        if (items_[f].pinned) {
            best.group = 0;
            best.t = 0;
            best.source = f;
            best.item = f;
        }
        folderKeys[f] = best;
        return best;
    };
    std::vector<Key> keys;
    keys.reserve(level.size());
    for (quint32 i : level)
        keys.push_back(byTime && isFolder(i) ? folderKey(i, 0) : keyOf(i, s));
    if (byTime) {
        std::sort(keys.begin(), keys.end(), [](const Key &a, const Key &b) {
            if (a.group != b.group)
                return a.group < b.group;
            if (a.group == 1 && a.t != b.t)
                return a.t > b.t;
            if (a.source != b.source)
                return a.source < b.source;
            return a.item < b.item;
        });
    } else {
        prepareCollation();
        const bool creator = s == Sort::Creator;
        std::sort(keys.begin(), keys.end(), [&](const Key &a, const Key &b) {
            if (a.group != b.group)
                return a.group < b.group;
            if (a.group == 2 && creator) {
                const bool ea = items_[a.item].creator.isEmpty(), eb = items_[b.item].creator.isEmpty();
                if (ea != eb)
                    return !ea; // no creator: last
                const int c = creatorKey_[a.item].compare(creatorKey_[b.item]);
                if (c != 0)
                    return c < 0;
                const QString &ra = items_[a.item].released;
                const QString &rb = items_[b.item].released;
                if (ra.isEmpty() != rb.isEmpty())
                    return !ra.isEmpty(); // no date: after the dated ones
                if (ra != rb)
                    return ra < rb;
            }
            if (a.group != 0) {
                const int c = nameKey_[a.item].compare(nameKey_[b.item]);
                if (c != 0)
                    return c < 0;
            }
            return a.source < b.source;
        });
    }
    for (size_t k = 0; k < keys.size(); ++k)
        level[k] = keys[k].item;
}

void Model::emitLevel(const QString &folder, int depth, const Query &q, std::vector<Key> &folderKeys,
                 std::vector<Row> &out) const {
    std::vector<quint32> level = childrenOf(folder);
    sortLevel(level, q.sort, folderKeys);
    // Each item once (a broken parent chain could lead back into a folder already listed).
    if (emitted_.size() != items_.size())
        emitted_.assign(items_.size(), 0);
    for (quint32 i : level) {
        if (emitted_[i])
            continue;
        emitted_[i] = 1;
        out.push_back({i, depth});
        if (isFolder(i) && q.expanded && depth < kMaxDepth && q.expanded(items_[i].id))
            emitLevel(items_[i].id, depth + 1, q, folderKeys, out);
    }
}

std::vector<Row> Model::order(const Query &q) const {
    std::vector<Row> out;
    std::vector<Key> folderKeys(items_.size());
    emitted_.assign(items_.size(), 0);
    // The listed folder itself never appears under itself (a broken chain).
    if (const auto f = folders_.constFind(q.root); f != folders_.constEnd())
        emitted_[f.value()] = 1;
    const QString query = trimmed(q.filter);
    if (query.isEmpty()) {
        out.reserve(childrenOf(q.root).size());
        emitLevel(q.root, 0, q, folderKeys, out);
        return out;
    }
    // Filtering: everything under the folder, best match first; ties keep the sort's order of the whole tree.
    Query all = q;
    all.filter.clear();
    all.expanded = [](const QString &) { return true; };
    std::vector<Row> tree;
    tree.reserve(items_.size());
    emitLevel(q.root, 0, all, folderKeys, tree);
    prepareText();
    const QString folded = fold(query);
    std::vector<std::pair<int, quint32>> hits; // score, item (tree order)
    for (const Row &r : tree) {
        const int s = filterScore(folded, foldedName_[r.item], foldedAll_[r.item]);
        if (s >= 0)
            hits.emplace_back(s, r.item);
    }
    std::stable_sort(hits.begin(), hits.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    out.reserve(hits.size());
    for (const auto &h : hits)
        out.push_back({h.second, 0});
    return out;
}

int filterScore(QStringView q, QStringView name, QStringView all) {
    // One or two letters: only word starts (else nearly everything matches); longer: anything but noise.
    const int minScore = q.size() <= 2 ? 700 : 200;
    int s = fuzzyScore(q, name);
    if (!all.isEmpty()) {
        const int s2 = fuzzyScore(q, all);
        if (s2 >= 0)
            s = std::max(s, s2 - 150); // a match in the creator counts less
    }
    return s >= minScore ? s : -1;
}

// ---- Recents -----------------------------------------------------------------------------------------------------

bool Recents::tracked(QStringView c) {
    if (c == u"liked")
        return true;
    for (QStringView p : {u"playlist:", u"album:", u"artist:"})
        if (c.startsWith(p) && c.size() > p.size())
            return true;
    return false;
}

bool Recents::record(const QString &context, qint64 at) {
    if (at <= 0 || !tracked(context))
        return false;
    const auto it = at_.find(context);
    if (it == at_.end()) {
        at_.insert(context, at);
        if (size_t(at_.size()) > kMax)
            trim();
        return true;
    }
    if (it.value() >= at)
        return false;
    it.value() = at;
    return true;
}

qint64 Recents::at(const QString &context) const {
    return at_.value(context, 0);
}

void Recents::trim() {
    if (size_t(at_.size()) <= kMax)
        return;
    std::vector<std::pair<qint64, QString>> v;
    v.reserve(size_t(at_.size()));
    for (auto it = at_.cbegin(); it != at_.cend(); ++it)
        v.emplace_back(it.value(), it.key());
    std::nth_element(v.begin(), v.begin() + std::ptrdiff_t(kMax), v.end(), std::greater<>());
    for (size_t i = kMax; i < v.size(); ++i)
        at_.remove(v[i].second);
}

QList<std::pair<QString, qint64>> Recents::newest(size_t n) const {
    QList<std::pair<QString, qint64>> v;
    v.reserve(at_.size());
    for (auto it = at_.cbegin(); it != at_.cend(); ++it)
        v.append({it.key(), it.value()});
    const auto newer = [](const auto &a, const auto &b) { return a.second != b.second ? a.second > b.second : a.first < b.first; };
    std::sort(v.begin(), v.end(), newer);
    if (size_t(v.size()) > n)
        v.resize(qsizetype(n));
    return v;
}

QByteArray Recents::toJson() const {
    QJsonArray rows;
    for (const auto &[context, time] : newest(size_t(at_.size())))
        rows.append(QJsonArray{context, double(time)});
    return QJsonDocument(QJsonObject{{"v", 1}, {"recent", rows}}).toJson(QJsonDocument::Compact);
}

Recents Recents::fromJson(const QByteArray &text) {
    Recents r;
    QJsonParseError error;
    const auto doc = QJsonDocument::fromJson(text, &error);
    if (error.error != QJsonParseError::NoError || !doc.isObject())
        return r;
    for (const QJsonValue &row : doc.object().value("recent").toArray()) {
        const QJsonArray pair = row.toArray();
        if (pair.size() == 2 && pair[0].isString() && pair[1].isDouble())
            r.record(pair[0].toString(), qint64(pair[1].toDouble()));
    }
    return r;
}

bool Recents::save(const QString &file) const {
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile out(file);
    const QByteArray data = toJson();
    if (!out.open(QIODevice::WriteOnly) || out.write(data) != data.size())
        return false;
    return out.commit();
}

Recents Recents::load(const QString &file) {
    QFile in(file);
    return in.open(QIODevice::ReadOnly) ? fromJson(in.readAll()) : Recents{};
}

// ---- PlayRecency -------------------------------------------------------------------------------------------------

void PlayRecency::build(const QJsonArray &history) {
    songs_.clear();
    albums_.clear();
    artists_.clear();
    auto bump = [](QHash<QString, qint64> &map, const QString &key, qint64 at) {
        if (key.isEmpty())
            return;
        auto it = map.find(key);
        if (it == map.end())
            map.insert(key, at);
        else if (it.value() < at)
            it.value() = at;
    };
    for (const QJsonValue &value : history) {
        const QJsonObject event = value.toObject();
        const qint64 at = timestampMs(event.value("timestamp"));
        const QString id = event.value("id").toString();
        if (at <= 0 || id.isEmpty())
            continue;
        bump(songs_, id, at);
        bump(albums_, event.value("album").toObject().value("id").toString(), at);
        for (const QJsonValue &ref : event.value("artistRefs").toArray()) {
            const QJsonObject artist = ref.toObject();
            bump(artists_, artist.value("id").toString(), at);
            const QString name = fold(artist.value("name").toString().trimmed());
            if (!name.isEmpty())
                bump(artists_, QStringLiteral("name:") + name, at);
        }
    }
}

qint64 PlayRecency::song(const QString &id) const {
    return songs_.value(id, 0);
}

qint64 PlayRecency::album(const QString &id) const {
    return albums_.value(id, 0);
}

qint64 PlayRecency::artist(const QString &id, const QString &name) const {
    qint64 best = id.isEmpty() ? 0 : artists_.value(id, 0);
    const QString folded = fold(name.trimmed());
    if (!folded.isEmpty())
        best = std::max(best, artists_.value(QStringLiteral("name:") + folded, 0));
    return best;
}

} // namespace velune::shade::libview
