package com.nikhil.yt.utils

import java.net.URI

/** Shared by every image request, independent of screen and requested thumbnail size. */
internal object ArtworkIdentity {
    fun videoId(url: String): String? {
        val uri = runCatching { URI(url) }.getOrNull() ?: return null
        val host = uri.host?.lowercase() ?: return null
        if (host != "ytimg.com" && !host.endsWith(".ytimg.com")) return null
        return Regex("^/(?:vi|vi_webp)/([A-Za-z0-9_-]+)/").find(uri.path.orEmpty())?.groupValues?.get(1)
    }

    /**
     * Other urls that point to the same artwork, from most to least likely to exist. The first url
     * the UI asked for is tried before these, so a missing high resolution image (404) never leaves
     * the cover empty.
     */
    fun fallbackUrls(url: String): List<String> {
        val uri = runCatching { URI(url) }.getOrNull() ?: return emptyList()
        val host = uri.host?.lowercase() ?: return emptyList()
        videoId(url)?.let { id ->
            val base = "${uri.scheme}://${uri.host}/vi/$id"
            return listOf("$base/hqdefault.jpg", "$base/mqdefault.jpg")
        }
        if (host == "googleusercontent.com" || host.endsWith(".googleusercontent.com") ||
            host == "ggpht.com" || host.endsWith(".ggpht.com")) {
            val base = url.substringBefore("=")
            return listOf("$base=w544-h544-l90-rj", "$base=w226-h226-l90-rj")
        }
        return emptyList()
    }

    fun canonical(url: String): String {
        val uri = runCatching { URI(url) }.getOrNull() ?: return url
        val host = uri.host?.lowercase() ?: return url
        videoId(url)?.let { return "youtube-cover:$it" }
        if (host == "googleusercontent.com" || host.endsWith(".googleusercontent.com") ||
            host == "ggpht.com" || host.endsWith(".ggpht.com")) {
            // Strip only a known image transformation suffix, never arbitrary URL parameters.
            return "https://$host" + uri.rawPath.replace(Regex("=(?:w\\d+|s\\d+).*?$"), "")
        }
        return url
    }
}

/** Song ID survives thumbnail URL changes, playlist entry IDs and navigation between screens. */
data class SongCover(val id: String, val url: String?)
