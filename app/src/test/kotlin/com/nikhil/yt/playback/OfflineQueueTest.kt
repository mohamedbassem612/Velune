package com.nikhil.yt.playback

import androidx.media3.common.C
import org.junit.Assert.assertEquals
import org.junit.Test

class OfflineQueueTest {
    @Test
    fun keepsCurrentTrackWhenAvailableOffline() {
        val index = MusicService.firstOfflinePlayableIndex(2, setOf(0, 1, 3)) {
            error("The current track is available")
        }
        assertEquals(2, index)
    }

    @Test
    fun skipsUnavailableItemsInShuffleOrder() {
        val next = mapOf(2 to 0, 0 to 3, 3 to 1)
        val index = MusicService.firstOfflinePlayableIndex(2, setOf(2, 0), next::getValue)
        assertEquals(3, index)
    }

    @Test
    fun endsQueueWhenOnlyAnAlreadyPlayedTrackIsAvailable() {
        val next = mapOf(1 to 2, 2 to C.INDEX_UNSET)
        val index = MusicService.firstOfflinePlayableIndex(1, setOf(1, 2), next::getValue)
        assertEquals(C.INDEX_UNSET, index)
    }
}
