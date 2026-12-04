import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Velune 1.0

ApplicationWindow {
    property alias backupSave: appDialogs.backupSave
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
    color: "#050505"
    title: (song.title || "").trim() || "Velune"
    flags: Qt.Window | Qt.FramelessWindowHint
    palette.window: "#111111"
    palette.windowText: "#eeeeee"
    palette.base: "#191919"
    palette.text: "#eeeeee"
    palette.button: "#202020"
    palette.buttonText: "#eeeeee"
    palette.highlight: "#777777"
    palette.highlightedText: "white"
    font.family: (st.preferences || {}).systemFont ? (st.systemFont || "Sans Serif") : "Inter"
    font.pixelSize: 14
    property var st: backend.state
    property var pb: st.playback || ({})
    readonly property real playbackPosition: backend.playbackPosition ?? (pb.position || 0)
    property var song: st.song || ({})
    property string page: "Home"
    property string section: "songs"
    property bool libraryOverview: true
    property string scope: "all"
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
    function statisticsText() {
        let s = root.st.stats || {};
        return Math.floor((s.listeningMs || 0) / 60000) + " minutes listened  ·  " + (s.songs || 0) + " songs  ·  " + (s.events || 0) + " plays";
    }
    function time(ms) {
        let n = Math.max(0, Math.floor((ms || 0) / 1000));
        return Math.floor(n / 60) + ":" + ("0" + (n % 60)).slice(-2);
    }
    function navigate(name) {
        page = name;
        if (name === "Library") libraryOverview = true;
        if (name === "Explore")
            backend.action("explore");
        if (name === "Available devices")
            backend.action("discover");
    }
    function openItem(item) {
        backend.action("open", {
                "item": item
            });
        if (item.kind && item.kind !== "song")
            collection.open();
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
        id: stage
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

                    sourceComponent: root.page === "Home" ? homePage
                                     : root.page === "Search" ? searchPage
                                     : root.page === "Library" ? (root.libraryOverview ? libraryOverviewPage : libraryPage)
                                     : root.page === "Available devices" ? devicesPage
                                     : root.page === "Settings" ? settingsPage
                                     : root.page === "Downloads" ? downloadsPage
                                     : explorePage
                }
            }
        }
        Component {
            id: homePage
            ScrollView {
                clip: true
                contentWidth: availableWidth
                ColumnLayout {
                    width: parent.width
                    spacing: 26
                    Text {
                        text: "Welcome back"
                        color: "white"
                        font.pixelSize: 40
                        font.weight: Font.Bold
                        Layout.topMargin: 20
                        font.letterSpacing: -1.6
                    }
                    Text {
                        text: "Your music, right where you left it."
                        color: "#818181"
                        font.pixelSize: 14
                        Layout.topMargin: -14
                    }
                    GridLayout {
                        columns: 3
                        rowSpacing: 12
                        columnSpacing: 14
                        Layout.fillWidth: true
                        Repeater {
                            model: 9
                            delegate: Rectangle {
                                required property int index
                                property var entry: index === 0 ? ({
                                        "title": "Liked songs",
                                        "artwork": ""
                                    }) : (root.st.home || [])[index - 1] || ({
                                        "title": index === 1 ? "Daily mix 1" : index === 2 ? "Daily mix 2" : "Your library",
                                        "artwork": ""
                                    })
                                Layout.fillWidth: true
                                Layout.preferredHeight: 82
                                radius: 13
                                color: quickHover.hovered ? "#242424" : "#141414"
                                Behavior on color  {
                                    ColorAnimation {
                                        duration: 130
                                    }
                                }
                                HoverHandler {
                                    id: quickHover
                                }
                                TapHandler {
                                    onTapped: {
                                        if (index === 0) {
                                            root.section = "songs";
                                            root.scope = "liked";
                                            root.libraryFilter();
                                            root.navigate("Library");
                                            root.libraryOverview = false;
                                        } else if (entry.id)
                                            root.openItem(entry);
                                        else {
                                            root.scope = "all";
                                            root.libraryFilter();
                                            root.navigate("Library");
                                        }
                                    }
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 12
                                    Artwork {
                                        source: entry.artwork || ""
                                        symbol: index === 0 ? "♥" : "♫"
                                        Layout.preferredWidth: 61
                                        Layout.preferredHeight: 61
                                        color: index === 0 ? "#262626" : "#191919"
                                    }
                                    Text {
                                        text: entry.title || ""
                                        color: "white"
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: "▶"
                                        color: "white"
                                        visible: quickHover.hovered
                                        Layout.rightMargin: 6
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Made for you"
                            color: "white"
                            font.pixelSize: 25
                            font.weight: Font.Bold
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        ActionButton {
                            text: "View library  →"
                            onClicked: root.navigate("Library")
                        }
                    }
                    GridLayout {
                        columns: 3
                        columnSpacing: 22
                        Layout.fillWidth: true
                        Repeater {
                            model: 3
                            delegate: Rectangle {
                                required property int index
                                property var entry: (root.st.home || [])[index] || ({
                                        "title": ["Your favorites", "Rediscover your music", "Find your next favorite"][index],
                                        "artist": ["All the songs you love", "Explore your library", "Search YouTube Music"][index]
                                    })
                                Layout.fillWidth: true
                                Layout.preferredHeight: width + 68
                                radius: 18
                                color: cardHover.hovered ? "#1c1c1c" : "#111111"
                                Behavior on color  {
                                    ColorAnimation {
                                        duration: 140
                                    }
                                }
                                HoverHandler {
                                    id: cardHover
                                }
                                TapHandler {
                                    onTapped: entry.id ? root.openItem(entry) : root.navigate(index === 2 ? "Search" : "Library")
                                }
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 10
                                    Artwork {
                                        source: entry.artwork || ""
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        symbol: ["♥", "♫", "⌕"][index]
                                        ActionButton {
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 12
                                            text: "▶"
                                            primary: true
                                            radius: 26
                                            implicitWidth: 48
                                            implicitHeight: 48
                                            opacity: cardHover.hovered ? 1 : 0
                                            Behavior on opacity  {
                                                NumberAnimation {
                                                    duration: 140
                                                }
                                            }
                                            onClicked: entry.id ? root.openItem(entry) : root.navigate(index === 2 ? "Search" : "Library")
                                        }
                                    }
                                    Text {
                                        text: entry.title || ""
                                        color: "white"
                                        font.pixelSize: 15
                                        font.weight: Font.DemiBold
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: entry.artist || ""
                                        color: "#7d7d7d"
                                        font.pixelSize: 12
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                    Item {
                        Layout.preferredHeight: 22
                    }
                }
            }
        }
        Component {
            id: searchPage
            ColumnLayout {
                function focusSearch() {
                    searchField.forceActiveFocus();
                }
                spacing: 16
                Text {
                    text: "Search"
                    color: "white"
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    Layout.topMargin: 15
                }
                TextField {
                    id: searchField
                    Component.onCompleted: root.searchInput = searchField
                    Layout.fillWidth: true
                    implicitHeight: 54
                    placeholderText: "Songs, artists, albums, playlists"
                    color: "white"
                    font.pixelSize: 17
                    selectByMouse: true
                    leftPadding: 20
                    background: Rectangle {
                        color: "#161616"
                        radius: 13
                        border.width: searchField.activeFocus ? 1 : 0
                        border.color: "#606060"
                    }
                    onAccepted: backend.action("search", {
                            "query": text,
                            "filter": searchFilter.currentValue,
                            "source": searchSource.currentValue
                        })
                    onTextEdited: suggestionTimer.restart()
                    Timer {
                        id: suggestionTimer
                        interval: 220
                        onTriggered: backend.action("suggest", {
                                "query": searchField.text
                            })
                    }
                }
                RowLayout {
                    ComboBox {
                        id: searchFilter
                        popup.scale: root.uiScale
                        popup.transformOrigin: Popup.TopLeft
                        textRole: "label"
                        valueRole: "value"
                        model: [{
                                "label": "Songs",
                                "value": "songs"
                            }, {
                                "label": "All",
                                "value": "all"
                            }, {
                                "label": "Albums",
                                "value": "albums"
                            }, {
                                "label": "Artists",
                                "value": "artists"
                            }, {
                                "label": "Playlists",
                                "value": "playlists"
                            }, {
                                "label": "Videos",
                                "value": "videos"
                            }]
                        onActivated: backend.action("search", {
                                "query": searchField.text,
                                "filter": currentValue
                            })
                    }
                    ComboBox {
                        id: searchSource
                        popup.scale: root.uiScale
                        popup.transformOrigin: Popup.TopLeft
                        textRole: "label"
                        valueRole: "value"
                        model: [{
                                "label": "Online",
                                "value": "online"
                            }, {
                                "label": "My library",
                                "value": "library"
                            }, {
                                "label": "Offline",
                                "value": "offline"
                            }]
                        onActivated: backend.action("search", {
                                "query": searchField.text,
                                "source": currentValue
                            })
                    }
                    ActionButton {
                        text: root.st.searchBusy ? "Searching…" : "Search"
                        primary: true
                        onClicked: backend.action("search", {
                                "query": searchField.text,
                                "filter": searchFilter.currentValue,
                                "source": searchSource.currentValue
                            })
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    BusyIndicator {
                        running: root.st.searchBusy || false
                        implicitWidth: 28
                        implicitHeight: 28
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 5
                    visible: searchField.text.length === 0
                    Repeater {
                        model: root.st.history || []
                        delegate: ActionButton {
                            required property string modelData
                            text: modelData
                            onClicked: {
                                searchField.text = modelData;
                                backend.action("search", {
                                        "query": modelData
                                    });
                            }
                            onPressAndHold: backend.action("historyRemove", {
                                    "query": modelData
                                })
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 5
                    visible: searchField.activeFocus && searchField.text.length > 0
                    Repeater {
                        model: ((root.st.suggestions || {}).queries || []).slice(0, 5)
                        delegate: ActionButton {
                            required property string modelData
                            text: modelData
                            onClicked: {
                                searchField.text = modelData;
                                backend.action("search", {
                                        "query": modelData
                                    });
                            }
                        }
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.st.results || []
                    spacing: 4
                    delegate: TrackRow {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        entry: modelData
                        number: index
                        onActivated: root.openItem(modelData)
                        onMenuRequested: root.menuItem(modelData)
                    }
                    footer: ActionButton {
                        text: "Load more"
                        visible: !!root.st.continuation
                        onClicked: backend.action("more")
                    }
                    ScrollBar.vertical: ScrollBar {
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: parent.count === 0 && !root.st.searchBusy
                        text: "Search for something you love"
                        color: "#777777"
                    }
                }
            }
        }
        Component {
            id: libraryOverviewPage
            LibraryPage {
                playlists: (root.st.playlists || []).filter(function(item) { return item.kind === "playlist"; })
                refreshing: !!root.st.refreshing
                onOpenPlaylist: function(item) { root.openItem(item); }
                onPlaylistMenu: function(item) { root.menuItem(item); }
                onBrowse: function(liked) {
                    root.section = "songs";
                    root.scope = liked ? "liked" : "all";
                    root.libraryFilter();
                    root.libraryOverview = false;
                }
                onCreatePlaylist: {
                    root.selectedItem = {};
                    playlistTitle.text = "";
                    playlistEditor.open();
                }
                onImportAudio: importDialog.open()
                onRefresh: backend.action("refresh")
            }
        }
        Component {
            id: libraryPage
            ColumnLayout {
                spacing: 14
                RowLayout {
                    Layout.topMargin: 15
                    IconButton {
                        iconName: "back"
                        hint: "Back to playlists"
                        onClicked: root.libraryOverview = true
                    }
                    Text {
                        text: "Your library"
                        color: "white"
                        font.pixelSize: 36
                        font.weight: Font.Bold
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    ActionButton {
                        text: "+ Playlist"
                        onClicked: {
                            root.selectedItem = {};
                            playlistTitle.text = "";
                            playlistEditor.open();
                        }
                    }
                    ActionButton {
                        text: "Import"
                        onClicked: importDialog.open()
                    }
                    ActionButton {
                        text: "↻"
                        hint: "Refresh library"
                        onClicked: backend.action("refresh")
                    }
                }
                RowLayout {
                    Repeater {
                        model: ["songs", "albums", "artists", "playlists", "history", "top", "cached"]
                        delegate: ActionButton {
                            required property string modelData
                            text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                            selected: root.section === modelData
                            onClicked: {
                                root.section = modelData;
                                root.libraryFilter();
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                }
                RowLayout {
                    ComboBox {
                        popup.scale: root.uiScale
                        popup.transformOrigin: Popup.TopLeft
                        textRole: "label"
                        valueRole: "value"
                        model: [{
                                "label": "All",
                                "value": "all"
                            }, {
                                "label": "Liked",
                                "value": "liked"
                            }, {
                                "label": "Offline",
                                "value": "offline"
                            }, {
                                "label": "Fully offline",
                                "value": "fullOffline"
                            }]
                        onActivated: {
                            root.scope = currentValue;
                            root.libraryFilter();
                        }
                        Component.onCompleted: currentIndex = root.scope === "liked" ? 1 : 0
                    }
                    ComboBox {
                        popup.scale: root.uiScale
                        popup.transformOrigin: Popup.TopLeft
                        textRole: "label"
                        valueRole: "value"
                        model: [{
                                "label": "Recently added",
                                "value": "added"
                            }, {
                                "label": "Title",
                                "value": "name"
                            }, {
                                "label": "Artist",
                                "value": "artist"
                            }, {
                                "label": "Most played",
                                "value": "playTime"
                            }, {
                                "label": "Duration",
                                "value": "duration"
                            }]
                        onActivated: backend.action("library", {
                                "sort": currentValue
                            })
                    }
                    ActionButton {
                        text: "↑↓"
                        property bool descending: true
                        hint: "Reverse sort"
                        onClicked: {
                            descending = !descending;
                            backend.action("library", {
                                    "descending": descending
                                });
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Text {
                        text: (root.st.library || []).length + " items"
                        color: "#737373"
                        font.pixelSize: 12
                    }
                    ActionButton {
                        text: root.grid ? "☷" : "▦"
                        hint: "Toggle layout"
                        onClicked: backend.action("preferences", {"view": root.grid ? "list" : "grid"})
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    sourceComponent: root.grid ? libraryGrid : libraryList
                }
            }
        }
        Component {
            id: libraryList
            ListView {
                clip: true
                model: root.st.library || []
                spacing: 3
                delegate: TrackRow {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    entry: modelData
                    number: index
                    current: root.song.id === modelData.id
                    onActivated: root.openItem(modelData)
                    onMenuRequested: root.menuItem(modelData)
                }
                ScrollBar.vertical: ScrollBar {
                }
                Label {
                    visible: parent.count === 0
                    anchors.centerIn: parent
                    color: "#777777"
                    text: "Your library is ready for music. Import audio or sign in."
                    wrapMode: Text.WordWrap
                }
            }
        }
        Component {
            id: libraryGrid
            GridView {
                id: libraryGridView
                clip: true
                model: root.st.library || []
                cellWidth: width / Math.max(3, Math.floor(width / 200))
                cellHeight: cellWidth + 55
                delegate: Item {
                    required property var modelData
                    width: libraryGridView.cellWidth
                    height: libraryGridView.cellHeight
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 8
                        Artwork {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            source: modelData.artwork || ""
                            TapHandler {
                                onTapped: root.openItem(modelData)
                            }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                onTapped: root.menuItem(modelData)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: modelData.title || ""
                                color: "white"
                                font.pixelSize: 13
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            ActionButton {
                                text: "···"
                                implicitWidth: 30
                                implicitHeight: 26
                                onClicked: root.menuItem(modelData)
                            }
                        }
                    }
                }
                ScrollBar.vertical: ScrollBar {
                }
            }
        }
        Component {
            id: explorePage
            ColumnLayout {
                spacing: 18
                Text {
                    text: "Explore"
                    color: "white"
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    Layout.topMargin: 15
                }
                RowLayout {
                    Text {
                        text: "Discover something new"
                        color: "#888888"
                        Layout.fillWidth: true
                    }
                    ActionButton {
                        text: "Refresh"
                        onClicked: backend.action("explore")
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.st.results || []
                    delegate: TrackRow {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        entry: modelData
                        number: index
                        onActivated: root.openItem(modelData)
                        onMenuRequested: root.menuItem(modelData)
                    }
                    ScrollBar.vertical: ScrollBar {
                    }
                }
            }
        }
        Component {
            id: devicesPage
            ColumnLayout {
                spacing: 18
                Text {
                    text: "Available devices"
                    color: "white"
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    Layout.topMargin: 15
                }
                Text {
                    text: "Keep your devices on the same network to listen together."
                    color: "#818181"
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 95
                    radius: 15
                    color: "#161616"
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 18
                        Text {
                            text: "▣"
                            color: "white"
                            font.pixelSize: 32
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "This computer"
                                color: "white"
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                            }
                            Text {
                                text: root.st.local ? "Selected for playback" : "Move playback here"
                                color: "#888888"
                                font.pixelSize: 12
                            }
                        }
                        ActionButton {
                            text: root.st.local ? "Selected" : "Listen here"
                            selected: root.st.local || false
                            onClicked: backend.action("local")
                        }
                    }
                }
                RowLayout {
                    Text {
                        text: "On your network"
                        color: "white"
                        font.pixelSize: 20
                        font.weight: Font.DemiBold
                        Layout.fillWidth: true
                    }
                    ActionButton {
                        text: "Refresh"
                        onClicked: backend.action("discover")
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    model: root.st.devices || []
                    clip: true
                    spacing: 10
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view.width
                        height: 85
                        radius: 14
                        color: "#121212"
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 18
                            Text {
                                text: "▯"
                                color: "#bbbbbb"
                                font.pixelSize: 32
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: modelData.name
                                    color: "white"
                                    font.pixelSize: 16
                                }
                                Text {
                                    text: modelData.renderer ? (root.pb.playing ? "Playing here" : "Playback paused here") :
                                          modelData.connected ? "In this session" :
                                          modelData.playingHere ? "Playing here" :
                                          modelData.playbackHere ? "Playback paused here" :
                                          modelData.hasPlayback ? "In a playback session" : modelData.host
                                    color: "#777777"
                                    font.pixelSize: 12
                                }
                            }
                            ActionButton {
                                text: modelData.renderer ? "Selected" :
                                      modelData.playbackHere ? "Play on this computer" : "Transfer playback"
                                selected: modelData.renderer || false
                                onClicked: backend.action(modelData.connected ? "output" : modelData.playbackHere ? "takePlayback" : "connect", {
                                        "id": modelData.id
                                    })
                            }
                        }
                    }
                    Label {
                        visible: parent.count === 0
                        anchors.centerIn: parent
                        text: "Open Velune on another device to see it here."
                        color: "#777777"
                    }
                }
                ActionButton {
                    visible: root.st.hasTarget || false
                    text: "Disconnect session"
                    onClicked: backend.action("disconnect")
                }
            }
        }
        Component {
            id: downloadsPage
            ColumnLayout {
                spacing: 14
                Text {
                    text: "Downloads"
                    color: "white"
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    Layout.topMargin: 15
                }
                Text {
                    text: "Choose or change your downloads folder in Settings → Storage."
                    color: "#aaaaaa"
                    wrapMode: Text.WrapAnywhere
                    Layout.fillWidth: true
                }
                Text {
                    text: "Completed songs are ready to play offline."
                    color: "#777777"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                RowLayout {
                    ActionButton {
                        text: "Storage settings"
                        onClicked: { root.settingsCategory = "Storage"; root.navigate("Settings"); }
                    }
                    ActionButton {
                        text: "Scan folder"
                        enabled: !!root.downloads.folder && !root.downloads.scanning && !root.downloads.busy
                        onClicked: backend.action("downloadScan")
                    }
                    BusyIndicator {
                        running: root.downloads.scanning || false
                        visible: running
                        implicitWidth: 28
                        implicitHeight: 28
                    }
                    Text {
                        text: root.downloads.scanning ? "Scanning… " + (root.downloads.scanned || 0) + " files" : (root.downloads.items || []).length + " songs · " + ((root.downloads.bytes || 0) / 1048576).toFixed(1) + " MB"
                        color: "#999999"
                    }
                }
                Text {
                    text: root.downloads.error || ""
                    visible: text.length > 0
                    color: "#efab98"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                ProgressBar {
                    visible: root.downloads.busy || false
                    value: root.downloads.progress || 0
                    Layout.fillWidth: true
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(180, count * 48)
                    visible: count > 0
                    clip: true
                    model: root.downloads.jobs || []
                    delegate: RowLayout {
                        required property var modelData
                        width: ListView.view.width
                        height: 48
                        Text {
                            text: modelData.title || modelData.id
                            color: "white"
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text { text: modelData.status; color: "#999999" }
                        ActionButton {
                            text: "Retry"
                            visible: modelData.status.indexOf("Failed") === 0
                            onClicked: root.downloadItems([modelData])
                        }
                        ActionButton {
                            text: modelData.status.indexOf("Failed") === 0 ? "Dismiss" : "Cancel"
                            onClicked: backend.action("downloadCancel", {"id": modelData.id})
                        }
                    }
                    ScrollBar.vertical: ScrollBar {}
                }
                Text {
                    text: "Use a song’s menu to download it, or choose Download all inside a collection."
                    visible: (root.downloads.items || []).length === 0 && !root.downloads.scanning
                    color: "#777777"
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.downloads.items || []
                    delegate: TrackRow {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        entry: modelData
                        number: index
                        onActivated: root.playItems(root.downloads.items, index)
                        onMenuRequested: root.menuItem(modelData)
                    }
                    ScrollBar.vertical: ScrollBar {}
                }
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
            id: overlayHost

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
        Menu {
            id: trackMenu
            parent: Overlay.overlay
            scale: root.uiScale
            transformOrigin: Popup.TopLeft
            MenuItem {
                text: "Play"
                onTriggered: root.openItem(root.selectedItem)
            }
            MenuItem {
                text: root.selectedItem.liked ? "Remove like" : "Like"
                visible: !root.selectedItem.kind || root.selectedItem.kind === "song"
                onTriggered: backend.action("like", {
                        "item": root.selectedItem
                    })
            }
            MenuItem {
                text: "Play next"
                onTriggered: backend.action("command", {
                        "name": "playNext",
                        "queue": [root.selectedItem]
                    })
            }
            MenuItem {
                text: "Add to queue"
                onTriggered: backend.action("command", {
                        "name": "append",
                        "queue": [root.selectedItem]
                    })
            }
            MenuItem {
                text: root.selectedItem.downloaded ? "Downloaded" : "Download MP3"
                visible: !root.selectedItem.kind || root.selectedItem.kind === "song"
                enabled: !root.selectedItem.downloaded
                onTriggered: root.downloadItems([root.selectedItem])
            }
            MenuItem {
                text: "Start radio"
                onTriggered: backend.action("radio", {
                        "item": root.selectedItem
                    })
            }
            MenuItem {
                text: "Add to playlist…"
                onTriggered: addPlaylist.open()
            }
            MenuItem {
                text: "Bookmark collection"
                visible: !!root.selectedItem.kind && root.selectedItem.kind !== "song"
                onTriggered: backend.action("bookmark", {
                        "item": root.selectedItem
                    })
            }
            MenuItem {
                text: "Rename playlist…"
                visible: root.selectedItem.kind === "playlist"
                onTriggered: {
                    playlistTitle.text = root.selectedItem.title || "";
                    playlistEditor.open();
                }
            }
            MenuItem {
                text: "Edit tags…"
                visible: root.selectedItem.kind === "playlist"
                onTriggered: {
                    tagText.text = (root.selectedItem.tags || []).join(", ");
                    tagEditor.open();
                }
            }
            MenuItem {
                text: "Delete playlist"
                visible: root.selectedItem.kind === "playlist"
                onTriggered: backend.action("playlistDelete", {
                        "id": root.selectedItem.id
                    })
            }
            MenuItem {
                text: "Remove from queue"
                visible: root.selectedQueue >= 0
                onTriggered: backend.action("command", {
                        "name": "remove",
                        "from": root.selectedQueue,
                        "to": root.selectedQueue + 1
                    })
            }
            MenuItem {
                text: "Move up in queue"
                visible: root.selectedQueue > 0
                onTriggered: backend.action("command", {
                        "name": "move",
                        "from": root.selectedQueue,
                        "to": root.selectedQueue - 1
                    })
            }
            MenuItem {
                text: "Move down in queue"
                visible: root.selectedQueue >= 0
                onTriggered: backend.action("command", {
                        "name": "move",
                        "from": root.selectedQueue,
                        "to": root.selectedQueue + 1
                    })
            }
        }
        component QueueTrack: Rectangle {
            id: queueTrack
            property var entry: ({})
            property bool current: false
            signal activated()
            signal menuRequested()
            implicitHeight: 64
            radius: 5
            color: queueHover.hovered ? "#202020" : "transparent"
            HoverHandler { id: queueHover }
            TapHandler { onTapped: queueTrack.activated() }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: queueTrack.menuRequested()
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                spacing: 12
                Artwork {
                    source: queueTrack.entry.artwork || backend.artwork(queueTrack.entry)
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    radius: 4
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Text {
                        Layout.fillWidth: true
                        text: queueTrack.entry.title || "Untitled"
                        color: queueTrack.current ? "#1ed760" : "#eeeeee"
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: queueTrack.entry.artist || (queueTrack.entry.artists || []).map(function(a) {
                            return typeof a === "string" ? a : a.name || "";
                        }).join(", ")
                        color: "#aaaaaa"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }
                ActionButton {
                    text: "···"
                    hint: "More"
                    implicitWidth: 28
                    opacity: queueHover.hovered || hovered || activeFocus ? 1 : 0
                    onClicked: queueTrack.menuRequested()
                }
            }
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
    component ResizeGrip: Item {
        id: grip
        property int edges: 0
        property alias cursor: gripHover.cursorShape
        enabled: root.visibility === Window.Windowed
        visible: enabled
        z: 1000
        HoverHandler {
            id: gripHover
        }
        DragHandler {
            target: null
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active)
                root.startSystemResize(grip.edges)
        }
    }
    ResizeGrip {
        edges: Qt.LeftEdge
        cursor: Qt.SizeHorCursor
        x: 0
        y: root.gripCorner
        width: root.gripEdge
        height: root.height - 2 * root.gripCorner
    }
    ResizeGrip {
        edges: Qt.RightEdge
        cursor: Qt.SizeHorCursor
        x: root.width - root.gripEdge
        y: root.gripCorner
        width: root.gripEdge
        height: root.height - 2 * root.gripCorner
    }
    ResizeGrip {
        edges: Qt.TopEdge
        cursor: Qt.SizeVerCursor
        x: root.gripCorner
        y: 0
        width: root.width - 2 * root.gripCorner
        height: root.gripEdge
    }
    ResizeGrip {
        edges: Qt.BottomEdge
        cursor: Qt.SizeVerCursor
        x: root.gripCorner
        y: root.height - root.gripEdge
        width: root.width - 2 * root.gripCorner
        height: root.gripEdge
    }
    ResizeGrip {
        edges: Qt.LeftEdge | Qt.TopEdge
        cursor: Qt.SizeFDiagCursor
        x: 0
        y: 0
        width: root.gripCorner
        height: root.gripCorner
    }
    ResizeGrip {
        edges: Qt.RightEdge | Qt.BottomEdge
        cursor: Qt.SizeFDiagCursor
        x: root.width - root.gripCorner
        y: root.height - root.gripCorner
        width: root.gripCorner
        height: root.gripCorner
    }
    ResizeGrip {
        edges: Qt.RightEdge | Qt.TopEdge
        cursor: Qt.SizeBDiagCursor
        x: root.width - root.gripCorner
        y: 0
        width: root.gripCorner
        height: root.gripCorner
    }
    ResizeGrip {
        edges: Qt.LeftEdge | Qt.BottomEdge
        cursor: Qt.SizeBDiagCursor
        x: 0
        y: root.height - root.gripCorner
        width: root.gripCorner
        height: root.gripCorner
    }
}
