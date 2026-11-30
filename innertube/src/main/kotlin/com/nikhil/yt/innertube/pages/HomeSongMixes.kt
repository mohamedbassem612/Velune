package com.nikhil.yt.innertube.pages

import com.nikhil.yt.innertube.models.Artist
import com.nikhil.yt.innertube.models.MusicCarouselShelfRenderer
import com.nikhil.yt.innertube.models.MusicResponsiveListItemRenderer
import com.nikhil.yt.innertube.models.PlaylistItem
import com.nikhil.yt.innertube.models.Runs
import com.nikhil.yt.innertube.models.WatchEndpoint

internal object HomeSongMixes {
    fun parse(content: MusicCarouselShelfRenderer.Content, shelfTitle: String): PlaylistItem? {
        val card = content.musicTwoRowItemRenderer
        val row = content.musicResponsiveListItemRenderer
        val navigation = card?.navigationEndpoint ?: row?.navigationEndpoint
        val overlay = card?.thumbnailOverlay ?: row?.overlay
        val overlayEndpoint = overlay?.musicItemThumbnailOverlayRenderer?.content
            ?.musicPlayButtonRenderer?.playNavigationEndpoint?.anyWatchEndpoint
        val browseId = navigation?.browseEndpoint?.browseId
            ?.takeIf { it.startsWith("VL") || it.startsWith("RD") }?.removePrefix("VL")
        val directEndpoint = navigation?.anyWatchEndpoint
        val isMixShelf = shelfTitle.trim().equals("Song mixes", ignoreCase = true)
        val endpoints = listOfNotNull(directEndpoint, overlayEndpoint)
        val radioEndpoint = endpoints.firstOrNull { it.playlistId?.startsWith("RD") == true }
        // A normal song may also have a radio action. Look at the card and its play button,
        // and accept an overlay-only radio outside the named shelf only on a playlist card.
        val isPlaylistCard = card?.isPlaylist == true || row?.isPlaylist == true || browseId != null
        if (!isMixShelf && browseId?.startsWith("RD") != true &&
            directEndpoint?.playlistId?.startsWith("RD") != true &&
            !(isPlaylistCard && radioEndpoint != null)
        ) return null

        val endpoint = radioEndpoint ?: endpoints.firstOrNull { !it.playlistId.isNullOrBlank() }
            ?: browseId?.let { WatchEndpoint(playlistId = it) }
            ?: return null
        val playlistId = endpoint.playlistId ?: return null
        val title = (card?.title ?: row?.columnText(0))?.runs?.joinToString("") { it.text }
            ?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        val subtitle = (card?.subtitle ?: row?.columnText(1))?.runs?.joinToString("") { it.text }
            ?.trim()?.takeIf { it.isNotEmpty() }
        val thumbnail = (card?.thumbnailRenderer ?: row?.thumbnail)
            ?.musicThumbnailRenderer?.getThumbnailUrl()
        return PlaylistItem(
            id = playlistId,
            title = title,
            author = subtitle?.let { Artist(it, null) },
            songCountText = null,
            thumbnail = thumbnail,
            playEndpoint = endpoint,
            shuffleEndpoint = null,
            radioEndpoint = null,
            isHomeSongMix = true,
        )
    }

    private fun MusicResponsiveListItemRenderer.columnText(index: Int): Runs? =
        flexColumns.getOrNull(index)?.musicResponsiveListItemFlexColumnRenderer?.text
}
