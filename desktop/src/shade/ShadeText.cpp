#include "ShadeText.h"

#include <algorithm>

namespace velune::shade {
namespace {

bool isSep(QChar c) {
    const char16_t u = c.unicode();
    return u == u' ' || u == u'-' || u == u'_' || u == u'/' || u == u'.' || u == u'(' || u == u',' || u == u':' ||
           u == 0x00B7 /* · */ || u == 0x203A /* › */ || u == u'\'' || u == u'&';
}

// One query word against the text (see fuzzyScore()).
int wordScore(QStringView q, QStringView t) {
    if (t == q)
        return 1000;
    if (t.size() >= q.size() && t.startsWith(q))
        return 900 - int(std::min<qsizetype>(100, t.size() - q.size()));
    int best = -1;
    for (qsizetype pos = t.indexOf(q); pos != -1; pos = t.indexOf(q, pos + 1)) {
        if (pos > 0 && isSep(t[pos - 1]))
            return 800 - int(std::min<qsizetype>(100, pos));
        if (best < 0)
            best = 600 - int(std::min<qsizetype>(100, pos));
    }
    if (best >= 0)
        return best;
    // Scattered subsequence ("sdc" in "sonraki dinleme cihazi").
    int score = 0;
    qsizetype ti = 0;
    qsizetype last = -1;
    for (QChar qc : q) {
        while (ti < t.size() && t[ti] != qc)
            ++ti;
        if (ti == t.size())
            return -1;
        if (ti == 0 || isSep(t[ti - 1]))
            score += 30;
        if (last >= 0) {
            if (ti == last + 1)
                score += 15;
            else
                score -= int(std::min<qsizetype>(10, ti - last - 1));
        }
        last = ti;
        ++ti;
    }
    return std::clamp(300 + score - int(std::min<qsizetype>(100, t.size() / 4)), 1, 499);
}

} // namespace

QString fold(QStringView text) {
    const QString lower = text.toString().toLower();
    // Decompose (NFKD), then drop combining marks (u-umlaut -> u, s-cedilla -> s). Dotless i has no decomposition: map
    // it explicitly. Dotted capital I lowercases to "i" + a combining dot, which the mark filter then removes.
    const QString decomposed = lower.normalized(QString::NormalizationForm_KD);
    QString out;
    out.reserve(decomposed.size());
    for (const QChar c : decomposed) {
        const char16_t u = c.unicode();
        if (u >= 0x0300 && u <= 0x036F)
            continue;
        out.append(u == 0x0131 ? QChar(u'i') : c);
    }
    return out;
}

int fuzzyScore(QStringView query, QStringView text) {
    int total = 0, words = 0;
    qsizetype i = 0;
    while (i < query.size()) {
        while (i < query.size() && query[i] == u' ')
            ++i;
        const qsizetype start = i;
        while (i < query.size() && query[i] != u' ')
            ++i;
        if (i == start)
            break;
        const int s = wordScore(query.mid(start, i - start), text);
        if (s < 0)
            return -1;
        total += s;
        ++words;
    }
    if (words == 0)
        return 0;
    int score = total / words;
    // The whole query as typed, at the start of the text: "yerel d" -> "Yerel dosyalar" above "Dosyalari yerel..."
    if (words > 1 && text.size() >= query.size() && text.startsWith(query))
        score += 150;
    return score;
}

} // namespace velune::shade
