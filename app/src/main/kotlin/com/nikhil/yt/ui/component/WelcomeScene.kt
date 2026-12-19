package com.nikhil.yt.ui.component

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.scaleIn
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.nikhil.yt.BuildConfig
import com.nikhil.yt.constants.LastSeenWhatsNewVersionKey
import com.nikhil.yt.constants.WelcomeShownKey
import com.nikhil.yt.utils.rememberPreference

// Keep these entries in sync with docs/release-notes/v<version>.md.
// CI checks that the current release notes and this list match exactly.
private val WhatsNewContent: Map<String, List<String>> = mapOf(
    "1.4.48" to listOf(
        "The home carousel now comes from the home feed's Trending songs shelf, and your recent plays no longer replace it once it does."
    ),
    "1.4.47" to listOf(
        "Quick picks now come straight from the home feed's Song mixes shelf, so they load with the home screen instead of a separate request."
    ),
    "1.4.46" to listOf(
        "Related-song requests now keep their network log tag, so the app log shows which screen or feature asked for them."
    ),
    "1.4.45" to listOf(
        "The home feed loads once and stays loaded while you move between screens, instead of reloading every time.",
        "The app log now names the screen or feature behind each network call, so unexpected traffic is easy to trace."
    ),
    "1.4.44" to listOf(
        "Startup timing and network logs now cover the home screen, cover loading and playback, so slow launch steps and any traffic for songs already on the phone are easy to spot in the app log."
    ),
    "1.4.43" to listOf(
        "AutoMix now favors a wider mix of artists and keeps the queue moving when the selection is limited."
    ),
    "1.4.42" to listOf(
        "Download menus now show progress percentages, and song lists and menus show when a download is converting."
    ),
    "1.4.41" to listOf(
        "Search now includes music videos, labels them, and replaces duplicates with their matching audio tracks."
    ),
    "1.4.40" to listOf(
        "Stability improvement"
    ),
    "1.4.39" to listOf(
        "Stability improvement"
    ),
    "1.4.38" to listOf(
        "Stability improvement"
    ),
    "1.4.37" to listOf(
        "Stability improvement"
    ),
    "1.4.36" to listOf(
        "Stability improvement"
    ),
    "1.4.35" to listOf(
        "Stability improvement"
    ),
    "1.4.34" to listOf(
        "Stability improvement"
    ),
    "1.4.33" to listOf(
        "Stability improvement"
    ),
    "1.4.32" to listOf(
        "Stability improvement"
    ),
    "1.4.31" to listOf(
        "Swiping the album art in the full player now keeps the cover on the song that is playing: when the song changes, its cover appears straight away instead of the previous song's.",
        "The previous cover no longer stays at the edge of the screen for a moment after a swipe.",
        "A swipe that passes the swipe distance now always changes the song, instead of sometimes snapping back with nothing changed.",
        "The carousel now moves the artwork layers only, so the player no longer redraws itself on every frame of the animation.",
        "Stability improvement"
    ),
    "1.4.30" to listOf(
        "Swiping the album art in the full player now slides a real cover carousel: the cover moves with your finger and the next or previous cover comes in from the other edge.",
        "Let go past the swipe distance and the cover you swiped slides off while the new one settles in and the song changes; let go before that and both covers slide back with nothing changed.",
        "The neighbouring covers are loaded ahead of time, so the next one is already there when the swipe starts."
    ),
    "1.4.29" to listOf(
        "Swiping the album art in the full player now changes the song: drag it left or right, and the song changes when you let go.",
        "The artwork follows your finger while you drag, and the swipe sensitivity setting applies here too."
    ),
    "1.4.28" to listOf(
        "Swipe the album art to change the song: it now takes effect when you let go, instead of only while the art was still moving.",
        "Swiping works in both directions, and the song that changes is the one the art settles on."
    ),
    "1.4.27" to listOf(
        "Playlist suggestions are now built only from the songs in the playlist; the playlist name is never used.",
        "Backup searches are built from the playlist's songs when the song-based picker finds nothing.",
        "Small cleanup in the suggestion engine."
    ),
    "1.4.26" to listOf(
        "Playlist suggestions now come from the songs inside the playlist and your listening taste, not the playlist name.",
        "Songs already in the playlist, disliked songs and heavy skips are never suggested.",
        "Refresh adds a little variation so the list is not identical every time."
    ),
    "1.4.25" to listOf(
        "Album pages now show the album cover on each song, in place of the track number."
    ),
    "1.4.24" to listOf(
        "Album covers now load for albums in your library.",
        "Album covers are saved on your device, so they still show without internet."
    ),
    "1.4.16" to listOf(
        "Welcome back screen after updating",
        "Old player removed from settings",
        "TV: Check for updates in Settings with an in-app update dialog",
        "Desktop: Check for updates in Settings and open the GitHub release page"
    ),
    "1.4.17" to listOf(
        "Songs saved before a reinstall show up in your downloads again",
        "One permission tap restores old songs: no more delete prompts"
    ),
    "1.4.18" to listOf(
        "Control playback with your keyboard's media keys and Windows lock-screen media controls.",
        "Play, pause, and skip tracks directly from the Windows taskbar thumbnail controls."
    ),
    "1.4.22" to listOf(
        "Fixed Connect showing devices that are no longer there: a device that turns off or leaves the network now disappears from the list on its own."
    )
)

@Composable
fun WelcomeGate() {
    val welcomeShown = rememberPreference(
        key = WelcomeShownKey,
        defaultValue = false
    )

    val lastSeenVersion = rememberPreference(
        key = LastSeenWhatsNewVersionKey,
        defaultValue = ""
    )

    val currentVersion = BuildConfig.VERSION_NAME

    // Show the scene once for each app version.
    if (lastSeenVersion.value != currentVersion) {
        val isReturningUser = welcomeShown.value
        val whatsNewItems = WhatsNewContent[currentVersion]
        val hasWhatsNew = whatsNewItems != null

        Dialog(
            onDismissRequest = {
                // Keep the scene visible until the user taps Continue.
            },
            properties = DialogProperties(
                usePlatformDefaultWidth = false
            )
        ) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color(0xFF080808))
                    .windowInsetsPadding(WindowInsets.safeDrawing),
                contentAlignment = Alignment.Center
            ) {
                AnimatedVisibility(
                    visible = true,
                    enter = fadeIn() + scaleIn(initialScale = 0.92f)
                ) {
                    Column(
                        modifier = Modifier
                            .widthIn(max = 440.dp)
                            .fillMaxSize()
                            .padding(horizontal = 32.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        BoxWithConstraints(
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                        ) {
                            val scrollState = rememberScrollState()

                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = maxHeight)
                                    .verticalScroll(scrollState),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.Center
                            ) {
                                if (hasWhatsNew) {
                                    Text(
                                        text = "♫",
                                        fontSize = 64.sp,
                                        color = MaterialTheme.colorScheme.primary
                                    )
                                    Spacer(modifier = Modifier.height(16.dp))
                                }

                                Text(
                                    text = if (isReturningUser) "Welcome back" else "Velune",
                                    fontSize = 42.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White,
                                    textAlign = TextAlign.Center
                                )

                                if (hasWhatsNew) {
                                    Spacer(modifier = Modifier.height(12.dp))

                                    Text(
                                        text = "Your music. Your experience.",
                                        fontSize = 20.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = Color.White,
                                        textAlign = TextAlign.Center
                                    )

                                    Spacer(modifier = Modifier.height(12.dp))

                                    Text(
                                        text = if (isReturningUser) {
                                            "Here's what's new in this update."
                                        } else {
                                            "Welcome to a better way to enjoy your music."
                                        },
                                        fontSize = 15.sp,
                                        color = Color(0xFFAAAAAA),
                                        textAlign = TextAlign.Center
                                    )

                                    Spacer(modifier = Modifier.height(28.dp))

                                    Text(
                                        text = "What's new in $currentVersion",
                                        fontSize = 18.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                        textAlign = TextAlign.Center
                                    )

                                    Spacer(modifier = Modifier.height(16.dp))

                                    whatsNewItems?.forEach { item ->
                                        WelcomeFeature("•", item)
                                    }
                                } else {
                                    Spacer(modifier = Modifier.height(12.dp))

                                    Text(
                                        text = "You're on version $currentVersion.",
                                        fontSize = 15.sp,
                                        color = Color(0xFFAAAAAA),
                                        textAlign = TextAlign.Center
                                    )
                                }

                                Spacer(modifier = Modifier.height(32.dp))
                            }
                        }

                        Button(
                            onClick = {
                                welcomeShown.value = true
                                lastSeenVersion.value = currentVersion
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(54.dp),
                            shape = RoundedCornerShape(16.dp),
                            colors = ButtonDefaults.buttonColors(
                                containerColor = MaterialTheme.colorScheme.primary
                            )
                        ) {
                            Text(
                                text = "Continue",
                                fontSize = 16.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WelcomeFeature(
    icon: String,
    description: String
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.Top
    ) {
        Box(
            modifier = Modifier.size(24.dp),
            contentAlignment = Alignment.TopCenter
        ) {
            Text(
                text = icon,
                fontSize = 18.sp,
                color = MaterialTheme.colorScheme.primary
            )
        }

        Spacer(modifier = Modifier.width(12.dp))

        Text(
            text = description,
            modifier = Modifier.weight(1f),
            fontSize = 15.sp,
            color = Color(0xFFE0E0E0),
            textAlign = TextAlign.Start
        )
    }
}