package com.nikhil.yt.ui.player

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.navigation.NavController
import com.nikhil.yt.LocalPlayerConnection
import com.nikhil.yt.R
import com.nikhil.yt.constants.MiniPlayerHeight
import com.nikhil.yt.constants.UseNewMiniPlayerDesignKey
import com.nikhil.yt.constants.SwipeThumbnailKey
import com.nikhil.yt.constants.SwipeSensitivityKey
import com.nikhil.yt.extensions.getCurrentQueueIndex
import com.nikhil.yt.extensions.metadata
import com.nikhil.yt.extensions.togglePlayPause
import com.nikhil.yt.extensions.toggleRepeatMode
import com.nikhil.yt.models.MediaMetadata
import com.nikhil.yt.playback.PlayerConnection
import com.nikhil.yt.ui.component.*
import com.nikhil.yt.ui.menu.PlayerMenu
import com.nikhil.yt.ui.utils.ShowMediaInfo
import com.nikhil.yt.utils.makeTimeString
import com.nikhil.yt.utils.rememberPreference
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive

/** All playback actions use the existing service connection; opening a surface never loads a queue. */
@Composable
fun BottomSheetPlayer(
    state: BottomSheetState,
    navController: NavController,
    modifier: Modifier = Modifier,
    pureBlack: Boolean,
    miniPlayerHeight: Dp = MiniPlayerHeight,
) {
    val connection = LocalPlayerConnection.current ?: return
    val metadata by connection.mediaMetadata.collectAsState()
    val isPlaying by connection.isPlaying.collectAsState()
    val playbackState by connection.playbackState.collectAsState()
    val canNext by connection.canSkipNext.collectAsState()
    val canPrevious by connection.canSkipPrevious.collectAsState()
    val queueWindows by connection.queueWindows.collectAsState()
    val shuffleOn by connection.shuffleModeEnabled.collectAsState()
    val repeatMode by connection.repeatMode.collectAsState()
    // Neighbours come from the player's own indices. The old code used them to index queueWindows, which is
    // in shuffle order, so the carousel showed the wrong neighbour art when shuffle was on.
    val nextMetadata = remember(queueWindows, metadata?.id, shuffleOn, repeatMode, canNext) {
        connection.player.mediaMetadataAt(connection.player.nextMediaItemIndex)
    }
    val previousMetadata = remember(queueWindows, metadata?.id, shuffleOn, repeatMode, canPrevious) {
        connection.player.mediaMetadataAt(connection.player.previousMediaItemIndex)
    }
    // Position of the current song in play order, read together with the neighbours so the carousel
    // never sees an index and a song list that belong to different moments.
    val queueIndex = remember(queueWindows, metadata?.id, shuffleOn, repeatMode) {
        connection.player.getCurrentQueueIndex().coerceAtLeast(0)
    }
    val automix by connection.service.automixItems.collectAsState()
    LaunchedEffect(canNext, automix, metadata?.id) {
        if (connection.service.handoverController.selected.value == null && !canNext && automix.isNotEmpty()) {
            connection.service.addToQueueAutomix(automix[0], 0)
        }
    }
    val currentSong by connection.currentSong.collectAsState(initial = null)
    val useNewMiniPlayerDesign by rememberPreference(UseNewMiniPlayerDesignKey, true)
    val swipeEnabled by rememberPreference(SwipeThumbnailKey, true)
    val swipeSensitivity by rememberPreference(SwipeSensitivityKey, 0.73f)
    val swipeState = rememberMiniPlayerSwipeState()
    val artworkCarouselState = rememberArtworkCarouselSwipeState(queueIndex)
    val canSwipe = state.isCollapsed && swipeEnabled && useNewMiniPlayerDesign
    val artworkSwipeEnabled = swipeEnabled && useNewMiniPlayerDesign
    LaunchedEffect(canSwipe) {
        if (!canSwipe) swipeState.reset()
    }

    // Keep the carousel resting on the current song. A swipe already ends on the next resting position, so
    // this only does work for changes that did not come from a swipe (buttons, queue, mini player).
    LaunchedEffect(queueIndex, artworkSwipeEnabled, state.isCollapsed) {
        artworkCarouselState.settleTo(
            queueIndex,
            animate = artworkSwipeEnabled && !state.isCollapsed,
        )
    }

    val commitArtworkSwipe: (Int) -> Boolean = { direction ->
        val current = metadata
        val target = if (direction < 0) nextMetadata else previousMetadata
        val allowed = if (direction < 0) canNext else canPrevious

        if (
            state.isCollapsed ||
            !artworkSwipeEnabled ||
            current == null ||
            target == null ||
            !allowed ||
            target.id == current.id
        ) {
            false
        } else {
            if (direction < 0) {
                connection.seekToNext()
            } else {
                connection.seekToPrevious()
            }

            true
        }
    }

    val menu = LocalMenuState.current
    val pages = LocalBottomSheetPageState.current
    val bottomInset = WindowInsets.systemBars.asPaddingValues().calculateBottomPadding()
    val queueState = rememberBottomSheetState(
        dismissedBound = 0.dp,
        collapsedBound = 0.dp,
        expandedBound = state.expandedBound,
        initialAnchor = COLLAPSED_ANCHOR,
    )
    var lyricsVisible by rememberSaveable { mutableStateOf(false) }
    val color = MaterialTheme.colorScheme.onSurface
    val surface = MaterialTheme.colorScheme.surface
    var sheetCoordinates by remember { mutableStateOf<LayoutCoordinates?>(null) }
    var coverBounds by remember { mutableStateOf<Rect?>(null) }
    var titleBounds by remember { mutableStateOf<Rect?>(null) }
    val showMenu: () -> Unit = {
        menu.show {
            PlayerMenu(metadata, navController, state,
                onShowDetailsDialog = { metadata?.id?.let { id -> pages.show { ShowMediaInfo(id) } } },
                onDismiss = menu::dismiss)
        }
    }
    BackHandler(!state.isCollapsed && !state.isDismissed) {
        when {
            lyricsVisible -> lyricsVisible = false
            !queueState.isCollapsed -> queueState.collapseSoft()
            else -> state.collapseSoft()
        }
    }
    BottomSheet(
        state = state,
        modifier = modifier,
        onSheetPositioned = { sheetCoordinates = it },
        backgroundColor = surface,
        onDismiss = { connection.service.stopAndClearPlayback() },
        collapsedContent = {
            if (!useNewMiniPlayerDesign) {
                val clock by rememberPlaybackClock(connection)
                MiniPlayer(position = clock.first, duration = clock.second, pureBlack = pureBlack)
            } else {
                MusicMiniPlayer(
                    isPlaying = isPlaying,
                    loading = playbackState == Player.STATE_BUFFERING,
                    canNext = canNext,
                    onPlayPause = connection::togglePlayPause,
                    onNext = connection::seekToNext,
                    onExpand = state::expandSoft,
                    connection = connection,
                    height = miniPlayerHeight,
                    swipeState = swipeState,
                    swipeEnabled = canSwipe,
                    swipeSensitivity = swipeSensitivity,
                    canPrevious = canPrevious,
                )
            }
        },
        overlayContent = {
            val progress = state.progress.coerceIn(0f, 1f)
            val density = LocalDensity.current
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
                val widthPx = with(density) { maxWidth.toPx() }
                fun px(value: Dp) = with(density) { value.toPx() }
                fun dp(value: Float) = with(density) { value.toDp() }
                val coverInset = if (useNewMiniPlayerDesign) 24.dp else 12.dp
                val miniCoverX = if (rtl) widthPx - px(coverInset + 48.dp) else px(coverInset)
                val coverY = px((miniPlayerHeight - 48.dp) / 2)
                val miniCover = Rect(miniCoverX, coverY, miniCoverX + px(48.dp), coverY + px(48.dp))
                val miniTitleX = if (rtl) px(if (useNewMiniPlayerDesign) 120.dp else 156.dp)
                    else px(if (useNewMiniPlayerDesign) 84.dp else 78.dp)
                val miniTitleY = with(density) { (miniPlayerHeight.toPx() - 44.sp.toPx()) / 2 }
                val miniTitle = Rect(miniTitleX, miniTitleY,
                    miniTitleX + (widthPx - px(if (useNewMiniPlayerDesign) 204.dp else 234.dp)).coerceAtLeast(1f), miniTitleY + px(48.dp))
                val targetCover = coverBounds ?: miniCover
                val targetTitle = titleBounds ?: miniTitle
                val cover = androidx.compose.ui.geometry.lerp(miniCover, targetCover, progress)
                val title = androidx.compose.ui.geometry.lerp(miniTitle, targetTitle, progress)
                val viewportTop = px(WindowInsets.safeDrawing.asPaddingValues().calculateTopPadding() + 56.dp)
                val viewportBottom = px(maxHeight - queueState.collapsedBound)
                if (!lyricsVisible && (useNewMiniPlayerDesign || progress > 0f)) {
                    Box(Modifier.fillMaxSize().graphicsLayer {
                        translationX = if (useNewMiniPlayerDesign) swipeState.offset else 0f
                        alpha = if (useNewMiniPlayerDesign) 1f else (progress * 4).coerceIn(0f, 1f)
                    }.drawWithContent {
                        clipRect(top = viewportTop * progress,
                            bottom = size.height + (viewportBottom - size.height) * progress) { this@drawWithContent.drawContent() }
                    }) {
                        val currentArtworkModifier = Modifier
                            .absoluteOffset(
                                with(density) { cover.left.toDp() },
                                with(density) { cover.top.toDp() },
                            )
                            .size(
                                with(density) { cover.width.toDp() },
                                with(density) { cover.height.toDp() },
                            )

                        if (!state.isCollapsed && artworkSwipeEnabled) {
                            Box(
                                Modifier
                                    .absoluteOffset(
                                        with(density) { cover.left.toDp() },
                                        with(density) { cover.top.toDp() },
                                    )
                                    .size(
                                        with(density) { cover.width.toDp() },
                                        with(density) { cover.height.toDp() },
                                    )
                                    .clipToBounds()
                                    .artworkCarouselSwipe(
                                        state = artworkCarouselState,
                                        enabled = artworkSwipeEnabled,
                                        canPrevious = canPrevious && previousMetadata != null,
                                        canNext = canNext && nextMetadata != null,
                                        sensitivity = swipeSensitivity,
                                        restingIndex = queueIndex,
                                        onCommit = commitArtworkSwipe,
                                    )
                            ) {
                                // One layer per song, keyed by id. When the song changes, the layer that was
                                // "next" becomes "current" without being recreated, so its image does not reload
                                // (a reload flashed the placeholder and broke the slide from the second swipe on).
                                val carouselLayers = buildList {
                                    previousMetadata?.let { add((queueIndex - 1) to it) }
                                    metadata?.let { add(queueIndex to it) }
                                    nextMetadata?.let { add((queueIndex + 1) to it) }
                                }
                                carouselLayers.forEach { (layerIndex, song) ->
                                    key(song.id) {
                                        MusicArtwork(
                                            song.thumbnailUrl,
                                            songId = song.id,
                                            modifier = Modifier
                                                .fillMaxSize()
                                                .graphicsLayer {
                                                    translationX =
                                                        (layerIndex - artworkCarouselState.position) * size.width
                                                },
                                        )
                                    }
                                }
                            }
                        } else {
                            MusicArtwork(
                                metadata?.thumbnailUrl,
                                songId = metadata?.id,
                                modifier = currentArtworkModifier
                                    .then(
                                        if (state.isCollapsed) {
                                            Modifier.miniPlayerSwipe(
                                                swipeState,
                                                canSwipe,
                                                connection::seekToPrevious,
                                                connection::seekToNext,
                                                canPrevious,
                                                canNext,
                                                swipeSensitivity,
                                                active = true,
                                            )
                                        } else {
                                            Modifier
                                        }
                                    )
                                    .then(
                                        if (progress == 0f) {
                                            Modifier.clickable(onClick = state::expandSoft)
                                        } else {
                                            Modifier
                                        }
                                    ),
                            )
                        }

                        MusicTrackInfo(metadata?.title.orEmpty(), metadata?.artists?.joinToString { it.name }.orEmpty(),
                            expandedFraction = progress,
                            modifier = Modifier.absoluteOffset(with(density) { title.left.toDp() }, with(density) { title.top.toDp() })
                                .width(with(density) { title.width.toDp() })
                                .miniPlayerSwipe(swipeState, canSwipe, connection::seekToPrevious, connection::seekToNext,
                                    canPrevious, canNext, swipeSensitivity, active = state.isCollapsed)
                                .then(if (progress == 0f) Modifier.clickable(onClick = state::expandSoft) else Modifier))
                    }
                }
                if (progress > 0f) {
                    if (queueState.progress > 0f) Box(Modifier.fillMaxSize()
                        .background(MaterialTheme.colorScheme.scrim.copy(alpha = 0.4f * queueState.progress.coerceIn(0f, 1f)))
                        .clickable(onClick = queueState::collapseSoft))
                    Queue(
                        state = queueState, playerBottomSheetState = state, navController = navController,
                        backgroundColor = MaterialTheme.colorScheme.surfaceContainer,
                        onBackgroundColor = color, TextBackgroundColor = color,
                        textButtonColor = color, iconButtonColor = surface,
                        onShowLyrics = { lyricsVisible = true }, pureBlack = pureBlack,
                    )
                }
            }
        },
    ) {
        metadata?.let { track ->
            MusicFullPlayer(
                metadata = track, connection = connection,
                isPlaying = isPlaying, loading = playbackState == Player.STATE_BUFFERING,
                canPrevious = canPrevious, canNext = canNext,
                liked = currentSong?.song?.liked == true,
                bottomPadding = bottomInset,
                onCollapse = state::collapseSoft, onMenu = showMenu,
                onQueue = queueState::expandSoft, onLyrics = { lyricsVisible = true },
                onArtworkPositioned = { coordinates ->
                    sheetCoordinates?.takeIf { it.isAttached && coordinates.isAttached }?.let {
                        coverBounds = it.localBoundingBoxOf(coordinates, clipBounds = false)
                    }
                },
                onTitlePositioned = { coordinates ->
                    sheetCoordinates?.takeIf { it.isAttached && coordinates.isAttached }?.let {
                        titleBounds = it.localBoundingBoxOf(coordinates, clipBounds = false)
                    }
                },
            )
        }
    }
    if (lyricsVisible) {
        // Keep lyrics and its option sheets in the same window, with an opaque full-screen surface.
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = surface.copy(alpha = 1f),
            contentColor = MaterialTheme.colorScheme.onSurface,
        ) {
            metadata?.let { LyricsScreen(it, { lyricsVisible = false }, navController) }
        }
    }
}

@Composable
private fun MusicMiniPlayer(
    isPlaying: Boolean, loading: Boolean, canNext: Boolean,
    onPlayPause: () -> Unit, onNext: () -> Unit, onExpand: () -> Unit,
    connection: PlayerConnection,
    height: Dp,
    swipeState: MiniPlayerSwipeState,
    swipeEnabled: Boolean,
    swipeSensitivity: Float,
    canPrevious: Boolean,
) {
    Box(Modifier.graphicsLayer { translationX = swipeState.offset }
        .padding(horizontal = 16.dp).fillMaxWidth().height(height)
        .clip(RoundedCornerShape(32.dp)).background(MaterialTheme.colorScheme.surfaceContainer)
        .miniPlayerSwipe(swipeState, swipeEnabled, connection::seekToPrevious, onNext,
            canPrevious, canNext, swipeSensitivity)
        .clickable(onClick = onExpand)) {
        Row(Modifier.fillMaxSize().padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Spacer(Modifier.weight(1f))
            IconButton(onClick = onPlayPause, modifier = Modifier.size(48.dp)) {
                if (loading) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
                else Icon(painterResource(if (isPlaying) R.drawable.pause else R.drawable.play),
                    stringResource(if (isPlaying) R.string.music_pause else R.string.play),
                    tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(28.dp))
            }
            IconButton(onClick = onNext, enabled = canNext, modifier = Modifier.size(48.dp)) {
                Icon(painterResource(R.drawable.skip_next), stringResource(R.string.music_next))
            }
        }
        MiniProgress(connection, Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(horizontal = 24.dp))
    }
}

@Composable
fun MusicTrackInfo(title: String, artist: String, expandedFraction: Float, modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.Center) {
        AnimatedContent(
            targetState = title,
            transitionSpec = { fadeIn() togetherWith fadeOut() },
            label = "MusicTrackTitle",
        ) { animatedTitle ->
            Text(animatedTitle, fontSize = lerp(16.sp, 26.sp, expandedFraction),
                lineHeight = lerp(24.sp, 36.sp, expandedFraction), fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = if (expandedFraction > 0.8f) 2 else 1, overflow = TextOverflow.Ellipsis)
        }
        Text(artist.ifBlank { stringResource(R.string.music_unknown_artist) },
            fontSize = lerp(12.sp, 15.sp, expandedFraction), lineHeight = lerp(20.sp, 24.sp, expandedFraction),
            color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun MusicFullPlayer(
    metadata: MediaMetadata, connection: PlayerConnection,
    isPlaying: Boolean, loading: Boolean, canPrevious: Boolean, canNext: Boolean, liked: Boolean,
    bottomPadding: Dp, onCollapse: () -> Unit, onMenu: () -> Unit,
    onQueue: () -> Unit, onLyrics: () -> Unit,
    onArtworkPositioned: (LayoutCoordinates) -> Unit, onTitlePositioned: (LayoutCoordinates) -> Unit,
) {
    val queueTitle by connection.queueTitle.collectAsState()
    val handover = connection.service.handoverController
    val output by handover.selected.collectAsState()
    val connected by handover.connected.collectAsState()
    BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(
        WindowInsetsSides.Horizontal + WindowInsetsSides.Top)).padding(bottom = bottomPadding)) {
        val wide = maxWidth > maxHeight
        val coverSize = minOf(if (wide) maxWidth * 0.4f else maxWidth - 48.dp, maxHeight * if (wide) 0.68f else 0.46f)
        Column(Modifier.fillMaxSize()) {
            Row(Modifier.fillMaxWidth().height(64.dp).padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = onCollapse) {
                    Icon(painterResource(R.drawable.expand_more), stringResource(R.string.music_collapse))
                }
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(R.string.music_now_playing), style = MaterialTheme.typography.titleMedium)
                    val source = if (connected || output != null)
                        stringResource(R.string.connect_playback_device, output?.name ?: stringResource(R.string.connect_this_phone))
                    else queueTitle?.takeIf { it.isNotBlank() } ?: metadata.album?.title
                    source?.let {
                        Text(it, style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
                Spacer(Modifier.size(48.dp))
            }
            val art: @Composable () -> Unit = {
                Spacer(Modifier.size(coverSize).onGloballyPositioned(onArtworkPositioned))
            }
            val controls: @Composable () -> Unit = {
                Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp)) {
                    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            // The shared title follows this exact slot and cannot overlap its actions.
                            MusicTrackInfo(metadata.title, metadata.artists.joinToString { it.name }, 1f,
                                Modifier.weight(1f).graphicsLayer { alpha = 0f }.clearAndSetSemantics { }
                                    .onGloballyPositioned(onTitlePositioned))
                            PlayerTrackActions(connection, liked, MaterialTheme.colorScheme.onSurface)
                        }
                    }
                    Spacer(Modifier.height(16.dp))
                    MusicProgress(connection, metadata.id)
                    PlayerTransportControls(connection, isPlaying, loading, canPrevious, canNext)
                    val error by connection.error.collectAsState()
                    error?.let { PlaybackError(it, retry = { connection.player.prepare() }) }
                }
            }
            if (wide) {
                Row(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) { art() }
                    Box(Modifier.weight(1f)) { controls() }
                }
            } else {
                Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()),
                    horizontalAlignment = Alignment.CenterHorizontally) {
                    Spacer(Modifier.height(8.dp))
                    art()
                    Spacer(Modifier.height(24.dp))
                    controls()
                }
            }
            Box(Modifier.fillMaxWidth().padding(horizontal = 24.dp)) {
                PlayerFooterActions(connection, MaterialTheme.colorScheme.onSurface, onQueue, onLyrics, onMenu)
            }
        }
    }
}

/** The clock is observed only by progress components, never by library rows or shared metadata. */
@Composable
private fun rememberPlaybackClock(connection: PlayerConnection): State<Pair<Long, Long>> {
    val playback by connection.playbackState.collectAsState()
    val metadata by connection.mediaMetadata.collectAsState()
    return produceState(connection.player.currentPosition to connection.player.duration, connection, playback, metadata?.id) {
        while (isActive) {
            value = connection.player.currentPosition.coerceAtLeast(0) to connection.player.duration.coerceAtLeast(0)
            delay(250)
        }
    }
}

@Composable
private fun MiniProgress(connection: PlayerConnection, modifier: Modifier) {
    val clock by rememberPlaybackClock(connection)
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        LinearProgressIndicator(progress = { (clock.first.toFloat() / clock.second.coerceAtLeast(1)).coerceIn(0f, 1f) },
            modifier = modifier.height(2.dp), color = MaterialTheme.colorScheme.primary,
            trackColor = MaterialTheme.colorScheme.outlineVariant, drawStopIndicator = {})
    }
}

@Composable
private fun MusicProgress(connection: PlayerConnection, trackId: String) {
    val clock by rememberPlaybackClock(connection)
    var seeking by remember(trackId) { mutableStateOf<Float?>(null) }
    val duration = clock.second
    val position = seeking?.toLong() ?: clock.first
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Column {
            Slider(value = position.toFloat().coerceIn(0f, duration.coerceAtLeast(1).toFloat()),
                onValueChange = { seeking = it }, enabled = duration > 0,
                onValueChangeFinished = { seeking?.let { connection.seekTo(it.toLong()) }; seeking = null },
                valueRange = 0f..duration.coerceAtLeast(1).toFloat(), modifier = Modifier.fillMaxWidth())
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(makeTimeString(position), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(makeTimeString(duration), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

private fun Player.mediaMetadataAt(index: Int): MediaMetadata? =
    if (index == C.INDEX_UNSET || index !in 0 until mediaItemCount) null
    else runCatching { getMediaItemAt(index).metadata }.getOrNull()
