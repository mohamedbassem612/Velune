package com.nikhil.yt.utils

import android.content.Context
import androidx.datastore.preferences.core.edit
import com.nikhil.yt.constants.OfflineModeKey
import com.nikhil.yt.innertube.net.NetworkGate
import com.nikhil.yt.innertube.net.NetworkReach
import com.nikhil.yt.innertube.net.NetworkState
import com.nikhil.yt.innertube.net.OfflineSwitch
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking

class DataStoreOfflineSwitch(context: Context) : OfflineSwitch {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val mutableState = runBlocking(Dispatchers.IO) {
        val preferences = appContext.dataStore.data.first()
        val deviceOnline = appContext.onlineFlow().first()
        MutableStateFlow(
            NetworkState(
                manualOffline = preferences[OfflineModeKey] ?: false,
                deviceOnline = deviceOnline,
            )
        )
    }

    override val state = mutableState.asStateFlow()
    override val current: NetworkState
        get() = mutableState.value

    init {
        scope.launch {
            appContext.dataStore.data.collect { preferences ->
                val manualOffline = preferences[OfflineModeKey] ?: false
                mutableState.update { it.copy(manualOffline = manualOffline) }
            }
        }
        scope.launch {
            appContext.onlineFlow().collect { deviceOnline ->
                mutableState.update { it.copy(deviceOnline = deviceOnline) }
            }
        }
    }

    override fun setManualOffline(enabled: Boolean) {
        mutableState.update { it.copy(manualOffline = enabled) }
        scope.launch {
            appContext.dataStore.edit { preferences ->
                preferences[OfflineModeKey] = enabled
            }
        }
    }

    override fun allows(host: String?): Boolean =
        NetworkGate.isExempt(host) || current.reach == NetworkReach.ONLINE
}

object OfflineModeRuntime {
    @Volatile
    private var offlineSwitch: DataStoreOfflineSwitch? = null

    val state get() = checkNotNull(offlineSwitch).state

    fun install(context: Context) {
        if (offlineSwitch != null) return
        synchronized(this) {
            if (offlineSwitch != null) return
            val switch = DataStoreOfflineSwitch(context.applicationContext)
            NetworkGate.install { switch.current }
            offlineSwitch = switch
        }
    }
}
