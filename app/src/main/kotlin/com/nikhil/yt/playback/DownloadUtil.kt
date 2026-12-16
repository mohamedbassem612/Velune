
/*
 * Velune - by Nikhil
 * Nikhil
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.playback

import com.nikhil.yt.utils.onlineFlow
import com.nikhil.yt.models.toMediaMetadata
import android.content.Context
import android.media.MediaCodecList
import android.net.ConnectivityManager
import androidx.core.content.getSystemService
import androidx.core.net.toUri
import javax.inject.Inject
import javax.inject.Singleton
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.database.DatabaseProvider
import androidx.media3.datasource.ResolvingDataSource
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadManager
import androidx.media3.exoplayer.offline.DownloadNotificationHelper
import androidx.media3.exoplayer.offline.DownloadRequest
import com.nikhil.yt.innertube.YouTube
import com.nikhil.yt.constants.AudioQuality
import com.nikhil.yt.constants.AudioQualityKey
import com.nikhil.yt.constants.PlayerStreamClient
import com.nikhil.yt.constants.PlayerStreamClientKey
import com.nikhil.yt.db.MusicDatabase
import com.nikhil.yt.db.entities.FormatEntity
import com.nikhil.yt.db.entities.SongEntity
import com.nikhil.yt.di.DownloadCache
import com.nikhil.yt.di.PlayerCache
import com.nikhil.yt.utils.YTPlayerUtils
import com.nikhil.yt.utils.StreamClientUtils
import com.nikhil.yt.utils.enumPreference
import com.nikhil.yt.constants.NetworkMeteredKey
import com.nikhil.yt.utils.dataStore
import com.nikhil.yt.utils.get
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import okhttp3.OkHttpClient
import java.time.LocalDateTime
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

@Singleton
class DownloadUtil
@Inject
constructor(
    @ApplicationContext context: Context,
    val database: MusicDatabase,
    val databaseProvider: DatabaseProvider,
    @DownloadCache val downloadCache: Cache,
    @PlayerCache val playerCache: Cache,
    private val mp3Converter: Mp3Converter,
    private val mp3Library: Mp3Library,
    private val lyricsHelper: com.nikhil.yt.lyrics.LyricsHelper,
) {
    private val appContext: Context = context
    private val connectivityManager = context.getSystemService<ConnectivityManager>()!!
    private val audioQuality by enumPreference(context, AudioQualityKey, AudioQuality.AUTO)
    private val preferredStreamClient by enumPreference(context, PlayerStreamClientKey, PlayerStreamClient.ANDROID_VR)
    private val songUrlCache = java.util.concurrent.ConcurrentHashMap<String, Pair<String, Long>>()

    // Anti-Bot & Throttling Fields
    private val downloadExecutor = Executors.newFixedThreadPool(3)
    @Volatile private var currentMaxParallelDownloads = 3
    @Volatile private var cooldownUntilMs = 0L
    private val consecutiveThrottleSignals = AtomicInteger(0)

    private val avoidStreamCodecs: Set<String> by lazy {
        if (deviceSupportsMimeType("audio/opus")) emptySet() else setOf("opus")
    }

    private val mediaOkHttpClient: OkHttpClient by lazy {
        OkHttpClient
            .Builder()
            .proxy(YouTube.streamProxy)
            .followRedirects(true)
            .followSslRedirects(true)
            .addInterceptor { chain ->
                val request = chain.request()
                val host = request.url.host
                val isYouTubeMediaHost =
                    host.endsWith("googlevideo.com") ||
                            host.endsWith("googleusercontent.com") ||
                            host.endsWith("youtube.com") ||
                            host.endsWith("youtube-nocookie.com") ||
                            host.endsWith("ytimg.com")

                if (!isYouTubeMediaHost) return@addInterceptor chain.proceed(request)

                // Force ANDROID_VR User-Agent to match download stream creation
                val exactClientName = "ANDROID_VR"
                val userAgent = StreamClientUtils.resolveUserAgent(exactClientName)
                val originReferer = StreamClientUtils.resolveOriginReferer(exactClientName)

                val builder = request.newBuilder().header("User-Agent", userAgent)
                originReferer.origin?.let { builder.header("Origin", it) }
                originReferer.referer?.let { builder.header("Referer", it) }

                chain.proceed(builder.build())
            }.build()
    }

    val downloads = MutableStateFlow<Map<String, Download>>(emptyMap())
    private val mp3RestoreMutex = Mutex()

    // Resolve a fresh URL only when both caches miss the requested bytes.
    private val resolvingNetworkFactory =
        ResolvingDataSource.Factory(OkHttpDataSource.Factory(mediaOkHttpClient)) { dataSpec ->
            val mediaId = dataSpec.key ?: error("No media id")

            val cachedUrl = songUrlCache[mediaId]
            if (cachedUrl != null && cachedUrl.second > System.currentTimeMillis()) {
                return@Factory dataSpec.withUri(cachedUrl.first.toUri())
            }

            val playbackData = runBlocking(Dispatchers.IO) {
                val remainingMs = cooldownUntilMs - System.currentTimeMillis()
                if (remainingMs > 0) delay(remainingMs)

                val networkMeteredPref = context.dataStore.get(NetworkMeteredKey, true)
                YTPlayerUtils.playerResponseForPlayback(
                    mediaId,
                    audioQuality = audioQuality,
                    preferredStreamClient = PlayerStreamClient.ANDROID_VR,
                    connectivityManager = connectivityManager,
                    networkMetered = networkMeteredPref,
                    avoidCodecs = avoidStreamCodecs,
                )
            }.getOrThrow()

            val format = playbackData.format

            database.query {
                upsert(
                    FormatEntity(
                        id = mediaId,
                        itag = format.itag,
                        mimeType = format.mimeType.split(";")[0],
                        codecs = format.mimeType.split("codecs=")[1].removeSurrounding("\""),
                        bitrate = format.bitrate,
                        sampleRate = format.audioSampleRate,
                        contentLength = format.contentLength ?: C.LENGTH_UNSET.toLong(),
                        loudnessDb = playbackData.audioConfig?.loudnessDb,
                        perceptualLoudnessDb = playbackData.audioConfig?.perceptualLoudnessDb,
                        playbackUrl = playbackData.playbackTracking?.videostatsPlaybackUrl?.baseUrl
                    ),
                )

                val now = LocalDateTime.now()
                val existing = getSongByIdBlocking(mediaId)?.song

                val updatedSong = if (existing != null) {
                    if (existing.dateDownload == null) existing.copy(dateDownload = now) else existing
                } else {
                    SongEntity(
                        id = mediaId,
                        title = playbackData.videoDetails?.title ?: "Unknown",
                        duration = playbackData.videoDetails?.lengthSeconds?.toIntOrNull() ?: 0,
                        thumbnailUrl = playbackData.videoDetails?.thumbnail?.thumbnails?.lastOrNull()?.url,
                        dateDownload = now
                    )
                }

                upsert(updatedSong)
            }

            val totalLength = format.contentLength ?: C.LENGTH_UNSET.toLong()
            val streamUrlWithRange = if (totalLength > 0) {
                "${playbackData.streamUrl}&range=0-${totalLength - 1}"
            } else {
                playbackData.streamUrl
            }

            songUrlCache[mediaId] = streamUrlWithRange to (System.currentTimeMillis() + (60 * 60 * 1000L))
            dataSpec.withUri(streamUrlWithRange.toUri())
        }

    private val dataSourceFactory = CacheDataSource.Factory()
        .setCache(downloadCache)
        .setUpstreamDataSourceFactory(
            CacheDataSource.Factory()
                .setCache(playerCache)
                .setCacheWriteDataSinkFactory(null)
                .setUpstreamDataSourceFactory(resolvingNetworkFactory)
                .setFlags(FLAG_IGNORE_CACHE_ON_ERROR),
        )
        .setFlags(FLAG_IGNORE_CACHE_ON_ERROR)

    val downloadNotificationHelper =
        DownloadNotificationHelper(context, ExoDownloadService.CHANNEL_ID)

    val downloadManager: DownloadManager =
        DownloadManager(
            context,
            databaseProvider,
            downloadCache,
            dataSourceFactory,
            downloadExecutor
        ).apply {
            minRetryCount = 3
            maxParallelDownloads = currentMaxParallelDownloads
            addListener(
                object : DownloadManager.Listener {
                    override fun onDownloadChanged(
                        downloadManager: DownloadManager,
                        download: Download,
                        finalException: Exception?,
                    ) {
                        com.nikhil.yt.utils.NetTrace.marker(
                            "DOWNLOAD ${download.request.id}: state=${download.state} " +
                                "percent=${download.percentDownloaded.toInt()} bytes=${download.bytesDownloaded / 1024}kB " +
                                "(0=queued 1=stopped 2=downloading 3=completed 4=failed 5=removing 7=restarting)"
                        )
                        if (download.state == Download.STATE_FAILED) {
                            songUrlCache.remove(download.request.id)
                            registerThrottleSignal(finalException)
                        } else if (download.state == Download.STATE_COMPLETED) {
                            clearThrottleSignal()
                            appContext.getSharedPreferences("offline_download_retries", Context.MODE_PRIVATE)
                                .edit().remove(download.request.id).apply()
                            CoroutineScope(Dispatchers.IO).launch {
                                try {
                                    val song = database.getSongsByIds(listOf(download.request.id)).firstOrNull() ?: return@launch
                                    song.song.thumbnailUrl?.let { url ->
                                        com.nikhil.yt.utils.CoverStore.saveFromUrl(appContext, song.song.id, url)
                                    }
                                    if (database.lyrics(song.song.id).first() == null) {
                                        val text = lyricsHelper.getLyrics(song.toMediaMetadata())
                                        if (text != com.nikhil.yt.db.entities.LyricsEntity.LYRICS_NOT_FOUND && text.isNotBlank()) {
                                            database.query { upsert(com.nikhil.yt.db.entities.LyricsEntity(id = song.song.id, lyrics = text)) }
                                        }
                                    }
                                } catch (e: CancellationException) { throw e }
                                catch (e: Exception) { timber.log.Timber.w(e, "Could not save download artwork or lyrics") }
                            }
                            // Finished download: convert it to mp3 in the background
                            mp3Converter.enqueue(download.request.id)
                        }

                        downloads.update { map ->
                            map.toMutableMap().apply {
                                set(download.request.id, download)
                            }
                        }
                    }

                    override fun onDownloadRemoved(
                        downloadManager: DownloadManager,
                        download: Download,
                    ) {
                        // Download removed by the user: delete the mp3 file too
                        downloads.update { it - download.request.id }
                        songUrlCache.remove(download.request.id)
                        removeMp3(download.request.id)
                    }
                }
            )
        }

    init {
        CoroutineScope(Dispatchers.IO).launch {
            appContext.onlineFlow().collect { online ->
                if (online) {
                    val attempts = appContext.getSharedPreferences("offline_download_retries", Context.MODE_PRIVATE)
                    downloadManager.downloadIndex.getDownloads(Download.STATE_FAILED).use { cursor ->
                        while (cursor.moveToNext()) {
                            val request = cursor.download.request
                            val count = attempts.getInt(request.id, 0)
                            if (count < 3) {
                                attempts.edit().putInt(request.id, count + 1).commit()
                                androidx.media3.exoplayer.offline.DownloadService.sendAddDownload(
                                    appContext, ExoDownloadService::class.java, request, false)
                            }
                        }
                    }
                }
            }
        }
        CoroutineScope(Dispatchers.IO).launch {
            val result = mutableMapOf<String, Download>()
            downloadManager.downloadIndex.getDownloads().use { cursor ->
                while (cursor.moveToNext()) {
                    result[cursor.download.request.id] = cursor.download
                }
            }
            downloads.update { current -> result + current }

            // Songs already saved as mp3 (also after a reinstall) count as downloaded.
            restoreMp3Library()

            // Convert old downloads (and any conversion that was interrupted) to MP3.
            result.values
                .filter { it.state == Download.STATE_COMPLETED }
                .forEach { mp3Converter.enqueue(it.request.id) }
        }
    }

    fun getDownload(songId: String): Flow<Download?> = downloads.map { it[songId] }

    /**
     * Percent downloaded (0-100) while the song is queued or downloading, otherwise null.
     * Media3 does not notify on every progress step, so the value is polled.
     */
    fun downloadProgress(songId: String): Flow<Int?> = flow {
        while (true) {
            val percent = downloadManager.currentDownloads
                .firstOrNull { it.request.id == songId }
                ?.percentDownloaded
            emit(percent?.takeIf { it >= 0f }?.toInt())
            delay(500)
        }
    }.distinctUntilChanged()

    /** True while the song is waiting for MP3 conversion or being converted. */
    fun isConverting(songId: String): Flow<Boolean> =
        mp3Converter.converting.map { songId in it }.distinctUntilChanged()

    /** True when the song has an MP3 file in the music folder that can still be opened. */
    fun hasMp3(songId: String): Boolean = mp3Library.playableUri(songId) != null

    fun saveFromCache(id: String): Boolean {
        if (downloads.value[id] != null || downloadManager.currentDownloads.any { it.request.id == id }) return false
        return mp3Converter.enqueueFromCache(id) { markMp3Downloaded(listOf(id)) }
    }

    /**
     * Rescans the music folder. [onComplete] is invoked on the main thread after
     * the restored MP3 index and download state have been updated.
     */
    fun restoreMp3Downloads(onComplete: (() -> Unit)? = null) {
        CoroutineScope(Dispatchers.IO).launch {
            restoreMp3Library()
            if (onComplete != null) {
                withContext(Dispatchers.Main) {
                    onComplete()
                }
            }
        }
    }

    /**
     * Returns the registered MP3s which have no confirmed Velune CUSTOM1 tag.
     * The Activity uses these URIs in one MediaStore.createWriteRequest().
     *
     * Call this only after restoreMp3Downloads() has completed.
     */
    fun mp3FilesNeedingWriteGrant(): List<Mp3TagTarget> =
        mp3Library.untaggedFiles()

    /**
     * Tags the selected restored MP3s after the Activity has received write
     * permission from MediaStore.createWriteRequest().
     *
     * The videoId is the existing song/download ID. No new identity is generated.
     * The same ID is retained in Mp3Library and in Media3's download state.
     */
    fun tagRestoredMp3Files(targets: Collection<Mp3TagTarget>) {
        if (targets.isEmpty()) return

        CoroutineScope(Dispatchers.IO).launch {
            val taggedIds = mutableListOf<String>()

            targets.forEach { target ->
                if (mp3Library.has(target.videoId) &&
                    mp3Library.writeVideoId(target.uri, target.videoId)
                ) {
                    taggedIds += target.videoId
                }
            }

            // The MP3 index already contains these IDs. This call only makes
            // sure the existing Media3-facing downloads state still represents
            // them as completed downloads; it does not enqueue a network job.
            markMp3Downloaded(taggedIds)
        }
    }

    /**
     * Builds an exact normalized-title -> videoId lookup from the existing
     * Room song table. Duplicate titles are excluded because they cannot
     * identify a unique videoId safely.
     */
    private suspend fun uniqueSongIdsByNormalizedTitle(): Map<String, String> {
        val songs = database.allSongsForMp3Restore()

        return songs
            .asSequence()
            .mapNotNull { song ->
                val normalizedTitle = normalizeRestoreTitle(song.title)
                if (normalizedTitle.isBlank()) null
                else normalizedTitle to song.id
            }
            .groupBy(
                keySelector = { it.first },
                valueTransform = { it.second },
            )
            .mapNotNull { (title, ids) ->
                ids.distinct().singleOrNull()?.let { title to it }
            }
            .toMap()
    }

    private fun normalizeRestoreTitle(value: String): String =
        value
            .substringBeforeLast('.', value)
            .replace('_', ' ')
            .lowercase()
            .replace(Regex("[^\\p{L}\\p{N}]+"), " ")
            .trim()
            .replace(Regex("\\s+"), " ")

    private suspend fun restoreMp3Library() = mp3RestoreMutex.withLock {
        try {
            // This query is added to DatabaseDao in the next file.
            // Only unambiguous database titles are used to recover renamed files.
            val titleLookup = uniqueSongIdsByNormalizedTitle()
            mp3Library.restoreFromFolder(titleLookup)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            timber.log.Timber.w(
                e,
                "Could not build the song-title lookup for MP3 restoration",
            )
            // Still restore files identifiable by their embedded tag or
            // original filename convention.
            mp3Library.restoreFromFolder()
        }

        val ids = mp3Library.ids()

        try {
            for (chunk in ids.toList().chunked(500)) {
                val existing = database.getSongsByIds(chunk).mapTo(hashSetOf()) { it.id }
                val missing = chunk
                    .filterNot { it in existing }
                    .mapNotNull(mp3Library::readSongMetadata)

                if (missing.isNotEmpty()) {
                    database.withTransaction {
                        missing.forEach { insert(it) }
                    }
                }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            timber.log.Timber.w(
                e,
                "Could not restore song rows from downloaded MP3s",
            )
        }

        // Keep the same videoId keys in the existing MP3 index and downloads map.
        // This makes restored files appear downloaded without creating a new
        // Media3 download request or initiating a network download.
        markMp3Downloaded(mp3Library.ids())
    }

    /** Makes the app show these songs as downloaded (only for songs the download manager does not know). */
    fun markMp3Downloaded(ids: Collection<String>) {
        if (ids.isEmpty()) return

        val now = System.currentTimeMillis()
        downloads.update { map ->
            val updated = map.toMutableMap()

            ids.forEach { id ->
                if (updated[id] == null) {
                    updated[id] = Download(
                        DownloadRequest.Builder(id, id.toUri())
                            .setCustomCacheKey(id)
                            .build(),
                        Download.STATE_COMPLETED,
                        now,
                        now,
                        C.LENGTH_UNSET.toLong(),
                        Download.STOP_REASON_NONE,
                        Download.FAILURE_REASON_NONE,
                    )
                }
            }

            updated
        }
    }

    /**
     * Number and total size of the downloaded songs: the MP3 files plus the songs
     * that finished downloading and are still waiting for MP3 conversion.
     */
    fun downloadedSongsStats(): Pair<Int, Long> {
        val (mp3Count, mp3Bytes) = mp3Library.stats()
        val mp3Ids = mp3Library.ids()

        val pending = runCatching {
            downloadCache.keys.count {
                it !in mp3Ids && downloadCache.getCachedSpans(it).isNotEmpty()
            }
        }.getOrDefault(0)

        val cacheBytes = runCatching {
            downloadCache.cacheSpace
        }.getOrDefault(0L)

        return (mp3Count + pending) to (mp3Bytes + cacheBytes)
    }

    /** Deletes every downloaded song: the MP3 files, the download cache and the download manager list. */
    fun clearAllDownloads() {
        CoroutineScope(Dispatchers.IO).launch {
            mp3Library.ids().forEach { removeMp3(it) }

            runCatching {
                downloadCache.keys.toList().forEach { downloadCache.removeResource(it) }
            }

            runCatching {
                androidx.media3.exoplayer.offline.DownloadService.sendRemoveAllDownloads(
                    appContext,
                    ExoDownloadService::class.java,
                    false,
                )
            }
        }
    }

    fun removeMp3(songId: String) {
        val needsConsent = mp3Library.delete(songId)
        downloads.update { it - songId }
        if (needsConsent != null) requestDeleteConsent(needsConsent)
    }

    // Files Android does not let us delete silently are collected for a moment
    // and sent together, so removing a whole playlist shows one permission dialog.
    private val deleteConsentLock = Any()
    private val pendingDeleteConsent = mutableSetOf<Uri>()
    private var deleteConsentJob: Job? = null
    private val deleteConsentScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val deleteConsentFlow = MutableSharedFlow<List<Uri>>(extraBufferCapacity = 8)

    /** Lists of MP3 files that need the user's permission to be deleted. */
    val deleteConsentRequests: SharedFlow<List<Uri>> = deleteConsentFlow.asSharedFlow()

    private fun requestDeleteConsent(uri: Uri) {
        synchronized(deleteConsentLock) {
            pendingDeleteConsent += uri
            deleteConsentJob?.cancel()
            deleteConsentJob = deleteConsentScope.launch {
                delay(500)

                val batch = synchronized(deleteConsentLock) {
                    pendingDeleteConsent.toList().also {
                        pendingDeleteConsent.clear()
                    }
                }

                deleteConsentFlow.emit(batch)
            }
        }
    }

    private fun deviceSupportsMimeType(mimeType: String): Boolean {
        return runCatching {
            val codecList = MediaCodecList(MediaCodecList.ALL_CODECS)
            codecList.codecInfos.any { info ->
                !info.isEncoder && info.supportedTypes.any {
                    it.equals(mimeType, ignoreCase = true)
                }
            }
        }.getOrDefault(false)
    }

    private fun registerThrottleSignal(exception: Throwable?) {
        val nextStrikeCount =
            if (exception == null || isProbablyThrottleSignal(exception)) {
                consecutiveThrottleSignals.incrementAndGet()
            } else {
                consecutiveThrottleSignals.updateAndGet { strikes ->
                    maxOf(1, strikes)
                }
            }

        val reducedParallelDownloads =
            when {
                nextStrikeCount >= 4 -> MIN_PARALLEL_DOWNLOADS
                nextStrikeCount >= 2 -> DEFAULT_MAX_PARALLEL_DOWNLOADS - 1
                else -> currentMaxParallelDownloads
            }.coerceIn(
                MIN_PARALLEL_DOWNLOADS,
                DEFAULT_MAX_PARALLEL_DOWNLOADS,
            )

        val cooldownMs =
            when {
                nextStrikeCount >= 4 -> LONG_COOLDOWN_MS
                nextStrikeCount >= 2 -> SHORT_COOLDOWN_MS
                else -> 0L
            }

        if (reducedParallelDownloads != currentMaxParallelDownloads) {
            currentMaxParallelDownloads = reducedParallelDownloads
            downloadManager.maxParallelDownloads = reducedParallelDownloads
        }

        if (cooldownMs > 0) {
            cooldownUntilMs = maxOf(
                cooldownUntilMs,
                System.currentTimeMillis() + cooldownMs,
            )
        }
    }

    private fun clearThrottleSignal() {
        val remainingStrikes = consecutiveThrottleSignals.updateAndGet { strikes ->
            if (strikes > 0) strikes - 1 else 0
        }

        if (remainingStrikes == 0 &&
            currentMaxParallelDownloads != DEFAULT_MAX_PARALLEL_DOWNLOADS
        ) {
            currentMaxParallelDownloads = DEFAULT_MAX_PARALLEL_DOWNLOADS
            downloadManager.maxParallelDownloads = DEFAULT_MAX_PARALLEL_DOWNLOADS
        }
    }

    private fun isProbablyThrottleSignal(exception: Throwable): Boolean {
        val message = buildString {
            append(exception.message.orEmpty())
            exception.cause?.message?.let {
                if (isNotBlank()) append(' ')
                append(it)
            }
        }.lowercase()

        return listOf(
            "429",
            "403",
            "quota",
            "rate",
            "too many",
            "temporarily unavailable",
            "timed out",
            "timeout",
            "unavailable",
            "reset by peer",
        ).any(message::contains)
    }

    companion object {
        private const val DEFAULT_MAX_PARALLEL_DOWNLOADS = 3
        private const val MIN_PARALLEL_DOWNLOADS = 1
        private const val SHORT_COOLDOWN_MS = 2_500L
        private const val LONG_COOLDOWN_MS = 8_000L
    }
}

