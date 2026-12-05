#include "ShadeSearch.h"
#include "ShadeText.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>

#include <algorithm>

namespace velune::shade {

// =====================================================================================================================
// Recent searches

QJsonObject RecentItem::toJson() const {
    return {{"kind", kind},           {"id", id},           {"title", title}, {"subtitle", subtitle},
            {"thumbnail", thumbnail}, {"item", item},       {"isQuery", isQuery()}};
}

RecentItem RecentItem::fromResult(const QJsonObject &result) {
    RecentItem recent;
    recent.kind = result.value("kind").toString("song");
    recent.id = result.value("id").toString();
    recent.title = result.value("title").toString();
    QStringList names;
    for (const QJsonValue &artist : result.value("artists").toArray()) {
        const QString name = artist.isString() ? artist.toString() : artist.toObject().value("name").toString();
        if (!name.isEmpty())
            names << name;
    }
    // An artist's own subtitle is just its kind ("Artist"); an album / song lists its artists.
    recent.subtitle = recent.kind == QLatin1String("artist") ? QString() : names.join(QStringLiteral(", "));
    recent.thumbnail = result.value("thumbnail").toString();
    recent.item = result;
    return recent;
}

QString RecentSearches::normalizeQuery(const QString &s) {
    QString out = s.simplified(); // trims and collapses every whitespace run to one space
    if (out.size() > 120)
        out.truncate(120);
    return out.trimmed();
}

// Case-insensitive, with Turkish dotted I treated as I / i (the ordinal table leaves U+0130 alone); dotless i stays its
// own letter.
bool RecentSearches::sameQuery(QString a, QString b) {
    a = normalizeQuery(a);
    b = normalizeQuery(b);
    a.replace(QChar(0x0130), QLatin1Char('i'));
    b.replace(QChar(0x0130), QLatin1Char('i'));
    return a.compare(b, Qt::CaseInsensitive) == 0;
}

bool RecentSearches::same(const RecentItem &a, const RecentItem &b) {
    if (a.kind != b.kind)
        return false;
    return a.isQuery() ? sameQuery(a.title, b.title) : a.id == b.id;
}

const QList<RecentItem> &RecentSearches::items() {
    load();
    return items_;
}

bool RecentSearches::fileExists() const {
    return QFile::exists(file_);
}

void RecentSearches::record(RecentItem item) {
    if (item.isQuery()) {
        item.title = normalizeQuery(item.title);
        item.id.clear();
        if (item.title.isEmpty())
            return;
    } else if (item.id.isEmpty() || item.kind.isEmpty()) {
        return;
    }
    load();
    items_.removeIf([&](const RecentItem &x) { return same(x, item); });
    items_.prepend(std::move(item));
    while (items_.size() > kMax)
        items_.removeLast();
    save();
}

void RecentSearches::recordQuery(const QString &query) {
    RecentItem q;
    q.kind = QStringLiteral("query");
    q.title = query;
    record(std::move(q));
}

bool RecentSearches::remove(const RecentItem &item) {
    load();
    const qsizetype before = items_.size();
    items_.removeIf([&](const RecentItem &x) { return same(x, item); });
    if (items_.size() == before)
        return false;
    save();
    return true;
}

bool RecentSearches::removeQuery(const QString &query) {
    RecentItem q;
    q.kind = QStringLiteral("query");
    q.title = query;
    return remove(q);
}

void RecentSearches::clear() {
    load();
    items_.clear();
    save();
}

QJsonArray RecentSearches::toJson() {
    load();
    QJsonArray array;
    for (const RecentItem &item : items_)
        array.append(item.toJson());
    return array;
}

void RecentSearches::load() {
    if (loaded_)
        return;
    loaded_ = true;
    QFile f(file_);
    if (!f.open(QIODevice::ReadOnly))
        return;
    QJsonParseError error;
    const auto doc = QJsonDocument::fromJson(f.readAll(), &error);
    if (error.error != QJsonParseError::NoError || !doc.isObject())
        return;
    const QJsonObject root = doc.object();
    auto add = [&](RecentItem it) {
        if (items_.size() >= kMax)
            return;
        if (it.isQuery()) {
            it.title = normalizeQuery(it.title);
            if (it.title.isEmpty())
                return;
        } else if (it.id.isEmpty() || it.kind.isEmpty() || it.title.isEmpty()) {
            return;
        }
        const bool duplicate = std::any_of(items_.begin(), items_.end(), [&](const RecentItem &x) { return same(x, it); });
        if (!duplicate)
            items_.append(std::move(it));
    };
    if (root.value("items").isArray()) {
        for (const QJsonValue &value : root.value("items").toArray()) {
            const QJsonObject e = value.toObject();
            if (e.isEmpty())
                continue;
            RecentItem it;
            it.kind = e.value("k").toString();
            it.id = e.value("id").toString();
            it.title = e.value("t").toString();
            it.subtitle = e.value("s").toString();
            it.thumbnail = e.value("img").toString();
            it.item = e.value("item").toObject();
            if (it.kind != QLatin1String("query") && it.item.isEmpty())
                continue; // nothing to open
            add(std::move(it));
        }
    } else if (root.value("queries").isArray()) { // version 1
        for (const QJsonValue &q : root.value("queries").toArray())
            if (q.isString()) {
                RecentItem it;
                it.kind = QStringLiteral("query");
                it.title = q.toString();
                add(std::move(it));
            }
    }
}

void RecentSearches::save() const {
    QJsonArray list;
    for (const RecentItem &it : items_) {
        QJsonObject e{{"k", it.kind}, {"t", it.title}};
        if (!it.id.isEmpty())
            e["id"] = it.id;
        if (!it.subtitle.isEmpty())
            e["s"] = it.subtitle;
        if (!it.thumbnail.isEmpty())
            e["img"] = it.thumbnail;
        if (!it.item.isEmpty())
            e["item"] = it.item;
        list.append(e);
    }
    QDir().mkpath(QFileInfo(file_).absolutePath());
    QSaveFile out(file_);
    const QByteArray data = QJsonDocument(QJsonObject{{"v", 2}, {"items", list}}).toJson(QJsonDocument::Compact);
    if (out.open(QIODevice::WriteOnly) && out.write(data) == data.size())
        out.commit();
}

// =====================================================================================================================
// Top result

namespace {

QStringList words(const QString &s) {
    return s.split(QRegularExpression(QStringLiteral("\\s+")), Qt::SkipEmptyParts);
}

int nameScore(const QString &fq, const QString &fn) {
    if (fq.isEmpty() || fn.isEmpty())
        return 0;
    if (fn == fq)
        return 100;
    if (fn.startsWith(fq))
        return 70;
    const QStringList qw = words(fq);
    if (!qw.isEmpty() && std::all_of(qw.begin(), qw.end(), [&](const QString &w) { return fn.contains(w); }))
        return 45;
    if (fq.startsWith(fn) && fn.size() >= 3)
        return 30;
    return 0;
}

} // namespace

int pickTopResult(const QString &query, const QList<TopCandidate> &candidates, const QStringList &songArtistIds) {
    if (candidates.isEmpty())
        return -1;
    const QString fq = fold(query).trimmed();
    int best = -1;
    double bestScore = 0;
    for (int i = 0; i < candidates.size(); ++i) {
        const TopCandidate &c = candidates[i];
        const int s = nameScore(fq, fold(c.name).trimmed());
        if (s <= 0)
            continue;
        double score = s;
        if (c.kind == QLatin1String("artist")) {
            score += 6;
            if (!c.id.isEmpty() && songArtistIds.contains(c.id))
                score += 35;
        } else if (c.kind == QLatin1String("song") || c.kind == QLatin1String("track")) {
            score += 3;
        }
        score -= double(std::min(c.index, 20));
        if (best < 0 || score > bestScore) {
            best = i;
            bestScore = score;
        }
    }
    return best < 0 ? 0 : best;
}

// =====================================================================================================================
// Links

namespace {

bool asciiAlnum(QChar c) {
    const char16_t u = c.unicode();
    return (u >= u'0' && u <= u'9') || (u >= u'a' && u <= u'z') || (u >= u'A' && u <= u'Z');
}

bool idChars(QStringView s) {
    return std::all_of(s.begin(), s.end(), [](QChar c) { return asciiAlnum(c) || c == u'-' || c == u'_'; });
}

QString queryValue(const QString &query, const QString &key) {
    for (const QString &part : query.split(QLatin1Char('&'))) {
        const qsizetype eq = part.indexOf(QLatin1Char('='));
        if (eq != -1 && QStringView(part).left(eq) == key)
            return part.mid(eq + 1);
    }
    return {};
}

Link make(LinkKind kind, QString id = {}) {
    return Link{kind, std::move(id)};
}

Link video(const QString &id) {
    return isVideoId(id) ? make(LinkKind::YouTubeVideo, id) : make(LinkKind::Unsupported);
}

// `music`: music.youtube.com, whose album (/browse/MPREb_...) and artist (/channel/UC...) pages open as Velune's.
Link parseYouTube(const QStringList &seg, const QString &query, bool music) {
    if (seg.isEmpty())
        return make(LinkKind::Unsupported);
    const QString first = seg[0].toLower();
    if (first == QLatin1String("watch"))
        return video(queryValue(query, QStringLiteral("v")));
    if ((first == QLatin1String("shorts") || first == QLatin1String("embed") || first == QLatin1String("live") ||
         first == QLatin1String("v") || first == QLatin1String("e")) &&
        seg.size() >= 2)
        return video(seg[1]);
    if (first == QLatin1String("playlist") && seg.size() == 1) { // /playlist?list=<id>
        const QString list = queryValue(query, QStringLiteral("list"));
        if (isPlaylistId(list))
            return make(LinkKind::YouTubePlaylist, list);
    }
    if (music && first == QLatin1String("browse") && seg.size() >= 2 && seg[1].size() >= 10 && seg[1].size() <= 48 &&
        seg[1].startsWith(QLatin1String("MPREb_")) && idChars(seg[1]))
        return make(LinkKind::YtmAlbum, seg[1]);
    if (music && first == QLatin1String("channel") && seg.size() >= 2 && seg[1].size() == 24 &&
        seg[1].startsWith(QLatin1String("UC")) && idChars(seg[1]))
        return make(LinkKind::YtmArtist, seg[1]);
    return make(LinkKind::Unsupported); // channels, @handles, search results...
}

} // namespace

bool isVideoId(QStringView s) {
    return s.size() == 11 && idChars(s);
}

bool isPlaylistId(QStringView s) {
    return s.size() >= 12 && s.size() <= 64 && idChars(s);
}

Link parseLink(const QString &text) {
    QString s = text.trimmed();
    // Pasted between <...> or quotes (chat apps, Markdown).
    while (s.size() >= 2 && ((s.front() == u'<' && s.back() == u'>') || (s.front() == u'"' && s.back() == u'"') ||
                             (s.front() == u'\'' && s.back() == u'\'')))
        s = s.mid(1, s.size() - 2).trimmed();
    if (s.isEmpty())
        return {};
    for (const QChar c : s)
        if (c.isSpace())
            return {};
    if (s.startsWith(QLatin1String("spotify:"), Qt::CaseInsensitive))
        return make(LinkKind::Unsupported);

    if (s.startsWith(QLatin1String("https://"), Qt::CaseInsensitive))
        s.remove(0, 8);
    else if (s.startsWith(QLatin1String("http://"), Qt::CaseInsensitive))
        s.remove(0, 7);
    const qsizetype hostEnd = s.indexOf(QRegularExpression(QStringLiteral("[/?#]")));
    QString authority = hostEnd == -1 ? s : s.left(hostEnd);
    if (const qsizetype at = authority.lastIndexOf(QLatin1Char('@')); at != -1)
        authority.remove(0, at + 1);
    if (const qsizetype colon = authority.indexOf(QLatin1Char(':')); colon != -1)
        authority.truncate(colon);
    QString host = authority.toLower();
    if (host.startsWith(QLatin1String("www.")))
        host.remove(0, 4);
    if (!host.contains(QLatin1Char('.')))
        return {};

    QString rest = hostEnd == -1 ? QString() : s.mid(hostEnd);
    if (const qsizetype hash = rest.indexOf(QLatin1Char('#')); hash != -1)
        rest.truncate(hash);
    QString path = rest, query;
    if (const qsizetype q = rest.indexOf(QLatin1Char('?')); q != -1) {
        path = rest.left(q);
        query = rest.mid(q + 1);
    }
    const QStringList seg = path.split(QLatin1Char('/'), Qt::SkipEmptyParts);

    if (host == QLatin1String("youtu.be"))
        return seg.isEmpty() ? make(LinkKind::Unsupported) : video(seg[0]);
    if (host == QLatin1String("youtube.com") || host == QLatin1String("m.youtube.com") ||
        host == QLatin1String("music.youtube.com") || host == QLatin1String("youtube-nocookie.com"))
        return parseYouTube(seg, query, host == QLatin1String("music.youtube.com"));
    static const QStringList others{"open.spotify.com",     "play.spotify.com",   "spotify.link",       "spotify.app.link",
                                    "musicbrainz.org",      "beta.musicbrainz.org", "deezer.com",       "link.deezer.com",
                                    "deezer.page.link",     "dzr.page.link",      "music.apple.com",    "geo.music.apple.com",
                                    "embed.music.apple.com", "itunes.apple.com",  "tidal.com",          "listen.tidal.com",
                                    "embed.tidal.com"};
    if (others.contains(host))
        return make(LinkKind::Unsupported);
    return {};
}

} // namespace velune::shade
