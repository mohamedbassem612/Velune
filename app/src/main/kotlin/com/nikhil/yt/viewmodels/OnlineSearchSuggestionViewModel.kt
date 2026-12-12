package com.nikhil.yt.viewmodels

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.nikhil.yt.constants.HideExplicitKey
import com.nikhil.yt.constants.HideVideoKey
import com.nikhil.yt.innertube.YouTube
import com.nikhil.yt.innertube.models.YTItem
import com.nikhil.yt.innertube.models.filterExplicit
import com.nikhil.yt.innertube.models.filterVideo
import com.nikhil.yt.utils.OfflineModeRuntime
import com.nikhil.yt.utils.dataStore
import com.nikhil.yt.utils.get
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import javax.inject.Inject

@OptIn(ExperimentalCoroutinesApi::class)
@HiltViewModel
class OnlineSearchSuggestionViewModel @Inject constructor(
    @ApplicationContext context: Context,
) : ViewModel() {
    val query = MutableStateFlow("")
    val online = OfflineModeRuntime.state
        .map { !it.isOffline }
        .distinctUntilChanged()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(), !OfflineModeRuntime.state.value.isOffline)

    val viewState = combine(query, online, ::Pair).flatMapLatest { (term, connected) ->
        flow {
            if (connected && term.isNotBlank()) {
                emit(SearchSuggestionViewState(query = term, isLoading = true))
                delay(200)
                val response = YouTube.searchSuggestions(term)
                val result = response.getOrNull()
                emit(
                    SearchSuggestionViewState(
                        query = term,
                        failed = response.isFailure,
                        suggestions = result?.queries.orEmpty().distinct(),
                        items = result?.recommendedItems.orEmpty()
                            .filterExplicit(context.dataStore.get(HideExplicitKey, false))
                            .filterVideo(context.dataStore.get(HideVideoKey, false)),
                    )
                )
            } else {
                emit(SearchSuggestionViewState(query = term))
            }
        }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(), SearchSuggestionViewState())
}

data class SearchSuggestionViewState(
    val query: String = "",
    val isLoading: Boolean = false,
    val failed: Boolean = false,
    val suggestions: List<String> = emptyList(),
    val items: List<YTItem> = emptyList(),
)
