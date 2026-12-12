/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */



package com.nikhil.yt.viewmodels

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nikhil.yt.innertube.YouTube
import com.nikhil.yt.innertube.models.YTItem
import com.nikhil.yt.innertube.models.filterExplicit
import com.nikhil.yt.innertube.models.filterVideo
import com.nikhil.yt.innertube.pages.SearchSummaryPage
import com.nikhil.yt.constants.HideExplicitKey
import com.nikhil.yt.constants.HideVideoKey
import com.nikhil.yt.models.ItemsPage
import com.nikhil.yt.utils.OfflineModeRuntime
import com.nikhil.yt.utils.dataStore
import com.nikhil.yt.utils.get
import com.nikhil.yt.utils.reportException
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import javax.inject.Inject

@HiltViewModel
class OnlineSearchViewModel
@Inject
constructor(
    @ApplicationContext val context: Context,
    savedStateHandle: SavedStateHandle,
) : ViewModel() {
    val query = checkNotNull(savedStateHandle.get<String>("query"))
    val online = OfflineModeRuntime.state
        .map { !it.isOffline }
        .distinctUntilChanged()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(), !OfflineModeRuntime.state.value.isOffline)
    val filter = MutableStateFlow<YouTube.SearchFilter?>(null)
    var summaryPage by mutableStateOf<SearchSummaryPage?>(null)
        private set
    val viewStateMap = mutableStateMapOf<String, ItemsPage>()
    var failed by mutableStateOf(false)
        private set
    private val retry = MutableStateFlow(0)
    private var pagination: Job? = null

    init {
        viewModelScope.launch {
            combine(filter, online, retry) { selected, connected, _ -> selected to connected }
                .collectLatest { (selected, connected) ->
                    pagination?.cancel()
                    failed = false
                    if (!connected) return@collectLatest

                    if (selected == null && summaryPage == null) {
                        val response = YouTube.searchSummary(query)
                        currentCoroutineContext().ensureActive()
                        response.onSuccess {
                            summaryPage = it.filterExplicit(context.dataStore.get(HideExplicitKey, false))
                                .filterVideo(context.dataStore.get(HideVideoKey, false))
                        }.onFailure {
                            failed = true
                            reportException(it)
                        }
                    } else if (selected != null && selected.value !in viewStateMap) {
                        val response = YouTube.search(query, selected)
                        currentCoroutineContext().ensureActive()
                        response.onSuccess {
                            viewStateMap[selected.value] = ItemsPage(it.items.visibleItems(), it.continuation)
                        }.onFailure {
                            failed = true
                            reportException(it)
                        }
                    }
                }
        }
    }

    fun retry() {
        retry.value++
    }

    fun loadMore() {
        val selected = filter.value ?: return
        val page = viewStateMap[selected.value] ?: return
        val continuation = page.continuation ?: return
        if (!online.value || pagination?.isActive == true) return
        pagination = viewModelScope.launch {
            val result = YouTube.searchContinuation(continuation, selected).getOrNull() ?: return@launch
            currentCoroutineContext().ensureActive()
            if (online.value && filter.value == selected) {
                viewStateMap[selected.value] = ItemsPage(
                    (page.items + result.items.visibleItems()).distinctBy { it.id },
                    result.continuation,
                )
            }
        }
    }

    private fun List<YTItem>.visibleItems() = distinctBy { it.id }
        .filterExplicit(context.dataStore.get(HideExplicitKey, false))
        .filterVideo(context.dataStore.get(HideVideoKey, false))
}
