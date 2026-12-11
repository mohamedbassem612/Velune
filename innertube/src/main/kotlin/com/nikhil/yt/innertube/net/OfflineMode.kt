package com.nikhil.yt.innertube.net

import java.io.IOException
import kotlinx.coroutines.flow.StateFlow

enum class NetworkReach {
    ONLINE,
    MANUAL_OFFLINE,
    NO_CONNECTION
}

data class NetworkState(
    val manualOffline: Boolean = false,
    val deviceOnline: Boolean = true
) {
    val reach: NetworkReach
        get() = when {
            manualOffline -> NetworkReach.MANUAL_OFFLINE
            !deviceOnline -> NetworkReach.NO_CONNECTION
            else -> NetworkReach.ONLINE
        }

    val isOffline: Boolean
        get() = reach != NetworkReach.ONLINE
}

class OfflineBlockedException(
    val host: String?,
    val reach: NetworkReach
) : IOException(
    "Network request blocked for ${host ?: "unknown host"}: $reach"
)

interface OfflineSwitch {
    val state: StateFlow<NetworkState>
    val current: NetworkState

    fun setManualOffline(enabled: Boolean)

    fun allows(host: String?): Boolean
}
