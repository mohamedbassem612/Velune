package com.nikhil.yt.ui.tv

import android.app.Activity
import android.content.res.Resources
import android.text.format.Formatter
import android.widget.Toast
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.text.font.FontWeight
import com.nikhil.yt.BuildConfig
import com.nikhil.yt.R
import com.nikhil.yt.constants.AppLanguageKey
import com.nikhil.yt.constants.SYSTEM_DEFAULT
import com.nikhil.yt.constants.HideExplicitKey
import com.nikhil.yt.constants.StopMusicOnTaskClearKey
import com.nikhil.yt.utils.rememberPreference
import com.nikhil.yt.utils.chosenAppLocale
import com.nikhil.yt.utils.setAppLocale
import com.nikhil.yt.utils.dataStore
import com.nikhil.yt.utils.Updater
import com.nikhil.yt.utils.ReleaseInfo
import com.nikhil.yt.utils.DeltaUpdater
import com.nikhil.yt.utils.ApkInstaller
import com.nikhil.yt.utils.InvalidUpdatePackageException
import androidx.datastore.preferences.core.edit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

@Composable
internal fun TvSettingsScreen(
    contentFocus: FocusRequester,
    railFocus: FocusRequester,
    onPhoneConnection: () -> Unit,
    onRefresh: () -> Unit,
) {
    val (hideExplicit, setHideExplicit) = rememberPreference(HideExplicitKey, false)
    val (stopOnExit, setStopOnExit) = rememberPreference(StopMusicOnTaskClearKey, false)
    val (language, _) = rememberPreference(AppLanguageKey, SYSTEM_DEFAULT)

    var languageDialog by remember { mutableStateOf(false) }

    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var checkingUpdates by remember { mutableStateOf(false) }
    var updateStatus by remember { mutableStateOf<String?>(null) }
    var availableUpdate by remember { mutableStateOf<ReleaseInfo?>(null) }

    fun checkForUpdates() {
        if (checkingUpdates) return

        checkingUpdates = true
        updateStatus = "Checking for updates..."

        scope.launch {
            try {
                val result = Updater.getAllReleases(forceRefresh = true)

                result.fold(
                    onSuccess = { releases ->
                        val latest = releases.firstOrNull {
                            it.apkUrl != null &&
                                Updater.isNewerThanInstalled(it)
                        }

                        if (latest != null) {
                            availableUpdate = latest
                            updateStatus = null
                        } else {
                            updateStatus = "You're up to date"
                        }
                    },
                    onFailure = {
                        updateStatus = "Couldn't check for updates. Select to retry."
                    },
                )
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                updateStatus = "Couldn't check for updates. Select to retry."
            } finally {
                checkingUpdates = false
            }
        }
    }

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(28.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text(
            stringResource(R.string.settings),
            style = MaterialTheme.typography.headlineMedium,
        )

        Spacer(Modifier.height(4.dp))

        TvSettingsTile(
            stringResource(R.string.tv_phone_connection),
            stringResource(R.string.tv_phone_connection_hint),
            Modifier
                .focusRequester(contentFocus)
                .focusProperties { left = railFocus },
            onClick = onPhoneConnection,
        )

        TvSettingsTile(
            "Check for updates",
            updateStatus ?: "Velune TV ${BuildConfig.VERSION_NAME}",
            onClick = { checkForUpdates() },
        )

        if (checkingUpdates) {
            LinearProgressIndicator(
                modifier = Modifier.fillMaxWidth(.86f),
                color = TvAccent,
            )
        }

        TvSettingsTile(
            stringResource(R.string.tv_language),
            stringResource(
                when (language) {
                    "en" -> R.string.tv_language_english
                    "ar" -> R.string.tv_language_arabic
                    else -> R.string.tv_language_system
                }
            ),
            onClick = { languageDialog = true },
        )

        TvSettingsTile(
            stringResource(R.string.tv_refresh_picks),
            stringResource(R.string.tv_refresh_hint),
            onClick = onRefresh,
        )

        TvSettingsTile(
            stringResource(R.string.hide_explicit),
            stringResource(
                if (hideExplicit) R.string.tv_enabled
                else R.string.tv_disabled
            ),
            onClick = {
                setHideExplicit(!hideExplicit)
                onRefresh()
            },
        )

        TvSettingsTile(
            stringResource(R.string.tv_stop_on_exit),
            stringResource(
                if (stopOnExit) R.string.tv_enabled
                else R.string.tv_disabled
            ),
            onClick = { setStopOnExit(!stopOnExit) },
        )

        Text(
            "Velune TV · ${BuildConfig.VERSION_NAME}",
            color = Color.White.copy(alpha = .35f),
            fontSize = 12.sp,
            modifier = Modifier.padding(top = 12.dp),
        )
    }

    if (languageDialog) {
        AlertDialog(
            onDismissRequest = { languageDialog = false },
            title = { Text(stringResource(R.string.tv_language)) },
            text = {
                Column(
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    listOf(
                        SYSTEM_DEFAULT to R.string.tv_language_system,
                        "en" to R.string.tv_language_english,
                        "ar" to R.string.tv_language_arabic,
                    ).forEach { (choice, label) ->
                        TvSettingsTile(
                            stringResource(label),
                            stringResource(
                                if (language == choice)
                                    R.string.tv_language_selected
                                else R.string.tv_language_choose
                            ),
                            Modifier.fillMaxWidth(),
                            onClick = {
                                languageDialog = false

                                if (language != choice) {
                                    scope.launch {
                                        withContext(Dispatchers.IO) {
                                            context.dataStore.edit {
                                                it[AppLanguageKey] = choice
                                            }
                                        }

                                        val system =
                                            Resources.getSystem()
                                                .configuration.locales[0]

                                        setAppLocale(
                                            context,
                                            chosenAppLocale(choice, system),
                                        )

                                        (context as? Activity)?.recreate()
                                    }
                                }
                            },
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { languageDialog = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }

    availableUpdate?.let { release ->
        TvUpdateDialog(
            release = release,
            onDismiss = {
                availableUpdate = null
            },
        )
    }
}

@Composable
private fun TvUpdateDialog(
    release: ReleaseInfo,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var progress by remember(release.tagName) {
        mutableIntStateOf(-1)
    }

    var downloading by remember(release.tagName) {
        mutableStateOf(false)
    }

    var error by remember(release.tagName) {
        mutableStateOf<String?>(null)
    }

    var readyFile by remember(release.apkUrl) {
        mutableStateOf(
            release.apkUrl?.let {
                ApkInstaller.downloaded(context, it)
            }
        )
    }

    LaunchedEffect(release.deltaManifestUrl, release.apkUrl) {
        val deltaFile = DeltaUpdater.completed(
            context = context,
            manifestUrl = release.deltaManifestUrl,
            expectedDevice = BuildConfig.FLAVOR_device,
        )

        if (deltaFile != null) {
            readyFile = deltaFile
        }
    }

    var patchSize by remember(release.tagName) {
        mutableStateOf<Long?>(null)
    }

    val updateFocus = remember { FocusRequester() }

    LaunchedEffect(release.deltaManifestUrl) {
        patchSize = DeltaUpdater.peekPatchSize(
            context,
            release.deltaManifestUrl,
        )
    }

    LaunchedEffect(Unit) {
        updateFocus.requestFocus()
    }

    val sizeBytes = patchSize
        ?: release.apkSizeBytes

    val sizeLabel = sizeBytes?.let {
        Formatter.formatShortFileSize(context, it)
    } ?: "Unknown size"

    val version = release.tagName.removePrefix("v")

    Dialog(
        onDismissRequest = {
            if (!downloading) onDismiss()
        },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
        ),
    ) {
        Surface(
            modifier = Modifier
                .padding(28.dp)
                .fillMaxWidth()
                .widthIn(max = 650.dp)
                .heightIn(max = 600.dp),
            shape = RoundedCornerShape(20.dp),
            color = TvBackground,
            contentColor = Color.White,
            border = BorderStroke(2.dp, TvAccent),
        ) {
            Column(
                Modifier.padding(28.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                Text(
                    "Update available",
                    style = MaterialTheme.typography.headlineMedium,
                    fontWeight = FontWeight.Bold,
                )

                Text(
                    "Velune TV $version",
                    style = MaterialTheme.typography.titleLarge,
                )

                Text(
                    if (patchSize != null) {
                        "Delta download: $sizeLabel"
                    } else {
                        "Full APK download: $sizeLabel"
                    },
                    color = Color.White.copy(alpha = .65f),
                    style = MaterialTheme.typography.bodyMedium,
                )

                HorizontalDivider(
                    color = Color.White.copy(alpha = .15f)
                )

                Text(
                    "What's new",
                    style = MaterialTheme.typography.titleMedium,
                )

                Column(
                    Modifier
                        .weight(1f, fill = false)
                        .verticalScroll(rememberScrollState()),
                ) {
                    Text(
                        release.body
                            .orEmpty()
                            .trim()
                            .take(2000)
                            .ifBlank { "No release notes available." },
                        color = Color.White.copy(alpha = .8f),
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }

                error?.let {
                    Text(
                        it,
                        color = Color(0xFFFF8A80),
                        style = MaterialTheme.typography.bodySmall,
                    )
                }

                if (downloading) {
                    if (progress < 0) {
                        LinearProgressIndicator(
                            modifier = Modifier.fillMaxWidth(),
                            color = TvAccent,
                        )
                    } else {
                        LinearProgressIndicator(
                            progress = { progress / 100f },
                            modifier = Modifier.fillMaxWidth(),
                            color = TvAccent,
                        )

                        Text(
                            "$progress%",
                            color = Color.White.copy(alpha = .7f),
                        )
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.End,
                ) {
                    TvButton(
                        label = "Later",
                        onClick = onDismiss,
                        enabled = !downloading,
                    )

                    Spacer(Modifier.width(12.dp))

                    TvButton(
                        label = when {
                            downloading -> "Downloading..."
                            readyFile != null -> "Install"
                            error != null -> "Retry"
                            else -> "Update"
                        },
                        modifier = Modifier.focusRequester(updateFocus),
                        enabled = !downloading,
                        onClick = {
                            val apkUrl = release.apkUrl

                            if (readyFile != null) {
                                if (!ApkInstaller.canInstall(context)) {
                                    Toast.makeText(
                                        context,
                                        R.string.update_dialog_install_permission,
                                        Toast.LENGTH_LONG,
                                    ).show()

                                    ApkInstaller.openInstallPermissionSettings(context)
                                    return@TvButton
                                }

                                try {
                                    ApkInstaller.install(context, readyFile!!)
                                    onDismiss()
                                } catch (e: Exception) {
                                    if (e is InvalidUpdatePackageException) {
                                        readyFile = null
                                    }

                                    error = context.getString(
                                        if (e is InvalidUpdatePackageException)
                                            R.string.update_dialog_wrong_package
                                        else R.string.update_dialog_failed
                                    )
                                }

                                return@TvButton
                            }

                            if (apkUrl.isNullOrBlank()) {
                                error = "No compatible APK found."
                                return@TvButton
                            }

                            error = null
                            progress = -1
                            downloading = true

                            scope.launch {
                                try {
                                    val delta = DeltaUpdater.tryUpdate(
                                        context = context,
                                        manifestUrl = release.deltaManifestUrl,
                                        expectedDevice = BuildConfig.FLAVOR_device,
                                        onProgress = {
                                            progress = it
                                        },
                                    )

                                    val file: File =
                                        if (delta != null) {
                                            delta.apk
                                        } else {
                                            ApkInstaller.download(
                                                context,
                                                apkUrl,
                                            ) {
                                                progress = it
                                            }
                                        }

                                    readyFile = file
                                } catch (e: CancellationException) {
                                    throw e
                                } catch (e: Exception) {
                                    error = context.getString(
                                        if (e is InvalidUpdatePackageException)
                                            R.string.update_dialog_wrong_package
                                        else R.string.update_dialog_failed
                                    )
                                } finally {
                                    downloading = false
                                }
                            }
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun TvSettingsTile(
    title: String,
    description: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    var focused by remember { mutableStateOf(false) }

    Surface(
        onClick = onClick,
        modifier = modifier
            .fillMaxWidth(.86f)
            .onFocusChanged { focused = it.isFocused },
        color = if (focused) TvFocusedSurface else TvBackground,
        border = BorderStroke(
            2.dp,
            if (focused) Color.White else Color.Transparent,
        ),
        shape = RoundedCornerShape(12.dp),
    ) {
        Column(
            Modifier.padding(
                horizontal = 20.dp,
                vertical = 14.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                title,
                color = Color.White,
                fontSize = 16.sp,
            )

            Text(
                description,
                color = Color.White.copy(alpha = .55f),
                fontSize = 12.sp,
            )
        }
    }
}

