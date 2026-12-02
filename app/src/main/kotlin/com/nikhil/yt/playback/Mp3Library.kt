
/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.playback

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.system.Os
import android.system.OsConstants
import androidx.core.content.ContextCompat
import androidx.core.net.toUri
import com.nikhil.yt.models.MediaMetadata
import dagger.hilt.android.qualifiers.ApplicationContext
import org.jaudiotagger.kt.AudioFormat
import org.jaudiotagger.kt.AudioTagger
import org.jaudiotagger.kt.io.FileChannelIo
import org.jaudiotagger.kt.io.FileDescriptorIo
import org.jaudiotagger.kt.tag.FieldKey
import timber.log.Timber
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import javax.inject.Inject
import javax.inject.Singleton

/**
 * A registered MP3 which has a reliable videoId but does not yet contain
 * Velune's embedded CUSTOM1 tag.
 */
data class Mp3TagTarget(
    val videoId: String,
    val uri: Uri,
)

/**
 * Keeps track of the songs that were converted to mp3 and saved in the Music/Velune folder.
 * The index (videoId -> file uri) is stored in SharedPreferences.
 */
@Singleton
class Mp3Library
@Inject
constructor(
    @ApplicationContext private val context: Context,
) {
    private val prefs = context.getSharedPreferences("mp3_library", Context.MODE_PRIVATE)

    fun ids(): Set<String> = prefs.all.keys.toSet()

    fun has(id: String): Boolean = prefs.contains(id)

    /** Number of songs saved as mp3 and the space they take on the phone. */
    fun stats(): Pair<Int, Long> {
        var count = 0
        var bytes = 0L
        prefs.all.values.forEach { value ->
            val stored = value as? String ?: return@forEach
            count++
            bytes += sizeOf(stored.toUri())
        }
        return count to bytes
    }

    private fun sizeOf(uri: Uri): Long =
        runCatching {
            if (uri.scheme == "file") {
                File(requireNotNull(uri.path)).length()
            } else {
                context.contentResolver
                    .query(uri, arrayOf(MediaStore.MediaColumns.SIZE), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getLong(0) else 0L } ?: 0L
            }
        }.getOrDefault(0L)

    /** Returns the uri of the mp3 if it still exists, otherwise forgets it and returns null. */
    @Synchronized
    fun playableUri(id: String): Uri? {
        val stored = prefs.getString(id, null) ?: return null
        val uri = stored.toUri()
        val exists = try {
            context.contentResolver.openAssetFileDescriptor(uri, "r")?.use { it.length != 0L } ?: false
        } catch (e: SecurityException) {
            // Permission can be restored; keep the index so the song becomes available again.
            Timber.tag(TAG).w(e, "No permission to read mp3 for $id")
            return null
        } catch (e: IOException) {
            Timber.tag(TAG).w(e, "Could not open mp3 for $id; retaining index for retry")
            return null
        }
        if (!exists) {
            Timber.tag(TAG).w("mp3 file for $id is missing, falling back to streaming")
            prefs.edit().remove(id).apply()
            return null
        }
        return uri
    }

    /**
     * Looks in Music/Velune for MP3 files and registers every file whose identity
     * can be recovered reliably.
     *
     * Identity resolution order:
     * 1. Existing embedded Velune CUSTOM1 tag.
     * 2. Existing Velune filename convention containing the real videoId.
     * 3. An exact, unique match of the filename against the supplied normalized
     *    Room song-title map.
     *
     * The supplied map must contain only titles that identify exactly one song.
     * This method does not invent IDs and does not write tags.
     */
    @Synchronized
    fun restoreFromFolder(
        videoIdsByNormalizedTitle: Map<String, String> = emptyMap(),
    ): Set<String> {
        val knownUris = prefs.all.values.mapNotNull { it as? String }.toSet()

        val found = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                findInMediaStore(knownUris, videoIdsByNormalizedTitle)
            } else {
                findInAppMusicDir(knownUris, videoIdsByNormalizedTitle)
            }
        }.onFailure {
            Timber.tag(TAG).w(it, "Scanning the music folder failed")
        }.getOrDefault(emptyMap())

        val newFiles = found.filterKeys { !prefs.contains(it) }
        if (newFiles.isEmpty()) return emptySet()

        val editor = prefs.edit()
        newFiles.forEach { (id, uri) ->
            editor.putString(id, uri.toString())
        }

        if (!editor.commit()) {
            Timber.tag(TAG).w("Could not persist the restored mp3 index")
            return emptySet()
        }

        Timber.tag(TAG).i("Restored ${newFiles.size} mp3 songs from the music folder")
        return newFiles.keys
    }

    /**
     * Returns registered files for which the embedded tag is confirmed absent.
     *
     * A tag-reading error is deliberately not treated as a missing tag. Such a
     * file is skipped rather than being modified based on an uncertain read.
     */
    fun untaggedFiles(): List<Mp3TagTarget> {
        val targets = mutableListOf<Mp3TagTarget>()

        prefs.all.forEach { (videoId, stored) ->
            val uriString = stored as? String ?: return@forEach
            val uri = uriString.toUri()

            when (readTagState(uri)) {
                TagState.Missing -> targets += Mp3TagTarget(videoId, uri)
                is TagState.Present -> Unit
                is TagState.Error -> Unit
            }
        }

        return targets
    }

    fun hasAudioPermission(): Boolean =
        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
                ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.READ_MEDIA_AUDIO,
                ) == PackageManager.PERMISSION_GRANTED

            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ->
                ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.READ_EXTERNAL_STORAGE,
                ) == PackageManager.PERMISSION_GRANTED

            else -> true
        }

    private fun findInMediaStore(
        knownUris: Set<String>,
        videoIdsByNormalizedTitle: Map<String, String>,
    ): Map<String, Uri> {
        val result = mutableMapOf<String, Uri>()
        val collection = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DISPLAY_NAME,
        )
        val selection = "${MediaStore.Audio.Media.RELATIVE_PATH} LIKE ?"
        val args = arrayOf("${Environment.DIRECTORY_MUSIC}/$FOLDER_NAME/%")

        context.contentResolver.query(
            collection,
            projection,
            selection,
            args,
            null,
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val nameColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)

            while (cursor.moveToNext()) {
                val name = cursor.getString(nameColumn) ?: continue
                if (!name.endsWith(".mp3", ignoreCase = true)) continue

                val uri = ContentUris.withAppendedId(
                    collection,
                    cursor.getLong(idColumn),
                )
                if (uri.toString() in knownUris) continue

                val videoId = resolveVideoId(
                    uri = uri,
                    displayName = name,
                    videoIdsByNormalizedTitle = videoIdsByNormalizedTitle,
                ) ?: continue

                result[videoId] = uri
            }
        }

        return result
    }

    private fun findInAppMusicDir(
        knownUris: Set<String>,
        videoIdsByNormalizedTitle: Map<String, String>,
    ): Map<String, Uri> {
        val dir = context.getExternalFilesDir(Environment.DIRECTORY_MUSIC)
            ?.resolve(FOLDER_NAME) ?: return emptyMap()

        val result = mutableMapOf<String, Uri>()

        dir.listFiles { file ->
            file.extension.equals("mp3", ignoreCase = true)
        }?.forEach { file ->
            val uri = Uri.fromFile(file)
            if (uri.toString() in knownUris) return@forEach

            val videoId = resolveVideoId(
                uri = uri,
                displayName = file.name,
                videoIdsByNormalizedTitle = videoIdsByNormalizedTitle,
            ) ?: return@forEach

            result[videoId] = uri
        }

        return result
    }

    private fun resolveVideoId(
        uri: Uri,
        displayName: String,
        videoIdsByNormalizedTitle: Map<String, String>,
    ): String? {
        when (val tag = readTagState(uri)) {
            is TagState.Present -> return tag.videoId
            is TagState.Error -> return null
            TagState.Missing -> Unit
        }

        videoIdFromFileName(displayName)?.let { return it }

        val normalizedName = normalizeTitle(
            displayName.substringBeforeLast('.', displayName),
        )
        if (normalizedName.isBlank()) return null

        return videoIdsByNormalizedTitle[normalizedName]
            ?.takeIf { VIDEO_ID_REGEX.matches(it) }
    }

    private fun videoIdFromFileName(name: String?): String? =
        name?.let {
            SAVED_FILE_NAME_REGEX.matchEntire(it)?.groupValues?.get(1)
        }

    private fun normalizeTitle(value: String): String =
        value
            .substringBeforeLast('.', value)
            .replace('_', ' ')
            .lowercase()
            .replace(Regex("[^\\p{L}\\p{N}]+"), " ")
            .trim()
            .replace(Regex("\\s+"), " ")

    /** Rebuilds a missing song row from the MP3 without a network request. */
    fun readSongMetadata(id: String): MediaMetadata? {
        val uri = playableUri(id) ?: return null
        val retriever = MediaMetadataRetriever()

        return try {
            retriever.setDataSource(context, uri)

            val title = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_TITLE,
            )
            val artist = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_ARTIST,
            )
            val durationMs = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION,
            )?.toLongOrNull()

            MediaMetadata(
                id = id,
                title = title?.takeIf { it.isNotBlank() } ?: id,
                artists = listOfNotNull(
                    artist
                        ?.takeIf { it.isNotBlank() }
                        ?.let { MediaMetadata.Artist(null, it) },
                ),
                duration = durationMs?.let { (it / 1_000).toInt() } ?: -1,
            )
        } catch (e: Exception) {
            Timber.tag(TAG).w(e, "Could not read mp3 metadata for $id")
            MediaMetadata(
                id = id,
                title = id,
                artists = emptyList(),
                duration = -1,
            )
        } finally {
            runCatching { retriever.release() }
        }
    }

    /** Reads the video id that was written inside the mp3 by [writeVideoId]. */
    private fun readVideoId(uri: Uri): String? =
        when (val state = readTagState(uri)) {
            is TagState.Present -> state.videoId
            TagState.Missing, is TagState.Error -> null
        }

    private sealed interface TagState {
        data class Present(val videoId: String) : TagState
        data object Missing : TagState
        data class Error(val cause: Throwable) : TagState
    }

    /**
     * Reads CUSTOM1 without confusing a read failure with a confirmed missing tag.
     */
    private fun readTagState(uri: Uri): TagState =
        try {
            context.contentResolver.openFileDescriptor(uri, "r")?.use { pfd ->
                val audio = AudioTagger.read(
                    FileDescriptorIo(pfd.fileDescriptor),
                    AudioFormat.MP3,
                )
                val raw = audio.tag.first(FieldKey.CUSTOM1)?.trim()

                if (raw.isNullOrBlank()) {
                    TagState.Missing
                } else if (raw.startsWith(ID_PREFIX)) {
                    val id = raw.removePrefix(ID_PREFIX)
                    if (VIDEO_ID_REGEX.matches(id)) {
                        TagState.Present(id)
                    } else {
                        TagState.Error(
                            IOException("Invalid Velune videoId in CUSTOM1"),
                        )
                    }
                } else {
                    // A different CUSTOM1 value is not proof that this is an
                    // untagged Velune file. Do not overwrite it automatically.
                    TagState.Error(
                        IOException("CUSTOM1 is already used by another tag"),
                    )
                }
            } ?: TagState.Error(IOException("Could not open MP3 descriptor"))
        } catch (e: Exception) {
            TagState.Error(e)
        }

    /**
     * Writes the same tag used by fresh downloads:
     *
     *     CUSTOM1 = "velune:<real YouTube videoId>"
     *
     * This overload is for MediaStore content URIs after the user has granted
     * write access with MediaStore.createWriteRequest().
     *
     * The original bytes are backed up before editing. If editing or verification
     * fails, the backup is written back to the original descriptor.
     */
    fun writeVideoId(uri: Uri, id: String): Boolean {
        if (!VIDEO_ID_REGEX.matches(id)) {
            Timber.tag(TAG).w("Refusing to write an invalid videoId")
            return false
        }

        val currentState = readTagState(uri)
        when (currentState) {
            is TagState.Present -> {
                if (currentState.videoId == id) return true

                Timber.tag(TAG).w(
                    "Refusing to replace a different existing Velune tag for $id",
                )
                return false
            }

            is TagState.Error -> {
                Timber.tag(TAG).w(
                    currentState.cause,
                    "Cannot safely inspect CUSTOM1 before tagging $id",
                )
                return false
            }

            TagState.Missing -> Unit
        }

        val backup = File.createTempFile("velune-mp3-backup-", ".mp3", context.cacheDir)

        return try {
            context.contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(backup).use { output ->
                    input.copyTo(output)
                    output.fd.sync()
                }
            } ?: throw IOException("Could not read original MP3 for backup")

            context.contentResolver.openFileDescriptor(uri, "rw")?.use { pfd ->
                val io = FileDescriptorIo(pfd.fileDescriptor)
                val audio = AudioTagger.read(io, AudioFormat.MP3)
                audio.tag.set(FieldKey.CUSTOM1, ID_PREFIX + id)
                AudioTagger.write(io, audio.tag, AudioFormat.MP3)
            } ?: throw IOException("Could not open MP3 for writing")

            when (val verified = readTagState(uri)) {
                is TagState.Present -> {
                    if (verified.videoId != id) {
                        throw IOException("Written videoId did not verify")
                    }
                }

                TagState.Missing ->
                    throw IOException("Written CUSTOM1 tag is missing")

                is TagState.Error ->
                    throw IOException("Could not verify written CUSTOM1 tag", verified.cause)
            }

            true
        } catch (e: Exception) {
            Timber.tag(TAG).w(e, "Could not write the video id inside restored MP3 $id")

            val restored = restoreBackup(uri, backup)
            if (!restored) {
                Timber.tag(TAG).e(
                    "CRITICAL: Could not restore the original MP3 after a failed tag write: $uri",
                )
            }

            false
        } finally {
            runCatching { backup.delete() }
        }
    }

    /**
     * Restores the exact original bytes from [backup] without opening the
     * destination in a truncating mode.
     */
    private fun restoreBackup(uri: Uri, backup: File): Boolean =
        runCatching {
            context.contentResolver.openFileDescriptor(uri, "rw")?.use { pfd ->
                val fd = pfd.fileDescriptor

                Os.lseek(fd, 0L, OsConstants.SEEK_SET)

                backup.inputStream().use { input ->
                    val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break

                        var offset = 0
                        while (offset < count) {
                            val written = Os.write(
                                fd,
                                ByteBuffer.wrap(buffer, offset, count - offset),
                            )
                            if (written <= 0) {
                                throw IOException("Could not restore MP3 backup")
                            }
                            offset += written
                        }
                    }
                }

                Os.ftruncate(fd, backup.length())
                Os.fsync(fd)
            } ?: throw IOException("Could not reopen MP3 to restore backup")

            true
        }.onFailure {
            Timber.tag(TAG).e(it, "Failed to restore original MP3 bytes")
        }.getOrDefault(false)

    /** Writes the video id inside a fresh MP3 before it is saved in the music folder. */
    fun writeVideoId(file: File, id: String) {
        if (!VIDEO_ID_REGEX.matches(id)) return

        runCatching {
            RandomAccessFile(file, "rw").use { raf ->
                val io = FileChannelIo(raf.channel)
                val audio = AudioTagger.read(io, AudioFormat.MP3)
                audio.tag.set(FieldKey.CUSTOM1, ID_PREFIX + id)
                AudioTagger.write(io, audio.tag, AudioFormat.MP3)
            }
        }.onFailure {
            Timber.tag(TAG).w(
                it,
                "Could not write the video id inside the mp3 of $id",
            )
        }
    }

    @Synchronized
    fun save(id: String, displayName: String, source: File): Uri? {
        val safeName = sanitize(displayName).take(80) + "-" + sanitize(id) + ".mp3"

        val uri = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                saveToMediaStore(safeName, source)
            } else {
                saveToAppMusicDir(safeName, source)
            }
        }.onFailure {
            Timber.tag(TAG).e(it, "Saving mp3 failed for $id")
        }.getOrNull()

        if (uri != null && !prefs.edit().putString(id, uri.toString()).commit()) {
            Timber.tag(TAG).e(
                "Could not persist mp3 index for $id; retaining original download",
            )
            return null
        }

        return uri
    }

    @Synchronized
    fun replaceArtwork(id: String, expected: Uri, source: File): Boolean {
        if (prefs.getString(id, null) != expected.toString()) return false

        if (expected.scheme == "file") {
            writeAtomically(File(requireNotNull(expected.path)), source)
            return true
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false

        val resolver = context.contentResolver
        val name = resolver.query(
            expected,
            arrayOf(MediaStore.Audio.Media.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use {
            if (it.moveToFirst()) it.getString(0) else null
        } ?: return false

        val replacement = saveToMediaStore(name, source) ?: return false

        if (!prefs.edit().putString(id, replacement.toString()).commit()) {
            prefs.edit().putString(id, expected.toString()).apply()
            runCatching { resolver.delete(replacement, null, null) }
            return false
        }

        if (runCatching {
                resolver.delete(expected, null, null)
            }.getOrDefault(0) != 1
        ) {
            prefs.edit().putString(id, expected.toString()).commit()
            runCatching { resolver.delete(replacement, null, null) }
            return false
        }

        runCatching {
            val values = ContentValues().apply {
                put(MediaStore.Audio.Media.DISPLAY_NAME, name)
            }
            resolver.update(replacement, values, null, null)
        }

        return true
    }

    /**
     * Forgets the song and deletes its mp3 file.
     * Returns the file uri when Android refuses the delete because this app does
     * not own the file: the caller can request delete consent separately.
     */
    @Synchronized
    fun delete(id: String): Uri? {
        val stored = prefs.getString(id, null) ?: return null
        prefs.edit().remove(id).apply()
        val uri = stored.toUri()

        return try {
            if (uri.scheme == "file") {
                File(requireNotNull(uri.path)).delete()
            } else {
                val rows = context.contentResolver.delete(uri, null, null)
                if (rows == 0) {
                    Timber.tag(TAG).w("Nothing was deleted for $id ($uri)")
                }
            }
            null
        } catch (e: SecurityException) {
            Timber.tag(TAG).w(
                e,
                "No permission to delete the mp3 of $id, asking the user",
            )
            uri
        } catch (e: Exception) {
            Timber.tag(TAG).w(e, "Could not delete the mp3 of $id")
            null
        }
    }

    private fun saveToMediaStore(fileName: String, source: File): Uri? {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Audio.Media.MIME_TYPE, "audio/mpeg")
            put(
                MediaStore.Audio.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_MUSIC}/$FOLDER_NAME",
            )
            put(MediaStore.Audio.Media.IS_PENDING, 1)
        }

        val collection = MediaStore.Audio.Media.getContentUri(
            MediaStore.VOLUME_EXTERNAL_PRIMARY,
        )
        val uri = resolver.insert(collection, values) ?: return null

        try {
            val out = resolver.openOutputStream(uri, "w")
                ?: throw IOException("No output stream")

            out.use { stream ->
                source.inputStream().use { it.copyTo(stream) }
            }

            values.clear()
            values.put(MediaStore.Audio.Media.IS_PENDING, 0)

            if (resolver.update(uri, values, null, null) != 1) {
                throw IOException("Could not publish completed mp3")
            }

            return uri
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
    }

    // Android 8 and 9: no scoped storage, use the app's own music folder.
    private fun saveToAppMusicDir(fileName: String, source: File): Uri? {
        val dir = context.getExternalFilesDir(Environment.DIRECTORY_MUSIC)
            ?: return null
        val target = File(dir, "$FOLDER_NAME/$fileName").apply {
            parentFile?.mkdirs()
        }

        writeAtomically(target, source)
        return Uri.fromFile(target)
    }

    private fun writeAtomically(target: File, source: File) {
        val atomic = android.util.AtomicFile(target)
        val stream = atomic.startWrite()

        try {
            source.inputStream().use { it.copyTo(stream) }
            atomic.finishWrite(stream)
        } catch (e: Exception) {
            atomic.failWrite(stream)
            throw e
        }
    }

    private fun sanitize(name: String): String =
        name.replace(Regex("[\\\\/:*?\"<>|\\[\\]]"), "_")
            .trim()
            .ifBlank { "song" }

    companion object {
        private const val TAG = "Mp3Library"

        const val FOLDER_NAME = "Velune"

        private const val ID_PREFIX = "velune:"

        private val VIDEO_ID_REGEX = Regex("[A-Za-z0-9_-]{11}")

        private val SAVED_FILE_NAME_REGEX = Regex(
            """.{1,80}-([A-Za-z0-9_-]{11})(?: \([0-9]+\))?\.(?i:mp3)""",
        )
    }
}

