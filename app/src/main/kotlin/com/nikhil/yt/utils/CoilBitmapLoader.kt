/*
 * Velune - by Nikhil
 * Licensed Under GPL-3.0
 */

package com.nikhil.yt.utils

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.media3.common.MediaMetadata
import androidx.media3.common.util.BitmapLoader
import coil3.imageLoader
import coil3.request.ErrorResult
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.request.allowHardware
import coil3.toBitmap
import com.google.common.util.concurrent.ListenableFuture
import com.nikhil.yt.extensions.ExtraArtworkSongId
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.guava.future
import kotlin.math.roundToInt

class CoilBitmapLoader(
    private val context: Context,
    private val scope: CoroutineScope,
) : BitmapLoader {
    private data class ArtworkRequest(val uri: Uri? = null, val songId: String? = null)

    private val maxIconSizePx = (context.resources.displayMetrics.density * 128f)
        .roundToInt().coerceIn(128, 512)
    // Six prepared software bitmaps retain recent/adjacent covers without keeping the whole queue.
    private val artwork = ArtworkLoadCache<ArtworkRequest, Bitmap>(maxEntries = 6) { request ->
        scope.future(Dispatchers.IO) { fetchBitmap(request) }
    }

    override fun supportsMimeType(mimeType: String): Boolean = mimeType.startsWith("image/")

    override fun decodeBitmap(data: ByteArray): ListenableFuture<Bitmap> =
        scope.future(Dispatchers.IO) {
            require(data.isNotEmpty()) { "Empty image data" }
            BitmapFactory.decodeByteArray(data, 0, data.size)
                ?: throw IOException("Could not decode notification artwork")
        }

    override fun loadBitmap(uri: Uri): ListenableFuture<Bitmap> = artwork.get(ArtworkRequest(uri = uri))

    override fun loadBitmapFromMetadata(metadata: MediaMetadata): ListenableFuture<Bitmap>? {
        metadata.artworkData?.let { return decodeBitmap(it) }
        return artworkRequest(metadata)?.let(artwork::get)
    }

    fun prefetch(items: List<MediaMetadata>) {
        items.mapNotNull { metadata ->
            if (metadata.artworkData == null) artworkRequest(metadata) else null
        }.distinct().forEach { artwork.prefetch(it) }
    }

    private fun artworkRequest(metadata: MediaMetadata): ArtworkRequest? {
        val songId = metadata.extras?.getString(ExtraArtworkSongId)?.takeIf { it.isNotBlank() }
        // Keep the song id next to the url so the local cover is found before the network.
        metadata.artworkUri?.takeIf { it != Uri.EMPTY }?.let { return ArtworkRequest(uri = it, songId = songId) }
        // Connect can provide a song ID without a thumbnail URL.
        return songId?.let { ArtworkRequest(songId = it) }
    }

    private suspend fun fetchBitmap(artworkRequest: ArtworkRequest): Bitmap {
        val requestedId = artworkRequest.songId
        val requestedUri = artworkRequest.uri
        val source: Any = if (requestedUri != null && requestedId != null) {
            SongCover(requestedId, requestedUri.toString())
        } else requestedUri ?: checkNotNull(requestedId).let { id ->
            val url = CoverStore.urlsForId(context, id).firstOrNull()
                ?: id.takeIf { it.matches(Regex("[A-Za-z0-9_-]{11}")) }
                    ?.let { "https://i.ytimg.com/vi/$it/hqdefault.jpg" }
            SongCover(id, url)
        }
        var lastFailure: Throwable? = null
        for (attempt in 1..3) {
            try {
                val request = ImageRequest.Builder(context)
                    .data(source)
                    .allowHardware(false)
                    .size(maxIconSizePx, maxIconSizePx)
                    .build()
                when (val result = context.imageLoader.execute(request)) {
                    is SuccessResult -> {
                        val bitmap = result.image.toBitmap()
                        check(bitmap.width > 0 && bitmap.height > 0) { "Empty artwork dimensions" }
                        val scaled = if (bitmap.width <= maxIconSizePx && bitmap.height <= maxIconSizePx) {
                            bitmap
                        } else {
                            val scale = minOf(maxIconSizePx.toFloat() / bitmap.width,
                                maxIconSizePx.toFloat() / bitmap.height)
                            Bitmap.createScaledBitmap(bitmap,
                                (bitmap.width * scale).roundToInt().coerceAtLeast(1),
                                (bitmap.height * scale).roundToInt().coerceAtLeast(1), true)
                        }
                        return requireNotNull(scaled.copy(Bitmap.Config.ARGB_8888, false))
                    }
                    is ErrorResult -> lastFailure = result.throwable
                }
            } catch (cancel: CancellationException) {
                throw cancel
            } catch (error: Exception) {
                lastFailure = error
            }
            if (attempt < 3) delay(250L * attempt)
        }
        // A transparent success bitmap changes the system palette and hides a genuine failure.
        // Report failure so Android can use its normal missing-artwork presentation instead.
        throw IOException("Could not load notification artwork", lastFailure).also { reportException(it) }
    }
}
