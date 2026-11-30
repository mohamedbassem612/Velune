/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */



package com.nikhil.yt.playback

import android.content.Context
import android.os.SystemClock
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM
import androidx.media3.common.Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM
import androidx.media3.common.Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM
import androidx.media3.common.Player.REPEAT_MODE_OFF
import androidx.media3.common.Player.STATE_ENDED
import androidx.media3.common.Timeline
import com.nikhil.yt.db.MusicDatabase
import com.nikhil.yt.extensions.currentMetadata
import com.nikhil.yt.extensions.getCurrentQueueIndex
import com.nikhil.yt.extensions.getQueueWindows
import com.nikhil.yt.extensions.metadata
import com.nikhil.yt.extensions.togglePlayPause
import com.nikhil.yt.models.MediaMetadata
import com.nikhil.yt.playback.MusicService.MusicBinder
import com.nikhil.yt.playback.queues.Queue
import com.nikhil.yt.utils.reportException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.io.IOException

@OptIn(ExperimentalCoroutinesApi::class)
class PlayerConnection(
    context: Context,
    binder: MusicBinder,
    val database: MusicDatabase,
    private val scope: CoroutineScope,
) : Player.Listener {
    val service = binder.service
    val player = service.sessionPlayer
    private val applicationContext = context.applicationContext
    private var pendingSearchSongId: String? = null
    private var pendingSearchSongExpiry = 0L

    val playbackState = MutableStateFlow(player.playbackState)
    private val playWhenReady = MutableStateFlow(player.playWhenReady)
    val playbackParameters = MutableStateFlow(player.playbackParameters)
    val isPlaying =
        combine(playbackState, playWhenReady, service.handoverController.selected, service.handoverController.playback) { playbackState, playWhenReady, target, remote ->
            if (target != null) remote?.playing == true else playWhenReady && playbackState != STATE_ENDED
        }.stateIn(
            scope,
            SharingStarted.Lazily,
            player.playWhenReady && player.playbackState != STATE_ENDED
        )
    /** True only while audio is really being rendered (not merely requested). */
    val isSoundPlaying = MutableStateFlow(player.isPlaying)
    val mediaMetadata = MutableStateFlow(player.currentMetadata)
    val currentSong =
        mediaMetadata.flatMapLatest {
            database.song(it?.id)
        }
    val currentLyrics = mediaMetadata.flatMapLatest { mediaMetadata ->
        database.lyrics(mediaMetadata?.id)
    }
    val currentFormat =
        mediaMetadata.flatMapLatest { mediaMetadata ->
            database.format(mediaMetadata?.id)
        }

    val queueTitle = MutableStateFlow<String?>(null)
    val queueWindows = MutableStateFlow<List<Timeline.Window>>(emptyList())
    val currentMediaItemIndex = MutableStateFlow(-1)
    val currentWindowIndex = MutableStateFlow(-1)

    val shuffleModeEnabled = MutableStateFlow(false)
    val repeatMode = MutableStateFlow(REPEAT_MODE_OFF)

    val canSkipPrevious = MutableStateFlow(true)
    val canSkipNext = MutableStateFlow(true)

    val error = MutableStateFlow<PlaybackException?>(null)
    val waitingForNetworkConnection = service.waitingForNetworkConnection
    val queueRestoreCompleted = service.queueRestoreCompleted

    init {
        service.handoverController.resumeFromUi()
        player.addListener(this)
        scope.launch {
            combine(service.handoverController.selected, service.handoverController.playback, ::Pair)
                .collect { (target, remote) ->
                    mediaMetadata.value = if (target != null) remote?.song else player.currentMetadata
                    if (target != null) {
                        if (remote?.playing == true) confirmSearchPlayback(remote.song)
                        queueTitle.value = remote?.queueTitle
                        queueWindows.value = player.getQueueWindows()
                        currentMediaItemIndex.value = player.currentMediaItemIndex
                        currentWindowIndex.value = player.getCurrentQueueIndex()
                    }
                    updateCanSkipPreviousAndNext()
                }
        }

        playbackState.value = player.playbackState
        playWhenReady.value = player.playWhenReady
        isSoundPlaying.value = player.isPlaying
        playbackParameters.value = player.playbackParameters
        val currentMeta = player.currentMetadata ?: service.currentMediaMetadata.value
        mediaMetadata.value = currentMeta
        queueTitle.value = service.queueTitle
        queueWindows.value = player.getQueueWindows()
        currentWindowIndex.value = player.getCurrentQueueIndex()
        currentMediaItemIndex.value = player.currentMediaItemIndex
        shuffleModeEnabled.value = player.shuffleModeEnabled
        repeatMode.value = player.repeatMode
        
        if (currentMeta == null && player.mediaItemCount > 0) {
            val mediaItem = player.currentMediaItem
            if (mediaItem != null) {
                mediaMetadata.value = mediaItem.metadata
            }
        }
    }

    fun playQueue(queue: Queue, searchSongId: String? = null) {
        markSearchPlayback(searchSongId)
        service.playQueue(queue)
    }

    fun toggleSearchPlayback(songId: String) {
        val isActive = if (service.handoverController.selected.value != null) {
            service.handoverController.playback.value?.playing == true
        } else {
            player.playWhenReady
        }
        markSearchPlayback(songId.takeUnless { isActive })
        togglePlayPause()
    }

    private fun markSearchPlayback(songId: String?) {
        pendingSearchSongId = songId
        pendingSearchSongExpiry = SystemClock.elapsedRealtime() + 60_000L
    }

    override fun onEvents(player: Player, events: Player.Events) {
        if (service.handoverController.selected.value != null) return
        if (events.contains(Player.EVENT_PLAYER_ERROR)) pendingSearchSongId = null
        if (player.isPlaying) confirmSearchPlayback(player.currentMetadata)
    }

    private fun confirmSearchPlayback(metadata: MediaMetadata?) {
        val songId = pendingSearchSongId ?: return
        if (SystemClock.elapsedRealtime() > pendingSearchSongExpiry) {
            pendingSearchSongId = null
        } else if (metadata?.id == songId) {
            pendingSearchSongId = null
            scope.launch {
                try {
                    recordSearchPlayback(applicationContext, database, metadata)
                } catch (error: IOException) {
                    reportException(error)
                }
            }
        }
    }

    fun startRadioSeamlessly() {
        service.startRadioSeamlessly()
    }

    fun playNext(item: MediaItem) = playNext(listOf(item))

    fun playNext(items: List<MediaItem>) {
        service.playNext(items)
    }

    fun addToQueue(item: MediaItem) = addToQueue(listOf(item))

    fun addToQueue(items: List<MediaItem>) {
        service.addToQueue(items)
    }

    fun toggleLike() {
        service.toggleLike()
    }

    fun togglePlayPause() {
        if (service.handoverController.selected.value != null) {
            service.handoverController.command(if (service.handoverController.playback.value?.playing == true) "pause" else "resume")
        } else {
            player.togglePlayPause()
        }
    }

    fun seekTo(positionMs: Long) {
        if (service.handoverController.selected.value != null) service.handoverController.command("seek", positionMs)
        else player.seekTo(positionMs)
    }

    fun seekToNext() {
        if (service.handoverController.selected.value != null) {
            service.handoverController.command("next")
            return
        }
        val state = service.togetherSessionState.value as? com.nikhil.yt.together.TogetherSessionState.Joined
        if (state?.role is com.nikhil.yt.together.TogetherRole.Guest) {
            service.requestTogetherControl(com.nikhil.yt.together.ControlAction.SkipNext)
            return
        }
        player.seekToNext()
        player.prepare()
        player.playWhenReady = true
        // Immediately restart the Discord presence updater so it picks up the new track without waiting
        if (com.nikhil.yt.ui.screens.settings.DiscordPresenceManager.isRunning()) {
            try {
                com.nikhil.yt.ui.screens.settings.DiscordPresenceManager.restart()
            } catch (_: Exception) {}
        }
    }

    fun seekToPrevious() {
        if (service.handoverController.selected.value != null) {
            service.handoverController.command("previous")
            return
        }
        val state = service.togetherSessionState.value as? com.nikhil.yt.together.TogetherSessionState.Joined
        if (state?.role is com.nikhil.yt.together.TogetherRole.Guest) {
            service.requestTogetherControl(com.nikhil.yt.together.ControlAction.SkipPrevious)
            return
        }
        player.seekToPrevious()
        player.prepare()
        player.playWhenReady = true
        // Immediately restart the Discord presence updater so it picks up the new track without waiting
        if (com.nikhil.yt.ui.screens.settings.DiscordPresenceManager.isRunning()) {
            try {
                com.nikhil.yt.ui.screens.settings.DiscordPresenceManager.restart()
            } catch (_: Exception) {}
        }
    }

    override fun onPlaybackStateChanged(state: Int) {
        playbackState.value = if (service.handoverController.selected.value != null)
            service.handoverController.playback.value?.playbackState ?: state else state
        error.value = if (service.handoverController.selected.value != null) null else player.playerError
    }

    override fun onPlayWhenReadyChanged(
        newPlayWhenReady: Boolean,
        reason: Int,
    ) {
        playWhenReady.value = newPlayWhenReady
        isSoundPlaying.value = player.isPlaying
    }

    override fun onIsPlayingChanged(isPlaying: Boolean) {
        isSoundPlaying.value = isPlaying
    }

    override fun onPlaybackParametersChanged(playbackParameters: PlaybackParameters) {
        this.playbackParameters.value = playbackParameters
    }

    override fun onMediaItemTransition(
        mediaItem: MediaItem?,
        reason: Int,
    ) {
        val meta = mediaItem?.metadata ?: service.currentMediaMetadata.value
        if (service.handoverController.selected.value == null &&
            mediaItem != null && mediaItem.mediaId != pendingSearchSongId
        ) {
            pendingSearchSongId = null
        }
        if (service.handoverController.selected.value == null) mediaMetadata.value = meta
        currentMediaItemIndex.value = player.currentMediaItemIndex
        currentWindowIndex.value = player.getCurrentQueueIndex()
        updateCanSkipPreviousAndNext()
    }

    override fun onTimelineChanged(
        timeline: Timeline,
        reason: Int,
    ) {
        queueWindows.value = player.getQueueWindows()
        queueTitle.value = service.queueTitle
        currentMediaItemIndex.value = player.currentMediaItemIndex
        currentWindowIndex.value = player.getCurrentQueueIndex()
        updateCanSkipPreviousAndNext()
    }

    override fun onShuffleModeEnabledChanged(enabled: Boolean) {
        shuffleModeEnabled.value = enabled
        queueWindows.value = player.getQueueWindows()
        currentWindowIndex.value = player.getCurrentQueueIndex()
        updateCanSkipPreviousAndNext()
    }

    override fun onRepeatModeChanged(mode: Int) {
        repeatMode.value = mode
        updateCanSkipPreviousAndNext()
    }

    override fun onPlayerErrorChanged(playbackError: PlaybackException?) {
        if (playbackError != null) {
            reportException(playbackError)
        }
        error.value = playbackError
    }

    private fun updateCanSkipPreviousAndNext() {
        if (!player.currentTimeline.isEmpty) {
            val window =
                player.currentTimeline.getWindow(player.currentMediaItemIndex, Timeline.Window())
            canSkipPrevious.value = player.isCommandAvailable(COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM) ||
                    !window.isLive ||
                    player.isCommandAvailable(COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM)
            canSkipNext.value = window.isLive &&
                    window.isDynamic ||
                    player.isCommandAvailable(COMMAND_SEEK_TO_NEXT_MEDIA_ITEM)
        } else {
            canSkipPrevious.value = false
            canSkipNext.value = false
        }
    }

    fun dispose() {
        player.removeListener(this)
    }
}
