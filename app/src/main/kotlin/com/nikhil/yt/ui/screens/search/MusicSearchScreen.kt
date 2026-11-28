package com.nikhil.yt.ui.screens.search

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.navigation.NavController
import com.nikhil.yt.LocalDatabase
import com.nikhil.yt.R
import com.nikhil.yt.playback.searchPlaybackHistory
import com.nikhil.yt.ui.component.EmptyPlaceholder

@Composable
fun MusicSearchScreen(navController: NavController, contentPadding: PaddingValues) {
    val context = LocalContext.current
    val database = LocalDatabase.current
    val songs by remember(context, database) { searchPlaybackHistory(context, database) }
        .collectAsState(initial = null)

    LazyColumn(Modifier.fillMaxSize(), contentPadding = contentPadding) {
        val history = songs ?: return@LazyColumn
        if (history.isEmpty()) {
            item {
                EmptyPlaceholder(R.drawable.history, stringResource(R.string.music_search_no_played_songs))
            }
        }
        items(history, key = { it.id }) { song ->
            SearchLibraryItem(song, history, navController, Modifier.animateItem())
        }
    }
}
