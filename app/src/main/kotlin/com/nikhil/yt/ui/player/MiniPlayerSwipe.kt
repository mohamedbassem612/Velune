package com.nikhil.yt.ui.player

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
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
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.coroutines.coroutineContext
import kotlin.math.abs

@Stable
internal class MiniPlayerSwipeState {
    private val translation = Animatable(0f)
    private var animation: Job? = null
    private var startOffset = 0f

    val offset: Float
        get() = translation.value

    fun start() {
        animation?.cancel()
        startOffset = offset
    }

    fun drag(distance: Float, limit: Float, scope: CoroutineScope) {
        // Follow the finger with resistance instead of sliding the whole card off screen.
        val resisted = limit * distance / (limit + abs(distance))

        animation?.cancel()
        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                translation.snapTo((startOffset + resisted).coerceIn(-limit, limit))
            } finally {
                clearAnimationIfCurrent(coroutineContext[Job])
            }
        }
        animation = job
        job.start()
    }

    fun settle(scope: CoroutineScope) {
        animation?.cancel()
        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                translation.animateTo(
                    0f,
                    spring(
                        dampingRatio = Spring.DampingRatioNoBouncy,
                        stiffness = Spring.StiffnessMediumLow,
                    ),
                )
            } finally {
                clearAnimationIfCurrent(coroutineContext[Job])
            }
        }
        animation = job
        job.start()
    }

    suspend fun reset() {
        animation?.cancel()
        animation = null
        translation.snapTo(0f)
    }

    private fun clearAnimationIfCurrent(job: Job?) {
        if (animation === job) {
            animation = null
        }
    }
}

@Composable
internal fun rememberMiniPlayerSwipeState() =
    remember { MiniPlayerSwipeState() }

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
    val threshold = with(LocalDensity.current) {
        (104f - 80f * sensitivity.coerceIn(0f, 1f)).dp.toPx()
    }
    val limit = with(LocalDensity.current) { 40.dp.toPx() }

    // Even when skipping is disabled, consume drags so they cannot turn into expand taps.
    return if (!active) this else pointerInput(state, threshold, limit, enabled) {
        var distance = 0f

        detectHorizontalDragGestures(
            onDragStart = {
                distance = 0f
                if (enabled) state.start()
            },
            onHorizontalDrag = { change, amount ->
                change.consume()
                if (enabled) {
                    distance += amount
                    state.drag(distance, limit, scope)
                }
            },
            onDragCancel = {
                distance = 0f
                if (enabled) state.settle(scope)
            },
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
 * Position-based artwork carousel.
 *
 * `position` is measured in songs along the play-order queue (1.0 = one artwork width). A layer for the song at
 * queue index `i` is drawn at `(i - position) * width`, so the picture depends only on (index, position) and
 * never on the order in which the player, the metadata flow and this state happen to update. A committed swipe
 * ends exactly on the next resting position, so when the player reports the new index nothing has to be reset.
 */
@Stable
internal class ArtworkCarouselSwipeState(initialIndex: Int) {
    private val animated = Animatable(initialIndex.coerceAtLeast(0).toFloat())
    private var dragPosition by mutableFloatStateOf(animated.value)
    private var dragging by mutableStateOf(false)
    private var dragOrigin = 0f
    private var widthPx = 0f
    private var finishJob: Job? = null
    private var watchdog: Job? = null

    private val spec = spring<Float>(
        dampingRatio = Spring.DampingRatioNoBouncy,
        stiffness = Spring.StiffnessMediumLow,
    )

    val position: Float
        get() = if (dragging) dragPosition else animated.value

    fun start(width: Float): Boolean {
        if (width <= 0f) return false

        finishJob?.cancel()
        finishJob = null
        watchdog?.cancel()
        watchdog = null

        widthPx = width
        dragOrigin = position
        dragPosition = dragOrigin
        dragging = true
        return true
    }

    fun drag(distance: Float, base: Int, canPrevious: Boolean, canNext: Boolean) {
        if (!dragging || widthPx <= 0f) return

        val low = (base - if (canPrevious) 1 else 0).toFloat()
        val high = (base + if (canNext) 1 else 0).toFloat()
        dragPosition = (dragOrigin - distance / widthPx).coerceIn(low, high)
    }

    /**
     * direction: -1 = next song, 1 = previous song, 0 = settle back.
     * onCommit must perform the seek and return true if it did.
     */
    fun finish(
        direction: Int,
        scope: CoroutineScope,
        base: () -> Int,
        onCommit: (Int) -> Boolean,
    ) {
        finishJob = scope.launch {
            animated.snapTo(dragPosition)
            dragging = false

            val dir = direction.coerceIn(-1, 1)
            animated.animateTo((base() - dir).toFloat(), spec)

            if (dir == 0) return@launch

            if (!onCommit(dir)) {
                animated.animateTo(base().toFloat(), spec)
                return@launch
            }

            // If the player never reports the new song, come back instead of staying half way.
            watchdog?.cancel()
            watchdog = scope.launch {
                delay(1_500)
                settleTo(base(), animate = true)
            }
        }
    }

    /** Bring the carousel to rest on [index] after the player changed song by any other means. */
    suspend fun settleTo(index: Int, animate: Boolean) {
        if (dragging || finishJob?.isActive == true) return

        val target = index.coerceAtLeast(0).toFloat()
        val distance = abs(animated.value - target)
        if (distance < 0.001f) return

        if (!animate || distance > 1.01f) {
            animated.snapTo(target)
        } else {
            animated.animateTo(target, spec)
        }
    }
}

@Composable
internal fun rememberArtworkCarouselSwipeState(initialIndex: Int) =
    remember { ArtworkCarouselSwipeState(initialIndex) }

/**
 * Attach to the expanded artwork container only.
 * Unavailable directions never move the artwork, so an empty incoming card
 * cannot be exposed.
 */
@Composable
internal fun Modifier.artworkCarouselSwipe(
    state: ArtworkCarouselSwipeState,
    enabled: Boolean,
    canPrevious: Boolean,
    canNext: Boolean,
    sensitivity: Float,
    restingIndex: Int,
    onCommit: (direction: Int) -> Boolean,
): Modifier {
    val scope = rememberCoroutineScope()
    val commit by rememberUpdatedState(onCommit)
    val previousAvailable by rememberUpdatedState(canPrevious)
    val nextAvailable by rememberUpdatedState(canNext)
    val resting by rememberUpdatedState(restingIndex)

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
                    state.drag(distance, resting, previousAvailable, nextAvailable)
                }
            },
            onDragCancel = {
                if (started) {
                    state.finish(0, scope, { resting }, { d -> commit(d) })
                }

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

                    state.finish(direction, scope, { resting }, { d -> commit(d) })
                }

                started = false
                distance = 0f
            },
        )
    }
}
