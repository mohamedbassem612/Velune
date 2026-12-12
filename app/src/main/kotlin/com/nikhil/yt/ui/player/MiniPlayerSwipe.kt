package com.nikhil.yt.ui.player

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
 * Full-width, unresisted artwork carousel.
 *
 * direction:
 *   -1 = next song (finger moves left)
 *    1 = previous song (finger moves right)
 *
 * A committed swipe keeps its outgoing translation until the player changes
 * media ID. A timeout returns the artwork to its resting position if no change
 * arrives. A new gesture always cancels and resets any previous handoff.
 */
@Stable
internal class ArtworkCarouselSwipeState {
    private val translation = Animatable(0f)

    private var animation: Job? = null
    private var handoffTimeout: Job? = null
    private var widthPx = 0f

    // The media ID that was current when the seek was committed.
    private var awaitingSourceId: String? = null

    var direction by mutableIntStateOf(0)
        private set

    // Animatable owns the running state; no manually managed busy flag exists.
    val isBusy: Boolean
        get() = translation.isRunning

    /**
     * Once the current media ID differs from the committed source ID,
     * draw that media item's layer at offset zero immediately.
     *
     * This is read inside graphicsLayer by the caller, not during composition.
     */
    fun offsetFor(mediaId: String?): Float {
        val sourceId = awaitingSourceId

        return if (sourceId != null && mediaId != sourceId) {
            0f
        } else {
            translation.value
        }
    }

    /**
     * Begin a fresh gesture.
     *
     * A previous pending handoff is deliberately not allowed to block a new
     * gesture. Its jobs are cancelled and the Animatable is returned to zero.
     */
    fun start(width: Float, scope: CoroutineScope): Boolean {
        if (width <= 0f) return false

        cancelPendingWork()

        widthPx = width
        direction = 0
        awaitingSourceId = null

        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                translation.snapTo(0f)
            } finally {
                clearAnimationIfCurrent(coroutineContext[Job])
            }
        }
        animation = job
        job.start()

        return true
    }

    fun drag(distance: Float, scope: CoroutineScope) {
        if (widthPx <= 0f) return

        animation?.cancel()

        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                direction = when {
                    distance < 0f -> -1
                    distance > 0f -> 1
                    else -> 0
                }

                translation.snapTo(distance.coerceIn(-widthPx, widthPx))
            } finally {
                clearAnimationIfCurrent(coroutineContext[Job])
            }
        }
        animation = job
        job.start()
    }

    fun finish(
        direction: Int,
        scope: CoroutineScope,
        onCommitted: (Int) -> String?,
    ) {
        val committedDirection = direction.coerceIn(-1, 1)
        val target = committedDirection * widthPx

        // A drag snap may still be running. Cancel it, then always run this
        // finish animation; never silently drop a commit because Animatable
        // happens to be busy with the previous drag update.
        animation?.cancel()
        handoffTimeout?.cancel()
        handoffTimeout = null
        awaitingSourceId = null

        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                translation.animateTo(
                    target,
                    spring(
                        dampingRatio = Spring.DampingRatioNoBouncy,
                        stiffness = Spring.StiffnessMediumLow,
                    ),
                )

                if (committedDirection == 0) {
                    this@ArtworkCarouselSwipeState.direction = 0
                    return@launch
                }

                val sourceId = onCommitted(committedDirection)

                // Rejected commit: return to the original artwork.
                if (sourceId == null) {
                    translation.animateTo(
                        0f,
                        spring(
                            dampingRatio = Spring.DampingRatioNoBouncy,
                            stiffness = Spring.StiffnessMediumLow,
                        ),
                    )
                    this@ArtworkCarouselSwipeState.direction = 0
                    return@launch
                }

                // Register the handoff immediately after the commit callback.
                awaitingSourceId = sourceId

                // The handoff is pending, not an animation. The next gesture
                // can cancel it and start from zero.
                startHandoffTimeout(sourceId, scope)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } finally {
                clearAnimationIfCurrent(coroutineContext[Job])
            }
        }

        animation = job
        job.start()
    }

    private fun startHandoffTimeout(
        sourceId: String,
        scope: CoroutineScope,
    ) {
        handoffTimeout?.cancel()

        val job = scope.launch(start = CoroutineStart.LAZY) {
            try {
                delay(2_000)

                // A newer gesture or a media change may already have resolved
                // this handoff. Never reset state belonging to a newer gesture.
                if (awaitingSourceId == sourceId) {
                    translation.animateTo(
                        0f,
                        spring(
                            dampingRatio = Spring.DampingRatioNoBouncy,
                            stiffness = Spring.StiffnessMediumLow,
                        ),
                    )

                    if (awaitingSourceId == sourceId) {
                        awaitingSourceId = null
                        direction = 0
                    }
                }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } finally {
                clearHandoffTimeoutIfCurrent(coroutineContext[Job])
            }
        }

        handoffTimeout = job
        job.start()
    }

    /**
     * Resolve the handoff when the player reports a different media ID.
     */
    suspend fun onMediaItemChanged(mediaId: String?) {
        val sourceId = awaitingSourceId ?: return
        if (mediaId == null || mediaId == sourceId) return

        handoffTimeout?.cancel()
        handoffTimeout = null

        awaitingSourceId = null
        direction = 0

        translation.snapTo(0f)
    }

    /**
     * Cancel every operation owned by this state and restore its invariant.
     */
    suspend fun reset() {
        cancelPendingWork()

        awaitingSourceId = null
        direction = 0

        translation.snapTo(0f)
    }

    private fun cancelPendingWork() {
        handoffTimeout?.cancel()
        handoffTimeout = null

        animation?.cancel()
        animation = null
    }

    private fun clearAnimationIfCurrent(job: Job?) {
        if (animation === job) {
            animation = null
        }
    }

    private fun clearHandoffTimeoutIfCurrent(job: Job?) {
        if (handoffTimeout === job) {
            handoffTimeout = null
        }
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
    canPrevious: Boolean,
    canNext: Boolean,
    sensitivity: Float,
    onCommit: (direction: Int) -> String?,
): Modifier {
    val scope = rememberCoroutineScope()
    val commit by rememberUpdatedState(onCommit)
    val previousAvailable by rememberUpdatedState(canPrevious)
    val nextAvailable by rememberUpdatedState(canNext)

    val threshold = with(LocalDensity.current) {
        (104f - 80f * sensitivity.coerceIn(0f, 1f)).dp.toPx()
    }

    return pointerInput(state, threshold, enabled) {
        var distance = 0f
        var started = false

        detectHorizontalDragGestures(
            onDragStart = {
                distance = 0f
                started = enabled && state.start(size.width.toFloat(), scope)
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

                    state.drag(
                        distance = if (allowed) distance else 0f,
                        scope = scope,
                    )
                }
            },
            onDragCancel = {
                if (started) {
                    state.finish(0, scope, commit)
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

                    state.finish(direction, scope, commit)
                }

                started = false
                distance = 0f
            },
        )
    }
}
