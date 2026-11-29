/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */



package com.nikhil.yt.extensions

import android.os.Bundle
import androidx.core.net.toUri
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata.MEDIA_TYPE_MUSIC
import com.nikhil.yt.innertube.models.SongItem
import com.nikhil.yt.innertube.models.WatchEndpoint.WatchEndpointMusicSupportedConfigs.WatchEndpointMusicConfig.Companion.MUSIC_VIDEO_TYPE_OMV
import com.nikhil.yt.innertube.models.WatchEndpoint.WatchEndpointMusicSupportedConfigs.WatchEndpointMusicConfig.Companion.MUSIC_VIDEO_TYPE_UGC
import com.nikhil.yt.db.entities.Song
import com.nikhil.yt.models.MediaMetadata
import com.nikhil.yt.models.toMediaMetadata
import com.nikhil.yt.utils.AutomixBlocklist
import com.nikhil.yt.utils.AutomixCandidate
import com.nikhil.yt.utils.AutomixFilter

const val ExtraIsMusicVideo = "com.nikhil.yt.extra.IS_MUSIC_VIDEO"
internal const val ExtraArtworkSongId = "com.nikhil.yt.extra.ARTWORK_SONG_ID"

val MediaItem.metadata: MediaMetadata?
    get() = localConfiguration?.tag as? MediaMetadata

internal fun MediaItem.toAutomixCandidate() = AutomixCandidate(
    id = mediaId,
    title = metadata?.title ?: mediaMetadata.title?.toString().orEmpty(),
    artist = metadata?.artists?.firstOrNull()?.name ?: mediaMetadata.artist?.toString(),
    album = metadata?.album?.title ?: mediaMetadata.albumTitle?.toString(),
)

internal fun List<MediaItem>.rankAutomix(seed: MediaItem?, blocklist: AutomixBlocklist): List<MediaItem> {
    val byId = distinctBy { it.mediaId }.associateBy { it.mediaId }
    val ids = AutomixFilter.refine(byId.values.map { it.toAutomixCandidate() }, blocklist, seed = seed?.toAutomixCandidate())
    return ids.map(byId::getValue)
}

/**
 * Drops repeats of the same video id from a radio or watch-next list. The item at [keepIndex]
 * always stays, and the returned index points to it in the shortened list.
 * Different recordings with the same title (live, remix) are kept: only the id decides.
 */
internal fun List<MediaItem>.withoutRepeats(keepIndex: Int): Pair<List<MediaItem>, Int> {
    val seen = HashSet<String>()
    getOrNull(keepIndex)?.let { seen.add(it.mediaId) }
    val kept = ArrayList<MediaItem>(size)
    var newIndex = 0
    forEachIndexed { index, item ->
        if (index == keepIndex) {
            newIndex = kept.size
            kept.add(item)
        } else if (seen.add(item.mediaId)) {
            kept.add(item)
        } else {
            timber.log.Timber.tag("QueueDedup").d("dropped repeat id=%s title=%s", item.mediaId, item.mediaMetadata.title)
        }
    }
    return kept to newIndex
}

/** The items whose video id is not in [existing] yet and not repeated inside this list. */
internal fun List<MediaItem>.withoutThoseIn(existing: List<MediaItem>): List<MediaItem> {
    val ids = existing.mapTo(HashSet()) { it.mediaId }
    return filter { item ->
        val fresh = ids.add(item.mediaId)
        if (!fresh) timber.log.Timber.tag("QueueDedup").d("not added, already queued id=%s title=%s", item.mediaId, item.mediaMetadata.title)
        fresh
    }
}

fun Song.toMediaItem() =
    MediaItem
        .Builder()
        .setMediaId(song.id)
        .setUri(song.id)
        .setCustomCacheKey(song.id)
        .setTag(toMediaMetadata())
        .setMediaMetadata(
            androidx.media3.common.MediaMetadata
                .Builder()
                .setTitle(song.title)
                .setSubtitle(artists.joinToString { it.name })
                .setArtist(artists.joinToString { it.name })
                .setArtworkUri(song.thumbnailUrl?.takeIf { it.isNotBlank() }?.toUri())
                .setAlbumTitle(song.albumName)
                .setMediaType(MEDIA_TYPE_MUSIC)
                .setExtras(Bundle().apply {
                    putBoolean(ExtraIsMusicVideo, false)
                    putString(ExtraArtworkSongId, song.id)
                })
                .build(),
        ).build()

fun SongItem.toMediaItem() =
    MediaItem
        .Builder()
        .setMediaId(id)
        .setUri(id)
        .setCustomCacheKey(id)
        .setTag(toMediaMetadata())
        .setMediaMetadata(
            androidx.media3.common.MediaMetadata
                .Builder()
                .setTitle(title)
                .setSubtitle(artists.joinToString { it.name })
                .setArtist(artists.joinToString { it.name })
                .setArtworkUri(thumbnail.takeIf { it.isNotBlank() }?.toUri())
                .setAlbumTitle(album?.name)
                .setMediaType(MEDIA_TYPE_MUSIC)
                .setExtras(Bundle().apply {
                    putBoolean(ExtraIsMusicVideo, isMusicVideo())
                    putString(ExtraArtworkSongId, id)
                })
                .build(),
        ).build()

fun MediaMetadata.toMediaItem() =
    MediaItem
        .Builder()
        .setMediaId(id)
        .setUri(id)
        .setCustomCacheKey(id)
        .setTag(this)
        .setMediaMetadata(
            androidx.media3.common.MediaMetadata
                .Builder()
                .setTitle(title)
                .setSubtitle(artists.joinToString { it.name })
                .setArtist(artists.joinToString { it.name })
                .setArtworkUri(thumbnailUrl?.takeIf { it.isNotBlank() }?.toUri())
                .setAlbumTitle(album?.title)
                .setMediaType(MEDIA_TYPE_MUSIC)
                .setExtras(Bundle().apply {
                    putBoolean(ExtraIsMusicVideo, false)
                    putString(ExtraArtworkSongId, id)
                })
                .build(),
        ).build()

private fun SongItem.isMusicVideo(): Boolean {
    val musicVideoType = endpoint?.watchEndpointMusicSupportedConfigs?.watchEndpointMusicConfig?.musicVideoType
    return musicVideoType == MUSIC_VIDEO_TYPE_OMV || musicVideoType == MUSIC_VIDEO_TYPE_UGC
}
