/*
 * Velune - the one place that decides what image request a song cover uses.
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.utils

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
