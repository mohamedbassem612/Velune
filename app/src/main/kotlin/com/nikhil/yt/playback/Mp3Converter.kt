/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.playback

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.core.net.toUri
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSourceInputStream
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.ContentMetadata
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.arthenica.ffmpegkit.FFmpegKit
import com.arthenica.ffmpegkit.ReturnCode
import com.nikhil.yt.db.MusicDatabase
import com.nikhil.yt.di.DownloadCache
import com.nikhil.yt.di.PlayerCache
import com.nikhil.yt.utils.CoverStore
import com.nikhil.yt.innertube.toHighResThumbnail
import dagger.hilt.EntryPoint
import dagger.hilt.InstallIn
import dagger.hilt.android.EntryPointAccessors
import dagger.hilt.components.SingletonComponent
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import com.nikhil.yt.innertube.net.okhttp
import okhttp3.Request
import timber.log.Timber
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import javax.inject.Inject
import javax.inject.Singleton

/**
 * Converts complete cached audio to MP3 in Music/Velune.
 * Artwork upgrades are queued separately after the MP3 has been saved.
 * Songs are converted one at a time.
 */
@UnstableApi
@Singleton
class Mp3Converter
@Inject
constructor(
    @ApplicationContext private val context: Context,
    private val database: MusicDatabase,
    @DownloadCache private val downloadCache: Cache,
    @PlayerCache private val playerCache: Cache,
    private val mp3Library: Mp3Library,
) {
    private val scope = CoroutineScope(
        SupervisorJob() + Executors.newSingleThreadExecutor { r ->
            Thread(r, "Mp3Converter").apply { priority = Thread.MIN_PRIORITY }
        }.asCoroutineDispatcher()
    )
    private val artworkLock = Mutex()
    private val queued = ConcurrentHashMap.newKeySet<String>()
    private val httpClient by lazy { okhttp {} }

    private val _converting = MutableStateFlow<Set<String>>(emptySet())

    /** Song ids that are waiting for conversion or being converted right now. */
    val converting: StateFlow<Set<String>> = _converting.asStateFlow()

    fun enqueue(id: String) {
        queue(id) {
            val length = cachedLength(downloadCache, id, formatLength(id)) ?: return@queue
            convert(id, downloadCache, length)
        }
    }

    fun enqueueFromCache(id: String, onSaved: () -> Unit): Boolean {
        val caches = listOf(downloadCache, playerCache).filter { it.getCachedLength(id, 0, 1) == 1L }
        if (caches.isEmpty()) return false
        val source = caches.firstNotNullOfOrNull { cache ->
            cachedLength(cache, id)?.let { cache to it }
        } ?: run {
            val length = formatLength(id)
            caches.firstNotNullOfOrNull { cache ->
                cachedLength(cache, id, length)?.let { cache to it }
            }
        } ?: return false
        queue(id) {
            if (convert(id, source.first, source.second)) onSaved()
        }
        return true
    }

    private fun formatLength(id: String): Long? =
        runBlocking(Dispatchers.IO) { database.format(id).first()?.contentLength }

    private fun cachedLength(cache: Cache, id: String, fallbackLength: Long? = null): Long? {
        val length = ContentMetadata.getContentLength(cache.getContentMetadata(id)).takeIf { it > 0 }
            ?: fallbackLength?.takeIf { it > 0 }
            ?: return null
        return length.takeIf { cache.isCached(id, 0, it) }
    }

    private fun queue(id: String, action: () -> Unit) {
        if (!queued.add(id)) return
        _converting.update { it + id }
        scope.launch {
            try {
                action()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                Timber.tag(TAG).e(e, "Conversion failed for $id")
            } finally {
                queued.remove(id)
                _converting.update { it - id }
            }
        }
    }

    private fun convert(id: String, cache: Cache, length: Long): Boolean {
        if (mp3Library.playableUri(id) != null) return true
        com.nikhil.yt.utils.NetTrace.marker("MP3 $id: converting from cache (no network needed)")
        val workDir = File(context.cacheDir, "mp3_convert").apply { mkdirs() }
        val input = File(workDir, "$id.src")
        val output = File(workDir, "$id.mp3")
        val cover = File(workDir, "$id.cover")
        try {
            copyFromCache(cache, id, length, input)

            val song = database.getSongByIdBlocking(id)
            val title = song?.song?.title?.takeIf { it.isNotBlank() } ?: id
            val artist = song?.artists?.joinToString(", ") { it.name }.orEmpty()
            val album = song?.song?.albumName.orEmpty()
            val albumId = song?.song?.albumId ?: song?.album?.id
            val albumInfo = albumId?.let { runCatching { runBlocking { database.album(it).first() } }.getOrNull() }
            val albumArtist = (albumInfo?.artists ?: song?.artists)?.firstOrNull()?.name.orEmpty()
            val year = song?.song?.year ?: albumInfo?.album?.year ?: song?.album?.year
            val coverUrl = song?.song?.thumbnailUrl ?: albumInfo?.album?.thumbnailUrl
            val hasCover = runCatching {
                coverUrl?.let { CoverStore.register(context, id, it) }
                CoverStore.localBytes(context, id, null)?.let { saveCover(it, cover) } == true
            }.getOrDefault(false)
            val info = TrackInfo(title, artist, album, albumArtist, year)

            var ok = runFfmpeg(input, if (hasCover) cover else null, output, info)
            if (!ok && hasCover) {
                output.delete()
                ok = runFfmpeg(input, null, output, info)
            }
            if (!ok || output.length() <= 0L) {
                Timber.tag(TAG).e("ffmpeg failed for $id, keeping the original download")
                return false
            }

            // Keeps the video id inside the file so the app can recognize it again after a reinstall
            mp3Library.writeVideoId(output, id)

            val displayName = if (artist.isNotBlank()) "$artist - $title" else title
            val saved = mp3Library.save(id, displayName, output)
            if (saved == null) {
                Timber.tag(TAG).e("Could not save mp3 for $id, keeping the original download")
                return false
            }

            runCatching { CoverStore.refreshEmbedded(context, id) }
            coverUrl?.let { url ->
                runCatching { enqueueArtwork(id, saved, url) }
                    .onFailure { Timber.tag(TAG).w(it, "Could not queue artwork for $id") }
            }
            if (cache === downloadCache) runCatching { downloadCache.removeResource(id) }
            Timber.tag(TAG).i("Converted $id to mp3")
            return true
        } finally {
            input.delete()
            output.delete()
            cover.delete()
        }
    }

    private fun copyFromCache(cache: Cache, id: String, length: Long, target: File) {
        // A bounded read stops at the known end of the song without asking an upstream for EOF.
        val dataSource = CacheDataSource
            .Factory()
            .setCache(cache)
            .setCacheWriteDataSinkFactory(null)
            .createDataSource()
        val spec = DataSpec.Builder()
            .setUri("velune://song/$id".toUri())
            .setKey(id)
            .setLength(length)
            .build()
        DataSourceInputStream(dataSource, spec).use { source ->
            val copied = target.outputStream().use { out -> source.copyTo(out) }
            check(copied == length) { "Cached song is incomplete: $id" }
        }
    }

    private fun enqueueArtwork(id: String, uri: Uri, url: String) {
        val request = OneTimeWorkRequestBuilder<Mp3ArtworkWorker>()
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInputData(workDataOf("id" to id, "uri" to uri.toString(), "url" to url))
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork("mp3-artwork:$id", ExistingWorkPolicy.REPLACE, request)
    }

    internal suspend fun upgradeArtwork(id: String, uri: Uri, url: String): Boolean =
        artworkLock.withLock { replaceWithBetterArtwork(id, uri, url) }

    private fun replaceWithBetterArtwork(id: String, uri: Uri, url: String): Boolean {
        if (mp3Library.playableUri(id) != uri) return true
        com.nikhil.yt.utils.NetTrace.marker("MP3 $id: cover upgrade worker is downloading a better cover (network)")

        val workDir = File(context.cacheDir, "mp3_convert").apply { mkdirs() }
        val artworkDir = java.nio.file.Files.createTempDirectory(workDir.toPath(), "artwork-").toFile()
        try {
            val cover = File(artworkDir, "cover.jpg")
            val currentSide = CoverStore.embeddedCover(context, id, mp3Library)?.bytes?.let(::imageSide) ?: 0
            val candidates = listOf(biggerCoverUrl(url), url.toHighResThumbnail(), url).distinct()
            var readImage = false
            for (candidate in candidates) {
                val bytes = runCatching {
                    httpClient.newCall(Request.Builder().url(candidate).build()).execute().use { response ->
                        if (response.isSuccessful) response.body?.bytes() else null
                    }
                }.getOrNull() ?: continue
                val side = imageSide(bytes).coerceAtMost(COVER_SIZE)
                if (side <= 0) continue
                readImage = true
                if (side <= currentSide || !saveCover(bytes, cover)) continue

                val input = File(artworkDir, "original.mp3")
                val output = File(artworkDir, "updated.mp3")
                val source = context.contentResolver.openInputStream(uri) ?: return false
                source.use { stream -> input.outputStream().use { stream.copyTo(it) } }
                val args = arrayOf(
                    "-i", input.absolutePath, "-i", cover.absolutePath,
                    "-map", "0:a:0", "-map", "1:v:0", "-map_metadata", "0",
                    "-c", "copy", "-id3v2_version", "3",
                    "-metadata:s:v", "title=Album cover", "-metadata:s:v", "comment=Cover (front)",
                    output.absolutePath,
                )
                if (!ReturnCode.isSuccess(FFmpegKit.executeWithArguments(args).returnCode) ||
                    output.length() <= 0L
                ) return false
                mp3Library.writeVideoId(output, id)
                val coverBytes = cover.readBytes()
                val replaced = mp3Library.replaceArtwork(id, uri, output)
                if (replaced) {
                    // The old low quality copy is not needed anymore: the mp3 now holds the better cover
                    runCatching { CoverStore.coverFile(context, id).delete() }
                    CoverStore.refreshEmbedded(context, id, coverBytes)
                }
                return replaced || mp3Library.playableUri(id) != uri
            }
            return readImage
        } finally {
            artworkDir.deleteRecursively()
        }
    }

    private fun imageSide(bytes: ByteArray): Int {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        return minOf(bounds.outWidth, bounds.outHeight)
    }

    private fun saveCover(bytes: ByteArray, target: File): Boolean {
        val bitmap = runCatching { BitmapFactory.decodeByteArray(bytes, 0, bytes.size) }.getOrNull() ?: return false
        val square = toSquare(bitmap)
        val saved = runCatching {
            target.outputStream().use { square.compress(Bitmap.CompressFormat.JPEG, COVER_QUALITY, it) }
        }.getOrDefault(false)
        if (square !== bitmap) bitmap.recycle()
        square.recycle()
        return saved && target.length() > 0L
    }

    // Google image links end with the size, for example "=w544-h544-l90-rj"
    private fun biggerCoverUrl(url: String): String =
        COVER_SIZE_REGEX.replace(url, "=w$COVER_SIZE-h$COVER_SIZE-l90-rj")

    private fun toSquare(source: Bitmap): Bitmap {
        val side = minOf(source.width, source.height)
        val x = (source.width - side) / 2
        val y = (source.height - side) / 2
        val cropped = if (side == source.width && side == source.height) source else Bitmap.createBitmap(source, x, y, side, side)
        if (cropped.width <= COVER_SIZE) return cropped
        val scaled = Bitmap.createScaledBitmap(cropped, COVER_SIZE, COVER_SIZE, true)
        if (cropped !== source) cropped.recycle()
        return scaled
    }

    private data class TrackInfo(
        val title: String,
        val artist: String,
        val album: String,
        val albumArtist: String,
        val year: Int?,
    )

    private fun runFfmpeg(
        input: File,
        cover: File?,
        output: File,
        info: TrackInfo,
    ): Boolean {
        val args = mutableListOf("-y", "-i", input.absolutePath)
        if (cover != null) {
            args += listOf("-i", cover.absolutePath, "-map", "0:a:0", "-map", "1:v:0", "-c:v", "copy")
            args += listOf("-metadata:s:v", "title=Album cover", "-metadata:s:v", "comment=Cover (front)")
        } else {
            args += listOf("-vn", "-map", "0:a:0")
        }
        args += listOf("-c:a", "libmp3lame", "-q:a", "2", "-id3v2_version", "3")
        args += listOf("-metadata", "title=${info.title}")
        if (info.artist.isNotBlank()) args += listOf("-metadata", "artist=${info.artist}")
        if (info.album.isNotBlank()) args += listOf("-metadata", "album=${info.album}")
        if (info.albumArtist.isNotBlank()) args += listOf("-metadata", "album_artist=${info.albumArtist}")
        if (info.year != null && info.year > 0) args += listOf("-metadata", "date=${info.year}")
        args += "-f"
        args += "mp3"
        args += output.absolutePath

        val session = FFmpegKit.executeWithArguments(args.toTypedArray())
        val success = ReturnCode.isSuccess(session.returnCode)
        if (!success) {
            Timber.tag(TAG).w("ffmpeg exit=${session.returnCode} ${session.failStackTrace.orEmpty()}")
        }
        return success
    }

    companion object {
        private const val TAG = "Mp3Converter"
        private const val COVER_SIZE = 1000
        private const val COVER_QUALITY = 92
        private val COVER_SIZE_REGEX = Regex("=[ws]\\d+(-h\\d+)?(-[A-Za-z0-9-]+)*$")
    }
}

@EntryPoint
@InstallIn(SingletonComponent::class)
interface Mp3ArtworkEntryPoint {
    fun mp3Converter(): Mp3Converter
}

class Mp3ArtworkWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val id = inputData.getString("id") ?: return@withContext Result.failure()
        val uri = inputData.getString("uri")?.toUri() ?: return@withContext Result.failure()
        val url = inputData.getString("url") ?: return@withContext Result.failure()
        val converter = EntryPointAccessors.fromApplication(applicationContext, Mp3ArtworkEntryPoint::class.java)
            .mp3Converter()
        try {
            if (converter.upgradeArtwork(id, uri, url)) Result.success() else Result.retry()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Timber.w(e, "Could not upgrade artwork for $id")
            Result.retry()
        }
    }
}
