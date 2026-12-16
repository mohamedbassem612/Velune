package com.nikhil.yt.utils

import android.net.TrafficStats
import android.os.Process
import androidx.media3.datasource.DataSpec
import com.nikhil.yt.innertube.net.NetworkGate
import com.nikhil.yt.innertube.net.NetworkRequestEvent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import timber.log.Timber

/**
 * Logs every network use of the app, to find out what uses the internet (for example while
 * playing a song that is already on the phone). Only host and path are logged, never the query.
 * Read the output with:  adb logcat -s NetTrace
 */
object NetTrace {
    const val TAG = "NetTrace"
    private const val SAMPLE_MS = 5_000L
    private const val SAMPLE_MIN_BYTES = 20 * 1024L

    fun install(scope: CoroutineScope) {
        NetworkGate.observer = { event -> Timber.tag(TAG).i(format(event)) }
        startTrafficSampler(scope)
    }

    /** A line that explains what the app was doing, so network lines can be matched to it. */
    fun marker(text: String) {
        Timber.tag(TAG).i("== $text")
    }

    /** ExoPlayer is about to open a network connection for the song (media data). */
    fun mediaOpen(dataSpec: DataSpec) {
        Timber.tag(TAG).i(
            "MEDIA OPEN ${dataSpec.uri.host}${dataSpec.uri.path} key=${dataSpec.key} " +
                "position=${dataSpec.position} length=${dataSpec.length} thread=${Thread.currentThread().name}"
        )
    }

    private fun format(e: NetworkRequestEvent): String = when (e.phase) {
        "START" -> "#${e.id} START ${e.via} ${e.method} ${e.host}${e.path}" +
            (if (e.origin.isEmpty()) "" else "  from " + e.origin.joinToString(" < "))
        "DONE" -> "#${e.id} DONE ${e.status} ${e.tookMs}ms size=${if (e.contentLength >= 0) "${e.contentLength / 1024}kB" else "unknown"} ${e.host}${e.path}"
        else -> "#${e.id} FAIL ${e.error} ${e.tookMs}ms ${e.host}${e.path}"
    }

    /**
     * Counts all bytes the app sent and received (Coil, ExoPlayer and everything else included) and
     * logs a line whenever something noticeable passed in the last few seconds.
     */
    private fun startTrafficSampler(scope: CoroutineScope) {
        scope.launch(Dispatchers.Default) {
            val uid = Process.myUid()
            var lastRx = TrafficStats.getUidRxBytes(uid)
            var lastTx = TrafficStats.getUidTxBytes(uid)
            if (lastRx == TrafficStats.UNSUPPORTED.toLong()) return@launch
            while (true) {
                delay(SAMPLE_MS)
                val rx = TrafficStats.getUidRxBytes(uid)
                val tx = TrafficStats.getUidTxBytes(uid)
                val dRx = rx - lastRx
                val dTx = tx - lastTx
                lastRx = rx
                lastTx = tx
                if (dRx + dTx >= SAMPLE_MIN_BYTES) {
                    Timber.tag(TAG).i("TRAFFIC last ${SAMPLE_MS / 1000}s: received ${dRx / 1024}kB, sent ${dTx / 1024}kB (all network use of the app)")
                }
            }
        }
    }
}
