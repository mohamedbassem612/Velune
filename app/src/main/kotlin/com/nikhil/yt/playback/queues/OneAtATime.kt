/*
 * Velune - guard so a queue never asks for the same page twice at the same time.
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.playback.queues

import androidx.media3.common.MediaItem
import java.util.concurrent.atomic.AtomicBoolean

internal class OneAtATime {
    private val busy = AtomicBoolean(false)

    /** Runs [load] unless the previous call is still running. A second caller gets an empty page. */
    suspend fun page(load: suspend () -> List<MediaItem>): List<MediaItem> {
        if (!busy.compareAndSet(false, true)) return emptyList()
        try {
            return load()
        } finally {
            busy.set(false)
        }
    }
}
