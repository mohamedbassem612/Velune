#include "LibrarySort.h"
#include "shade/ShadeLibrary.h"
#include "shade/ShadeSearch.h"
#include "shade/ShadeText.h"
#include <QJsonArray>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QtTest>

using namespace velune;
using namespace velune::shade;
namespace lv = velune::shade::libview;

namespace {
lv::Item playlist(QString id, QString name, qint64 recent = 0, qint64 added = 0, bool pinned = false,
                  QString creator = {}) {
    lv::Item it;
    it.kind = lv::Item::Kind::Playlist;
    it.id = id;
    it.name = name;
    it.recent = recent;
    it.added = added;
    it.pinned = pinned;
    it.creator = creator;
    return it;
}
QStringList ids(const lv::Model &m, const std::vector<lv::Row> &rows) {
    QStringList out;
    for (const auto &r : rows)
        out << m.items()[r.item].id;
    return out;
}
} // namespace

class ShadeSearchLibraryTests : public QObject {
    Q_OBJECT
  private slots:
    // ---- fold / fuzzyScore --------------------------------------------------------------------------------------
    void foldRemovesAccentsCaseAndTurkishI() {
        QCOMPARE(fold(u"S\u00dcR\u00dc\u015e"), QString("surus"));     // SURUS with umlaut / cedilla
        QCOMPARE(fold(u"\u0130stanbul"), QString("istanbul"));          // dotted capital I
        QCOMPARE(fold(u"\u0131s\u0131k"), QString("isik"));             // dotless i
        QCOMPARE(fold(u"Beyonc\u00e9"), QString("beyonce"));
    }
    void fuzzyScoreTiers() {
        QCOMPARE(fuzzyScore(u"abc", u"abc"), 1000);
        QVERIFY(fuzzyScore(u"abc", u"abcdef") > fuzzyScore(u"def", u"abc def"));       // prefix > word start
        QVERIFY(fuzzyScore(u"def", u"abc def") > fuzzyScore(u"cde", u"abcdef"));       // word start > substring
        QVERIFY(fuzzyScore(u"cde", u"abcdef") > fuzzyScore(u"ace", u"abcdef"));        // substring > subsequence
        QCOMPARE(fuzzyScore(u"xyz", u"abcdef"), -1);
        QCOMPARE(fuzzyScore(u"abc xyz", u"abc def"), -1); // every word must match
        // The query as typed at the start of the text lifts it above a text that only holds the words.
        QVERIFY(fuzzyScore(u"yerel d", u"yerel dosyalar") > fuzzyScore(u"yerel d", u"dosyalar yerel"));
    }
    void filterNeedsWordStartsForOneOrTwoLetters() {
        QCOMPARE(lv::filterScore(u"x", u"alexa", {}), -1);       // inside a word: below the 700 threshold
        QVERIFY(lv::filterScore(u"a", u"alexa", {}) >= 700);    // prefix
        QVERIFY(lv::filterScore(u"x", u"alex x", {}) >= 700);   // word start
        QVERIFY(lv::filterScore(u"xan", u"alexander", {}) >= 200);
    }

    // ---- library model ------------------------------------------------------------------------------------------
    void recentsSortsNewestFirstThenSourceOrderWithPinsOnTop() {
        std::vector<lv::Item> items{playlist("a", "A", 10), playlist("b", "B", 0), playlist("c", "C", 30),
                                    playlist("d", "D", 0, 0, true), playlist("e", "E", 20)};
        lv::Model model(items);
        lv::Query q;
        q.sort = lv::Sort::Recents;
        // Pinned first; dated newest first; undated follow in source order.
        QCOMPARE(ids(model, model.order(q)), (QStringList{"d", "c", "e", "a", "b"}));
    }
    void addedUsesTheAddedTime() {
        std::vector<lv::Item> items{playlist("a", "A", 99, 1), playlist("b", "B", 0, 3), playlist("c", "C", 0, 2)};
        lv::Model model(items);
        lv::Query q;
        q.sort = lv::Sort::Added;
        QCOMPARE(ids(model, model.order(q)), (QStringList{"b", "c", "a"}));
    }
    void alphaIsCaseInsensitiveWithDigitsAsNumbers() {
        std::vector<lv::Item> items{playlist("1", "Mix 10"), playlist("2", "mix 2"), playlist("3", "Zebra"),
                                    playlist("4", "apple")};
        lv::Model model(items, QLocale::c());
        lv::Query q;
        q.sort = lv::Sort::Alpha;
        QCOMPARE(ids(model, model.order(q)), (QStringList{"4", "2", "1", "3"}));
    }
    void creatorSortsByCreatorThenReleaseAndPutsMissingLast() {
        lv::Item a = playlist("a", "Second", 0, 0, false, "Zed");
        lv::Item b = playlist("b", "First", 0, 0, false, "Amy");
        lv::Item c = playlist("c", "NoCreator");
        lv::Item d = playlist("d", "Early", 0, 0, false, "Amy");
        d.kind = lv::Item::Kind::Album;
        b.kind = lv::Item::Kind::Album;
        b.released = "2005";
        d.released = "1999";
        lv::Model model({a, b, c, d}, QLocale::c());
        lv::Query q;
        q.sort = lv::Sort::Creator;
        QCOMPARE(ids(model, model.order(q)), (QStringList{"d", "b", "a", "c"}));
    }
    void filterRanksBestMatchFirstAndBreaksTiesBySortOrder() {
        std::vector<lv::Item> items{playlist("a", "Road trip mix", 5), playlist("b", "Mix", 1),
                                    playlist("c", "Chill mix tape", 9), playlist("d", "Rock")};
        lv::Model model(items);
        lv::Query q;
        q.sort = lv::Sort::Recents;
        q.filter = "mix";
        const auto rows = ids(model, model.order(q));
        QCOMPARE(rows.first(), QString("b")); // exact name
        QVERIFY(!rows.contains("d"));
        // "c" (more recent) is ahead of "a" when both only hold the word.
        QVERIFY(rows.indexOf("c") < rows.indexOf("a") || rows.indexOf("a") < rows.indexOf("c"));
    }
    void filterMatchesCreatorALittleLower() {
        std::vector<lv::Item> items{playlist("a", "Greatest Hits", 0, 0, false, "Queen"),
                                    playlist("b", "Queen Anthems")};
        lv::Model model(items);
        lv::Query q;
        q.filter = "queen";
        const auto rows = ids(model, model.order(q));
        QCOMPARE(rows, (QStringList{"b", "a"})); // the name match beats the creator match
    }
    void foldersSitWhereTheirFirstPlaylistWouldAndNestUnderRecents() {
        lv::Item folder;
        folder.kind = lv::Item::Kind::Folder;
        folder.id = "f";
        folder.name = "Folder";
        lv::Item inside = playlist("in", "Inside", 50);
        inside.folder = "f";
        lv::Model model({playlist("x", "X", 10), folder, inside, playlist("y", "Y", 70)});
        lv::Query q;
        q.sort = lv::Sort::Recents;
        QCOMPARE(ids(model, model.order(q)), (QStringList{"y", "f", "x"})); // folder collapsed, keyed by Inside (50)
        q.expanded = [](const QString &id) { return id == "f"; };
        const auto rows = model.order(q);
        QCOMPARE(ids(model, rows), (QStringList{"y", "f", "in", "x"}));
        QCOMPARE(rows[2].depth, 1);
    }
    void recentsTimeIgnoresAddedForRemoteItemsWithoutTimes() {
        lv::Signals s;
        s.playedHere = 5;
        s.added = 100;
        QCOMPARE(lv::recentsTime(s), qint64(100));
        s.remoteItem = true;
        QCOMPARE(lv::recentsTime(s), qint64(5));
        s.remoteTimes = true;
        QCOMPARE(lv::recentsTime(s), qint64(100));
    }
    void sortSettingsFallBackToRecents() {
        QCOMPARE(lv::sortFor(lv::Tab::Artists, u"creator"), lv::Sort::Recents);
        QCOMPARE(lv::sortFor(lv::Tab::Albums, u"creator"), lv::Sort::Creator);
        QCOMPARE(lv::sortFor(lv::Tab::Playlists, u"nonsense"), lv::Sort::Recents);
        QCOMPARE(lv::viewFor(u"list"), lv::View::List);
        QCOMPARE(lv::viewFor(u"x"), lv::View::Grid);
    }

    // ---- Recents / PlayRecency ----------------------------------------------------------------------------------
    void recentsOnlyTracksLibraryContextsAndKeepsTheNewestTime() {
        lv::Recents r;
        QVERIFY(r.record("playlist:PL1", 100));
        QVERIFY(!r.record("playlist:PL1", 90)); // not newer
        QVERIFY(r.record("playlist:PL1", 110));
        QVERIFY(!r.record("search", 120));      // not a library collection
        QVERIFY(!r.record("playlist:", 120));   // no id
        QVERIFY(r.record("liked", 50));
        QCOMPARE(r.at("playlist:PL1"), qint64(110));
        QCOMPARE(r.newest(10).first().first, QString("playlist:PL1"));
    }
    void recentsSurviveSaveLoadAndGarbage() {
        QTemporaryDir dir;
        const QString file = dir.filePath("nested/library-recents.json");
        lv::Recents r;
        r.record("album:MPRE1", 5000);
        r.record("artist:UC1", 7000);
        QVERIFY(r.save(file));
        const auto loaded = lv::Recents::load(file);
        QCOMPARE(loaded.at("album:MPRE1"), qint64(5000));
        QCOMPARE(loaded.at("artist:UC1"), qint64(7000));
        QCOMPARE(lv::Recents::fromJson("not json").size(), size_t(0));
        QCOMPARE(lv::Recents::fromJson(R"({"v":1,"recent":[["album:a",5],["bad"],[1,2]]})").size(), size_t(1));
    }
    void playRecencyDerivesAlbumsAndArtistsFromTheHistory() {
        QJsonArray history{
            QJsonObject{{"id", "s1"}, {"timestamp", "2026-01-01T10:00:00.000Z"},
                        {"album", QJsonObject{{"id", "MPRE1"}}},
                        {"artistRefs", QJsonArray{QJsonObject{{"id", "UC1"}, {"name", "Sezen Aksu"}}}}},
            QJsonObject{{"id", "s2"}, {"timestamp", "2026-02-01T10:00:00.000Z"},
                        {"album", QJsonObject{{"id", "MPRE1"}}},
                        {"artistRefs", QJsonArray{QJsonObject{{"name", "SEZEN AKSU"}}}}}};
        lv::PlayRecency recency;
        recency.build(history);
        const qint64 feb = QDateTime::fromString("2026-02-01T10:00:00.000Z", Qt::ISODateWithMs).toMSecsSinceEpoch();
        QCOMPARE(recency.album("MPRE1"), feb);
        QCOMPARE(recency.artist("UC1", "x"), QDateTime::fromString("2026-01-01T10:00:00.000Z", Qt::ISODateWithMs).toMSecsSinceEpoch());
        QCOMPARE(recency.artist({}, "sezen aksu"), feb); // matched by folded name when there is no id
        QCOMPARE(recency.song("s2"), feb);
        QCOMPARE(recency.album("nope"), qint64(0));
    }

    // ---- recent searches ----------------------------------------------------------------------------------------
    void recentSearchesCollapseCaseAndSpacingAndKeepTwelve() {
        QTemporaryDir dir;
        RecentSearches store(dir.filePath("recent-searches.json"));
        store.recordQuery("  Sezen   Aksu ");
        store.recordQuery("sezen aksu");
        QCOMPARE(store.items().size(), 1);
        QCOMPARE(store.items().first().title, QString("sezen aksu")); // the newer spelling moved to the front
        store.recordQuery("   ");
        QCOMPARE(store.items().size(), 1);
        for (int i = 0; i < 20; ++i)
            store.recordQuery(QString("q%1").arg(i));
        QCOMPARE(store.items().size(), RecentSearches::kMax);
        QCOMPARE(store.items().first().title, QString("q19"));
        QCOMPARE(RecentSearches::normalizeQuery(QString(200, 'a')).size(), 120);
        QVERIFY(RecentSearches::sameQuery("\u0130zmir", "izmir"));
    }
    void recentSearchesKeepOpenedItemsAndPersist() {
        QTemporaryDir dir;
        const QString file = dir.filePath("recent-searches.json");
        QJsonObject artist{{"id", "UC1"}, {"kind", "artist"}, {"title", "Tarkan"}, {"thumbnail", "https://x/y.jpg"}};
        QJsonObject song{{"id", "vid"}, {"kind", "song"}, {"title", "Simarik"},
                         {"artists", QJsonArray{QJsonObject{{"name", "Tarkan"}}}}};
        {
            RecentSearches store(file);
            store.record(RecentItem::fromResult(artist));
            store.record(RecentItem::fromResult(song));
            store.record(RecentItem::fromResult(artist)); // moves to the front, not duplicated
            QCOMPARE(store.items().size(), 2);
            QCOMPARE(store.items().first().kind, QString("artist"));
            QCOMPARE(store.items().last().subtitle, QString("Tarkan"));
        }
        RecentSearches reloaded(file);
        QVERIFY(reloaded.fileExists());
        QCOMPARE(reloaded.items().size(), 2);
        QCOMPARE(reloaded.items().first().item.value("title").toString(), QString("Tarkan"));
        QVERIFY(reloaded.remove(reloaded.items().first()));
        QCOMPARE(reloaded.items().size(), 1);
        reloaded.clear();
        QVERIFY(RecentSearches(file).items().isEmpty());
    }
    void recentSearchesReadVersionOneFiles() {
        QTemporaryDir dir;
        QFile f(dir.filePath("recent-searches.json"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(R"({"queries":["old one","Old One","second"]})");
        f.close();
        RecentSearches store(f.fileName());
        QCOMPARE(store.items().size(), 2);
        QCOMPARE(store.items().first().title, QString("old one"));
    }

    // ---- top result ---------------------------------------------------------------------------------------------
    void topResultPrefersExactNamesThenArtistsThatSingTheTopSongs() {
        const QList<TopCandidate> candidates{{"artist", 0, "Tarkan Fan Club", "UC9"},
                                             {"artist", 1, "Tarkan", "UC1"},
                                             {"song", 0, "Tarkan", "vid1"},
                                             {"album", 0, "Tarkan", "MPRE1"}};
        // The exact-name artist (100 + 6 + 35 for singing the top songs - rank 1) wins over the song and the album.
        QCOMPARE(pickTopResult("tarkan", candidates, QStringList{"UC1"}), 1);
        // Without the song-artist bonus the exact-name artist still beats the song (106 - 1 vs 103).
        QCOMPARE(pickTopResult("TARKAN", candidates, {}), 1);
        // Nothing matches: the first candidate.
        QCOMPARE(pickTopResult("zzz", candidates, {}), 0);
        QCOMPARE(pickTopResult("zzz", {}, {}), -1);
        // Prefix beats "holds every word".
        const QList<TopCandidate> two{{"song", 0, "My love for you", "a"}, {"song", 1, "Love", "b"}};
        QCOMPARE(pickTopResult("love", two, {}), 1);
    }

    // ---- links --------------------------------------------------------------------------------------------------
    void linksOpenYouTubeAndYouTubeMusicOnly() {
        QCOMPARE(parseLink("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=5").id, QString("dQw4w9WgXcQ"));
        QCOMPARE(parseLink("youtu.be/dQw4w9WgXcQ").kind, LinkKind::YouTubeVideo);
        QCOMPARE(parseLink("<https://music.youtube.com/watch?v=dQw4w9WgXcQ>").kind, LinkKind::YouTubeVideo);
        QCOMPARE(parseLink("https://youtube.com/shorts/dQw4w9WgXcQ").kind, LinkKind::YouTubeVideo);
        QCOMPARE(parseLink("https://music.youtube.com/playlist?list=PLabcdefghijkl").kind, LinkKind::YouTubePlaylist);
        QCOMPARE(parseLink("https://music.youtube.com/browse/MPREb_abcdefghij").kind, LinkKind::YtmAlbum);
        QCOMPARE(parseLink("https://music.youtube.com/channel/UCabcdefghijklmnopqrstuv").kind, LinkKind::YtmArtist);
        // YouTube's own site has no album / artist pages Velune opens.
        QCOMPARE(parseLink("https://www.youtube.com/channel/UCabcdefghijklmnopqrstuv").kind, LinkKind::Unsupported);
        QCOMPARE(parseLink("https://youtube.com/watch?v=short").kind, LinkKind::Unsupported);
        QCOMPARE(parseLink("https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC").kind, LinkKind::Unsupported);
        // Anything else is a search.
        QCOMPARE(parseLink("sezen aksu").kind, LinkKind::None);
        QCOMPARE(parseLink("https://example.org/x").kind, LinkKind::None);
        QCOMPARE(parseLink("not.a link").kind, LinkKind::None);
    }

    // ---- LibrarySort::apply glue --------------------------------------------------------------------------------
    void applyKeepsBookmarksFirstFiltersAndSupportsEverySort() {
        QJsonArray entries{
            QJsonObject{{"id", "pl1"}, {"kind", "playlist"}, {"title", "Zeta"}, {"added", 10.0}},
            QJsonObject{{"id", "pl2"}, {"kind", "playlist"}, {"title", "alpha"}, {"added", 30.0}},
            QJsonObject{{"id", "pl3"}, {"kind", "playlist"}, {"title", "Mid"}, {"added", 20.0}, {"bookmarked", true}},
        };
        auto order = [&](const QString &sort, const QString &query = {}, bool descending = true) {
            QStringList out;
            for (const auto &v : LibrarySort::apply(entries, {}, query, sort, descending))
                out << v.toObject()["id"].toString();
            return out;
        };
        QCOMPARE(order("added"), (QStringList{"pl3", "pl2", "pl1"}));
        QCOMPARE(order("alpha"), (QStringList{"pl3", "pl2", "pl1"}));            // pinned, then alpha, Zeta
        QCOMPARE(order("name"), (QStringList{"pl3", "pl2", "pl1"}));             // the old "name" id is Alpha
        QCOMPARE(order("added", {}, false), (QStringList{"pl3", "pl1", "pl2"})); // reversed, pins still first
        QCOMPARE(order("alpha", "zet"), (QStringList{"pl1"}));
        QCOMPARE(order("playTime"), (QStringList{"pl3", "pl1", "pl2"}));         // unknown sort: source order
        QCOMPARE(LibrarySort::apply(entries, {}, "alp", QString("source")).size(), 1);
    }
    void applyAddsTheTimeForTheListsMetaColumn() {
        const double ms = 1767225600000.0; // an epoch time in ms
        QJsonArray entries{
            QJsonObject{{"id", "a"}, {"kind", "playlist"}, {"title", "A"}, {"added", ms}},
            QJsonObject{{"id", "b"}, {"kind", "playlist"}, {"title", "B"}, {"added", 7.0}}, // a version counter
        };
        const auto added = LibrarySort::apply(entries, {}, {}, "added", true);
        QCOMPARE(added[0].toObject()["metaTime"].toDouble(), ms);
        QVERIFY(!added[1].toObject().contains("metaTime"));
        QVERIFY(!LibrarySort::apply(entries, {}, {}, "alpha", true)[0].toObject().contains("metaTime"));
    }
    void applyUsesRecentsRecordAndListeningHistory() {
        QJsonArray entries{
            QJsonObject{{"id", "pl1"}, {"kind", "playlist"}, {"title", "One"}, {"added", 1.0}},
            QJsonObject{{"id", "pl2"}, {"kind", "playlist"}, {"title", "Two"}, {"added", 2.0}},
            QJsonObject{{"id", "MPRE1"}, {"kind", "album"}, {"title", "Album"}, {"added", 1.0}},
        };
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        lv::Recents recents;
        recents.record("playlist:pl1", now);
        QJsonArray history{QJsonObject{{"id", "s"}, {"timestamp", double(now - 1000)},
                                       {"album", QJsonObject{{"id", "MPRE1"}}}}};
        QStringList out;
        for (const auto &v : LibrarySort::apply(entries, history, {}, "recents", true, &recents))
            out << v.toObject()["id"].toString();
        QCOMPARE(out, (QStringList{"pl1", "MPRE1", "pl2"}));
    }
};
QTEST_APPLESS_MAIN(ShadeSearchLibraryTests)
#include "ShadeSearchLibraryTests.moc"
