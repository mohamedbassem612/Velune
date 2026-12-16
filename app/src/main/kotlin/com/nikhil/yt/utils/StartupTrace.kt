package com.nikhil.yt.utils

import android.os.Process
import android.os.SystemClock
import timber.log.Timber
import java.util.concurrent.ConcurrentHashMap

/**
 * Logs how many milliseconds passed since the app process started. Used to find slow startup steps.
 * Read the output with:  adb logcat -s StartupTrace
 */
object StartupTrace {
    const val TAG = "StartupTrace"
    private const val STARTUP_WINDOW_MS = 30_000L

    private val seen = ConcurrentHashMap.newKeySet<String>()

    fun sinceStartMs(): Long = SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime()

    /** True during the first seconds after the process started. */
    fun inStartupWindow(): Boolean = sinceStartMs() < STARTUP_WINDOW_MS

    fun mark(name: String) {
        Timber.tag(TAG).i("$name +${sinceStartMs()}ms since process start (thread=${Thread.currentThread().name})")
    }

    /** Same as [mark], but only the first time the name is used (safe to call from Compose). */
    fun markOnce(name: String) {
        if (seen.add(name)) mark(name)
    }

    /** Runs [block] and logs how long it took, also when it throws. */
    inline fun <T> span(name: String, block: () -> T): T {
        val begin = SystemClock.elapsedRealtime()
        try {
            return block()
        } finally {
            val took = SystemClock.elapsedRealtime() - begin
            Timber.tag(TAG).i("$name took ${took}ms, ended +${sinceStartMs()}ms since process start (thread=${Thread.currentThread().name})")
        }
    }
}
