package com.nikhil.yt.utils

import kotlin.math.exp

/**
 * Orders playlist suggestions by how well they fit the songs inside the playlist, and nothing else.
 * It does not look at the playlist name or at the listening history. A candidate scores high when
 * it is very close to one playlist song, and higher still when several playlist songs point to it.
 */
object PlaylistSuggestionRanker {
    private const val MAX_PER_ARTIST = 2

    data class Track(val id: String, val title: String, val artists: Set<String>, val albumId: String? = null)

    /** One playlist song (seed) saying "this candidate is close to me", strength 0..1. */
    data class Vote(val seedId: String, val strength: Double)

    data class Candidate(val track: Track, val votes: List<Vote>)

    fun rank(
        candidates: List<Candidate>,
        shownIds: Set<String> = emptySet(),
        skipPenalty: Map<String, Double> = emptyMap(),
        limit: Int = 40,
    ): List<Track> {
        if (limit <= 0) return emptyList()
        val merged = candidates.groupBy { it.track.id }.map { (_, same) ->
            val bySeed = same.flatMap { it.votes }.groupBy { it.seedId }
                .mapValues { (_, votes) -> votes.maxOf { it.strength.coerceIn(0.0, 1.0) } }
            same.first().track to bySeed.values.sortedDescending()
        }
        val scored = merged.mapNotNull { (track, votes) ->
            val skip = skipPenalty[track.id] ?: 0.0
            if (skip >= 0.5 || votes.isEmpty()) return@mapNotNull null
            val closest = votes.first()
            val consensus = 1 - exp(-votes.drop(1).sum())
            val shown = if (track.id in shownIds) 0.10 else 0.0
            track to (0.65 * closest + 0.35 * consensus - shown - 0.65 * skip)
        }.sortedWith(compareByDescending<Pair<Track, Double>> { it.second }.thenBy { it.first.id }).toMutableList()

        val result = mutableListOf<Track>()
        val artistCounts = mutableMapOf<String, Int>()
        val recordings = mutableSetOf<String>()
        while (result.size < limit && scored.isNotEmpty()) {
            val next = scored.filter { (track, _) ->
                track.artists.none { (artistCounts[it] ?: 0) >= MAX_PER_ARTIST } && recordingKey(track) !in recordings
            }.maxByOrNull { (track, score) ->
                val overlap = result.maxOfOrNull { picked ->
                    val union = track.artists + picked.artists
                    val artistSimilarity = if (union.isEmpty()) 0.0 else
                        track.artists.intersect(picked.artists).size.toDouble() / union.size
                    maxOf(artistSimilarity, if (track.albumId != null && track.albumId == picked.albumId) 0.7 else 0.0)
                } ?: 0.0
                score - 0.12 * overlap
            } ?: break
            scored.remove(next)
            result += next.first
            recordings += recordingKey(next.first)
            next.first.artists.forEach { artistCounts[it] = (artistCounts[it] ?: 0) + 1 }
        }
        return result
    }

    private fun recordingKey(track: Track): String {
        val title = QuickPicksRecommender.artistKey(track.title)
            .replace(Regex("\\s*[\\[(](official (music )?(video|audio)|lyrics?|audio)[\\])]"), "").trim()
        return if (track.artists.isEmpty()) track.id else title + "|" + track.artists.sorted().joinToString("|")
    }
}
