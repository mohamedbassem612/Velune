import QtQuick
import QtQuick.Controls
import Velune 1.0

ApplicationWindow {
    property alias backupSave: appDialogs.backupSave
    property var libraryOverviewInfo: ({})
    property var libraryOverviewItems: []
    property var librarySections: []
    property var libraryItems: []
    property var libraryFilters: []
    property var librarySortOptions: []
    property string librarySelectedSection: "playlists"
    property string librarySelectedScope: "all"
    property string librarySelectedSort: "recent"
    property string librarySelectedView: "grid"
    property alias backupOpen: appDialogs.backupOpen
    property alias restoreConfirmation: appDialogs.restoreConfirmation
    property alias downloadFolder: appDialogs.downloadFolder
    property alias importDialog: appDialogs.importDialog
    property alias collection: appDialogs.collection
    property alias lyrics: appDialogs.lyrics
    property alias playlistEditor: appDialogs.playlistEditor
    property alias tagEditor: appDialogs.tagEditor
    property alias addPlaylist: appDialogs.addPlaylist
    property alias playlistTitle: appDialogs.playlistTitleField
    id: root
    visible: true
    width: 1440
    height: 900
    minimumWidth: 640
    minimumHeight: 440
    color: Theme.bgBase
    title: (song.title || "").trim() || "Velune"
    flags: Qt.Window | Qt.FramelessWindowHint
    palette.window: Theme.bgRaised
    palette.windowText: Theme.fgPrimary
    palette.base: Theme.bgSurface
    palette.text: Theme.fgPrimary
    palette.button: Theme.bgControl
    palette.buttonText: Theme.fgPrimary
    palette.highlight: Theme.accentMuted
    palette.highlightedText: "white"
    font.family: (st.preferences || {}).systemFont ? (st.systemFont || "Sans Serif") : "Inter"
    font.pixelSize: 14
    property var st: backend.state
    property var pb: st.playback || ({})
    readonly property real playbackPosition: backend.playbackPosition ?? (pb.position || 0)
    property var song: st.song || ({})
    property string page: "Home"
    property string section: "songs"
    property bool libraryOverview: false
    property string scope: "all"
    property var artistItem: ({})
    property bool grid: (st.preferences || {}).view === "grid"
    property string settingsCategory: "All"
    property var selectedItem: ({})
    property int selectedQueue: -1
    property bool queueOpen: false
    property string toast: ""
    // The layout is designed for a 1000x680 canvas and up. Below that the whole interface shrinks to
    // fit, so nothing ever gets clipped; on large windows it grows gently so it does not look tiny.
    readonly property real designWidth: 1000
    readonly property real designHeight: 680
    readonly property real uiScale: {
        const fit = Math.min(width / designWidth, height / designHeight);
        if (fit < 1)
            return Math.max(0.5, fit);
        return Math.min(1.5, Math.max(1, Math.min(width / 1600, height / 1000)));
    }
    readonly property real viewW: width / uiScale
    readonly property real viewH: height / uiScale
    readonly property bool compactHeight: viewH < 840
    readonly property real popupLimitW: (width - 100) / Math.max(1, uiScale)
    readonly property real popupLimitH: (height - 100) / Math.max(1, uiScale)
    readonly property bool queueDocked: queueOpen && viewW - sideWidth - 28 - Math.min(400, viewW * 0.32) - 20 >= 560
    readonly property int gripEdge: 6
    readonly property int gripCorner: 14
    property int sideWidth: viewW < 1250 ? 245 : 285
    property var searchInput: null
    property var collectionItems: st.collection || []
    Component.onCompleted: {
        if (Screen.desktopAvailableWidth > 0 && Screen.desktopAvailableHeight > 0) {
            root.width = Math.max(root.minimumWidth, Math.min(root.width, Math.round(Screen.desktopAvailableWidth * 0.94)));
            root.height = Math.max(root.minimumHeight, Math.min(root.height, Math.round(Screen.desktopAvailableHeight * 0.92)));
        }
        root.navigate((root.st.preferences || {}).defaultPage || "Home");
    }
    property var downloads: st.downloads || ({})
    property var pendingDownloads: []
    function downloadItems(items) {
        if (!downloads.folder) {
            pendingDownloads = items;
            settingsCategory = "Storage";
            navigate("Settings");
            toast = "Choose your downloads folder in Settings → Storage to start downloading.";
            toastTimer.restart();
        } else backend.action("download", {"items": items});
    }
    function saveDownloadFolder(url) {
        let startDownloads = root.pendingDownloads.length > 0;
        backend.action("downloadFolder", {"url": url, "items": root.pendingDownloads});
        root.pendingDownloads = [];
        if (startDownloads) Qt.callLater(function() {
            if (root.downloads.folder) root.navigate("Downloads");
        });
    }
    function time(ms) {
        let n = Math.max(0, Math.floor((ms || 0) / 1000));
        return Math.floor(n / 60) + ":" + ("0" + (n % 60)).slice(-2);
    }
    function navigate(name) {
        page = name;
        if (name === "Library") libraryOverview = false;
        if (name === "Explore")
            backend.action("explore");
        if (name === "Available devices")
            backend.action("discover");
    }
    function openItem(item, fromSearch) {
        backend.action("open", {
                "item": item,
                "fromSearch": !!fromSearch
            });
        if (item.kind === "artist") {
            root.artistItem = item;
            navigate("Artist");
            return;
        }
        if (item.kind && item.kind !== "song")
            navigate("Collection");
    }
    function menuItem(item, index) {
        selectedItem = item;
        selectedQueue = index === undefined ? -1 : index;
        trackMenu.popup();
    }
    function playItems(items, index) {
        backend.action("play", {
                "items": items,
                "index": index || 0
            });
    }
    function libraryFilter() {
        backend.action("library", {
                "section": section,
                "scope": scope
            });
    }
    Item {
        width: root.viewW
        height: root.viewH
        scale: root.uiScale
        transformOrigin: Item.TopLeft
        Connections {
            target: backend
            function onDownloadFolderRequired() { root.settingsCategory = "Storage"; root.navigate("Settings"); }
            function onRestorePreviewReady() { restoreConfirmation.open(); }
            function onNotification(text) {
                root.toast = text;
                toastTimer.restart();
            }
        }
        Timer {
            id: toastTimer
            interval: 6500
            onTriggered: root.toast = ""
        }
        Shortcut {
            sequence: "Space"
            enabled: !(root.activeFocusItem instanceof TextInput) && !(root.activeFocusItem instanceof TextEdit)
            onActivated: backend.action(root.pb.playing ? "pause" : "resume")
        }
        Shortcut {
            sequence: "Ctrl+F"
            onActivated: {
                root.page = "Search";
                searchFocus.start();
            }
        }
        Shortcut {
            sequence: "F11"
            onActivated: root.visibility === Window.FullScreen ? root.showNormal() : root.showFullScreen()
        }
        Timer {
            id: searchFocus
            interval: 60
            onTriggered: {
                if (root.searchInput)
                    root.searchInput.forceActiveFocus();
            }
        }
        AppSidebar {
            id: appSidebar

            width: root.sideWidth
            anchors.top: parent.top
            anchors.bottom: player.top

            currentPage: root.page

            statusText: root.st.connected
                        ? root.st.renderer
                        : (root.st.connection || "This computer")

            accountText: root.st.loginPending
                         ? "Cancel sign-in"
                         : root.st.loggedIn
                           ? (root.st.account || "Account")
                           : "Sign in"

            loginPending: root.st.loginPending

            onNavigationRequested: function(page) {
                root.navigate(page)
            }

            onSettingsRequested: {
                root.settingsCategory = "All"
                root.navigate("Settings")
            }

            onLoginRequested: {
                if (root.st.loggedIn)
                    root.navigate("Settings")
                else
                    backend.action("login")
            }
        }
        Item {
            anchors.left: parent.left
            anchors.leftMargin: root.sideWidth
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: player.top
            AppTitleBar {
                id: titlebar
            
                width: parent.width
                height: 68
            
                appWindow: root
                currentPage: root.page
            
                onHomeRequested: root.navigate("Home")
            }
            MainContent {
                id: content

                anchors.top: titlebar.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom

                anchors.leftMargin: root.viewW < 1250 ? 28 : 42
                anchors.rightMargin: root.queueDocked
                                    ? queuePanel.width + 20
                                    : (root.viewW < 1250 ? 28 : 42)

                pageKey: root.page

                Loader {
                    anchors.fill: parent

                    sourceComponent: root.page === "Home" ? homePage : root.page === "LibraryOverview" ? shadeOverviewPage : root.page === "LibraryShade" ? libraryShadePage : root.page === "Artist" ? artistPage : root.page === "Collection" ? collectionPage
                                     : root.page === "Search" ? searchPage
                                     : root.page === "Library" ? (root.libraryOverview ? shadeOverviewPage : libraryShadePage)
                                     : root.page === "Available devices" ? devicesPage
                                     : root.page === "Settings" ? settingsPage
                                     : root.page === "Downloads" ? downloadsPage
                                     : explorePage
                }
            }
        }
    Component {
        id: collectionPage

        CollectionPage {
            collectionItems: root.collectionItems
            collectionTitle: root.st.collectionTitle || "Collection"
            collectionBusy: root.st.collectionBusy || false
            playItems: function(items, index) { root.playItems(items, index) }
            downloadItems: function(items) { root.downloadItems(items) }
            menuItem: function(item) { root.menuItem(item) }
            backAction: function() { root.navigate("Home") }
        }
    }

    Component {
        id: artistPage

        ArtistPage {
            artist: root.artistItem
            collectionItems: (root.st.artistPage && root.st.artistPage.popularSongs) || []
            albums: ((root.st.artistPage && root.st.artistPage.albums) || []).concat((root.st.artistPage && root.st.artistPage.singles) || [])
            related: (root.st.artistPage && root.st.artistPage.relatedArtists) || []
            playItems: function(items, index) { root.playItems(items, index) }
            menuItem: function(item) { root.menuItem(item) }
            openItem: function(item) { root.openItem(item) }
            navigate: function(name) { root.navigate(name) }
        }
    }
    Component {
        id: shadeOverviewPage
        LibraryOverviewPage {
            st: root.st
            overview: ({ "title": "Your Library" })
            property var pls: (root.st.playlists || []).filter(function(item) { return item.kind === "playlist"; })
            items: pls
            sections: [{ "id": "playlists", "title": "Playlists", "scope": "all", "items": pls, "showAll": true }]
            openItem: function(item) { root.openItem(item) }
            playItems: function(items, index) { root.playItems(items, index) }
            menuItem: function(item) { root.menuItem(item) }
            navigate: function(name) {
                if (name === "LibraryShade") {
                    root.libraryOverview = false
                } else {
                    root.navigate(name)
                }
            }
            libraryFilter: function(section, scope) {
                root.section = "songs"
                root.scope = scope
                root.libraryFilter()
            }
            createAction: function() {
                root.selectedItem = {}
                playlistTitle.text = ""
                playlistEditor.open()
            }
            importAction: function() { importDialog.open() }
            refreshAction: function() { backend.action("refresh") }
        }
    }

    Component {
        id: libraryShadePage
        LibraryShadePage {
            st: root.st
            sections: [
                { "label": "Playlists", "value": "playlists" },
                { "label": "Albums", "value": "albums" },
                { "label": "Artists", "value": "artists" },
                { "label": "History", "value": "history" }
            ]
            filters: [
                { "label": "All", "value": "all" },
                { "label": "Liked", "value": "liked" },
                { "label": "Offline", "value": "offline" },
                { "label": "Fully offline", "value": "fullOffline" }
            ]
            selectedSection: root.section
            selectedScope: root.scope
            selectedSort: root.st.librarySort || "recents"
            selectedView: root.st.libraryView || (root.grid ? "grid" : "list")
            items: root.st.library || []
            openItem: function(item) { root.openItem(item) }
            playItems: function(items, index) { root.playItems(items, index) }
            menuItem: function(item) { root.menuItem(item) }
            navigate: function(name) {
                if (name === "LibraryOverview") {
                    root.libraryOverview = true
                } else {
                    root.navigate(name)
                }
            }
            libraryFilter: function(section, scope) {
                root.section = section
                root.scope = scope
                root.libraryFilter()
            }
            sortChanged: function(sort) { backend.action("library", { "sort": sort }) }
            searchChanged: function(text) { backend.action("libraryQuery", { "query": text }) }
            viewChanged: function(view) {
                root.grid = (view === "grid")
                backend.action("libraryView", { "section": root.section, "view": view })
            }
            playCollection: function(entry) {
                const tracks = entry.localTracks || []
                if (tracks.length > 0)
                    backend.action("play", { "item": entry, "items": tracks, "index": 0 })
                else
                    root.openItem(entry)
            }
            createAction: function() {
                root.selectedItem = {}
                playlistTitle.text = ""
                playlistEditor.open()
            }
            importAction: function() { importDialog.open() }
            refreshAction: function() { backend.action("refresh") }
        }
    }


        Component {
        id: homePage

        HomePage {
            homeModel: root.st.home || []
            currentSong: root.song
            isPlaying: !!root.pb.playing
            heroItem: root.st.homeHero || ({})
            quickItems: root.st.homeQuickItems || []
            shelves: root.st.homeShelves || []
            recentlyPlayed: root.st.recentlyPlayed || []
            newReleases: root.st.newReleases || []
            forYou: root.st.forYou || []
            concerts: root.st.concerts || []
            upcoming: root.st.upcoming || []
            podcastItems: root.st.podcasts || []
            radioItems: root.st.radio || []
            navigatePage: function(name) { root.navigate(name) }
            openItem: function(item) { root.openItem(item) }
            setSection: function(value) { root.section = value }
            setScope: function(value) { root.scope = value }
            applyLibraryFilter: function() { root.libraryFilter() }
            setLibraryOverview: function(value) { root.libraryOverview = value }
            togglePlayback: function() { backend.action(root.pb.playing ? "pause" : "resume") }
            menuItem: function(item) { root.menuItem(item) }
        }
    }
        Component {
            id: searchPage

            SearchPage {
                id: searchPageInstance

                st: root.st
                uiScale: root.uiScale

                openItem: function(item) {
                    root.openItem(item, true)
                }

                menuItem: function(item) {
                    root.menuItem(item)
                }

                openMood: function(title, params) {
                    backend.action("moodCategory", { "title": title, "params": params })
                }
                closeMood: function() {
                    backend.action("moodCategoryClose")
                }
                Component.onCompleted: {
                    root.searchInput = searchPageInstance.searchInput
                }
            }
        }
        Component {
            id: explorePage

            ExplorePage {
                st: root.st

                openItem: function(item) {
                    root.openItem(item)
                }

                menuItem: function(item) {
                    root.menuItem(item)
                }
            }
        }
        Component {
            id: devicesPage

            DevicesPage {
                st: root.st
                pb: root.pb
            }
        }
        Component {
        id: downloadsPage

        DownloadsPage {
            downloads: root.downloads
            navigatePage: function(name) { root.navigate(name) }
            setSettingsCategory: function(value) { root.settingsCategory = value }
            downloadItems: function(items) { root.downloadItems(items) }
            playItems: function(items, index) { root.playItems(items, index) }
            menuItem: function(item) { root.menuItem(item) }
        }
    }
        Component {
            id: settingsPage
            SettingsPage {
                appState: root.st
                category: root.settingsCategory
                onChooseDownloadFolder: downloadFolder.open()
                onImportAudio: importDialog.open()
                onOpenDownloads: root.navigate("Downloads")
                onOpenDevices: root.navigate("Available devices")
                onExportBackup: backupSave.open()
                onImportBackup: backupOpen.open()
                onToggleFullScreen: root.visibility === Window.FullScreen ? root.showNormal() : root.showFullScreen()
            }
        }
        PlayerBar {
            id: player

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            height: 128

            st: root.st
            pb: root.pb
            song: root.song
            playbackPosition: root.playbackPosition
            viewWidth: root.viewW
            queueOpen: root.queueOpen

            timeFormatter: function(value) {
                return root.time(value)
            }

            onLikeRequested: {
                backend.action("like", {
                    "item": root.song
                })
            }

            onShuffleRequested: {
                backend.action("command", {
                    "name": "shuffle",
                    "enabled": !root.pb.shuffle
                })
            }

            onPreviousRequested: {
                backend.action("previous")
            }

            onPlayPauseRequested: {
                backend.action(root.pb.playing ? "pause" : "resume")
            }

            onNextRequested: {
                backend.action("next")
            }

            onRepeatRequested: {
                backend.action("command", {
                    "name": "repeat",
                    "mode": ((root.pb.repeat || 0) + 1) % 3
                })
            }

            onSeekRequested: function(position) {
                backend.action("seek", {
                    "position": position
                })
            }

            onLyricsRequested: {
                backend.action("lyrics")
                lyrics.open()
            }

            onQueueRequested: {
                root.queueOpen = !root.queueOpen
            }

            onDevicesRequested: {
                root.navigate("Available devices")
            }

            onVolumeRequested: function(value) {
                backend.action("volume", {
                    "value": value
                })
            }
        }
        OverlayHost {

            anchors.fill: parent
            z: 50

            toastMessage: root.toast
            toastVisible: root.toast.length > 0
            toastMaxWidth: root.viewW - 70
            toastBottomMargin: 146
        }
        AppDialogs {
            id: appDialogs

            uiScale: root.uiScale
            popupLimitW: root.popupLimitW
            popupLimitH: root.popupLimitH
            playbackPosition: root.playbackPosition

            st: root.st
            collectionItems: root.collectionItems
            selectedItem: root.selectedItem

            playItemsHandler: function(items, index) {
                root.playItems(items, index);
            }

            downloadItemsHandler: function(items) {
                root.downloadItems(items);
            }

            menuItemHandler: function(item) {
                root.menuItem(item);
            }

            saveDownloadFolderHandler: function(url) {
                root.saveDownloadFolder(url);
            }

            onPendingDownloadsClearRequested: {
                root.pendingDownloads = [];
            }
        }
        TrackContextMenu {
            id: trackMenu

            uiScale: root.uiScale
            selectedItem: root.selectedItem
            selectedQueue: root.selectedQueue
            st: root.st
            pb: root.pb

            openItemHandler: function(item) {
                root.openItem(item);
            }

            downloadItemsHandler: function(items) {
                root.downloadItems(items);
            }

            addPlaylistDialog: appDialogs.addPlaylist
            playlistEditorDialog: appDialogs.playlistEditor
            tagEditorDialog: appDialogs.tagEditor

            playlistTitleField: appDialogs.playlistTitleField
            tagTextField: appDialogs.tagTextField
        }
        QueuePanel {
            id: queuePanel

            visible: root.queueOpen

            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.topMargin: 68
            anchors.bottom: player.top
            anchors.bottomMargin: 8

            width: Math.min(400, root.viewW * 0.32)

            pb: root.pb
            st: root.st
            song: root.song

            trackMenuVisible: trackMenu.visible

            menuItemHandler: function(item, index) {
                root.menuItem(item, index)
            }

            playItemsHandler: function(items, index) {
                root.playItems(items, index)
            }

            onVisibleChanged: {
                if (!visible)
                    root.queueOpen = false
            }
        }
    }
    WindowResizeGrips {
        appWindow: root
        gripEdge: root.gripEdge
        gripCorner: root.gripCorner
    }
}
