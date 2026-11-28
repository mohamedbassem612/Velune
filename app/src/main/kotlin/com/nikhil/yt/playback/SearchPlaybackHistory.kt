package com.nikhil.yt.playback

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import com.nikhil.yt.constants.PauseSearchHistoryKey
import com.nikhil.yt.db.MusicDatabase
import com.nikhil.yt.models.MediaMetadata
import com.nikhil.yt.utils.dataStore
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

private val RecentSearchSongIds = stringPreferencesKey("recentSearchSongIds")
private const val HISTORY_LIMIT = 50

@OptIn(ExperimentalCoroutinesApi::class)
internal fun searchPlaybackHistory(context: Context, database: MusicDatabase) =
    context.dataStore.data.map { decodeSearchSongIds(it[RecentSearchSongIds]) }
        .distinctUntilChanged()
        .flatMapLatest { ids ->
            if (ids.isEmpty()) flowOf(emptyList())
            else database.observeSongsByIds(ids).map { songs ->
                val byId = songs.associateBy { it.id }
                ids.mapNotNull(byId::get)
            }
        }

internal suspend fun recordSearchPlayback(context: Context, database: MusicDatabase, song: MediaMetadata) {
    context.dataStore.edit { preferences ->
        if (preferences[PauseSearchHistoryKey] == true) return@edit
        database.withTransaction { insert(song) }
        val ids = decodeSearchSongIds(preferences[RecentSearchSongIds])
        preferences[RecentSearchSongIds] =
            Json.encodeToString((listOf(song.id) + ids.filterNot { it == song.id }).take(HISTORY_LIMIT))
    }
}

internal suspend fun clearSearchPlaybackHistory(context: Context) {
    context.dataStore.edit { it.remove(RecentSearchSongIds) }
}

private fun decodeSearchSongIds(value: String?): List<String> =
    value?.let { runCatching { Json.decodeFromString<List<String>>(it) }.getOrDefault(emptyList()) }.orEmpty()
