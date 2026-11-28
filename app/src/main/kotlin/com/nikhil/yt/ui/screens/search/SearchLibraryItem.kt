/* Velune - Licensed Under GPL-3.0 */

package com.nikhil.yt.ui.screens.search

import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.navigation.NavController
import com.nikhil.yt.LocalPlayerConnection
import com.nikhil.yt.R
import com.nikhil.yt.db.entities.Album
import com.nikhil.yt.db.entities.Artist
import com.nikhil.yt.db.entities.LocalItem
import com.nikhil.yt.db.entities.Playlist
import com.nikhil.yt.db.entities.Song
import com.nikhil.yt.extensions.toMediaItem
import com.nikhil.yt.playback.queues.ListQueue
import com.nikhil.yt.ui.component.AlbumListItem
import com.nikhil.yt.ui.component.ArtistListItem
import com.nikhil.yt.ui.component.LocalMenuState
import com.nikhil.yt.ui.component.PlaylistListItem
import com.nikhil.yt.ui.component.SongListItem
import com.nikhil.yt.ui.component.offlineSongClick
import com.nikhil.yt.ui.menu.SongMenu

@Composable
internal fun SearchLibraryItem(
    item: LocalItem,
    songs: List<Song>,
    navController: NavController,
    modifier: Modifier = Modifier,
    onNavigate: () -> Unit = {},
) {
    val context = LocalContext.current
    val playerConnection = LocalPlayerConnection.current ?: return
    val menuState = LocalMenuState.current
    val isPlaying by playerConnection.isPlaying.collectAsState()
    val mediaMetadata by playerConnection.mediaMetadata.collectAsState()

    when (item) {
        is Song -> SongListItem(
            song = item,
            showInLibraryIcon = true,
            isActive = item.id == mediaMetadata?.id,
            isPlaying = isPlaying,
            trailingContent = {
                IconButton(
                    onClick = {
                        menuState.show {
                            SongMenu(
                                originalSong = item,
                                fromSearch = true,
                                navController = navController,
                                onDismiss = menuState::dismiss,
                            )
                        }
                    }
                ) {
                    Icon(
                        painter = painterResource(R.drawable.more_vert),
                        contentDescription = null,
                    )
                }
            },
            modifier = modifier
                .combinedClickable(
                    onClick = offlineSongClick(item.id) {
                        if (item.id == mediaMetadata?.id) {
                            playerConnection.toggleSearchPlayback(item.id)
                        } else {
                            val queueItems = songs.map { it.toMediaItem() }
                            playerConnection.playQueue(
                                ListQueue(
                                    title = context.getString(R.string.queue_searched_songs),
                                    items = queueItems,
                                    startIndex = queueItems.indexOfFirst { it.mediaId == item.id },
                                ),
                                searchSongId = item.id,
                            )
                        }
                    },
                    onLongClick = {
                        menuState.show {
                            SongMenu(
                                originalSong = item,
                                fromSearch = true,
                                navController = navController,
                                onDismiss = menuState::dismiss,
                            )
                        }
                    }
                ),
        )

        is Album -> AlbumListItem(
            album = item,
            isActive = item.id == mediaMetadata?.album?.id,
            isPlaying = isPlaying,
            modifier = modifier
                .clickable {
                    onNavigate()
                    navController.navigate("album/${item.id}")
                },
        )

        is Artist -> ArtistListItem(
            artist = item,
            modifier = modifier
                .clickable {
                    onNavigate()
                    navController.navigate("artist/${item.id}")
                },
        )

        is Playlist -> PlaylistListItem(
            playlist = item,
            modifier = modifier
                .clickable {
                    onNavigate()
                    navController.navigate("local_playlist/${item.id}")
                },
        )
    }
}
