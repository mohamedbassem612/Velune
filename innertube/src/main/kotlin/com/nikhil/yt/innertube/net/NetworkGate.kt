package com.nikhil.yt.innertube.net

object NetworkGate {

    @Volatile
    private var source: () -> NetworkState = { NetworkState() }

    @Volatile
    var exemptLocalNetwork: Boolean = false

    fun install(source: () -> NetworkState) {
        this.source = source
    }

    fun state(): NetworkState = source()

    fun isOffline(): Boolean = state().isOffline

    fun isExempt(host: String?): Boolean {
        if (!exemptLocalNetwork || host == null) {
            return false
        }

        return when (host.lowercase()) {
            "127.0.0.1",
            "localhost",
            "::1" -> true

            else -> false
        }
    }

    fun requireOnline(host: String? = null) {
        val networkState = state()

        if (networkState.isOffline && !isExempt(host)) {
            throw OfflineBlockedException(
                host = host,
                reach = networkState.reach
            )
        }
    }
}
