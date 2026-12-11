/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */


package com.nikhil.yt.utils

import com.nikhil.yt.models.PlaylistSuggestionQuery
import com.nikhil.yt.db.entities.PlaylistSong

/**
 * Backup search queries for playlist suggestions, used only when the song based recommendation
 * (QuickPicksRecommendationEngine.recommendForPlaylist) finds nothing. They are built from the
 * songs inside the playlist. The playlist name is never used.
 */
object PlaylistSuggestionQueryBuilder {

    fun buildSuggestionQueries(
        playlistSongs: List<PlaylistSong>
    ): List<PlaylistSuggestionQuery> {
        val queries = mutableListOf<PlaylistSuggestionQuery>()

        playlistSongs.shuffled().take(4).forEachIndexed { index, playlistSong ->
            val artist = playlistSong.song.artists.firstOrNull()?.name.orEmpty()
            queries.add(PlaylistSuggestionQuery("songs like ${playlistSong.song.song.title} $artist".trim(), index + 1))
        }

        extractArtists(playlistSongs).take(3).forEachIndexed { index, artist ->
            queries.add(PlaylistSuggestionQuery("songs like $artist", 5 + index))
        }

        return queries.sortedBy { it.priority }
    }

    private fun extractArtists(playlistSongs: List<PlaylistSong>): List<String> {
        return playlistSongs
            .flatMap { it.song.artists }
            .map { it.name }
            .filter { it.isNotBlank() }
            .groupBy { it }
            .entries
            .sortedByDescending { it.value.size }
            .map { it.key }
            .shuffled()
    }

    fun shouldRefreshSuggestions(lastTimestamp: Long, cacheExpiryHours: Long = 12): Boolean {
        val currentTime = System.currentTimeMillis()
        val timeDiff = currentTime - lastTimestamp
        val expiryTime = cacheExpiryHours * 60 * 60 * 1000 // Convert hours to milliseconds

        return timeDiff > expiryTime
    }
}
