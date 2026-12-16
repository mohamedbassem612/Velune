package com.nikhil.yt.playback

import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.cache.CacheDataSource
import com.nikhil.yt.utils.NetTrace

/**
 * Tells how much of a song was served from a cache and when the cache was skipped.
 * If a song that is saved on the phone still shows "MEDIA OPEN" in NetTrace, these lines
 * show whether the cache was used for the rest of it.
 * Read the output with:  adb logcat -s NetTrace
 */
@UnstableApi
class CacheTrace(private val layer: String) : CacheDataSource.EventListener {
    override fun onCachedBytesRead(cacheSizeBytes: Long, cachedBytesRead: Long) {
        NetTrace.marker("CACHE $layer: ${cachedBytesRead / 1024}kB read from cache (cache size ${cacheSizeBytes / (1024 * 1024)}MB)")
    }

    override fun onCacheIgnored(reason: Int) {
        val why = when (reason) {
            CacheDataSource.CACHE_IGNORED_REASON_ERROR -> "cache error"
            CacheDataSource.CACHE_IGNORED_REASON_UNSET_LENGTH -> "unknown length"
            else -> "reason $reason"
        }
        NetTrace.marker("CACHE $layer: cache ignored ($why), data comes from the network")
    }
}
