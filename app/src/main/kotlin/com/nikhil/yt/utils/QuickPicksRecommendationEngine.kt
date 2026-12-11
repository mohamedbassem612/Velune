package com.nikhil.yt.utils

import com.nikhil.yt.db.MusicDatabase
import com.nikhil.yt.db.entities.Song
import com.nikhil.yt.innertube.YouTube
import com.nikhil.yt.innertube.models.SongItem
import com.nikhil.yt.innertube.models.WatchEndpoint
import com.nikhil.yt.innertube.models.filterExplicit
import com.nikhil.yt.innertube.models.filterVideo
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.supervisorScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withTimeoutOrNull
import java.time.ZoneId
import javax.inject.Inject

/** Bounded candidate retrieval; a failed chart/seed never discards other sources. */
class QuickPicksRecommendationEngine @Inject constructor(private val database: MusicDatabase) {
    private suspend fun profile(lastListenOnly: Boolean = false): QuickPicksRecommender.Profile {
        val zone = ZoneId.systemDefault()
        val events = database.recentEvents(2000).first()
        val likes = database.likedSongsByRowIdAsc().first().asReversed()
        return QuickPicksRecommender.profile(
            listens = events.map {
                QuickPicksRecommender.Listen(it.song.track(), it.event.timestamp.atZone(zone).toInstant().toEpochMilli(), it.event.playTime)
            },
            likes = likes.map { it.track() },
            skips = database.getAllSkips().first().associate { it.songId to QuickPicksRecommender.Skip(it.skipCount, it.lastSkippedAt) },
            now = System.currentTimeMillis(),
            lastListenOnly = lastListenOnly,
            excludedSeedIds = (events.map { it.song } + likes).filter { it.song.isLocal }.map { it.id }.toSet(),
        )
    }

    suspend fun recommend(
        hideExplicit: Boolean,
        hideVideo: Boolean,
        lastListenOnly: Boolean,
        shownIds: Set<String>,
    ): List<SongItem> = supervisorScope {
        val profile = profile(lastListenOnly)
        val permits = Semaphore(3)
        val charts = async {
            fetchWithin(4_000) {
                YouTube.getChartsPage(maxAgeMs = YouTube.FEED_MAX_AGE_MS).getOrNull()?.sections.orEmpty()
                    .flatMap { section -> section.items.filterIsInstance<SongItem>().mapIndexed { index, song ->
                        song to (1.0 / (1.0 + (song.chartPosition?.minus(1)?.coerceAtLeast(0) ?: index) / 15.0))
                    } }
            }.orEmpty()
        }
        val neighbours = profile.seeds.map { seed ->
            async {
                permits.withPermit {
                    // Saved related pages are reused, so most seeds need no network at all.
                    val songs = fetchWithin(3_500) {
                        YouTube.relatedOfSong(seed.track.id).getOrNull()?.songs.orEmpty()
                    }.orEmpty().distinctBy { it.id }.take(60)
                    seed to songs
                }
            }
        }.awaitAll()
        val candidates = mutableListOf<QuickPicksRecommender.Candidate>()
        val songsById = linkedMapOf<String, SongItem>()
        fun add(song: SongItem, candidate: QuickPicksRecommender.Candidate) {
            if (listOf(song).filterExplicit(hideExplicit).filterVideo(hideVideo).isEmpty()) return
            songsById.putIfAbsent(song.id, song)
            candidates += candidate
        }
        neighbours.forEach { (seed, songs) ->
            songs.forEachIndexed { index, song ->
                add(song, QuickPicksRecommender.Candidate(song.track(),
                    related = mapOf(seed.track.id to seed.weight * (0.65 + 0.35 / (1 + index / 10.0)))))
            }
        }
        charts.await().forEach { (song, trend) ->
            add(song, QuickPicksRecommender.Candidate(song.track(), trend = trend))
        }
        QuickPicksRecommender.rank(candidates, profile, System.currentTimeMillis(), shownIds)
            .mapNotNull { songsById[it.id] }
    }

    /**
     * Suggestions for one playlist ("You might like"). They depend only on the songs inside the
     * playlist: not on its name and not on the listening history.
     * - seeds: up to 8 playlist songs (max 2 per artist); on refresh a different random set
     * - candidates: the YouTube Music radio of every seed (the songs YouTube plays after it) and its
     *   related songs; a song that several seeds lead to scores higher
     * - gates: songs already in the playlist, disliked songs (unless liked again) and songs that
     *   are skipped a lot are never suggested
     */
    suspend fun recommendForPlaylist(
        playlistSongs: List<Song>,
        hideExplicit: Boolean,
        hideVideo: Boolean,
        dislikedIds: Set<String>,
        shownIds: Set<String>,
        limit: Int = 40,
    ): List<SongItem> = supervisorScope {
        val likedIds = database.likedSongsByRowIdAsc().first().map { it.id }.toSet()
        val blocked = dislikedIds - likedIds
        val now = System.currentTimeMillis()
        val skipPenalty = database.getAllSkips().first().associate { skip ->
            val recent = now - skip.lastSkippedAt <= 30 * 86_400_000L
            skip.songId to if (recent) skip.skipCount.toDouble() / (skip.skipCount + 2) else 0.0
        }
        val inPlaylist = playlistSongs.map { it.id }.toSet()
        val refreshing = shownIds.any { it !in inPlaylist }

        val usable = playlistSongs.filter { !it.song.isLocal && it.id !in blocked && (skipPenalty[it.id] ?: 0.0) < 0.5 }
        // Newest additions first on the first load, a random set on every refresh.
        val ordered = if (refreshing) usable.shuffled() else usable.asReversed()
        val artistUse = mutableMapOf<String, Int>()
        val seeds = ordered.filter { song ->
            val keys = song.artists.map { QuickPicksRecommender.artistKey(it.name) }.filter { it.isNotBlank() }
            if (keys.any { (artistUse[it] ?: 0) >= 2 }) false else {
                keys.forEach { artistUse[it] = (artistUse[it] ?: 0) + 1 }
                true
            }
        }.take(8)
        if (seeds.isEmpty()) return@supervisorScope emptyList()

        val permits = Semaphore(3)
        val neighbours = seeds.map { seed ->
            async {
                permits.withPermit {
                    val radio = fetchWithin(4_000) {
                        YouTube.next(WatchEndpoint(videoId = seed.id)).getOrNull()?.items.orEmpty()
                    }.orEmpty().filter { it.id != seed.id }.distinctBy { it.id }.take(50)
                    val related = fetchWithin(3_500) {
                        YouTube.relatedOfSong(seed.id).getOrNull()?.songs.orEmpty()
                    }.orEmpty().filter { it.id != seed.id }.distinctBy { it.id }.take(30)
                    Triple(seed, radio, related)
                }
            }
        }.awaitAll()

        val candidates = mutableListOf<PlaylistSuggestionRanker.Candidate>()
        val songsById = linkedMapOf<String, SongItem>()
        fun add(seed: Song, song: SongItem, strength: Double) {
            if (song.id in inPlaylist || song.id in blocked) return
            if (listOf(song).filterExplicit(hideExplicit).filterVideo(hideVideo).isEmpty()) return
            songsById.putIfAbsent(song.id, song)
            candidates += PlaylistSuggestionRanker.Candidate(
                PlaylistSuggestionRanker.Track(song.id, song.title,
                    song.artists.map { QuickPicksRecommender.artistKey(it.name) }.filter { it.isNotBlank() }.toSet(),
                    song.album?.id),
                listOf(PlaylistSuggestionRanker.Vote(seed.id, strength)),
            )
        }
        neighbours.forEach { (seed, radio, related) ->
            radio.forEachIndexed { index, song -> add(seed, song, 0.55 + 0.45 / (1 + index / 10.0)) }
            related.forEachIndexed { index, song -> add(seed, song, 0.80 * (0.55 + 0.45 / (1 + index / 10.0))) }
        }
        PlaylistSuggestionRanker.rank(candidates, shownIds, skipPenalty, limit).mapNotNull { songsById[it.id] }
    }

    suspend fun localFallback(hideExplicit: Boolean): List<Song> {
        val profile = profile()
        val songs = (database.quickPicks().first() + database.mostPlayedSongs(
            System.currentTimeMillis() - 90 * 86_400_000L, limit = 100,
        ).first() + database.likedSongsByRowIdAsc().first().takeLast(100))
            .distinctBy { it.id }.filter { !hideExplicit || !it.song.explicit }
        val byId = songs.associateBy { it.id }
        return QuickPicksRecommender.rank(songs.map { QuickPicksRecommender.Candidate(it.track()) },
            profile, System.currentTimeMillis(), discovery = false).mapNotNull { byId[it.id] }
    }

    private suspend fun <T> fetchWithin(timeoutMs: Long, block: suspend () -> T): T? =
        withTimeoutOrNull(timeoutMs) {
            try {
                block().also { currentCoroutineContext().ensureActive() }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                null
            }
        }

    private fun Song.track() = QuickPicksRecommender.Track(id, title,
        artists.map { QuickPicksRecommender.artistKey(it.name) }.filter { it.isNotBlank() }.toSet(), song.duration, song.albumId)

    private fun SongItem.track() = QuickPicksRecommender.Track(id, title,
        artists.map { QuickPicksRecommender.artistKey(it.name) }.filter { it.isNotBlank() }.toSet(), duration ?: 0, album?.id)
}
