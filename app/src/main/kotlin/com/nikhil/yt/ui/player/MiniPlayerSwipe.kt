package com.nikhil.yt.ui.player

import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.math.abs

@Stable
internal class MiniPlayerSwipeState {
    private val translation = Animatable(0f)
    private var animation: Job? = null
    private var startOffset = 0f
    val offset: Float get() = translation.value

    fun start() {
        animation?.cancel()
        startOffset = offset
    }

    fun drag(distance: Float, limit: Float, scope: CoroutineScope) {
        // Follow the finger with resistance instead of sliding the whole card off screen.
        val resisted = limit * distance / (limit + abs(distance))
        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            translation.snapTo((startOffset + resisted).coerceIn(-limit, limit))
        }
    }

    fun settle(scope: CoroutineScope) {
        animation?.cancel()
        animation = scope.launch(start = CoroutineStart.UNDISPATCHED) {
            translation.animateTo(0f, spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessMediumLow))
        }
    }

    suspend fun reset() {
        animation?.cancel()
        translation.snapTo(0f)
    }
}

@Composable
internal fun rememberMiniPlayerSwipeState() = remember { MiniPlayerSwipeState() }

/** Share motion between the mini player's background, cover and title layers. */
@Composable
internal fun Modifier.miniPlayerSwipe(
    state: MiniPlayerSwipeState,
    enabled: Boolean,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    canPrevious: Boolean,
    canNext: Boolean,
    sensitivity: Float,
    active: Boolean = true,
): Modifier {
    val scope = rememberCoroutineScope()
    val previous by rememberUpdatedState(onPrevious)
    val next by rememberUpdatedState(onNext)
    val previousAvailable by rememberUpdatedState(canPrevious)
    val nextAvailable by rememberUpdatedState(canNext)
    val threshold = with(LocalDensity.current) { (104f - 80f * sensitivity.coerceIn(0f, 1f)).dp.toPx() }
    val limit = with(LocalDensity.current) { 40.dp.toPx() }
    // Even when skipping is disabled, consume drags so they cannot turn into expand taps.
    return if (!active) this else pointerInput(state, threshold, limit, enabled) {
        var distance = 0f
        detectHorizontalDragGestures(
            onDragStart = { distance = 0f; if (enabled) state.start() },
            onHorizontalDrag = { change, amount ->
                change.consume()
                if (enabled) {
                    distance += amount
                    state.drag(distance, limit, scope)
                }
            },
            onDragCancel = { distance = 0f; if (enabled) state.settle(scope) },
            onDragEnd = {
                if (enabled) {
                    state.settle(scope)
                    when {
                        distance <= -threshold && nextAvailable -> next()
                        distance >= threshold && previousAvailable -> previous()
                    }
                }
                distance = 0f
            },
        )
    }
}

/**
 * Full-width, unresisted artwork carousel.
 *
 * direction:
 *   -1 = next song (finger moves left)
 *    1 = previous song (finger moves right)
 *
 * A successful finish remains locked at the completed position until the caller
 * observes the expected media item and calls reset().
 */
@Stable
internal class ArtworkCarouselSwipeState {
    private val translation = Animatable(0f)
    private var animation: Job? = null
    private var widthPx = 0f

    var direction by mutableIntStateOf(0)
        private set

    var isSettling by mutableStateOf(false)
        private set

    private var awaitingHandoff by mutableStateOf(false)

    val currentOffset: Float
        get() = translation.value

    val incomingOffset: Float
        get() = translation.value - direction * widthPx

    val isBusy: Boolean
        get() = isSettling || awaitingHandoff

    fun start(width: Float): Boolean {
        if (isBusy || width <= 0f) return false

        animation?.cancel()
        widthPx = width
        direction = 0
        return true
    }

    fun drag(distance: Float, scope: CoroutineScope) {
        if (isBusy) return

        direction = when {
            distance < 0f -> -1
            distance > 0f -> 1
            else -> 0
        }

        scope.launch(start = CoroutineStart.UNDISPATCHED) {
            translation.snapTo(distance.coerceIn(-widthPx, widthPx))
        }
    }

    /**
     * Animates out first, then asks the caller to commit the skip.
     * If validation rejects the commit, the artwork animates back to its origin.
     */
    fun finish(
        commit: Boolean,
        scope: CoroutineScope,
        onCommitted: () -> Boolean,
    ) {
        if (isBusy) return

        val target = if (commit) direction * widthPx else 0f
        if (commit && direction == 0) return

        isSettling = true
        animation?.cancel()
        animation = scope.launch(start = CoroutineStart.UNDISPATCHED) {
            translation.animateTo(
                target,
                spring(
                    dampingRatio = Spring.DampingRatioNoBouncy,
                    stiffness = Spring.StiffnessMediumLow,
                ),
            )

            if (commit) {
                val accepted = onCommitted()
                if (accepted) {
                    // Keep both layers exactly where they are until mediaMetadata changes.
                    awaitingHandoff = true
                } else {
                    translation.animateTo(
                        0f,
                        spring(
                            dampingRatio = Spring.DampingRatioNoBouncy,
                            stiffness = Spring.StiffnessMediumLow,
                        ),
                    )
                    direction = 0
                }
            } else {
                direction = 0
            }

            isSettling = false
        }
    }

    suspend fun reset() {
        animation?.cancel()
        animation = null
        translation.snapTo(0f)
        direction = 0
        isSettling = false
        awaitingHandoff = false
    }
}

@Composable
internal fun rememberArtworkCarouselSwipeState() =
    remember { ArtworkCarouselSwipeState() }

/**
 * Attach to the expanded artwork container only.
 * Unavailable directions never move the artwork, so an empty incoming card
 * cannot be exposed.
 */
@Composable
internal fun Modifier.artworkCarouselSwipe(
    state: ArtworkCarouselSwipeState,
    enabled: Boolean,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    canPrevious: Boolean,
    canNext: Boolean,
    sensitivity: Float,
    onCommit: (direction: Int) -> Boolean,
): Modifier {
    val scope = rememberCoroutineScope()
    val previous by rememberUpdatedState(onPrevious)
    val next by rememberUpdatedState(onNext)
    val previousAvailable by rememberUpdatedState(canPrevious)
    val nextAvailable by rememberUpdatedState(canNext)
    val commit by rememberUpdatedState(onCommit)
    val threshold = with(LocalDensity.current) {
        (104f - 80f * sensitivity.coerceIn(0f, 1f)).dp.toPx()
    }

    return pointerInput(state, threshold, enabled) {
        var distance = 0f
        var started = false

        detectHorizontalDragGestures(
            onDragStart = {
                distance = 0f
                started = enabled && state.start(size.width.toFloat())
            },
            onHorizontalDrag = { change, amount ->
                change.consume()
                if (started) {
                    distance += amount
                    val allowed = when {
                        distance < 0f -> nextAvailable
                        distance > 0f -> previousAvailable
                        else -> false
                    }
                    state.drag(if (allowed) distance else 0f, scope)
                }
            },
            onDragCancel = {
                if (started) state.finish(false, scope) { false }
                started = false
                distance = 0f
            },
            onDragEnd = {
                if (started) {
                    val direction = when {
                        distance <= -threshold && nextAvailable -> -1
                        distance >= threshold && previousAvailable -> 1
                        else -> 0
                    }

                    state.finish(direction != 0, scope) {
                        if (direction == 0) {
                            false
                        } else {
                            commit(direction)
                        }
                    }
                }

                started = false
                distance = 0f
            },
        )
    }
}
