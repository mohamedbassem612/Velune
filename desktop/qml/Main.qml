import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import Velune 1.0

ApplicationWindow {
    id: root
    FontLoader { id: fontDisplay; source: "qrc:/assets/fonts/BricolageGrotesque.ttf" }
    FontLoader { id: fontMono; source: "qrc:/assets/fonts/JetBrainsMono.ttf" }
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
    palette.base: Theme.bgOverlay
    palette.text: Theme.fgPrimary
    palette.button: Theme.bgElevated
    palette.buttonText: Theme.fgPrimary
    palette.highlight: Theme.accentBase
    palette.highlightedText: Theme.accentOn
    font.family: (st.preferences || {}).systemFont ? (st.systemFont || "Sans Serif")
                 : (fontDisplay.status === FontLoader.Ready ? fontDisplay.name : Typography.uiFamily)
    font.pixelSize: Typography.bodySize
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
        Rectangle {
            width: root.sideWidth
            anchors.top: parent.top
            anchors.bottom: player.top
            color: "#070707"
            Rectangle {
                anchors.right: parent.right
                height: parent.height
                width: 1
                color: Theme.bgRaised
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.compactHeight ? 18 : 25
                spacing: root.compactHeight ? 5 : 10
                RowLayout {
                    Layout.topMargin: root.compactHeight ? 4 : 12
                    Layout.bottomMargin: root.compactHeight ? 14 : 38
                    spacing: 13
                    Image {
                        source: "qrc:/assets/velune.svg"
                        sourceSize.width: 34
                        sourceSize.height: 34
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                    }
                    Text {
                        text: "velune"
                        color: Theme.fgPrimary
                        font.pixelSize: 26
                        font.weight: Font.Bold
                        font.letterSpacing: -0.6
                    }
                }
                Repeater {
                    model: [{
                            "name": "Home",
                            "icon": "home"
                        }, {
                            "name": "Search",
                            "icon": "search"
                        }, {
                            "name": "Explore",
                            "icon": "explore"
                        }, {
                            "name": "Library",
                            "icon": "library"
                        }, {
                            "name": "Downloads",
                            "icon": "download"
                        }, {
                            "name": "Available devices",
                            "icon": "devices"
                        }, {
                            "name": "Settings",
                            "icon": "settings"
                        }]
                    delegate: ActionButton {
                        id: navButton
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: Metrics.navItemHeight
                        text: modelData.name
                        selected: root.page === modelData.name
                        onClicked: {
                            if (modelData.name === "Settings") root.settingsCategory = "All";
                            root.navigate(modelData.name);
                        }
                        contentItem: RowLayout {
                            spacing: Metrics.s3
                            Rectangle {
                                width: 2
                                height: 16
                                radius: 1
                                color: Theme.accentBase
                                visible: navButton.selected
                            }
                            GraphicIcon {
                                Layout.leftMargin: navButton.selected ? 0 : 2
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                name: navButton.modelData.icon
                                opacity: navButton.selected || navButton.hovered ? 1 : 0.6
                            }
                            Text {
                                Layout.fillWidth: true
                                text: navButton.text
                                color: navButton.selected ? Theme.accentBase : (navButton.hovered ? Theme.fgPrimary : Theme.fgSecondary)
                                font.pixelSize: Typography.bodySize
                                font.weight: navButton.selected ? Font.DemiBold : Font.Normal
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
                Item {
                    Layout.fillHeight: true
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.bgOverlay
                    Layout.bottomMargin: root.compactHeight ? 6 : 12
                }
                RowLayout {
                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Theme.fgPrimary
                    }
                    Text {
                        text: root.st.connected ? root.st.renderer : (root.st.connection || "This computer")
                        color: "#989898"
                        font.pixelSize: 12
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }
                ActionButton {
                    text: root.st.loginPending ? "Cancel sign-in" : root.st.loggedIn ? (root.st.account || "Account") : "Sign in"
                    Layout.fillWidth: true
                    onClicked: root.st.loggedIn ? root.navigate("Settings") : backend.action("login")
                }
            }
        }
        Item {
            anchors.left: parent.left
            anchors.leftMargin: root.sideWidth
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: player.top
            Rectangle {
                id: titlebar
                height: 68
                width: parent.width
                color: Theme.bgBase
                DragHandler {
                    target: null
                    onActiveChanged: if (active)
                        root.startSystemMove()
                }
                TapHandler {
                    onDoubleTapped: root.visibility === Window.Maximized ? root.showNormal() : root.showMaximized()
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 28
                    anchors.rightMargin: 15
                    spacing: 8
                    ActionButton {
                        text: "‹"
                        font.pixelSize: 25
                        hint: "Home"
                        onClicked: root.navigate("Home")
                    }
                    Text {
                        text: root.page
                        color: Theme.accentBase
                        font.pixelSize: 13
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Text {
                        text: "0.3.0"
                        color: Theme.fgTertiary
                        font.pixelSize: 11
                        Layout.rightMargin: 15
                    }
                    ActionButton {
                        text: "−"
                        hint: "Minimize"
                        onClicked: root.showMinimized()
                    }
                    ActionButton {
                        text: "□"
                        hint: "Maximize"
                        onClicked: root.visibility === Window.Maximized ? root.showNormal() : root.showMaximized()
                    }
                    ActionButton {
                        text: "×"
                        hint: "Close"
                        onClicked: root.close()
                    }
                }
            }
            Loader {
                id: content
                anchors.top: titlebar.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: root.viewW < 1250 ? 28 : 42
                anchors.rightMargin: root.queueDocked ? queuePanel.width + 20 : (root.viewW < 1250 ? 28 : 42)
                sourceComponent: root.page === "Home" ? homePage : root.page === "Search" ? searchPage : root.page === "Library" ? (root.libraryOverview ? libraryOverviewPage : libraryPage) : root.page === "Available devices" ? devicesPage : root.page === "Settings" ? settingsPage : root.page === "Downloads" ? downloadsPage : explorePage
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
                        color: Theme.fgSecondary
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
                                color: quickHover.hovered ? Theme.bgElevated : "#141414"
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
                                        color: index === 0 ? Theme.bgElevated : Theme.bgOverlay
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
                                color: cardHover.hovered ? Theme.bgOverlay : Theme.bgRaised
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
                        color: Theme.bgRaised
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
                        color: Theme.accentBase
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
                    color: Theme.accentBase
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
                        color: Theme.fgSecondary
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
                    color: Theme.fgSecondary
                }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 95
                    radius: 15
                    color: Theme.bgRaised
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
                                color: Theme.fgSecondary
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
                                color: Theme.fgSecondary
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
                                    color: Theme.accentBase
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
                        color: Theme.accentBase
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
                    color: Theme.fgSecondary
                    wrapMode: Text.WrapAnywhere
                    Layout.fillWidth: true
                }
                Text {
                    text: "Completed songs are ready to play offline."
                    color: Theme.accentBase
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
                        color: Theme.fgSecondary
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
                        Text { text: modelData.status; color: Theme.fgSecondary }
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
                    color: Theme.accentBase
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
        Rectangle {
            id: player
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 128
            radius: 24
            color: Theme.bgRaised
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 28
                color: parent.color
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 28
                anchors.rightMargin: 28
                spacing: 20
                RowLayout {
                    Layout.preferredWidth: Math.max(270, root.viewW * .27)
                    spacing: 15
                    Artwork {
                        source: root.song.artwork || ""
                        visible: !(root.st.preferences || {}).hidePlayerArtwork
                        Layout.preferredWidth: 76
                        Layout.preferredHeight: 76
                        radius: 13
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 7
                        Text {
                            text: root.song.title || "No song playing"
                            color: "white"
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: root.song.artist || "Choose something to listen to"
                            color: Theme.fgSecondary
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                    ActionButton {
                        text: root.song.liked ? "♥" : "♡"
                        enabled: !!root.song.id
                        hint: "Like song"
                        onClicked: backend.action("like", {
                                "item": root.song
                            })
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 15
                        ActionButton {
                            text: "⤨"
                            selected: root.pb.shuffle || false
                            hint: "Shuffle"
                            onClicked: backend.action("command", {
                                    "name": "shuffle",
                                    "enabled": !root.pb.shuffle
                                })
                        }
                        ActionButton {
                            text: "◀│"
                            hint: "Previous"
                            onClicked: backend.action("previous")
                        }
                        ActionButton {
                            text: root.pb.playing ? "Ⅱ" : "▶"
                            hint: "Play or pause"
                            primary: true
                            radius: 28
                            implicitWidth: 55
                            implicitHeight: 55
                            font.pixelSize: 21
                            onClicked: backend.action(root.pb.playing ? "pause" : "resume")
                        }
                        ActionButton {
                            text: "│▶"
                            hint: "Next"
                            onClicked: backend.action("next")
                        }
                        ActionButton {
                            text: root.pb.repeat === 1 ? "↻¹" : "↻"
                            selected: (root.pb.repeat || 0) !== 0
                            hint: "Repeat"
                            onClicked: backend.action("command", {
                                    "name": "repeat",
                                    "mode": ((root.pb.repeat || 0) + 1) % 3
                                })
                        }
                    }
                    RowLayout {
                        spacing: 10
                        Layout.fillWidth: true
                        Text {
                            text: root.time(seek.pressed ? seek.value : root.playbackPosition)
                            color: Theme.accentBase
                            font.pixelSize: 10
                        }
                        Slider {
                            id: seek
                            Layout.fillWidth: true
                            from: 0
                            to: Math.max(1, root.pb.duration || 0)
                            enabled: (root.pb.duration || 0) > 0 && (!root.st.hasTarget || root.st.connected)
                            property bool dragged: false
                            property string trackAtPress: ""
                            property real requestedPosition: 0
                            Binding on value {
                                when: !seek.pressed
                                value: root.playbackPosition
                                restoreMode: Binding.RestoreNone
                            }
                            onPressedChanged: {
                                if (pressed) {
                                    dragged = false
                                    trackAtPress = root.song.id || ""
                                } else if (dragged && trackAtPress === root.song.id) {
                                    backend.action("seek", {"position": requestedPosition})
                                }
                            }
                            onMoved: {
                                if (pressed) {
                                    dragged = true
                                    requestedPosition = value
                                } else
                                    backend.action("seek", {"position": value})
                            }
                            implicitHeight: 22
                            background: Rectangle {
                                x: seek.leftPadding
                                y: seek.topPadding + seek.availableHeight / 2 - height / 2
                                width: seek.availableWidth
                                height: 3
                                radius: 2
                                color: "#363636"
                                Rectangle {
                                    width: seek.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2
                                    color: Theme.fgPrimary
                                }
                            }
                            handle: Rectangle {
                                x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                                y: seek.topPadding + seek.availableHeight / 2 - height / 2
                                width: 10
                                height: 10
                                radius: 5
                                color: "white"
                                visible: seek.hovered || seek.pressed
                            }
                        }
                        Text {
                            text: root.time(root.pb.duration)
                            color: Theme.accentBase
                            font.pixelSize: 10
                        }
                    }
                }
                RowLayout {
                    spacing: 1
                    Layout.preferredWidth: root.viewW < 1250 ? 205 : 265
                    Layout.alignment: Qt.AlignRight
                    ActionButton {
                        text: "≋"
                        hint: "Lyrics"
                        onClicked: {
                            backend.action("lyrics");
                            lyrics.open();
                        }
                    }
                    ActionButton {
                        text: "☷"
                        hint: "Queue"
                        selected: root.queueOpen
                        onClicked: root.queueOpen = !root.queueOpen
                    }
                    ActionButton {
                        text: "▣"
                        hint: root.st.connected ? root.st.renderer : "Available devices"
                        onClicked: root.navigate("Available devices")
                    }
                    ActionButton {
                        text: volume.value === 0 ? "◌" : "◖"
                        hint: "Mute"
                        enabled: !root.st.hasTarget || (root.pb.deviceVolume || {}).remoteControllable !== false
                        onClicked: backend.action("volume", {
                                "value": volume.value === 0 ? 75 : 0
                            })
                    }
                    Slider {
                        id: volume
                        enabled: !root.st.hasTarget || (root.pb.deviceVolume || {}).remoteControllable !== false
                        Layout.fillWidth: true
                        implicitHeight: 28
                        from: 0
                        to: 100
                        property bool sendPending: false
                        property int lastSent: -1
                        // The backend echoes every volume change back as a full playback
                        // state. While the user is interacting, the handle follows the
                        // pointer locally and only follows the backend value afterwards.
                        Binding on value {
                            when: !volumeArea.pressed && !volumeSend.running && !volumeSettle.running
                            value: (root.pb.deviceVolume || {}).level === undefined ? 75 : root.pb.deviceVolume.level
                            restoreMode: Binding.RestoreNone
                        }
                        function send() {
                            const level = Math.round(value)
                            if (level === lastSent)
                                return
                            lastSent = level
                            backend.action("volume", {
                                "value": level
                            })
                        }
                        // Keyboard and wheel input still arrive through the Slider itself.
                        onMoved: send()
                        // Pointer input: jump straight to the clicked position, then follow the drag.
                        // Updates are limited to ~20 per second so the backend is not flooded.
                        Timer {
                            id: volumeSend
                            interval: 50
                            onTriggered: {
                                if (volume.sendPending) {
                                    volume.sendPending = false
                                    volume.send()
                                    volumeSend.start()
                                }
                            }
                        }
                        Timer {
                            id: volumeSettle
                            interval: 400
                        }
                        MouseArea {
                            id: volumeArea
                            anchors.fill: parent
                            enabled: volume.enabled
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            function setFromPointer(x) {
                                const handleWidth = volume.handle ? volume.handle.width : 0
                                const travel = Math.max(1, volume.availableWidth - handleWidth)
                                const fraction = Math.max(0, Math.min(1, (x - volume.leftPadding - handleWidth / 2) / travel))
                                volume.value = volume.from + fraction * (volume.to - volume.from)
                                if (volumeSend.running)
                                    volume.sendPending = true
                                else {
                                    volume.send()
                                    volumeSend.start()
                                }
                            }
                            onPressed: mouse => {
                                // The level may have changed elsewhere (mute button, remote device).
                                volume.lastSent = -1
                                setFromPointer(mouse.x)
                            }
                            onPositionChanged: mouse => {
                                if (pressed)
                                    setFromPointer(mouse.x)
                            }
                            onReleased: {
                                volume.sendPending = false
                                volume.send()
                                volumeSettle.restart()
                            }
                            onCanceled: {
                                volume.sendPending = false
                                volumeSettle.restart()
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            visible: root.toast.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: player.top
            anchors.bottomMargin: 18
            width: Math.min(root.viewW - 70, toastText.implicitWidth + 40)
            height: toastText.implicitHeight + 28
            color: "#292929"
            radius: 12
            z: 50
            Text {
                id: toastText
                anchors.centerIn: parent
                width: parent.width - 36
                text: root.toast
                wrapMode: Text.WordWrap
                color: "white"
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
            }
        }
        FileDialog {
            id: backupSave
            title: "Save Velune backup"
            fileMode: FileDialog.SaveFile
            defaultSuffix: "velune.json"
            nameFilters: ["Velune backup (*.velune.json)"]
            onAccepted: backend.action("backupExport", {"url": selectedFile.toString()})
        }
        FileDialog {
            id: backupOpen
            title: "Open Velune backup"
            fileMode: FileDialog.OpenFile
            nameFilters: ["Velune backup (*.velune.json *.json)"]
            onAccepted: backend.action("backupInspect", {"url": selectedFile.toString()})
        }
        Dialog {
            id: restoreConfirmation
            parent: Overlay.overlay
            anchors.centerIn: parent
            scale: root.uiScale
            width: Math.min(500, root.popupLimitW)
            title: "Restore this backup?"
            modal: true
            standardButtons: Dialog.Cancel | Dialog.Ok
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "Backup: " + ((root.st.restorePreview || {}).createdAt || "Unknown date") + "\n" +
                    ((root.st.restorePreview || {}).likes || 0) + " liked songs · " + ((root.st.restorePreview || {}).playlists || 0) + " playlists\n\n" +
                    "Saved library and settings will be replaced, and Velune will restart. Music files and sign-in sessions are kept. A recovery snapshot of the current data is saved first."
            }
            onAccepted: backend.action("backupRestore")
        }
        FolderDialog {
            id: downloadFolder
            objectName: "downloadFolderDialog"
            // Keep native dialogs enabled; the desktop platform theme provides the picker.
            title: "Choose where to save your downloads"
            onAccepted: root.saveDownloadFolder(selectedFolder.toString())
            onRejected: root.pendingDownloads = []
        }
        FileDialog {
            id: importDialog
            title: "Import local audio"
            fileMode: FileDialog.OpenFiles
            nameFilters: ["Audio (*.mp3 *.m4a *.flac *.ogg *.wav *.opus *.aac)"]
            onAccepted: {
                let paths = [];
                for (let i = 0; i < selectedFiles.length; i++)
                    paths.push(selectedFiles[i].toString());
                backend.action("import", {
                        "urls": paths
                    });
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
        Dialog {
            id: collection
            parent: Overlay.overlay
            anchors.centerIn: parent
            scale: root.uiScale
            width: Math.min(850, root.popupLimitW)
            height: Math.min(650, root.popupLimitH)
            title: root.st.collectionTitle || "Collection"
            modal: true
            standardButtons: Dialog.Close
            ColumnLayout {
                anchors.fill: parent
                RowLayout {
                    ActionButton {
                        text: "Play all"
                        primary: true
                        enabled: root.collectionItems.length > 0
                        onClicked: root.playItems(root.collectionItems, 0)
                    }
                    ActionButton {
                        text: "Download all"
                        enabled: root.collectionItems.length > 0 && !root.st.collectionBusy
                        onClicked: root.downloadItems(root.collectionItems)
                    }
                    BusyIndicator {
                        running: root.st.collectionBusy || false
                        implicitWidth: 30
                        implicitHeight: 30
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.collectionItems
                    delegate: TrackRow {
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        entry: modelData
                        number: index
                        onActivated: root.playItems(root.collectionItems, index)
                        onMenuRequested: root.menuItem(modelData)
                    }
                    ScrollBar.vertical: ScrollBar {
                    }
                }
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
            color: queueHover.hovered ? Theme.bgElevated : "transparent"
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
                        color: queueTrack.current ? Theme.accentBase : Theme.fgPrimary
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: queueTrack.entry.artist || (queueTrack.entry.artists || []).map(function(a) {
                            return typeof a === "string" ? a : a.name || "";
                        }).join(", ")
                        color: Theme.fgSecondary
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
        Rectangle {
            id: queuePanel
            visible: root.queueOpen
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.topMargin: 68
            anchors.bottom: player.top
            anchors.bottomMargin: 8
            width: Math.min(400, root.viewW * 0.32)
            radius: 8
            color: Theme.bgRaised
            border.width: 1
            border.color: Theme.bgElevated
            property bool showRecent: false
            readonly property int nextIndex: Math.max(0, (root.pb.index ?? -1) + 1)
            readonly property var upcoming: (root.pb.queue || []).slice(nextIndex)
            Shortcut {
                sequence: "Escape"
                enabled: root.queueOpen && !trackMenu.visible
                onActivated: root.queueOpen = false
            }
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 16
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Repeater {
                        model: ["Queue", "Recently played"]
                        delegate: ActionButton {
                            id: queueTab
                            required property int index
                            required property string modelData
                            text: modelData
                            selected: queuePanel.showRecent === (index === 1)
                            font.bold: true
                            padding: 4
                            onClicked: queuePanel.showRecent = index === 1
                            background: Item {
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 2
                                    color: Theme.accentBase
                                    visible: queueTab.selected
                                }
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                    ActionButton {
                        text: "×"
                        hint: "Close queue"
                        font.pixelSize: 24
                        implicitWidth: 30
                        onClicked: root.queueOpen = false
                    }
                }
                ListView {
                    id: queueList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: queuePanel.showRecent ? (root.st.recentlyPlayed || []) : queuePanel.upcoming
                    onModelChanged: positionViewAtBeginning()
                    header: Column {
                        width: queueList.width
                        spacing: 8
                        Text {
                            visible: !queuePanel.showRecent
                            text: "Now playing"
                            color: Theme.fgPrimary
                            font.pixelSize: 15
                            font.bold: true
                            topPadding: 12
                        }
                        QueueTrack {
                            visible: !queuePanel.showRecent && !!root.song.id
                            width: parent.width
                            entry: root.song
                            current: true
                            onActivated: backend.action(root.pb.playing ? "pause" : "resume")
                            onMenuRequested: root.menuItem(root.song, root.pb.index)
                        }
                        Text {
                            visible: !queuePanel.showRecent && !root.song.id
                            text: "No song playing"
                            color: Theme.fgSecondary
                            bottomPadding: 12
                        }
                        RowLayout {
                            width: parent.width
                            height: 56
                            Text {
                                Layout.fillWidth: true
                                text: queuePanel.showRecent ? "Recently played" : "Next up"
                                color: Theme.fgPrimary
                                font.pixelSize: 15
                                font.bold: true
                            }
                            ActionButton {
                                visible: !queuePanel.showRecent && (root.pb.queue || []).length > 0
                                text: "Clear"
                                hint: "Clear queue"
                                onClicked: backend.action("command", {"name": "clear"})
                            }
                        }
                    }
                    delegate: QueueTrack {
                        required property var modelData
                        required property int index
                        width: queueList.width
                        entry: modelData
                        onActivated: {
                            if (queuePanel.showRecent) root.playItems([modelData], 0);
                            else backend.action("command", {
                                "name": "seek", "index": queuePanel.nextIndex + index, "position": 0
                            });
                        }
                        onMenuRequested: root.menuItem(modelData, queuePanel.showRecent ? -1 : queuePanel.nextIndex + index)
                    }
                    footer: Text {
                        width: queueList.width
                        visible: queueList.count === 0
                        text: queuePanel.showRecent ? "No recently played songs" : "No more songs in the queue"
                        color: Theme.fgSecondary
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                        padding: 4
                    }
                    ScrollBar.vertical: ScrollBar {}
                }
            }
        }
        Dialog {
            id: lyrics
            readonly property string songId: root.st.playback?.song?.id || ""
            onSongIdChanged: if (visible) backend.action("lyrics")
            parent: Overlay.overlay
            anchors.centerIn: parent
            scale: root.uiScale
            width: Math.min(700, root.popupLimitW)
            height: Math.min(650, root.popupLimitH)
            title: "Lyrics"
            modal: true
            standardButtons: Dialog.Close
            readonly property var lines: {
                const rows = []
                const raw = root.st.lyrics || ""
                const offset = raw.match(/\[offset:\s*([+-]?\d+)\s*\]/i)
                for (const line of raw.split("\n")) {
                    const timestamps = /^\s*((?:\[\d+:[0-5]\d(?:[.:]\d{1,3})?\])+)(.*)$/.exec(line)
                    if (!timestamps) continue
                    const pattern = /\[(\d+):([0-5]\d)(?:[.:](\d{1,3}))?\]/g
                    let tag
                    while ((tag = pattern.exec(timestamps[1])) !== null) {
                        const ms = (Number(tag[1]) * 60 + Number(tag[2])) * 1000
                                 + Number(((tag[3] || "") + "000").slice(0, 3))
                        rows.push({time: ms - (offset ? Number(offset[1]) : 0), text: timestamps[2].trim()})
                    }
                }
                return rows.sort((a, b) => a.time - b.time)
            }
            contentItem: Item {
                ListView {
                    id: timedLyrics
                    anchors.fill: parent
                    clip: true
                    visible: lyrics.lines.length > 0
                    model: lyrics.lines
                    currentIndex: {
                        if (!lyrics.visible) return -1
                        const rows = lyrics.lines
                        const position = root.playbackPosition
                        let lo = 0, hi = rows.length
                        while (lo < hi) {
                            const mid = Math.floor((lo + hi) / 2)
                            if (rows[mid].time <= position) lo = mid + 1
                            else hi = mid
                        }
                        return lo - 1
                    }
                    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Center)
                    delegate: Text {
                        required property var modelData
                        width: timedLyrics.width
                        padding: 8
                        text: modelData.text
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        font.pixelSize: (root.st.preferences || {}).lyricsFontSize || 18
                        lineHeight: (root.st.preferences || {}).lyricsLineHeight || 1.4
                        font.bold: ListView.isCurrentItem
                        color: ListView.isCurrentItem ? "white" : Theme.fgSecondary
                    }
                }
                ScrollView {
                    id: lyricsScroll
                    visible: !timedLyrics.visible
                    anchors.fill: parent
                    contentWidth: availableWidth
                    Text {
                        width: lyricsScroll.availableWidth
                        text: root.st.lyrics || "No lyrics are available for this song yet."
                        font.pixelSize: (root.st.preferences || {}).lyricsFontSize || 18
                        lineHeight: (root.st.preferences || {}).lyricsLineHeight || 1.4
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        color: Theme.fgPrimary
                    }
                }
            }
        }
        Dialog {
            id: playlistEditor
            parent: Overlay.overlay
            anchors.centerIn: parent
            scale: root.uiScale
            width: Math.min(440, root.popupLimitW)
            title: root.selectedItem.id ? "Rename playlist" : "New playlist"
            modal: true
            standardButtons: Dialog.Save | Dialog.Cancel
            TextField {
                id: playlistTitle
                width: parent.width
                placeholderText: "Playlist name"
                maximumLength: 200
            }
            onAccepted: if (playlistTitle.text.trim())
                backend.action("playlistSave", {
                        "id": root.selectedItem.id || "",
                        "title": playlistTitle.text,
                        "items": root.selectedItem.localTracks || root.selectedItem.songs || []
                    })
        }
        Dialog {
            id: tagEditor
            parent: Overlay.overlay
            anchors.centerIn: parent
            scale: root.uiScale
            width: Math.min(440, root.popupLimitW)
            title: "Playlist tags"
            modal: true
            standardButtons: Dialog.Save | Dialog.Cancel
            TextField {
                id: tagText
                width: parent.width
                placeholderText: "Comma-separated tags"
            }
            onAccepted: backend.action("tags", {
                    "id": root.selectedItem.id,
                    "tags": tagText.text.split(",").map(function (t) {
                            return t.trim();
                        }).filter(function (t) {
                            return t.length > 0;
                        })
                })
        }
        Dialog {
            id: addPlaylist
            parent: Overlay.overlay
            anchors.centerIn: parent
            scale: root.uiScale
            width: Math.min(440, root.popupLimitW)
            height: Math.min(400, root.popupLimitH)
            title: "Add to playlist"
            modal: true
            standardButtons: Dialog.Close
            ListView {
                anchors.fill: parent
                model: root.st.playlists || []
                delegate: ActionButton {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.title || "Playlist"
                    onClicked: {
                        backend.action("playlistAdd", {
                                "id": modelData.id,
                                "item": root.selectedItem
                            });
                        addPlaylist.close();
                    }
                }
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
