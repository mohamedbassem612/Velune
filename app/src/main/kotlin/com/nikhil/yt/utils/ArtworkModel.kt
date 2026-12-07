/*
 * Velune - the one place that decides what image request a song cover uses.
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.utils

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.nikhil.yt.App
import com.nikhil.yt.LocalDatabase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.withContext

/**
 * Every song cover in the app must be requested with this, never with a bare url.
 * With the song id the image loader can use the local cover (inside the mp3 or in the covers
 * folder) before the image cache and before the network. Without it only the url is known and
 * the local cover is found only by luck.
 *
 * Things that are not songs (artists, albums, playlists, account photos) keep using their url.
 */
fun songArtworkModel(songId: String?, url: String?): Any? =
    if (songId.isNullOrBlank()) url else SongCover(songId, url)

/**
 * Albums have no cover of their own in the local cover store, so they borrow the cover of one of
 * their songs: the first song that has a local cover (inside its mp3 or in the covers folder),
 * otherwise the first song. The result goes into the normal song cover path, so albums use the
 * same cache as everything else. Returns null until known (the url is used meanwhile).
 */
@Composable
fun rememberAlbumCoverSongId(albumId: String?): String? {
    if (albumId.isNullOrBlank()) return null
    val context = LocalContext.current
    val database = LocalDatabase.current
    var songId by remember(albumId) { mutableStateOf<String?>(null) }
    LaunchedEffect(albumId) {
        database.albumSongIds(albumId).collectLatest { ids ->
            songId = withContext(Dispatchers.IO) {
                val mp3 = runCatching { (context.applicationContext as App).mp3Library }.getOrNull()
                ids.firstOrNull { id -> CoverStore.localSource(context, id, mp3) != null } ?: ids.firstOrNull()
            }
        }
    }
    return songId
}
