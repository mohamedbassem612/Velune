package com.nikhil.yt.innertube

import org.junit.Assert.*
import org.junit.Test

class RelatedCacheTest {
    private val hour = 3_600_000L

    @Test fun aRecentPageIsFreshAndAnOldOneIsNot() {
        assertTrue(isFresh(savedAtMs = 0, nowMs = hour - 1, maxAgeMs = hour))
        assertFalse(isFresh(savedAtMs = 0, nowMs = hour, maxAgeMs = hour))
        assertFalse(isFresh(savedAtMs = 0, nowMs = 5 * hour, maxAgeMs = hour))
    }

    @Test fun noMaxAgeMeansAlwaysAskTheNetwork() {
        assertFalse(isFresh(savedAtMs = 100, nowMs = 100, maxAgeMs = 0))
    }

    @Test fun aPageSavedInTheFutureIsNotTrusted() {
        assertFalse(isFresh(savedAtMs = 2 * hour, nowMs = hour, maxAgeMs = 24 * hour))
    }

    @Test fun rememberedPageIdIsReturnedAndCanBeForgotten() {
        val memory = RelatedIdMemory()
        assertNull(memory["song"])
        memory.put("song", "MPTR1")
        assertEquals("MPTR1", memory["song"])
        memory.remove("song")
        assertNull(memory["song"])
    }

    @Test fun theOldestSongIsDroppedWhenTheLimitIsReached() {
        val memory = RelatedIdMemory(limit = 2)
        memory.put("a", "1")
        memory.put("b", "2")
        memory.put("c", "3")
        assertNull(memory["a"])
        assertEquals("2", memory["b"])
        assertEquals("3", memory["c"])
    }

    @Test fun puttingASongAgainMakesItTheNewest() {
        val memory = RelatedIdMemory(limit = 2)
        memory.put("a", "1")
        memory.put("b", "2")
        memory.put("a", "1")
        memory.put("c", "3")
        assertEquals("1", memory["a"])
        assertNull(memory["b"])
    }

    @Test fun snapshotIsACopy() {
        val memory = RelatedIdMemory()
        memory.put("a", "1")
        val snapshot = memory.snapshot()
        memory.put("b", "2")
        assertEquals(mapOf("a" to "1"), snapshot)
    }

    @Test fun loadedEntriesRespectTheLimit() {
        val memory = RelatedIdMemory(limit = 2)
        memory.putAll(linkedMapOf("a" to "1", "b" to "2", "c" to "3"))
        assertEquals(mapOf("b" to "2", "c" to "3"), memory.snapshot())
    }
}
