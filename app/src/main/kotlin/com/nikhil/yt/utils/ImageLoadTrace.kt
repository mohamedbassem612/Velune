package com.nikhil.yt.utils

import android.os.SystemClock
import coil3.EventListener
import coil3.request.ErrorResult
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import timber.log.Timber

/**
 * Logs how long covers take to load and where they come from (memory, disk or network),
 * only during the first seconds after the process started.
 * Read the output with:  adb logcat -s ImageTrace
 */
class ImageLoadTrace : EventListener() {
    private var startedAt = 0L

    override fun onStart(request: ImageRequest) {
        startedAt = SystemClock.elapsedRealtime()
    }

    override fun onSuccess(request: ImageRequest, result: SuccessResult) =
        report(request, result.dataSource.name)

    override fun onError(request: ImageRequest, result: ErrorResult) =
        report(request, "ERROR ${result.throwable.javaClass.simpleName}")

    private fun report(request: ImageRequest, outcome: String) {
        if (startedAt == 0L) return
        val usesNetwork = outcome == "NETWORK"
        // Network loads are always logged (they use internet). The rest only during startup.
        if (!usesNetwork && !StartupTrace.inStartupWindow()) return
        val took = SystemClock.elapsedRealtime() - startedAt
        // Memory hits are instant and would only add noise.
        if (outcome.startsWith("MEMORY") && took < 100) return
        if (usesNetwork) {
            Timber.tag(NetTrace.TAG).i("IMAGE NETWORK ${took}ms data=${request.data.toString().take(90)}")
            return
        }
        Timber.tag("ImageTrace").i(
            "$outcome ${took}ms +${StartupTrace.sinceStartMs()}ms since process start data=${request.data.toString().take(90)}"
        )
    }
}
