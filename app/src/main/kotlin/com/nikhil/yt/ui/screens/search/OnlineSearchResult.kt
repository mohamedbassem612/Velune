/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */



package com.nikhil.yt.ui.screens.search

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.add
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyItemScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.hilt.lifecycle.viewmodel.compose.hiltViewModel
import androidx.navigation.NavController
import com.nikhil.yt.innertube.YouTube.SearchFilter.Companion.FILTER_ALBUM
import com.nikhil.yt.innertube.YouTube.SearchFilter.Companion.FILTER_ARTIST
import com.nikhil.yt.innertube.YouTube.SearchFilter.Companion.FILTER_COMMUNITY_PLAYLIST
import com.nikhil.yt.innertube.YouTube.SearchFilter.Companion.FILTER_FEATURED_PLAYLIST
import com.nikhil.yt.innertube.YouTube.SearchFilter.Companion.FILTER_SONG
import com.nikhil.yt.innertube.models.AlbumItem
import com.nikhil.yt.innertube.models.ArtistItem
import com.nikhil.yt.innertube.models.PlaylistItem
import com.nikhil.yt.innertube.models.SongItem
import com.nikhil.yt.innertube.models.WatchEndpoint
import com.nikhil.yt.innertube.models.YTItem
import com.nikhil.yt.LocalPlayerAwareWindowInsets
import com.nikhil.yt.LocalPlayerConnection
import com.nikhil.yt.R
import com.nikhil.yt.constants.AppBarHeight
import com.nikhil.yt.constants.SearchFilterHeight
import com.nikhil.yt.models.toMediaMetadata
import com.nikhil.yt.playback.queues.YouTubeQueue
import com.nikhil.yt.ui.component.offlineSongClick
import com.nikhil.yt.ui.component.ChipsRow
import com.nikhil.yt.ui.component.EmptyPlaceholder
import com.nikhil.yt.ui.component.LocalMenuState
import com.nikhil.yt.ui.component.YouTubeListItem
import com.nikhil.yt.ui.component.shimmer.ListItemPlaceHolder
import com.nikhil.yt.ui.component.shimmer.ShimmerHost
import com.nikhil.yt.ui.menu.YouTubeAlbumMenu
import com.nikhil.yt.ui.menu.YouTubeArtistMenu
import com.nikhil.yt.ui.menu.YouTubePlaylistMenu
import com.nikhil.yt.ui.menu.YouTubeSongMenu
import com.nikhil.yt.db.entities.Song
import com.nikhil.yt.viewmodels.LocalFilter
import com.nikhil.yt.viewmodels.LocalSearchViewModel
import com.nikhil.yt.viewmodels.OnlineSearchViewModel
import kotlinx.coroutines.launch

@OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)
@Composable
fun OnlineSearchResult(
    navController: NavController,
    viewModel: OnlineSearchViewModel = hiltViewModel(),
    libraryViewModel: LocalSearchViewModel = hiltViewModel(),
) {
    val menuState = LocalMenuState.current
    val playerConnection = LocalPlayerConnection.current ?: return
    val haptic = LocalHapticFeedback.current
    val isPlaying by playerConnection.isPlaying.collectAsState()
    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()

    val coroutineScope = rememberCoroutineScope()
    val lazyListState = rememberLazyListState()

    val searchFilter by viewModel.filter.collectAsState()
    val online by viewModel.online.collectAsState()
    val libraryResult by libraryViewModel.result.collectAsState()
    val localFilter = when (searchFilter) {
        null -> LocalFilter.ALL
        FILTER_SONG -> LocalFilter.SONG
        FILTER_ALBUM -> LocalFilter.ALBUM
        FILTER_ARTIST -> LocalFilter.ARTIST
        FILTER_COMMUNITY_PLAYLIST -> LocalFilter.PLAYLIST
        else -> null
    }
    val libraryReady = localFilter == null || (
        libraryResult.query == viewModel.query && libraryResult.filter == localFilter &&
            libraryResult.online == online
        )
    val libraryItems = if (localFilter != null && libraryReady) libraryResult.map.values.flatten() else emptyList()
    val librarySongs = libraryItems.filterIsInstance<Song>()
    val libraryIds = libraryItems.mapTo(hashSetOf()) { it.id }
    val showOnline = online && libraryReady
    val searchSummary = viewModel.summaryPage.takeIf { showOnline }
    val itemsPage = searchFilter?.value?.let { viewModel.viewStateMap[it] }.takeIf { showOnline }

    LaunchedEffect(viewModel.query, localFilter) {
        if (localFilter != null) libraryViewModel.search(viewModel.query, localFilter)
    }

    LaunchedEffect(online) {
        if (!online && searchFilter == FILTER_FEATURED_PLAYLIST) viewModel.filter.value = null
    }

    LaunchedEffect(lazyListState, searchFilter, online, libraryReady) {
        if (!showOnline) return@LaunchedEffect
        snapshotFlow {
            searchFilter?.value?.let { viewModel.viewStateMap[it]?.continuation }?.takeIf {
                lazyListState.layoutInfo.visibleItemsInfo.any { it.key == "loading" }
            }
        }.collect { continuation ->
            if (continuation != null) viewModel.loadMore()
        }
    }

    val ytItemContent: @Composable LazyItemScope.(YTItem) -> Unit = { item: YTItem ->
        val longClick = {
            haptic.performHapticFeedback(HapticFeedbackType.LongPress)
            menuState.show {
                when (item) {
                    is SongItem ->
                        YouTubeSongMenu(
                            song = item,
                            fromSearch = true,
                            navController = navController,
                            onDismiss = menuState::dismiss,
                        )

                    is AlbumItem ->
                        YouTubeAlbumMenu(
                            albumItem = item,
                            navController = navController,
                            onDismiss = menuState::dismiss,
                        )

                    is ArtistItem ->
                        YouTubeArtistMenu(
                            artist = item,
                            onDismiss = menuState::dismiss,
                        )

                    is PlaylistItem ->
                        YouTubePlaylistMenu(
                            playlist = item,
                            coroutineScope = coroutineScope,
                            onDismiss = menuState::dismiss,
                        )
                }
            }
        }
        YouTubeListItem(
            item = item,
            isActive =
            when (item) {
                is SongItem -> mediaMetadata?.id == item.id
                is AlbumItem -> mediaMetadata?.album?.id == item.id
                else -> false
            },
            isPlaying = isPlaying,
            trailingContent = {
                IconButton(
                    onClick = longClick,
                ) {
                    Icon(
                        painter = painterResource(R.drawable.more_vert),
                        contentDescription = null,
                    )
                }
            },
            modifier =
            Modifier
                .combinedClickable(
                    onClick = offlineSongClick(item) {
                        when (item) {
                            is SongItem -> {
                                if (item.id == mediaMetadata?.id) {
                                    playerConnection.toggleSearchPlayback(item.id)
                                } else {
                                    playerConnection.playQueue(
                                        YouTubeQueue(WatchEndpoint(videoId = item.id), item.toMediaMetadata()),
                                        searchSongId = item.id,
                                    )
                                }
                            }

                            is AlbumItem -> navController.navigate("album/${item.id}")
                            is ArtistItem -> navController.navigate("artist/${item.id}")
                            is PlaylistItem -> navController.navigate("online_playlist/${item.id}")
                        }
                    },
                    onLongClick = longClick,
                )
                .animateItem(),
        )
    }

    LazyColumn(
        state = lazyListState,
        contentPadding =
        LocalPlayerAwareWindowInsets.current
            .add(WindowInsets(top = SearchFilterHeight + 8.dp))
            .asPaddingValues(),
    ) {
        if (!online) {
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
                SearchLibraryItem(item, librarySongs, navController, Modifier.animateItem())
            }
        }

        val remoteSections = searchSummary?.summaries.orEmpty().mapNotNull { section ->
            val results = section.items.filterNot { it.id in libraryIds }.distinctBy { it.id }
            if (results.isEmpty()) null else section.title to results
        }
        remoteSections.forEachIndexed { index, (title, results) ->
            if (index > 0 || libraryItems.isNotEmpty()) {
                item(key = "divider_$index") {
                    HorizontalDivider(
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 4.dp),
                        thickness = 0.5.dp,
                        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.4f),
                    )
                }
            }
            item(key = "online_header_$index") { SearchSectionTitle(title) }
            items(results, key = { "online_${index}_${it.id}" }, itemContent = ytItemContent)
            item { Spacer(Modifier.height(4.dp)) }
        }

        val remoteItems = itemsPage?.items.orEmpty().filterNot { it.id in libraryIds }
        items(remoteItems, key = { "filtered_${it.id}" }, itemContent = ytItemContent)

        val waitingForOnline = showOnline && !viewModel.failed &&
            (if (searchFilter == null) searchSummary == null else itemsPage == null)
        if (!libraryReady || waitingForOnline || itemsPage?.continuation != null) {
            item(key = "loading") {
                ShimmerHost {
                    repeat(if (itemsPage?.continuation != null || libraryItems.isNotEmpty()) 3 else 8) {
                        ListItemPlaceHolder()
                    }
                }
            }
        } else if (showOnline && viewModel.failed) {
            item(key = "retry") {
                TextButton(onClick = viewModel::retry, modifier = Modifier.padding(horizontal = 16.dp)) {
                    Text(stringResource(R.string.music_search_retry))
                }
            }
        } else if (libraryItems.isEmpty() && remoteSections.isEmpty() && remoteItems.isEmpty()) {
            item {
                EmptyPlaceholder(R.drawable.search, stringResource(R.string.no_results_found))
            }
        }
    }

    Surface(
        color = MaterialTheme.colorScheme.surface,
        tonalElevation = 0.dp,
        shadowElevation = 4.dp,
        modifier = Modifier
            .windowInsetsPadding(WindowInsets.systemBars.only(WindowInsetsSides.Top).add(WindowInsets(top = AppBarHeight)))
            .fillMaxWidth()
    ) {
        ChipsRow(
            chips =
            listOf(
                null to stringResource(R.string.filter_all),
                FILTER_SONG to stringResource(R.string.filter_songs),
                FILTER_ALBUM to stringResource(R.string.filter_albums),
                FILTER_ARTIST to stringResource(R.string.filter_artists),
                FILTER_COMMUNITY_PLAYLIST to stringResource(if (online) R.string.filter_community_playlists else R.string.filter_playlists),
            ) + if (online) {
                listOf(FILTER_FEATURED_PLAYLIST to stringResource(R.string.filter_featured_playlists))
            } else {
                emptyList()
            },
            currentValue = searchFilter,
            onValueUpdate = {
                if (viewModel.filter.value != it) {
                    viewModel.filter.value = it
                }
                coroutineScope.launch {
                    lazyListState.animateScrollToItem(0)
                }
            },
            icons = mapOf(
                null to R.drawable.search,
                FILTER_SONG to R.drawable.music_note,
                FILTER_ALBUM to R.drawable.album,
                FILTER_ARTIST to R.drawable.person,
                FILTER_COMMUNITY_PLAYLIST to R.drawable.queue_music,
                FILTER_FEATURED_PLAYLIST to R.drawable.playlist_play,
            ),
        )
    }
}

@Composable
internal fun SearchSectionTitle(title: String) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Box(
            modifier = Modifier
                .width(3.dp)
                .height(18.dp)
                .clip(RoundedCornerShape(2.dp))
                .background(MaterialTheme.colorScheme.primary),
        )
        Spacer(Modifier.width(10.dp))
        Text(
            text = title,
            style = MaterialTheme.typography.titleSmall,
            fontWeight = FontWeight.SemiBold,
            color = MaterialTheme.colorScheme.onSurface,
        )
    }
}
