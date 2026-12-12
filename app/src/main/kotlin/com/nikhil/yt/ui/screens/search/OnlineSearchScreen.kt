/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */



package com.nikhil.yt.ui.screens.search

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.navigation.NavController
import com.nikhil.yt.innertube.models.*
import com.nikhil.yt.LocalDatabase
import com.nikhil.yt.LocalPlayerConnection
import com.nikhil.yt.R
import com.nikhil.yt.models.toMediaMetadata
import com.nikhil.yt.playback.queues.YouTubeQueue
import com.nikhil.yt.ui.component.EmptyPlaceholder
import com.nikhil.yt.ui.component.offlineSongClick
import com.nikhil.yt.ui.component.LocalMenuState
import com.nikhil.yt.ui.component.YouTubeListItem
import com.nikhil.yt.ui.menu.*
import com.nikhil.yt.viewmodels.OnlineSearchSuggestionViewModel
import com.nikhil.yt.viewmodels.LocalSearchViewModel
import com.nikhil.yt.viewmodels.LocalFilter
import com.nikhil.yt.db.entities.Song
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.launch
import androidx.compose.ui.graphics.Color

@Composable
internal fun SearchKeywordHistory(
    onSearch: (String) -> Unit,
    onQueryChange: (TextFieldValue) -> Unit,
    pureBlack: Boolean,
    contentPadding: PaddingValues,
) {
    val database = LocalDatabase.current
    val history by remember(database) { database.searchHistory() }.collectAsState(initial = null)

    LazyColumn(Modifier.fillMaxSize(), contentPadding = contentPadding) {
        val entries = history ?: return@LazyColumn
        if (entries.isEmpty()) {
            item {
                EmptyPlaceholder(R.drawable.history, stringResource(R.string.music_search_no_keywords))
            }
        } else {
            item { SearchSectionTitle(stringResource(R.string.music_search_keyword_history)) }
            items(entries, key = { it.id }) { entry ->
                SuggestionItem(
                    query = entry.query,
                    onClick = { onSearch(entry.query) },
                    onFillTextField = {
                        onQueryChange(TextFieldValue(entry.query, TextRange(entry.query.length)))
                    },
                    pureBlack = pureBlack,
                    isHistory = true,
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalComposeUiApi::class, ExperimentalMaterial3Api::class)
@Composable
fun OnlineSearchScreen(
    query: String,
    onQueryChange: (TextFieldValue) -> Unit,
    navController: NavController,
    onSearch: (String) -> Unit,
    onDismiss: () -> Unit,
    pureBlack: Boolean,
    contentPadding: PaddingValues,
    libraryViewModel: LocalSearchViewModel = hiltViewModel(),
    viewModel: OnlineSearchSuggestionViewModel = hiltViewModel(),
) {
    val keyboardController = LocalSoftwareKeyboardController.current
    val menuState = LocalMenuState.current
    val playerConnection = LocalPlayerConnection.current ?: return

    val scope = rememberCoroutineScope()

    val haptic = LocalHapticFeedback.current
    val isPlaying by playerConnection.isPlaying.collectAsState()
    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()

    val coroutineScope = rememberCoroutineScope()
    val latestSuggestions by viewModel.viewState.collectAsState()
    val libraryResult by libraryViewModel.result.collectAsState()
    val online by viewModel.online.collectAsState()
    val term = query.trim()
    val libraryReady = libraryResult.query == term && libraryResult.online == online
    val libraryItems = if (libraryReady) libraryResult.map.values.flatten() else emptyList()
    val librarySongs = libraryItems.filterIsInstance<Song>()
    val libraryIds = libraryItems.mapTo(hashSetOf()) { it.id }
    val viewState = latestSuggestions.takeIf { online && libraryReady && it.query == term }
    val suggestedItems = viewState?.items.orEmpty().filterNot { it.id in libraryIds }
    val suggestions = viewState?.suggestions.orEmpty()

    val lazyListState = rememberLazyListState()

    LaunchedEffect(lazyListState, keyboardController) {
        lazyListState.interactionSource.interactions
            .filterIsInstance<DragInteraction.Start>()
            .collect {
                keyboardController?.hide()
            }
    }

    LaunchedEffect(term) {
        libraryViewModel.search(term, LocalFilter.ALL, preview = true)
        viewModel.query.value = term
    }

    LazyColumn(
        state = lazyListState,
        contentPadding = contentPadding,
        modifier = Modifier
            .fillMaxSize()
            .background(if (pureBlack) Color.Black else MaterialTheme.colorScheme.background)
    ) {
        if (!online && term.isNotBlank()) {
            item(key = "offline_library_notice") {
                Text(
                    "Offline mode: showing downloaded and cached items from your library",
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
                )
            }
        }
        if (libraryItems.isNotEmpty()) {
            item(key = "library_header") { SearchSectionTitle(stringResource(R.string.music_my_library)) }
            items(libraryItems, key = { "library_${it::class.simpleName}_${it.id}" }) { item ->
                SearchLibraryItem(item, librarySongs, navController, Modifier.animateItem(), onDismiss)
            }
        }
        if (!libraryReady || viewState?.isLoading == true) {
            item(key = "search_loading") {
                Row(Modifier.fillMaxWidth().padding(24.dp), verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                    Text(stringResource(R.string.music_search_loading), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        } else if ((viewState != null || !online) && libraryItems.isEmpty() && suggestedItems.isEmpty() && suggestions.isEmpty()) {
            item(key = "search_empty") {
                Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 40.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(painterResource(R.drawable.search), null, Modifier.size(40.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(
                        stringResource(if (viewState?.failed == true) R.string.music_search_failed else R.string.no_results_found),
                        style = MaterialTheme.typography.titleMedium,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    )
                }
            }
        }
        items(suggestions, key = { "suggestion_$it" }) { query ->
            SuggestionItem(
                query = query,
                onClick = { onSearch(query) },
                onFillTextField = {
                    onQueryChange(TextFieldValue(query, TextRange(query.length)))
                },
                modifier = Modifier.animateItem(),
                pureBlack = pureBlack
            )
        }

        if (suggestedItems.isNotEmpty() && (suggestions.isNotEmpty() || libraryItems.isNotEmpty())) {
            item { SearchSectionTitle(stringResource(R.string.top_results)) }
        }

        items(suggestedItems.distinctBy { it.id }, key = { "item_${it.id}" }) { item ->
            YouTubeListItem(
                item = item,
                isActive = when (item) {
                    is SongItem -> mediaMetadata?.id == item.id
                    is AlbumItem -> mediaMetadata?.album?.id == item.id
                    else -> false
                },
                isPlaying = isPlaying,
                trailingContent = {
                    IconButton(
                        onClick = {
                            menuState.show {
                                when (item) {
                                    is SongItem -> YouTubeSongMenu(
                                        song = item,
                                        fromSearch = true,
                                        navController = navController,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                    is AlbumItem -> YouTubeAlbumMenu(
                                        albumItem = item,
                                        navController = navController,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                    is ArtistItem -> YouTubeArtistMenu(
                                        artist = item,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                    is PlaylistItem -> YouTubePlaylistMenu(
                                        playlist = item,
                                        coroutineScope = scope,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                }
                            }
                        }
                    ) {
                        Icon(
                            painter = painterResource(R.drawable.more_vert),
                            contentDescription = null
                        )
                    }
                },
                modifier = Modifier
                    .combinedClickable(
                        onClick = offlineSongClick(item) {
                            when (item) {
                                is SongItem -> {
                                    if (item.id == mediaMetadata?.id) {
                                        playerConnection.toggleSearchPlayback(item.id)
                                    } else {
                                        playerConnection.playQueue(
                                            YouTubeQueue.radio(item.toMediaMetadata()), searchSongId = item.id,
                                        )
                                        onDismiss()
                                    }
                                }
                                is AlbumItem -> {
                                    navController.navigate("album/${item.id}")
                                    onDismiss()
                                }
                                is ArtistItem -> {
                                    navController.navigate("artist/${item.id}")
                                    onDismiss()
                                }
                                is PlaylistItem -> {
                                    navController.navigate("online_playlist/${item.id}")
                                    onDismiss()
                                }
                            }
                        },
                        onLongClick = {
                            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                            menuState.show {
                                when (item) {
                                    is SongItem -> YouTubeSongMenu(
                                        song = item,
                                        fromSearch = true,
                                        navController = navController,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                    is AlbumItem -> YouTubeAlbumMenu(
                                        albumItem = item,
                                        navController = navController,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                    is ArtistItem -> YouTubeArtistMenu(
                                        artist = item,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                    is PlaylistItem -> YouTubePlaylistMenu(
                                        playlist = item,
                                        coroutineScope = coroutineScope,
                                        onDismiss = {
                                            menuState.dismiss()
                                            onDismiss()
                                        }
                                    )
                                }
                            }
                        }
                    )
                    .animateItem()
            )
        }
    }
}

@Composable
private fun SuggestionItem(
    modifier: Modifier = Modifier,
    query: String,
    onClick: () -> Unit,
    onFillTextField: () -> Unit,
    pureBlack: Boolean,
    isHistory: Boolean = false,
) {
    val iconContainerColor = if (pureBlack) {
        Color.White.copy(alpha = 0.08f)
    } else {
        MaterialTheme.colorScheme.primary.copy(alpha = 0.08f)
    }

    val iconTint = if (pureBlack) {
        Color.White.copy(alpha = 0.7f)
    } else {
        MaterialTheme.colorScheme.primary
    }

    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 6.dp),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(40.dp)
                .background(
                    color = iconContainerColor,
                    shape = RoundedCornerShape(12.dp)
                )
        ) {
            Icon(
                painterResource(if (isHistory) R.drawable.history else R.drawable.search),
                contentDescription = null,
                tint = iconTint,
                modifier = Modifier.size(20.dp)
            )
        }

        Spacer(Modifier.width(14.dp))

        Text(
            text = query,
            style = MaterialTheme.typography.bodyLarge,
            color = if (pureBlack) Color.White.copy(alpha = 0.9f) else MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )

        IconButton(onClick = onFillTextField) {
            Icon(
                painter = painterResource(R.drawable.arrow_top_left),
                contentDescription = null,
                tint = if (pureBlack) Color.White.copy(alpha = 0.4f) else MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp)
            )
        }
    }
}
