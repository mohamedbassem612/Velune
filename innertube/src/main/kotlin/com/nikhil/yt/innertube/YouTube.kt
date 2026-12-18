/*
 * Velune Project Original (2026)
 * Kòi Natsuko (github.com/koiverse)
 * Licensed Under GPL-3.0 | see git history for contributors
 */



package com.nikhil.yt.innertube

import com.nikhil.yt.innertube.models.AccountInfo
import com.nikhil.yt.innertube.models.YTItem
import com.nikhil.yt.innertube.models.AlbumItem
import com.nikhil.yt.innertube.models.Artist
import com.nikhil.yt.innertube.models.ArtistItem
import com.nikhil.yt.innertube.models.BrowseEndpoint
import com.nikhil.yt.innertube.models.GridRenderer
import com.nikhil.yt.innertube.models.MediaInfo
import com.nikhil.yt.innertube.models.MusicResponsiveListItemRenderer
import com.nikhil.yt.innertube.models.MusicTwoRowItemRenderer
import com.nikhil.yt.innertube.models.MusicCarouselShelfRenderer
import com.nikhil.yt.innertube.models.MusicShelfRenderer
import com.nikhil.yt.innertube.models.PlaylistItem
import com.nikhil.yt.innertube.models.SearchSuggestions
import com.nikhil.yt.innertube.models.Run
import com.nikhil.yt.innertube.models.Runs
import com.nikhil.yt.innertube.models.SongItem
import com.nikhil.yt.innertube.models.isVideo
import com.nikhil.yt.innertube.models.WatchEndpoint
import com.nikhil.yt.innertube.models.WatchEndpoint.WatchEndpointMusicSupportedConfigs.WatchEndpointMusicConfig.Companion.MUSIC_VIDEO_TYPE_ATV
import com.nikhil.yt.innertube.models.YouTubeClient
import com.nikhil.yt.innertube.models.YouTubeClient.Companion.WEB
import com.nikhil.yt.innertube.models.YouTubeClient.Companion.WEB_REMIX
import com.nikhil.yt.innertube.models.YouTubeLocale
import com.nikhil.yt.innertube.models.getContinuation
import com.nikhil.yt.innertube.models.getItems
import com.nikhil.yt.innertube.models.oddElements
import com.nikhil.yt.innertube.models.response.AccountMenuResponse
import com.nikhil.yt.innertube.models.response.BrowseResponse
import io.ktor.client.statement.bodyAsText
import kotlinx.serialization.json.Json
import java.io.File
import com.nikhil.yt.innertube.models.response.CreatePlaylistResponse
import com.nikhil.yt.innertube.models.response.GetQueueResponse
import com.nikhil.yt.innertube.models.response.GetSearchSuggestionsResponse
import com.nikhil.yt.innertube.models.response.GetTranscriptResponse
import com.nikhil.yt.innertube.models.response.NextResponse
import com.nikhil.yt.innertube.models.response.PlayerResponse
import com.nikhil.yt.innertube.models.response.SearchResponse
import com.nikhil.yt.innertube.pages.AlbumPage
import com.nikhil.yt.innertube.pages.ArtistItemsContinuationPage
import com.nikhil.yt.innertube.pages.ArtistItemsPage
import com.nikhil.yt.innertube.pages.ArtistPage
import com.nikhil.yt.innertube.pages.ChartsPage
import com.nikhil.yt.innertube.pages.BrowseResult
import com.nikhil.yt.innertube.pages.ExplorePage
import com.nikhil.yt.innertube.pages.HistoryPage
import com.nikhil.yt.innertube.pages.HomePage
import com.nikhil.yt.innertube.pages.LibraryContinuationPage
import com.nikhil.yt.innertube.pages.LibraryPage
import com.nikhil.yt.innertube.pages.MoodAndGenres
import com.nikhil.yt.innertube.pages.NewReleaseAlbumPage
import com.nikhil.yt.innertube.pages.NextPage
import com.nikhil.yt.innertube.pages.NextResult
import com.nikhil.yt.innertube.pages.PlaylistContinuationPage
import com.nikhil.yt.innertube.pages.PlaylistPage
import com.nikhil.yt.innertube.pages.RelatedPage
import com.nikhil.yt.innertube.pages.SearchPage
import com.nikhil.yt.innertube.pages.SearchResult
import com.nikhil.yt.innertube.pages.SearchSuggestionPage
import com.nikhil.yt.innertube.pages.SearchSummary
import com.nikhil.yt.innertube.pages.SearchSummaryPage
import com.nikhil.yt.innertube.utils.PoTokenGenerator
import io.ktor.client.call.body

import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive
import java.net.Proxy
import java.util.Locale
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.withLock
import kotlin.random.Random


object YouTube {
    private val innerTube = InnerTube()

    var locale: YouTubeLocale
        get() = innerTube.locale
        set(value) {
            innerTube.locale = value
        }

    var authState: PlaybackAuthState
        get() = innerTube.authState
        set(value) {
            innerTube.authState = value
        }

    var visitorData: String?
        get() = authState.visitorData
        set(value) { authState = authState.copy(visitorData = value) }

    var dataSyncId: String?
        get() = authState.dataSyncId
        set(value) { authState = authState.copy(dataSyncId = value) }

    var cookie: String?
        get() = authState.cookie
        set(value) { authState = authState.copy(cookie = value) }

    var poToken: String?
        get() = authState.poToken
        set(value) { authState = authState.copy(poToken = value) }

    var poTokenGvs: String?
        get() = authState.poTokenGvs
        set(value) { authState = authState.copy(poTokenGvs = value) }

    var poTokenPlayer: String?
        get() = authState.poTokenPlayer
        set(value) { authState = authState.copy(poTokenPlayer = value) }

    var proxy: Proxy?
        get() = innerTube.proxy
        set(value) {
            innerTube.proxy = value
        }

    var streamBypassProxy: Boolean = false
    val streamProxy: Proxy?
        get() = if (streamBypassProxy) null else proxy

    var useLoginForBrowse: Boolean
        get() = innerTube.useLoginForBrowse
        set(value) {
            innerTube.useLoginForBrowse = value
        }

    internal fun appendGvsPoToken(url: String, client: YouTubeClient? = null): String {
        val token = authState.resolveGvsPoToken(client) ?: return url

        if (url.contains("pot=")) return url

        val separator = if (url.contains("?")) "&" else "?"
        return "$url${separator}pot=$token"
    }

    suspend fun searchSuggestions(query: String): Result<SearchSuggestions> = runCatching {
        val response = innerTube.getSearchSuggestions(WEB_REMIX, query).body<GetSearchSuggestionsResponse>()
        SearchSuggestions(
            queries = response.contents?.getOrNull(0)?.searchSuggestionsSectionRenderer?.contents?.mapNotNull { content ->
                content.searchSuggestionRenderer?.suggestion?.runs?.joinToString(separator = "") { it.text }
            }.orEmpty(),
            recommendedItems = response.contents?.getOrNull(1)?.searchSuggestionsSectionRenderer?.contents?.mapNotNull {
                it.musicResponsiveListItemRenderer?.let { renderer ->
                    SearchSuggestionPage.fromMusicResponsiveListItemRenderer(renderer)
                }
            }.orEmpty()
        )
    }

    suspend fun searchSummary(query: String): Result<SearchSummaryPage> = runCatching {
        val response = innerTube.search(WEB_REMIX, query).body<SearchResponse>()

        var parsedSummaries = response.contents?.tabbedSearchResultsRenderer?.tabs?.firstOrNull()
            ?.tabRenderer?.content?.sectionListRenderer?.contents?.mapNotNull { section ->
                try {
                    when {
                        section.musicCardShelfRenderer != null -> {
                            val renderer = section.musicCardShelfRenderer
                            val topItem = SearchSummaryPage.fromMusicCardShelfRenderer(renderer)
                            val subItems = renderer.contents?.mapNotNull { content ->
                                try {
                                    content.musicResponsiveListItemRenderer?.let {
                                        SearchSummaryPage.fromMusicResponsiveListItemRenderer(it)
                                    }
                                } catch (e: Exception) { null }
                            }.orEmpty()

                            SearchSummary(
                                title = renderer.header?.musicCardShelfHeaderBasicRenderer?.title?.runs?.firstOrNull()?.text ?: "Top result",
                                items = (listOfNotNull(topItem) + subItems).distinctBy { it.id }
                            )
                        }

                        section.musicShelfRenderer != null -> {
                            val renderer = section.musicShelfRenderer
                            val parsedItems = renderer.contents?.mapNotNull { content ->
                                val mrlir = content.musicResponsiveListItemRenderer ?: return@mapNotNull null
                                var item = try { SearchSummaryPage.fromMusicResponsiveListItemRenderer(mrlir) } catch(e: Exception) { null }
                                if (item == null) {
                                    item = try { SearchPage.toYTItem(mrlir) } catch(e: Exception) { null }
                                }
                                item
                            }.orEmpty()

                            SearchSummary(
                                title = renderer.title?.runs?.firstOrNull()?.text ?: "Other",
                                items = parsedItems.distinctBy { it.id }
                            )
                        }

                        section.musicCarouselShelfRenderer != null -> {
                            val renderer = section.musicCarouselShelfRenderer
                            val parsedItems = renderer.contents.mapNotNull { content ->
                                try {
                                    content.musicTwoRowItemRenderer?.let { convertMusicTwoRowItem(it) }
                                } catch (e: Exception) { null }
                            }.orEmpty()

                            SearchSummary(
                                title = renderer.header?.musicCarouselShelfBasicHeaderRenderer?.title?.runs?.firstOrNull()?.text ?: "More",
                                items = parsedItems.distinctBy { it.id }
                            )
                        }
                        else -> null
                    }
                } catch (e: Exception) {
                    null
                }
            }.orEmpty().filter { it.items.isNotEmpty() }

        if (parsedSummaries.size <= 1) {

            val songsFallback = runCatching {
                search(query, SearchFilter.FILTER_SONG).getOrNull()?.items ?: emptyList()
            }.getOrDefault(emptyList())

            if (songsFallback.isNotEmpty()) {
                parsedSummaries = parsedSummaries + SearchSummary(title = "Songs", items = songsFallback.take(12))
            }

            val albumsFallback = runCatching {
                search(query, SearchFilter.FILTER_ALBUM).getOrNull()?.items ?: emptyList()
            }.getOrDefault(emptyList())

            if (albumsFallback.isNotEmpty()) {
                parsedSummaries = parsedSummaries + SearchSummary(title = "Albums", items = albumsFallback.take(12))
            }
        }

        SearchSummaryPage(summaries = parsedSummaries.replaceVideosWithMatchingSongs())
    }




    /**
     * A music video and its official audio track come back as two results. When both are present, keep only the
     * audio track, in the place the video had (so a video Top result becomes the song). Matching is by artists and
     * duration, because titles differ between the video and the track. Videos without a match stay.
     */
    private fun List<SearchSummary>.replaceVideosWithMatchingSongs(): List<SearchSummary> {
        val all = flatMap { it.items }.filterIsInstance<SongItem>()
        val songs = all.filter { !it.isVideo }

        fun SongItem.artistKey() = artists.map { it.name.trim().lowercase() }.filter { it.isNotEmpty() }.toSet()

        val replacement = all.filter { it.isVideo }.mapNotNull { video ->
            val duration = video.duration ?: return@mapNotNull null
            val key = video.artistKey().takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val song = songs.firstOrNull { candidate ->
                val candidateDuration = candidate.duration ?: return@firstOrNull false
                kotlin.math.abs(candidateDuration - duration) <= 2 && candidate.artistKey() == key
            } ?: return@mapNotNull null
            video.id to song
        }.toMap()

        if (replacement.isEmpty()) return this

        val replacedSongIds = replacement.values.mapTo(hashSetOf()) { it.id }
        val emitted = hashSetOf<String>()
        return mapNotNull { summary ->
            val items = summary.items.mapNotNull { item ->
                val target = (item as? SongItem)?.let { replacement[it.id] } ?: item
                if (target.id in replacedSongIds && !emitted.add(target.id)) null else target
            }
            summary.copy(items = items).takeIf { items.isNotEmpty() }
        }
    }

    // Only the Songs tab is audio-only. Everywhere else (All, suggestions) videos are returned like YouTube Music does,
    // and the "Hide video" setting is applied by the app.
    private fun YTItem.isAudioSearchResult(allowUnclassifiedSong: Boolean = false): Boolean {
        if (this !is SongItem) return true
        val type = endpoint?.watchEndpointMusicSupportedConfigs?.watchEndpointMusicConfig?.musicVideoType
        return type == MUSIC_VIDEO_TYPE_ATV || (type == null && allowUnclassifiedSong)
    }

    suspend fun search(query: String, filter: SearchFilter): Result<SearchResult> = runCatching {
        val response = innerTube.search(WEB_REMIX, query, filter.value).body<SearchResponse>()
        SearchResult(
            items = response.contents?.tabbedSearchResultsRenderer?.tabs?.firstOrNull()
                ?.tabRenderer?.content?.sectionListRenderer?.contents?.lastOrNull()
                ?.musicShelfRenderer?.contents?.getItems()?.mapNotNull {
                    SearchPage.toYTItem(it)
                }.orEmpty().filter { filter != SearchFilter.FILTER_SONG || it.isAudioSearchResult(allowUnclassifiedSong = true) },
            continuation = response.contents?.tabbedSearchResultsRenderer?.tabs?.firstOrNull()
                ?.tabRenderer?.content?.sectionListRenderer?.contents?.lastOrNull()
                ?.musicShelfRenderer?.continuations?.getContinuation()
        )
    }

    suspend fun searchContinuation(continuation: String, filter: SearchFilter): Result<SearchResult> = runCatching {
        val response = innerTube.search(WEB_REMIX, continuation = continuation).body<SearchResponse>()
        val items = response.continuationContents?.musicShelfContinuation?.contents
            ?.mapNotNull {
                SearchPage.toYTItem(it.musicResponsiveListItemRenderer)
            } ?: emptyList()
        SearchResult(
            items = items.filter { filter != SearchFilter.FILTER_SONG || it.isAudioSearchResult(allowUnclassifiedSong = true) },
            continuation = response.continuationContents?.musicShelfContinuation?.continuations?.getContinuation()
                ?.takeUnless { it == continuation }
        )
    }

    suspend fun album(browseId: String, withSongs: Boolean = true): Result<AlbumPage> = runCatching {
        val response = cachedBrowse(WEB_REMIX, browseId)
        val contents = response.contents ?: throw IllegalStateException("Missing browse contents for $browseId")
        val twoColumn = contents.twoColumnBrowseResultsRenderer
            ?: throw IllegalStateException("Missing twoColumnBrowseResultsRenderer for $browseId")
        val tabs = twoColumn.tabs ?: throw IllegalStateException("Missing tabs for $browseId")
        val header = tabs.firstOrNull()
            ?.tabRenderer
            ?.content
            ?.sectionListRenderer
            ?.contents
            ?.firstOrNull()
            ?.musicResponsiveHeaderRenderer
            ?: throw IllegalStateException("Missing album header for $browseId")
        val playlistId = response.microformat?.microformatDataRenderer?.urlCanonical?.substringAfterLast('=')!!
        val albumTitle = header.title.runs?.firstOrNull()?.text
            ?: throw IllegalStateException("Missing album title for $browseId")
        val albumArtists = (header.straplineTextOne ?: throw IllegalStateException("Missing album artists for $browseId"))
            .runs
            ?.oddElements()
            ?.map {
                Artist(
                    name = it.text,
                    id = it.navigationEndpoint?.browseEndpoint?.browseId
                )
            }
            ?: throw IllegalStateException("Missing album artists runs for $browseId")
        val albumYear = header.subtitle.runs?.lastOrNull()?.text?.toIntOrNull()
        val albumThumbnail = (header.thumbnail ?: throw IllegalStateException("Missing album thumbnail for $browseId"))
            .musicThumbnailRenderer
            ?.getThumbnailUrl()
            ?: throw IllegalStateException("Missing album thumbnail url for $browseId")
        AlbumPage(
            album = AlbumItem(
                browseId = browseId,
                playlistId = playlistId,
                title = albumTitle,
                artists = albumArtists,
                year = albumYear,
                thumbnail = albumThumbnail,
                explicit = false, // TODO: Extract explicit badge for albums from YouTube response
            ),
            songs = if (withSongs) albumSongs(playlistId, AlbumItem(
                browseId = browseId,
                playlistId = playlistId,
                title = albumTitle,
                artists = albumArtists,
                year = albumYear,
                thumbnail = albumThumbnail,
                explicit = false
            )).getOrThrow() else emptyList(),
            otherVersions = twoColumn.secondaryContents?.sectionListRenderer?.contents?.getOrNull(1)?.musicCarouselShelfRenderer?.contents
                ?.mapNotNull { it.musicTwoRowItemRenderer }
                ?.mapNotNull(NewReleaseAlbumPage::fromMusicTwoRowItemRenderer)
                .orEmpty()
        )
    }

    suspend fun albumSongs(playlistId: String, album: AlbumItem? = null): Result<List<SongItem>> = runCatching {
        var response = cachedBrowse(WEB_REMIX, "VL$playlistId")
        val songs = response.contents?.twoColumnBrowseResultsRenderer
            ?.secondaryContents?.sectionListRenderer
            ?.contents?.firstOrNull()
            ?.musicPlaylistShelfRenderer?.contents?.getItems()
            ?.mapNotNull {
                AlbumPage.getSong(it, album)
            }!!
            .toMutableList()
        var continuation = response.contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer
            .contents.firstOrNull()?.musicPlaylistShelfRenderer?.contents?.getContinuation()
        val seenContinuations = mutableSetOf<String>()
        var requestCount = 0
        val maxRequests = 50 // Prevent excessive API calls
        
        var consecutiveEmptyResponses = 0
        while (continuation != null && requestCount < maxRequests) {
            if (continuation in seenContinuations) {
                break
            }
            seenContinuations.add(continuation)
            requestCount++
            
            response = cachedBrowse(
                client = WEB_REMIX,
                continuation = continuation,
            )
            
            val newSongs = response.onResponseReceivedActions?.firstOrNull()?.appendContinuationItemsAction?.continuationItems?.getItems()?.mapNotNull {
                AlbumPage.getSong(it, album)
            }.orEmpty()
            
            if (newSongs.isEmpty()) {
                consecutiveEmptyResponses++
                if (consecutiveEmptyResponses >= 2) break
            } else {
                consecutiveEmptyResponses = 0
                songs += newSongs
            }
            
            continuation = response.continuationContents?.musicPlaylistShelfContinuation?.continuations?.getContinuation()
        }
        songs
    }

    suspend fun artist(browseId: String, maxAgeMs: Long = 0L): Result<ArtistPage> = runCatching {
        val response = cachedBrowse(WEB_REMIX, browseId, maxAgeMs = maxAgeMs)

        ArtistPage(
            artist = ArtistItem(
                id = browseId,
                title = response.header?.musicImmersiveHeaderRenderer?.title?.runs?.firstOrNull()?.text
                    ?: response.header?.musicVisualHeaderRenderer?.title?.runs?.firstOrNull()?.text
                    ?: response.header?.musicHeaderRenderer?.title?.runs?.firstOrNull()?.text!!,
                thumbnail = response.header?.musicImmersiveHeaderRenderer?.thumbnail?.musicThumbnailRenderer?.getThumbnailUrl()
                    ?: response.header?.musicVisualHeaderRenderer?.foregroundThumbnail?.musicThumbnailRenderer?.getThumbnailUrl()
                    ?: response.header?.musicDetailHeaderRenderer?.thumbnail?.musicThumbnailRenderer?.getThumbnailUrl(),
                channelId = response.header?.musicImmersiveHeaderRenderer?.subscriptionButton?.subscribeButtonRenderer?.channelId,
                playEndpoint = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
                    ?.tabRenderer?.content?.sectionListRenderer?.contents?.firstOrNull()?.musicShelfRenderer
                    ?.contents?.firstOrNull()?.musicResponsiveListItemRenderer?.overlay?.musicItemThumbnailOverlayRenderer
                    ?.content?.musicPlayButtonRenderer?.playNavigationEndpoint?.watchEndpoint,
                shuffleEndpoint = response.header?.musicImmersiveHeaderRenderer?.playButton?.buttonRenderer?.navigationEndpoint?.watchEndpoint
                    ?: response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()?.tabRenderer?.content?.sectionListRenderer
                        ?.contents?.firstOrNull()?.musicShelfRenderer?.contents?.firstOrNull()?.musicResponsiveListItemRenderer?.navigationEndpoint?.watchPlaylistEndpoint,
                radioEndpoint = response.header?.musicImmersiveHeaderRenderer?.startRadioButton?.buttonRenderer?.navigationEndpoint?.watchEndpoint
            ),
            sections = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
                ?.tabRenderer?.content?.sectionListRenderer?.contents
                ?.mapNotNull(ArtistPage::fromSectionListRendererContent)!!,
            description = response.header?.musicImmersiveHeaderRenderer?.description?.runs?.firstOrNull()?.text
        )
    }

    suspend fun artistItems(endpoint: BrowseEndpoint): Result<ArtistItemsPage> = runCatching {
        val response = cachedBrowse(WEB_REMIX, endpoint.browseId, endpoint.params)
        val gridRenderer = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
            ?.tabRenderer?.content?.sectionListRenderer?.contents?.firstOrNull()
            ?.gridRenderer
        if (gridRenderer != null) {
            ArtistItemsPage(
                title = gridRenderer.header?.gridHeaderRenderer?.title?.runs?.firstOrNull()?.text.orEmpty(),
                items = gridRenderer.items.mapNotNull {
                    it.musicTwoRowItemRenderer?.let { renderer ->
                        ArtistItemsPage.fromMusicTwoRowItemRenderer(renderer)
                    }
                },
                continuation = gridRenderer.continuations?.getContinuation()
            )
        } else {
            val musicPlaylistShelfRenderer = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
                ?.tabRenderer?.content?.sectionListRenderer?.contents?.firstOrNull()
                ?.musicPlaylistShelfRenderer
            ArtistItemsPage(
                title = response.header?.musicHeaderRenderer?.title?.runs?.firstOrNull()?.text!!,
                items = musicPlaylistShelfRenderer?.contents?.getItems()?.mapNotNull {
                        ArtistItemsPage.fromMusicResponsiveListItemRenderer(it)
                    } ?: emptyList(),
                continuation = musicPlaylistShelfRenderer?.contents?.getContinuation()
            )
        }
    }

    suspend fun artistItemsContinuation(continuation: String): Result<ArtistItemsContinuationPage> = runCatching {
        val response = cachedBrowse(WEB_REMIX, continuation = continuation)

        when {
            response.continuationContents?.gridContinuation != null -> {
                val gridContinuation = response.continuationContents.gridContinuation
                val items = gridContinuation.items.mapNotNull {
                    it.musicTwoRowItemRenderer?.let { renderer ->
                        ArtistItemsPage.fromMusicTwoRowItemRenderer(renderer)
                    }
                }
                ArtistItemsContinuationPage(
                    items = items,
                    continuation = if (items.isEmpty()) null else gridContinuation.continuations?.getContinuation()
                )
            }

            response.continuationContents?.musicPlaylistShelfContinuation != null -> {
                val musicPlaylistShelfContinuation = response.continuationContents.musicPlaylistShelfContinuation
                val items = musicPlaylistShelfContinuation.contents.getItems().mapNotNull {
                    ArtistItemsPage.fromMusicResponsiveListItemRenderer(it)
                }
                ArtistItemsContinuationPage(
                    items = items,
                    continuation = if (items.isEmpty()) null else musicPlaylistShelfContinuation.continuations?.getContinuation()
                )
            }

            else -> {
                val continuationItems = response.onResponseReceivedActions?.firstOrNull()
                    ?.appendContinuationItemsAction?.continuationItems
                val items = continuationItems?.getItems()?.mapNotNull {
                    ArtistItemsPage.fromMusicResponsiveListItemRenderer(it)
                } ?: emptyList()
                ArtistItemsContinuationPage(
                    items = items,
                    continuation = if (items.isEmpty()) null else continuationItems?.getContinuation()
                )
            }
        }
    }

    suspend fun player(
        videoId: String,
        playlistId: String? = null,
        client: YouTubeClient,
        signatureTimestamp: Int? = null,
        poToken: String? = null
    ): Result<PlayerResponse> = runCatching {

        var resolvedPoToken = authState.resolvePlayerPoToken(client, explicitPoToken = poToken)

        if (resolvedPoToken == null && PlaybackAuthState.needsServiceIntegrity(client)) {
              resolvedPoToken = com.nikhil.yt.innertube.utils.PoTokenGenerator.generateContentToken(
                identifier = authState.visitorData ?: "dummy_visitor_data_for_token",
                videoId = videoId
            )
            authState = authState.copy(poTokenPlayer = resolvedPoToken)
        }

        innerTube.player(client, videoId, playlistId, signatureTimestamp, resolvedPoToken).body<PlayerResponse>()
    }

    suspend fun playlist(playlistId: String): Result<PlaylistPage> = runCatching {
        val response = cachedBrowse(
            client = WEB_REMIX,
            browseId = "VL$playlistId",
            setLogin = true
        )
        val base = response.contents?.twoColumnBrowseResultsRenderer?.tabs?.firstOrNull()?.tabRenderer?.content?.sectionListRenderer?.contents?.firstOrNull()
        val header = base?.musicResponsiveHeaderRenderer ?: base?.musicEditablePlaylistDetailHeaderRenderer?.header?.musicResponsiveHeaderRenderer
        if (header == null) throw IllegalStateException("PLAYLIST_PRIVATE")

        val title = header.title.runs?.firstOrNull()?.text ?: throw IllegalStateException("PLAYLIST_PRIVATE")

        val rawThumbnail = header.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails?.lastOrNull()?.url?.toHighResThumbnail()
            ?: throw IllegalStateException("PLAYLIST_PRIVATE")

        val thumbnail = rawThumbnail.toHighResThumbnail()


        val editable = base?.musicEditablePlaylistDetailHeaderRenderer != null

        PlaylistPage(
            playlist = PlaylistItem(
                id = playlistId,
                title = title,
                author = header.straplineTextOne?.runs?.firstOrNull()?.let {
                    Artist(
                        name = it.text,
                        id = it.navigationEndpoint?.browseEndpoint?.browseId
                    )
                },
                songCountText = header.secondSubtitle?.runs?.firstOrNull()?.text,
                thumbnail = thumbnail,
                playEndpoint = null,
                shuffleEndpoint = header.buttons.lastOrNull()?.menuRenderer?.items?.firstOrNull()?.menuNavigationItemRenderer?.navigationEndpoint?.watchPlaylistEndpoint,
                radioEndpoint = header.buttons.getOrNull(2)?.menuRenderer?.items?.find {
                    it.menuNavigationItemRenderer?.icon?.iconType == "MIX"
                }?.menuNavigationItemRenderer?.navigationEndpoint?.watchPlaylistEndpoint,
                isEditable = editable
            ),
            songs = response.contents?.twoColumnBrowseResultsRenderer?.secondaryContents?.sectionListRenderer
                ?.contents?.firstOrNull()?.musicPlaylistShelfRenderer?.contents?.getItems()?.mapNotNull {
                    PlaylistPage.fromMusicResponsiveListItemRenderer(it)
                } ?: emptyList(),
            songsContinuation = response.contents?.twoColumnBrowseResultsRenderer?.secondaryContents?.sectionListRenderer
                ?.contents?.firstOrNull()?.musicPlaylistShelfRenderer?.contents?.getContinuation(),
            continuation = response.contents?.twoColumnBrowseResultsRenderer?.secondaryContents?.sectionListRenderer
                ?.continuations?.getContinuation()
        )
    }


    suspend fun playlistContinuation(continuation: String): Result<PlaylistContinuationPage> = runCatching {
        val response = cachedBrowse(
            client = WEB_REMIX,
            continuation = continuation,
            browseId = "",
            setLogin = true
        )

        val mainContents: List<MusicShelfRenderer.Content> = buildList {
            response.continuationContents?.sectionListContinuation?.contents
                .orEmpty()
                .forEach { sectionContent ->
                    addAll(sectionContent.musicPlaylistShelfRenderer?.contents.orEmpty())
                }
        }

        val appendedContents = response.onResponseReceivedActions
            ?.firstOrNull()
            ?.appendContinuationItemsAction
            ?.continuationItems
            .orEmpty()

        val allContents = mainContents + appendedContents

        val songs = allContents
            .mapNotNull(MusicShelfRenderer.Content::musicResponsiveListItemRenderer)
            .mapNotNull(PlaylistPage::fromMusicResponsiveListItemRenderer)

        val nextContinuation = if (songs.isEmpty()) null else {
            response.continuationContents
                ?.sectionListContinuation
                ?.continuations
                ?.getContinuation()
                ?: response.continuationContents
                    ?.musicPlaylistShelfContinuation
                    ?.continuations
                    ?.getContinuation()
                ?: response.continuationContents
                    ?.musicShelfContinuation
                    ?.continuations
                    ?.getContinuation()
                ?: response.onResponseReceivedActions
                    ?.firstOrNull()
                    ?.appendContinuationItemsAction
                    ?.continuationItems
                    ?.getContinuation()
        }

        PlaylistContinuationPage(
            songs = songs,
            continuation = nextContinuation
        )
    }


    /** Connectivity is supplied by the Android app; JVM callers retain network behavior. */
    var networkAvailable: () -> Boolean = { true }
    private val offlineMutex = kotlinx.coroutines.sync.Mutex()
    private fun offlineIdentity(): String = java.security.MessageDigest.getInstance("SHA-256")
        .digest("${innerTube.cookie.orEmpty()}|${innerTube.dataSyncId.orEmpty()}|${innerTube.locale}".toByteArray())
        .joinToString("") { "%02x".format(it) }

    private fun offlineDirectory(): File? = homeCacheDir?.resolve("pages_${offlineIdentity()}")?.also { it.mkdirs() }

    private suspend fun cachedBrowse(
        client: YouTubeClient,
        browseId: String? = null,
        params: String? = null,
        continuation: String? = null,
        setLogin: Boolean = false,
        // Above 0: a saved page younger than this is used and the network is not asked at all.
        maxAgeMs: Long = 0L,
    ): BrowseResponse = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
        val key = java.security.MessageDigest.getInstance("SHA-256")
            .digest(homeCacheJson.encodeToString(listOf(client.clientId.toString(), browseId, params, continuation, setLogin.toString())).toByteArray())
            .joinToString("") { "%02x".format(it) }
        val file = offlineDirectory()?.resolve("$key.json")
        if (!networkAvailable()) {
            return@withContext file?.takeIf { it.isFile }?.let {
                homeCacheJson.decodeFromString<BrowseResponse>(it.readText())
            } ?: throw java.io.IOException("This page has not been saved for offline use")
        }
        if (file != null && file.isFile && isFresh(file.lastModified(), System.currentTimeMillis(), maxAgeMs)) {
            runCatching { homeCacheJson.decodeFromString<BrowseResponse>(file.readText()) }
                .getOrNull()?.let { return@withContext it }
        }
        try {
            val text = innerTube.browse(client, browseId, params, continuation, setLogin).bodyAsText()
            val response = homeCacheJson.decodeFromString<BrowseResponse>(text)
            if (file != null) runCatching {
                val tmp = File.createTempFile("page", ".tmp", file.parentFile)
                tmp.writeText(text)
                java.nio.file.Files.move(tmp.toPath(), file.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
                val pages = file.parentFile.listFiles()?.filter { it.name != "pending.json" && it.name != "rejected.json" && it.extension == "json" }.orEmpty()
                var bytes = pages.sumOf { it.length() }
                for (old in pages.sortedBy { it.lastModified() }) {
                    if (bytes <= 64L * 1024 * 1024) break
                    val size = old.length()
                    if (old.delete()) bytes -= size
                }
            }
            response
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            // Online but the request failed (weak signal, timeout, server error): show the saved page if there is one.
            val saved = if (e is java.io.IOException || e is io.ktor.client.plugins.ServerResponseException) {
                file?.takeIf { it.isFile }?.let {
                    runCatching { homeCacheJson.decodeFromString<BrowseResponse>(it.readText()) }.getOrNull()
                }
            } else null
            saved ?: throw e
        }
    }

    private suspend fun pendingMutation(command: List<String>, send: suspend () -> Unit) = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
        offlineMutex.lock()
        try {
            var queueIt = !networkAvailable()
            if (!queueIt) {
                try {
                    flushPendingMutationsLocked()
                } catch (e: kotlinx.coroutines.CancellationException) {
                    throw e
                } catch (_: Exception) {
                }
                // Older edits that could not be sent yet stay first, so the new one waits behind them.
                queueIt = pendingFile()?.let { it.isFile && it.length() > 2 } == true
            }
            if (queueIt) {
                val file = offlineDirectory()?.resolve("pending.json") ?: throw java.io.IOException("Offline storage unavailable")
                val pending = if (file.exists()) homeCacheJson.decodeFromString<List<List<String>>>(file.readText()) else emptyList()
                writePending(file, pending + listOf(command))
            } else {
                send()
            }
        } finally { offlineMutex.unlock() }
    }

    private fun writePending(file: File, commands: List<List<String>>) {
        val tmp = File(file.parentFile, "pending.tmp")
        tmp.writeText(homeCacheJson.encodeToString(commands))
        java.nio.file.Files.move(tmp.toPath(), file.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
    }

    private fun pendingFile(): File? =
        homeCacheDir?.resolve("pages_${offlineIdentity()}")?.resolve("pending.json")

    suspend fun flushPendingMutations() = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
        // Nothing waiting: return without taking the lock, so calling this often costs almost nothing.
        if (pendingFile()?.isFile != true) return@withContext
        offlineMutex.lock()
        try { flushPendingMutationsLocked() } finally { offlineMutex.unlock() }
    }

    // Network trouble, server trouble or an expired login: the edit is still valid, so try it again later.
    private fun shouldRetryLater(e: Throwable): Boolean = when (e) {
        is java.io.IOException -> true
        is io.ktor.client.plugins.ServerResponseException -> true
        is io.ktor.client.plugins.ClientRequestException -> e.response.status.value in intArrayOf(401, 403, 408, 429)
        else -> false
    }

    // An edit the server refuses for good (for example the song was deleted) is moved here,
    // so it does not block the edits behind it.
    private fun saveRejectedMutation(dir: File, command: List<String>) {
        runCatching {
            val file = File(dir, "rejected.json")
            val old = if (file.exists()) homeCacheJson.decodeFromString<List<List<String>>>(file.readText()) else emptyList()
            file.writeText(homeCacheJson.encodeToString((old + listOf(command)).takeLast(50)))
        }
    }

    private suspend fun flushPendingMutationsLocked() {
        val identity = offlineIdentity()
        val file = offlineDirectory()?.resolve("pending.json") ?: return
        if (!file.exists()) return
        val pending = homeCacheJson.decodeFromString<List<List<String>>>(file.readText()).toMutableList()
        while (pending.isNotEmpty() && networkAvailable() && identity == offlineIdentity()) {
            val c = pending.first()
            try {
                when (c[0]) {
                    "likeVideo" -> if (c[2].toBoolean()) innerTube.likeVideo(WEB_REMIX, c[1]) else innerTube.unlikeVideo(WEB_REMIX, c[1])
                    "likePlaylist" -> if (c[2].toBoolean()) innerTube.likePlaylist(WEB_REMIX, c[1]) else innerTube.unlikePlaylist(WEB_REMIX, c[1])
                    "renamePlaylist" -> innerTube.renamePlaylist(WEB_REMIX, c[1], c[2])
                    "addToPlaylist" -> innerTube.addToPlaylist(WEB_REMIX, c[1], c[2])
                    "removeFromPlaylist" -> innerTube.removeFromPlaylist(WEB_REMIX, c[1], c[2], c[3])
                    "moveSongPlaylist" -> innerTube.moveSongPlaylist(WEB_REMIX, c[1], c[2], c[3].ifEmpty { null })
                    else -> throw IllegalArgumentException("Unsupported pending operation")
                }
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Exception) {
                if (shouldRetryLater(e)) return
                saveRejectedMutation(file.parentFile, c)
            }
            pending.removeAt(0)
            writePending(file, pending)
        }
    }

    // Folder for the saved Home feed. Set by the app at startup. Null means no disk cache.
    @Volatile
    var homeCacheDir: File? = null

    private val homeCacheJson = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
        encodeDefaults = true
    }

    // One file per account and language, so another account never sees the old feed.
    private fun homeCacheFile(): File? {
        val dir = homeCacheDir ?: return null
        val key = "${innerTube.dataSyncId.orEmpty()}|${innerTube.locale.gl}|${innerTube.locale.hl}".hashCode()
        return File(dir, "home_$key.json")
    }

    /** Last saved Home feed and the time it was saved, or null if there is none. */
    suspend fun cachedHome(): Pair<HomePage, Long>? = runCatching {
        val file = homeCacheFile()?.takeIf { it.exists() } ?: return@runCatching null
        val response = homeCacheJson.decodeFromString<BrowseResponse>(file.readText())
        val page = parseHomeResponse(response)
        if (page.sections.isEmpty()) null else page to file.lastModified()
    }.getOrNull()

    private fun saveHomeCache(text: String) {
        try {
            val file = homeCacheFile() ?: return
            file.parentFile?.mkdirs()
            val temp = File(file.parentFile, file.name + ".tmp")
            temp.writeText(text)
            if (!temp.renameTo(file)) {
                file.writeText(text)
                temp.delete()
            }
        } catch (_: Exception) {
        }
    }

    private fun parseHomeResponse(response: BrowseResponse): HomePage {
        val sectionListRender = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
            ?.tabRenderer?.content?.sectionListRenderer
            ?: response.contents?.sectionListRenderer

        val continuation = sectionListRender?.continuations?.getContinuation()
            ?: response.continuationContents?.sectionListContinuation?.continuations?.getContinuation()

        val rawSections = sectionListRender?.contents
            ?: response.continuationContents?.sectionListContinuation?.contents

        val sections = rawSections.orEmpty()
            .mapNotNull { it.musicCarouselShelfRenderer }
            .mapNotNull {
                HomePage.Section.fromMusicCarouselShelfRenderer(it)
            }.toMutableList()
        val chips = sectionListRender?.header?.chipCloudRenderer?.chips?.mapNotNull { HomePage.Chip.fromChipCloudChipRenderer(it) }
        return HomePage(chips, sections, continuation)
    }

    suspend fun home(continuation: String? = null, params: String? = null): Result<HomePage> = runCatching {
        if (continuation != null) {
            return@runCatching homeContinuation(continuation).getOrThrow()
        }

        val text = innerTube.browse(WEB_REMIX, browseId = "FEmusic_home", params = params, setLogin = true).bodyAsText()
        val page = parseHomeResponse(homeCacheJson.decodeFromString<BrowseResponse>(text))
        // Only the plain Home feed is saved (not a mood chip) and only when it has content.
        if (params == null && page.sections.isNotEmpty()) saveHomeCache(text)
        page
    }

    private suspend fun homeContinuation(continuation: String): Result<HomePage> = runCatching {
        val response =
            innerTube.browse(WEB_REMIX, continuation = continuation).body<BrowseResponse>()
        val sections = response.continuationContents?.sectionListContinuation?.contents
            ?.mapNotNull { it.musicCarouselShelfRenderer }
            ?.mapNotNull {
                HomePage.Section.fromMusicCarouselShelfRenderer(it)
            }.orEmpty()
        val nextContinuation = if (sections.isEmpty()) null else {
            response.continuationContents?.sectionListContinuation?.continuations?.getContinuation()
        }
        HomePage(
            chips = null,
            sections = sections,
            continuation = nextContinuation
        )
    }

    suspend fun explore(maxAgeMs: Long = 0L): Result<ExplorePage> = runCatching {
        val response = cachedBrowse(WEB_REMIX, browseId = "FEmusic_explore", maxAgeMs = maxAgeMs)
        ExplorePage(
            newReleaseAlbums = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()?.tabRenderer?.content?.sectionListRenderer?.contents?.find {
                it.musicCarouselShelfRenderer?.header?.musicCarouselShelfBasicHeaderRenderer?.moreContentButton?.buttonRenderer?.navigationEndpoint?.browseEndpoint?.browseId == "FEmusic_new_releases_albums"
            }?.musicCarouselShelfRenderer?.contents
                ?.mapNotNull { it.musicTwoRowItemRenderer }
                ?.mapNotNull(NewReleaseAlbumPage::fromMusicTwoRowItemRenderer).orEmpty(),
            moodAndGenres = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()?.tabRenderer?.content?.sectionListRenderer?.contents?.find {
                it.musicCarouselShelfRenderer?.header?.musicCarouselShelfBasicHeaderRenderer?.moreContentButton?.buttonRenderer?.navigationEndpoint?.browseEndpoint?.browseId == "FEmusic_moods_and_genres"
            }?.musicCarouselShelfRenderer?.contents
                ?.mapNotNull { it.musicNavigationButtonRenderer }
                ?.mapNotNull(MoodAndGenres.Companion::fromMusicNavigationButtonRenderer)
                .orEmpty()
        )
    }

    suspend fun newReleaseAlbums(): Result<List<AlbumItem>> = runCatching {
        val response = cachedBrowse(WEB_REMIX, browseId = "FEmusic_new_releases_albums")
        val contents =
            response.contents
                ?.singleColumnBrowseResultsRenderer
                ?.tabs
                ?.firstOrNull()
                ?.tabRenderer
                ?.content
                ?.sectionListRenderer
                ?.contents
                .orEmpty()

        contents
            .asSequence()
            .flatMap { content ->
                when {
                    content.gridRenderer?.items != null -> {
                        content.gridRenderer.items
                            .asSequence()
                            .mapNotNull { it.musicTwoRowItemRenderer }
                            .mapNotNull(NewReleaseAlbumPage::fromMusicTwoRowItemRenderer)
                    }

                    content.musicCarouselShelfRenderer?.contents != null -> {
                        content.musicCarouselShelfRenderer.contents
                            .asSequence()
                            .mapNotNull { it.musicTwoRowItemRenderer }
                            .mapNotNull(NewReleaseAlbumPage::fromMusicTwoRowItemRenderer)
                    }

                    else -> emptySequence()
                }
            }
            .toList()
    }

    suspend fun moodAndGenres(): Result<List<MoodAndGenres>> = runCatching {
        val response = cachedBrowse(WEB_REMIX, browseId = "FEmusic_moods_and_genres")
        val sectionListRender = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()?.tabRenderer?.content?.sectionListRenderer
            ?: response.contents?.sectionListRenderer
        sectionListRender?.contents.orEmpty()
            .mapNotNull(MoodAndGenres.Companion::fromSectionListRendererContent)
    }

    suspend fun browse(browseId: String, params: String?): Result<BrowseResult> = runCatching {
        val response = cachedBrowse(WEB_REMIX, browseId = browseId, params = params)
        BrowseResult(
            title = response.header?.musicHeaderRenderer?.title?.runs?.firstOrNull()?.text,
            items = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()?.tabRenderer?.content?.sectionListRenderer?.contents?.mapNotNull { content ->
                when {
                    content.gridRenderer != null -> {
                        BrowseResult.Item(
                            title = content.gridRenderer.header?.gridHeaderRenderer?.title?.runs?.firstOrNull()?.text,
                            items = content.gridRenderer.items
                                .mapNotNull(GridRenderer.Item::musicTwoRowItemRenderer)
                                .mapNotNull(RelatedPage.Companion::fromMusicTwoRowItemRenderer)
                        )
                    }

                    content.musicCarouselShelfRenderer != null -> {
                        BrowseResult.Item(
                            title = content.musicCarouselShelfRenderer.header?.musicCarouselShelfBasicHeaderRenderer?.title?.runs?.firstOrNull()?.text,
                            items = content.musicCarouselShelfRenderer.contents
                                .mapNotNull(MusicCarouselShelfRenderer.Content::musicTwoRowItemRenderer)
                                .mapNotNull(RelatedPage.Companion::fromMusicTwoRowItemRenderer)
                        )
                    }

                    else -> null
                }
            }.orEmpty()
        )
    }

    suspend fun library(browseId: String, tabIndex: Int = 0) = runCatching {
        val response = cachedBrowse(
            client = WEB_REMIX,
            browseId = browseId,
            setLogin = true
        )

        val tabs = response.contents?.singleColumnBrowseResultsRenderer?.tabs

        val contents = if (tabs != null && tabIndex >= 0 && tabIndex < tabs.size) {
            tabs[tabIndex].tabRenderer.content?.sectionListRenderer?.contents?.firstOrNull()
        } else {
            null
        }

        when {
            contents?.gridRenderer != null -> {
                LibraryPage(
                    items = contents.gridRenderer.items.orEmpty()
                        .mapNotNull(GridRenderer.Item::musicTwoRowItemRenderer)
                        .mapNotNull { LibraryPage.fromMusicTwoRowItemRenderer(it) },
                    continuation = contents.gridRenderer.continuations?.getContinuation()
                )
            }

            contents?.musicShelfRenderer?.contents != null -> {
                LibraryPage(
                    items = contents.musicShelfRenderer.contents
                        .mapNotNull(MusicShelfRenderer.Content::musicResponsiveListItemRenderer)
                        .mapNotNull { LibraryPage.fromMusicResponsiveListItemRenderer(it) },
                    continuation = contents.musicShelfRenderer.continuations?.getContinuation()
                )
            }

            else -> {
                LibraryPage(
                    items = emptyList(),
                    continuation = null
                )
            }
        }
    }

    suspend fun libraryContinuation(continuation: String) = runCatching {
        val response = cachedBrowse(
            client = WEB_REMIX,
            continuation = continuation,
            setLogin = true
        )

        val contents = response.continuationContents

        when {
            contents?.gridContinuation != null -> {
                val items = contents.gridContinuation.items
                    .mapNotNull(GridRenderer.Item::musicTwoRowItemRenderer)
                    .mapNotNull { LibraryPage.fromMusicTwoRowItemRenderer(it) }
                LibraryContinuationPage(
                    items = items,
                    continuation = if (items.isEmpty()) null else contents.gridContinuation.continuations?.getContinuation()
                )
            }

            contents?.musicShelfContinuation?.contents != null -> {
                val items = contents.musicShelfContinuation.contents
                    .mapNotNull(MusicShelfRenderer.Content::musicResponsiveListItemRenderer)
                    .mapNotNull { LibraryPage.fromMusicResponsiveListItemRenderer(it) }
                LibraryContinuationPage(
                    items = items,
                    continuation = if (items.isEmpty()) null else contents.musicShelfContinuation.continuations?.getContinuation()
                )
            }

            else -> {
                LibraryContinuationPage(
                    items = emptyList(),
                    continuation = null
                )
            }
        }
    }

    suspend fun libraryRecentActivity(): Result<LibraryPage> = runCatching {
        val continuation = LibraryFilter.FILTER_RECENT_ACTIVITY.value

        val response = cachedBrowse(
            client = WEB_REMIX,
            continuation = continuation,
            setLogin = true
        )

        val gridItems = response.continuationContents?.sectionListContinuation?.contents?.firstOrNull()
            ?.gridRenderer?.items
        
        if (gridItems == null) {
            return@runCatching LibraryPage(
                items = emptyList(),
                continuation = null
            )
        }
        
        val items = gridItems.mapNotNull {
            it.musicTwoRowItemRenderer?.let { renderer ->
                LibraryPage.fromMusicTwoRowItemRenderer(renderer)
            }
        }.toMutableList()

        /*
         * We need to fetch the artist page when accessing the library because it allows to have
         * a proper playEndpoint, which is needed to correctly report the playing indicator in
         * the home page.
         *
         * Despite this, we need to use the old thumbnail because it's the proper format for a
         * square picture, which is what we need.
         */
        items.forEachIndexed { index, item ->
            if (item is ArtistItem) {
                artist(item.id).getOrNull()?.artist?.let { fetchedArtist ->
                    items[index] = fetchedArtist.copy(thumbnail = item.thumbnail)
                }
            }
        }

        LibraryPage(
            items = items,
            continuation = null
        )
    }

    suspend fun getChartsPage(continuation: String? = null, maxAgeMs: Long = 0L): Result<ChartsPage> = runCatching {
        val response = cachedBrowse(
            client = WEB_REMIX,
            browseId = "FEmusic_charts",
            params = "ggMGCgQIgAQ%3D",
            continuation = continuation,
            maxAgeMs = maxAgeMs,
        )

        val sections = mutableListOf<ChartsPage.ChartSection>()
    
        response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
            ?.tabRenderer?.content?.sectionListRenderer?.contents?.forEach { content ->
            
                content.musicCarouselShelfRenderer?.let { renderer ->
                    val title = renderer.header?.musicCarouselShelfBasicHeaderRenderer?.title?.runs?.firstOrNull()?.text
                        ?: return@forEach
                
                    val items = renderer.contents.mapNotNull { item ->
                        when {
                            item.musicResponsiveListItemRenderer != null ->
                                convertToChartItem(item.musicResponsiveListItemRenderer)
                            item.musicTwoRowItemRenderer != null -> 
                                convertMusicTwoRowItem(item.musicTwoRowItemRenderer)
                            else -> null
                        }
                    }.filterNotNull()
                
                    if (items.isNotEmpty()) {
                        sections.add(
                            ChartsPage.ChartSection(
                                title = title,
                                items = items,
                                chartType = determineChartType(title)
                            )
                        )
                    }
                }
            
                content.gridRenderer?.let { renderer ->
                    val title = renderer.header?.gridHeaderRenderer?.title?.runs?.firstOrNull()?.text
                        ?: return@let
                
                    val items = renderer.items.mapNotNull { item ->
                        item.musicTwoRowItemRenderer?.let { renderer ->
                            convertMusicTwoRowItem(renderer)
                        }
                    }.filterNotNull()
                
                    if (items.isNotEmpty()) {
                        sections.add(
                            ChartsPage.ChartSection(
                                title = title,
                                items = items,
                                chartType = ChartsPage.ChartType.NEW_RELEASES
                            )
                        )
                    }
                }
            }

        ChartsPage(
            sections = sections,
            continuation = response.continuationContents?.sectionListContinuation?.continuations?.getContinuation()
        )
    }

    private fun determineChartType(title: String): ChartsPage.ChartType {
        return when {
            title.contains("Trending", ignoreCase = true) -> ChartsPage.ChartType.TRENDING
            title.contains("Top", ignoreCase = true) -> ChartsPage.ChartType.TOP
            else -> ChartsPage.ChartType.GENRE
        }
    }

    private fun convertToChartItem(renderer: MusicResponsiveListItemRenderer): YTItem? {
        return try {
            when {
                renderer.flexColumns.size >= 3 && renderer.playlistItemData?.videoId != null -> {
                    val firstColumn = renderer.flexColumns.getOrNull(0)
                        ?.musicResponsiveListItemFlexColumnRenderer
                        ?.text ?: return null
                
                    val secondColumn = renderer.flexColumns.getOrNull(1)
                        ?.musicResponsiveListItemFlexColumnRenderer
                        ?.text ?: return null

                    val titleRun = firstColumn.runs?.firstOrNull() ?: return null
                    val title = titleRun.text.takeIf { it.isNotBlank() } ?: return null

                    val artists = secondColumn.runs?.mapNotNull { run ->
                        run.text.takeIf { it.isNotBlank() }?.let { name ->
                            Artist(
                                name = name,
                                id = run.navigationEndpoint?.browseEndpoint?.browseId
                            )
                        }
                    } ?: emptyList()

                    val thirdColumn = renderer.flexColumns.getOrNull(2)
                        ?.musicResponsiveListItemFlexColumnRenderer
                        ?.text

                    SongItem(
                        id = renderer.playlistItemData.videoId,
                        title = title,
                        artists = artists,
                        thumbnail = renderer.thumbnail?.musicThumbnailRenderer?.getThumbnailUrl() ?: return null,
                        explicit = renderer.badges?.any { 
                            it.musicInlineBadgeRenderer?.icon?.iconType == "MUSIC_EXPLICIT_BADGE" 
                        } == true,
                        chartPosition = thirdColumn?.runs?.firstOrNull()?.text?.toIntOrNull(),
                        chartChange = thirdColumn?.runs?.getOrNull(1)?.text
                    )
                }
                else -> null
            }
        } catch (e: Exception) {
            println("Error converting chart item: ${e.message}\n${Json.encodeToString(renderer)}")
            null
        }
    }

    private fun convertMusicTwoRowItem(renderer: MusicTwoRowItemRenderer): YTItem? {
        return try {
            when {
                renderer.isSong -> {
                    val subtitle = renderer.subtitle?.runs ?: return null
                    SongItem(
                        id = renderer.navigationEndpoint.watchEndpoint?.videoId ?: return null,
                        endpoint = renderer.navigationEndpoint.watchEndpoint,
                        title = renderer.title.runs?.firstOrNull()?.text ?: return null,
                        artists = subtitle.mapNotNull {
                            it.navigationEndpoint?.browseEndpoint?.browseId?.let { id ->
                                Artist(name = it.text, id = id)
                            }
                        },
                        thumbnail = renderer.thumbnailRenderer.musicThumbnailRenderer?.getThumbnailUrl() ?: return null,
                        explicit = renderer.subtitleBadges?.any {
                            it.musicInlineBadgeRenderer?.icon?.iconType == "MUSIC_EXPLICIT_BADGE"
                        } == true
                    )
                }
                renderer.isAlbum -> {
                    AlbumItem(
                        browseId = renderer.navigationEndpoint.browseEndpoint?.browseId ?: return null,
                        playlistId = renderer.thumbnailOverlay?.musicItemThumbnailOverlayRenderer?.content
                            ?.musicPlayButtonRenderer?.playNavigationEndpoint
                            ?.watchPlaylistEndpoint?.playlistId ?: return null,
                        title = renderer.title.runs?.firstOrNull()?.text ?: return null,
                        artists = renderer.subtitle?.runs?.oddElements()?.drop(1)?.mapNotNull {
                            it.navigationEndpoint?.browseEndpoint?.browseId?.let { id ->
                                Artist(name = it.text, id = id)
                            }
                        },
                        year = renderer.subtitle?.runs?.lastOrNull()?.text?.toIntOrNull(),
                        thumbnail = renderer.thumbnailRenderer.musicThumbnailRenderer?.getThumbnailUrl() ?: return null,
                        explicit = renderer.subtitleBadges?.any {
                            it.musicInlineBadgeRenderer?.icon?.iconType == "MUSIC_EXPLICIT_BADGE"
                        } == true
                    )
                }
                else -> null
            }
        } catch (e: Exception) {
            println("Error converting two row item: ${e.message}\n${Json.encodeToString(renderer)}")
            null
        }
    }

    suspend fun musicHistory() = runCatching {
        val response = cachedBrowse(
            client = WEB_REMIX,
            browseId = "FEmusic_history",
            setLogin = true
        )

        HistoryPage(
            sections = response.contents?.singleColumnBrowseResultsRenderer?.tabs?.firstOrNull()
                ?.tabRenderer?.content?.sectionListRenderer?.contents
                ?.mapNotNull {
                    it.musicShelfRenderer?.let { musicShelfRenderer ->
                        HistoryPage.fromMusicShelfRenderer(musicShelfRenderer)
                    }
                }
        )
    }

    suspend fun likeVideo(videoId: String, like: Boolean) = runCatching {
        pendingMutation(listOf("likeVideo", videoId, like.toString())) {
        if (like)
            innerTube.likeVideo(WEB_REMIX, videoId)
        else
            innerTube.unlikeVideo(WEB_REMIX, videoId)
            Unit
        }
    }

    suspend fun likePlaylist(playlistId: String, like: Boolean) = runCatching {
        pendingMutation(listOf("likePlaylist", playlistId, like.toString())) {
        if (like)
            innerTube.likePlaylist(WEB_REMIX, playlistId)
        else
            innerTube.unlikePlaylist(WEB_REMIX, playlistId)
            Unit
        }
    }

    suspend fun subscribeChannel(channelId: String, subscribe: Boolean) = runCatching {
        if (subscribe)
            innerTube.subscribeChannel(WEB_REMIX, channelId)
        else
            innerTube.unsubscribeChannel(WEB_REMIX, channelId)
    }

    suspend fun getChannelId(browseId: String): String {
        artist(browseId).onSuccess {
            return it.artist.channelId ?: ""
        }
        return ""
    }

    suspend fun addToPlaylist(playlistId: String, videoId: String) = runCatching {
        pendingMutation(listOf("addToPlaylist", playlistId, videoId)) {
        innerTube.addToPlaylist(WEB_REMIX, playlistId, videoId)
            Unit
        }
    }

    suspend fun addPlaylistToPlaylist(playlistId: String, addPlaylistId: String) = runCatching {
        innerTube.addPlaylistToPlaylist(WEB_REMIX, playlistId, addPlaylistId)
    }

    suspend fun removeFromPlaylist(playlistId: String, videoId: String, setVideoId: String) = runCatching {
        pendingMutation(listOf("removeFromPlaylist", playlistId, videoId, setVideoId)) {
        innerTube.removeFromPlaylist(WEB_REMIX, playlistId, videoId, setVideoId)
            Unit
        }
    }

    suspend fun moveSongPlaylist(playlistId: String, setVideoId: String, successorSetVideoId: String?) = runCatching {
        pendingMutation(listOf("moveSongPlaylist", playlistId, setVideoId, successorSetVideoId.orEmpty())) {
        innerTube.moveSongPlaylist(WEB_REMIX, playlistId, setVideoId, successorSetVideoId)
            Unit
        }
    }

    suspend fun createPlaylist(title: String) = runCatching {
        innerTube.createPlaylist(WEB_REMIX, title).body<CreatePlaylistResponse>().playlistId
    }

    suspend fun renamePlaylist(playlistId: String, name: String) = runCatching {
        pendingMutation(listOf("renamePlaylist", playlistId, name)) {
        innerTube.renamePlaylist(WEB_REMIX, playlistId, name)
            Unit
        }
    }

    suspend fun deletePlaylist(playlistId: String) = runCatching {
        innerTube.deletePlaylist(WEB_REMIX, playlistId)
    }

    suspend fun registerPlayback(playlistId: String? = null, playbackTracking: String) = runCatching {
        val cpn = (1..16).map {
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"[kotlin.random.Random.Default.nextInt(0, 64)]
        }.joinToString("")

        val playbackUrl = playbackTracking.replace(
            "https://s.youtube.com",
            "https://music.youtube.com",
        )

        innerTube.registerPlayback(
            url = playbackUrl,
            playlistId = playlistId,
            cpn = cpn,
            poToken = authState.resolveGvsPoToken()
        )
    }


    suspend fun next(endpoint: WatchEndpoint, continuation: String? = null): Result<NextResult> = runCatching {
        val response = innerTube.next(
            WEB_REMIX,
            endpoint.videoId,
            endpoint.playlistId,
            endpoint.playlistSetVideoId,
            endpoint.index,
            endpoint.params,
            continuation).body<NextResponse>()
        val playlistPanelRenderer = response.continuationContents?.playlistPanelContinuation
            ?: response.contents.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer
                ?.watchNextTabbedResultsRenderer?.tabs?.get(0)?.tabRenderer?.content?.musicQueueRenderer
                ?.content?.playlistPanelRenderer!!
        val title = response.contents.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer
            ?.watchNextTabbedResultsRenderer?.tabs?.get(0)?.tabRenderer?.content?.musicQueueRenderer
            ?.header?.musicQueueHeaderRenderer?.subtitle?.runs?.firstOrNull()?.text
        val items = playlistPanelRenderer.contents.mapNotNull { content ->
            content.playlistPanelVideoRenderer
                ?.let(NextPage::fromPlaylistPanelVideoRenderer)
                ?.let { it to content.playlistPanelVideoRenderer.selected }
        }
        val songs = items.map { it.first }
        val currentIndex = items.indexOfFirst { it.second }.takeIf { it != -1 }

        // load automix items
        playlistPanelRenderer.contents.lastOrNull()?.automixPreviewVideoRenderer?.content?.automixPlaylistVideoRenderer?.navigationEndpoint?.watchPlaylistEndpoint?.let { watchPlaylistEndpoint ->
            return@runCatching next(watchPlaylistEndpoint).getOrThrow().let { result ->
                result.copy(
                    title = title,
                    items = songs + result.items,
                    lyricsEndpoint = response.contents.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs?.getOrNull(1)?.tabRenderer?.endpoint?.browseEndpoint,
                    relatedEndpoint = response.contents.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs?.getOrNull(2)?.tabRenderer?.endpoint?.browseEndpoint,
                    currentIndex = currentIndex,
                    endpoint = watchPlaylistEndpoint
                )
            }
        }
        NextResult(
            title = title,
            items = songs,
            currentIndex = currentIndex,
            lyricsEndpoint = response.contents.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs?.getOrNull(1)?.tabRenderer?.endpoint?.browseEndpoint,
            relatedEndpoint = response.contents.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs?.getOrNull(2)?.tabRenderer?.endpoint?.browseEndpoint,
            continuation = playlistPanelRenderer.continuations?.getContinuation(),
            endpoint = endpoint
        )
    }

    suspend fun lyrics(endpoint: BrowseEndpoint): Result<String?> = runCatching {
        val response = cachedBrowse(WEB_REMIX, endpoint.browseId, endpoint.params)
        response.contents?.sectionListRenderer?.contents?.firstOrNull()?.musicDescriptionShelfRenderer?.description?.runs?.firstOrNull()?.text
    }

    // How long a saved Home-style page may be reused without asking the network.
    const val FEED_MAX_AGE_MS = 6 * 60 * 60 * 1000L
    const val RELATED_MAX_AGE_MS = 24 * 60 * 60 * 1000L

    private val relatedIds = RelatedIdMemory()
    @Volatile private var relatedIdsLoaded = false
    private val relatedLock = kotlinx.coroutines.sync.Mutex()
    private val relatedInFlight = HashMap<String, kotlinx.coroutines.Deferred<Result<RelatedPage>>>()
    private val relatedScope = kotlinx.coroutines.CoroutineScope(
        kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.IO,
    )
    @Volatile private var relatedSaveJob: kotlinx.coroutines.Job? = null

    private fun relatedIdsFile(): File? = homeCacheDir?.resolve("related_endpoints.json")

    private fun loadRelatedIds() {
        if (relatedIdsLoaded) return
        val file = relatedIdsFile() ?: return
        synchronized(relatedIds) {
            if (relatedIdsLoaded) return
            runCatching {
                if (file.isFile) relatedIds.putAll(homeCacheJson.decodeFromString<Map<String, String>>(file.readText()))
            }
            relatedIdsLoaded = true
        }
    }

    // Saved a moment after the last change, so a burst of new songs writes the file once.
    private fun scheduleRelatedIdsSave() {
        relatedSaveJob?.cancel()
        relatedSaveJob = relatedScope.launch {
            kotlinx.coroutines.delay(2_000)
            val file = relatedIdsFile() ?: return@launch
            runCatching {
                file.parentFile?.mkdirs()
                val snapshot: Map<String, String> = relatedIds.snapshot()
                val tmp = File.createTempFile("related", ".tmp", file.parentFile)
                tmp.writeText(homeCacheJson.encodeToString(snapshot))
                java.nio.file.Files.move(tmp.toPath(), file.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
            }
        }
    }

    private suspend fun loadRelated(videoId: String, maxAgeMs: Long): Result<RelatedPage> {
        loadRelatedIds()
        relatedIds[videoId]?.let { remembered ->
            val page = related(BrowseEndpoint(browseId = remembered), maxAgeMs)
            val failure = page.exceptionOrNull()
            // No connection is not a reason to forget the page id. Anything else may mean it is out of date.
            if (failure == null || failure is java.io.IOException) return page
            relatedIds.remove(videoId)
        }
        return runCatching {
            val browseId = next(WatchEndpoint(videoId = videoId)).getOrThrow().relatedEndpoint?.browseId
                ?: error("No related page for $videoId")
            relatedIds.put(videoId, browseId)
            scheduleRelatedIdsSave()
            related(BrowseEndpoint(browseId = browseId), maxAgeMs).getOrThrow()
        }
    }

    /**
     * The related page of a song (songs, albums, artists, playlists), with the heavy `next` request
     * skipped for songs seen before and a saved page reused for [maxAgeMs].
     * Callers that ask for the same song at the same time share one request, and the request
     * is finished and saved even if a caller gives up waiting.
     */
    suspend fun relatedOfSong(videoId: String, maxAgeMs: Long = RELATED_MAX_AGE_MS): Result<RelatedPage> {
        // The request runs in its own scope, so the caller's network origin tag is passed along for NetTrace.
        val origin: kotlin.coroutines.CoroutineContext =
            kotlin.coroutines.coroutineContext[com.nikhil.yt.innertube.net.NetOrigin] ?: kotlin.coroutines.EmptyCoroutineContext
        val request = relatedLock.withLock {
            relatedInFlight.getOrPut(videoId) {
                relatedScope.async(origin) {
                    try {
                        loadRelated(videoId, maxAgeMs)
                    } finally {
                        relatedLock.withLock { relatedInFlight.remove(videoId) }
                    }
                }
            }
        }
        return request.await()
    }

    suspend fun related(endpoint: BrowseEndpoint, maxAgeMs: Long = 0L): Result<RelatedPage> = runCatching {
        val response = cachedBrowse(WEB_REMIX, endpoint.browseId, maxAgeMs = maxAgeMs)
        val songs = mutableListOf<SongItem>()
        val albums = mutableListOf<AlbumItem>()
        val artists = mutableListOf<ArtistItem>()
        val playlists = mutableListOf<PlaylistItem>()
        response.contents?.sectionListRenderer?.contents?.forEach { sectionContent ->
            sectionContent.musicCarouselShelfRenderer?.contents?.forEach { content ->
                when (val item = content.musicResponsiveListItemRenderer?.let(RelatedPage.Companion::fromMusicResponsiveListItemRenderer)
                    ?: content.musicTwoRowItemRenderer?.let(RelatedPage.Companion::fromMusicTwoRowItemRenderer)) {
                    is SongItem -> if (content.musicResponsiveListItemRenderer?.overlay
                            ?.musicItemThumbnailOverlayRenderer?.content
                            ?.musicPlayButtonRenderer?.playNavigationEndpoint
                            ?.watchEndpoint?.watchEndpointMusicSupportedConfigs
                            ?.watchEndpointMusicConfig?.musicVideoType == MUSIC_VIDEO_TYPE_ATV
                    ) songs.add(item)

                    is AlbumItem -> albums.add(item)
                    is ArtistItem -> artists.add(item)
                    is PlaylistItem -> playlists.add(item)
                    null -> {}
                }
            }
        }
        RelatedPage(songs, albums, artists, playlists)
    }

    suspend fun queue(videoIds: List<String>? = null, playlistId: String? = null): Result<List<SongItem>> = runCatching {
        if (videoIds != null) {
            assert(videoIds.size <= MAX_GET_QUEUE_SIZE) // Max video limit
        }
        innerTube.getQueue(WEB_REMIX, videoIds, playlistId).body<GetQueueResponse>().queueDatas
            .mapNotNull {
                it.content.playlistPanelVideoRenderer?.let { renderer ->
                    NextPage.fromPlaylistPanelVideoRenderer(renderer)
                }
            }
    }

    suspend fun transcript(videoId: String): Result<String> = runCatching {
        val response = innerTube.getTranscript(WEB, videoId).body<GetTranscriptResponse>()
        response.actions?.firstOrNull()?.updateEngagementPanelAction?.content?.transcriptRenderer?.body?.transcriptBodyRenderer?.cueGroups?.joinToString(separator = "\n") { group ->
            val time = group.transcriptCueGroupRenderer.cues[0].transcriptCueRenderer.startOffsetMs
            val text = group.transcriptCueGroupRenderer.cues[0].transcriptCueRenderer.cue.simpleText
                .trim('♪')
                .trim(' ')
            "[%02d:%02d.%03d]$text".format(time / 60000, (time / 1000) % 60, time % 1000)
        }!!
    }

    suspend fun visitorData(): Result<String> = runCatching {
        Json.parseToJsonElement(innerTube.getSwJsData().bodyAsText().substring(5))
            .jsonArray[0]
            .jsonArray[2]
            .jsonArray.first {
                (it as? JsonPrimitive)?.contentOrNull?.let { candidate ->
                    VISITOR_DATA_REGEX.containsMatchIn(candidate)
                } ?: false
            }
            .jsonPrimitive.content
    }

    suspend fun accountInfo(): Result<AccountInfo> = runCatching {
        val response = innerTube.accountMenu(WEB_REMIX).body<AccountMenuResponse>()
        val accountInfo = response.actions.firstOrNull()
            ?.openPopupAction?.popup?.multiPageMenuRenderer
            ?.header?.activeAccountHeaderRenderer
            ?.toAccountInfo()
        accountInfo ?: throw IllegalStateException("Failed to get account info - user may not be logged in")
    }

    suspend fun getMediaInfo(videoId: String): Result<MediaInfo> = runCatching {
        return innerTube.getMediaInfo(videoId)
    }

    @JvmInline
    value class SearchFilter(val value: String) {
        companion object {
            val FILTER_SONG = SearchFilter("EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D")
            val FILTER_VIDEO = SearchFilter("EgWKAQIQAWoKEAkQChAFEAMQBA%3D%3D")
            val FILTER_ALBUM = SearchFilter("EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D")
            val FILTER_ARTIST = SearchFilter("EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D")
            val FILTER_FEATURED_PLAYLIST = SearchFilter("EgeKAQQoADgBagwQDhAKEAMQBRAJEAQ%3D")
            val FILTER_COMMUNITY_PLAYLIST = SearchFilter("EgeKAQQoAEABagoQAxAEEAoQCRAF")
        }
    }

    @JvmInline
    value class LibraryFilter(val value: String) {
        companion object {
            val FILTER_RECENT_ACTIVITY = LibraryFilter("4qmFsgIrEhdGRW11c2ljX2xpYnJhcnlfbGFuZGluZxoQZ2dNR0tnUUlCaEFCb0FZQg%3D%3D")
            val FILTER_RECENTLY_PLAYED = LibraryFilter("4qmFsgIrEhdGRW11c2ljX2xpYnJhcnlfbGFuZGluZxoQZ2dNR0tnUUlCUkFCb0FZQg%3D%3D")
            val FILTER_PLAYLISTS_ALPHABETICAL = LibraryFilter("4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBUkFBb0FZQg%3D%3D")
            val FILTER_PLAYLISTS_RECENTLY_SAVED = LibraryFilter("4qmFsgIrEhdGRW11c2ljX2xpa2VkX3BsYXlsaXN0cxoQZ2dNR0tnUUlBQkFCb0FZQg%3D%3D")
        }
    }

    const val MAX_GET_QUEUE_SIZE = 1000

    private val VISITOR_DATA_REGEX = Regex("^Cg[t|s]")
}

fun String.toHighResThumbnail(): String {
    if (this.contains("=")) {
        return this.substringBefore("=") + "=w540-h540-l90-rj"
    }
    if (this.contains("hqdefault.jpg")) {
        return this.replace("hqdefault.jpg", "maxresdefault.jpg")
    }

    return this
}
