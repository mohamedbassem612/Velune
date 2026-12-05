#pragma once
// Port of ShadeTube's text matching (src/core/Utf foldForSearch and src/app/Shortcuts fuzzyScore).
// Used by the Library filter and by the Search page's top-result scoring, so both rank exactly like ShadeTube.
#include <QString>
#include <QStringView>

namespace velune::shade {

// Accent- and case-insensitive form both sides are compared in (Turkish I/i/ı/İ all fold to "i", ü to "u", ...).
QString fold(QStringView text);

// Score of `text` for `query` (both folded): -1 = no match. Every whitespace-separated query word must be found. A
// word scores most as the whole text, then as a prefix, at a word start, as a substring and last as a scattered
// subsequence (consecutive runs and word starts count extra, gaps and a long text cost a little).
int fuzzyScore(QStringView foldedQuery, QStringView foldedText);

} // namespace velune::shade
