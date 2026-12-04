#include "LibrarySort.h"

#include <QDateTime>
#include <QHash>
#include <QJsonObject>
#include <QJsonValue>
#include <QRegularExpression>
#include <QStringList>
#include <QVector>

#include <algorithm>

namespace velune {
namespace {

QString normalize(QString text) {
    text = text.normalized(QString::NormalizationForm_D);
    QString result;
    result.reserve(text.size());
    for (const QChar ch : text) {
        const auto category = ch.category();
        if (category == QChar::Mark_NonSpacing || category == QChar::Mark_SpacingCombining ||
            category == QChar::Mark_Enclosing)
            continue;
        result.append(ch.toCaseFolded());
    }
    return result.simplified();
}

QStringList words(const QString &text) {
    static const QRegularExpression separator(QStringLiteral("[\\s\\p{P}\\p{S}]+"));
    return normalize(text).split(separator, Qt::SkipEmptyParts);
}

int editDistance(const QString &a, const QString &b) {
    if (a == b)
        return 0;
    if (a.isEmpty())
        return b.size();
    if (b.isEmpty())
        return a.size();
    QVector<int> previous(b.size() + 1);
    QVector<int> current(b.size() + 1);
    for (int j = 0; j <= b.size(); ++j)
        previous[j] = j;
    for (int i = 1; i <= a.size(); ++i) {
        current[0] = i;
        for (int j = 1; j <= b.size(); ++j) {
            const int cost = a[i - 1] == b[j - 1] ? 0 : 1;
            current[j] = std::min({previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost});
        }
        previous.swap(current);
    }
    return previous[b.size()];
}

bool fuzzyWordMatch(const QString &query, const QString &candidate) {
    if (query.isEmpty() || candidate.isEmpty())
        return false;
    if (candidate.contains(query))
        return true;
    int position = 0;
    for (const QChar ch : candidate) {
        if (position < query.size() && ch == query[position])
            ++position;
    }
    if (position == query.size())
        return true;
    const int threshold = query.size() <= 4 ? 1 : query.size() / 3;
    if (qAbs(query.size() - candidate.size()) > threshold)
        return false;
    return editDistance(query, candidate) <= threshold;
}

bool fuzzyMatch(const QJsonObject &entry, const QString &query) {
    const QString normalizedQuery = normalize(query);
    if (normalizedQuery.isEmpty())
        return true;
    const QStringList queryWords = words(normalizedQuery);
    if (queryWords.isEmpty())
        return true;
    const QStringList candidates = words(entry.value("title").toString()) + words(entry.value("artist").toString());
    if (candidates.isEmpty())
        return false;
    for (const QString &queryWord : queryWords) {
        bool matched = false;
        for (const QString &candidate : candidates) {
            if (fuzzyWordMatch(queryWord, candidate)) {
                matched = true;
                break;
            }
        }
        if (!matched)
            return false;
    }
    return true;
}

QDateTime parseTimestamp(const QJsonValue &value) {
    if (value.isDouble())
        return QDateTime::fromMSecsSinceEpoch(static_cast<qint64>(value.toDouble()));
    const QString text = value.toString();
    QDateTime result = QDateTime::fromString(text, Qt::ISODateWithMs);
    if (!result.isValid())
        result = QDateTime::fromString(text, Qt::ISODate);
    return result;
}

struct RecentValue {
    QDateTime date;
    QString fallback;
    bool valid = false;
};

bool newer(const RecentValue &a, const RecentValue &b) {
    if (a.valid && b.valid)
        return a.date > b.date;
    if (a.valid != b.valid)
        return a.valid;
    return a.fallback > b.fallback;
}

} // namespace

QJsonArray LibrarySort::apply(const QJsonArray &entries, const QJsonArray &history, const QString &query,
                              bool sortByRecents, bool descending) {
    QVector<QJsonObject> sortable;
    sortable.reserve(entries.size());
    for (const QJsonValue &value : entries) {
        const QJsonObject entry = value.toObject();
        if (!fuzzyMatch(entry, query))
            continue;
        sortable.append(entry);
    }

    QHash<QString, RecentValue> recentById;
    if (sortByRecents) {
        for (const QJsonValue &value : history) {
            const QJsonObject event = value.toObject();
            const QString id = event.value("id").toString();
            if (id.isEmpty())
                continue;
            RecentValue candidate;
            candidate.date = parseTimestamp(event.value("timestamp"));
            candidate.valid = candidate.date.isValid();
            candidate.fallback = event.value("timestamp").toString();
            const auto existing = recentById.constFind(id);
            if (existing == recentById.cend() || newer(candidate, existing.value()))
                recentById.insert(id, candidate);
        }
    }

    std::stable_sort(sortable.begin(), sortable.end(),
                     [&recentById, sortByRecents, descending](const QJsonObject &a, const QJsonObject &b) {
                         const bool aPinned = a.value("bookmarked").toBool();
                         const bool bPinned = b.value("bookmarked").toBool();
                         if (aPinned != bPinned)
                             return aPinned;
                         if (!sortByRecents)
                             return false;
                         const auto aIt = recentById.constFind(a.value("id").toString());
                         const auto bIt = recentById.constFind(b.value("id").toString());
                         const bool aHasRecent = aIt != recentById.cend();
                         const bool bHasRecent = bIt != recentById.cend();
                         if (aHasRecent != bHasRecent)
                             return aHasRecent;
                         if (!aHasRecent)
                             return false;
                         const bool aNewer = newer(aIt.value(), bIt.value());
                         const bool bNewer = newer(bIt.value(), aIt.value());
                         if (aNewer == bNewer)
                             return false;
                         return descending ? aNewer : bNewer;
                     });

    QJsonArray result;
    for (const QJsonObject &entry : sortable)
        result.append(entry);
    return result;
}

} // namespace velune
