package com.nikhil.yt.innertube

/** True while a saved page is still recent enough to be used instead of asking the network. */
internal fun isFresh(savedAtMs: Long, nowMs: Long, maxAgeMs: Long): Boolean =
    maxAgeMs > 0 && (nowMs - savedAtMs) in 0 until maxAgeMs

/**
 * Remembers which "related" page belongs to which song, so the heavy `next` request
 * is only needed once per song. Keeps the most recently used [limit] songs.
 */
internal class RelatedIdMemory(private val limit: Int = 2000) {
    private val map = LinkedHashMap<String, String>()

    @Synchronized
    operator fun get(videoId: String): String? = map[videoId]

    @Synchronized
    fun put(videoId: String, browseId: String) {
        map.remove(videoId)
        map[videoId] = browseId
        while (map.size > limit) map.remove(map.keys.first())
    }

    @Synchronized
    fun putAll(entries: Map<String, String>) = entries.forEach { (videoId, browseId) -> put(videoId, browseId) }

    @Synchronized
    fun remove(videoId: String) {
        map.remove(videoId)
    }

    @Synchronized
    fun snapshot(): Map<String, String> = LinkedHashMap(map)
}
