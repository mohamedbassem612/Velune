package com.nikhil.yt.ui.player

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

@Suppress("UNUSED_PARAMETER")
@Composable
fun PlayerVisualizer(
    isPlaying: Boolean,
    audioSessionId: Int,
    color: Color,
    modifier: Modifier = Modifier
) {
    val transition = rememberInfiniteTransition(
        label = "PlayerVisualizer"
    )

    val phase by transition.animateFloat(
        initialValue = 0f,
        targetValue = (2.0 * PI).toFloat(),
        animationSpec = infiniteRepeatable(
            animation = tween(
                durationMillis = 1800,
                easing = LinearEasing
            ),
            repeatMode = RepeatMode.Restart
        ),
        label = "VisualizerPhase"
    )

    val animationPhase = if (isPlaying) phase else 0f

    Canvas(modifier = modifier) {
        if (size.width <= 0f || size.height <= 0f) {
            return@Canvas
        }

        val barCount = 31
        val barWidth = size.width / (barCount * 1.8f)
        val spacing = barWidth * 0.8f
        val totalWidth = barCount * barWidth +
            (barCount - 1) * spacing

        val startX = (size.width - totalWidth) / 2f
        val centerY = size.height / 2f

        for (i in 0 until barCount) {
            val position = i.toFloat() / (barCount - 1)

            val envelope = 0.25f +
                0.75f * abs(
                    sin(position * PI).toFloat()
                )

            val wave1 = abs(
                sin(i * 0.48f + animationPhase)
            )

            val wave2 = abs(
                sin(i * 0.23f - animationPhase * 1.4f)
            )

            val amplitude = (0.25f + wave1 * 0.55f +
                wave2 * 0.2f) * envelope

            val barHeight = (
                size.height * 0.12f +
                    size.height * 0.76f * amplitude
                ).coerceIn(
                    size.height * 0.12f,
                    size.height * 0.95f
                )

            val x = startX + i * (barWidth + spacing)
            val y = centerY - barHeight / 2f

            drawRoundRect(
                color = color,
                topLeft = Offset(x, y),
                size = Size(barWidth, barHeight),
                cornerRadius = CornerRadius(
                    barWidth / 2f,
                    barWidth / 2f
                ),
                alpha = 0.9f
            )
        }
    }
}
