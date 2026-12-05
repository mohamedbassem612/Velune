import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0
ColumnLayout {
    id: page
    property var st: ({})
    property string lastSentSearchQuery: ""
    property real uiScale: 1.0
    property var menuItem
    property var openItem
    property var openMood
    property var closeMood
    property alias searchInput: searchField
    readonly property var category: page.st.moodCategory || ({})
    readonly property bool categoryOpen: !!category.title
    function focusSearch() {
        searchField.forceActiveFocus()
    }
    function moodSections() {
        var moods = page.st.moods || []
        var sections = []
        for (var i = 0; i < moods.length; ++i) {
            var name = moods[i].section || "Moods & moments"
            if (sections.indexOf(name) < 0)
                sections.push(name)
        }
        return sections
    }
    function moodsFor(section) {
        var moods = page.st.moods || []
        var result = []
        for (var i = 0; i < moods.length; ++i) {
            if ((moods[i].section || "Moods & moments") === section)
                result.push(moods[i])
        }
        return result
    }
    function moodColor(value) {
        if (typeof value === "string" && value.length)
            return value
        if (typeof value === "number" && value !== 0) {
            var c = value >>> 0
            return Qt.rgba(
                ((c >> 16) & 255) / 255,
                ((c >> 8) & 255) / 255,
                (c & 255) / 255,
                1
            )
        }
        return "#292929"
    }
    readonly property bool grouped: true
    component GroupSection: ColumnLayout {
        id: sec
        property string heading: ""
        property string kindKey: ""
        property var items: []
        property bool busy: false
        property bool hasMore: false
        property bool single: false
        readonly property int shown: single ? items.length : Math.min(items.length, kindKey === "songs" ? 4 : 5)
        Layout.fillWidth: true
        spacing: 8
        visible: items.length > 0 || busy
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: sec.heading
                color: "white"
                font.pixelSize: 21
                font.weight: Font.Bold
            }
            ActionButton {
                visible: !sec.single && sec.items.length > sec.shown
                text: "Show all"
                onClicked: backend.action("groupedShowAll", { "kind": sec.kindKey })
            }
        }
        Repeater {
            model: sec.kindKey === "songs" ? sec.items.slice(0, sec.shown) : []
            delegate: Loader {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                sourceComponent: songRow
                onLoaded: {
                    item.entry = modelData || ({})
                    item.idx = index
                }
            }
        }
        ListView {
            visible: sec.kindKey !== "songs" && !sec.single
            Layout.fillWidth: true
            Layout.preferredHeight: 215
            orientation: ListView.Horizontal
            spacing: 18
            clip: true
            interactive: true
            model: sec.kindKey !== "songs" ? sec.items : []
            delegate: Loader {
                required property var modelData
                sourceComponent: cardItem
                onLoaded: item.entry = modelData || ({})
            }
        }
        Flow {
            visible: sec.kindKey !== "songs" && sec.single
            Layout.fillWidth: true
            spacing: 18
            Repeater {
                model: sec.kindKey !== "songs" && sec.single ? sec.items : []
                delegate: Loader {
                    required property var modelData
                    sourceComponent: cardItem
                    onLoaded: item.entry = modelData || ({})
                }
            }
        }
        Text {
            visible: sec.busy && sec.items.length === 0
            text: "Loading…"
            color: "#777777"
            font.pixelSize: 14
        }
        ActionButton {
            visible: sec.single && sec.hasMore
            text: sec.busy ? "Loading…" : "Load more"
            onClicked: backend.action("groupedMore", { "kind": sec.kindKey })
        }
    }
    Component {
        id: cardItem
        Item {
            id: citem
            property var entry: ({})
            readonly property bool round: (entry.kind || "") === "artist"
            width: 150
            height: 205
            ColumnLayout {
                anchors.fill: parent
                spacing: 6
                Rectangle {
                    Layout.preferredWidth: 150
                    Layout.preferredHeight: 150
                    radius: citem.round ? 75 : 10
                    color: "#292929"
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: citem.entry.thumbnail || ""
        fillMode: Image.PreserveAspectCrop
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: citem.entry.title || ""
                    color: "white"
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    horizontalAlignment: citem.round ? Text.AlignHCenter : Text.AlignLeft
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: citem.round ? "Artist" : (citem.entry.subtitle || "")
                    color: "#9a9a9a"
                    font.pixelSize: 12
                    horizontalAlignment: citem.round ? Text.AlignHCenter : Text.AlignLeft
                    elide: Text.ElideRight
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: page.openItem(citem.entry)
            }
        }
    }
    Component {
        id: topCard
        Rectangle {
            id: tc
            property var entry: ({})
            implicitHeight: 230
            radius: 14
            color: "#161616"
            ColumnLayout {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.top: parent.top
                anchors.margins: 22
                spacing: 8
                Rectangle {
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 100
                    radius: (tc.entry.kind || "") === "artist" ? 50 : 8
                    color: "#292929"
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: tc.entry.thumbnail || ""
        fillMode: Image.PreserveAspectCrop
                    }
                }
                Item { Layout.fillHeight: true }
                Text {
                    text: tc.entry.title || ""
                    color: "white"
                    font.pixelSize: 30
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    Layout.maximumWidth: tc.width - 44
                }
                Text {
                    text: ((tc.entry.kind || "") + "").toUpperCase() + ((tc.entry.kind || "") === "artist" ? "" : "  " + (tc.entry.subtitle || ""))
                    color: "#9a9a9a"
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    Layout.maximumWidth: tc.width - 44
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: page.openItem(tc.entry)
            }
        }
    }
    Component {
        id: songRow
        TrackRow {
            property int idx: 0
            width: parent ? parent.width : 400
            number: idx
            onActivated: page.openItem(entry)
            onMenuRequested: page.menuItem(entry)
        }
    }
    Component {
        id: mediaRow
        Rectangle {
            id: mrow
            property var entry: ({})
            property int idx: 0
            width: parent ? parent.width : 400
            implicitHeight: 62
            radius: 10
            color: mouse.containsMouse ? "#1f1f1f" : "transparent"
            RowLayout {
                anchors.fill: parent
                anchors.margins: 6
                spacing: 12
                Rectangle {
                    Layout.preferredWidth: 50
                    Layout.preferredHeight: 50
                    radius: mrow.entry.kind === "artist" ? 25 : 6
                    color: "#292929"
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: mrow.entry.thumbnail || ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: mrow.entry.title || ""
                        color: "white"
                        font.pixelSize: 15
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: mrow.entry.subtitle || ""
                        color: "#9a9a9a"
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: page.openItem(mrow.entry)
            }
        }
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
        onAccepted: {
            if (text.trim().length === 0)
                return
            backend.action("search", {
                "query": text,
                "submit": true
            })
        }
        onTextEdited: liveSearchTimer.restart()
        Timer {
            id: liveSearchTimer
            interval: 300
            onTriggered: {
                var query = searchField.text.trim()
                if (query.length === 0 || query === page.lastSentSearchQuery)
                    return

                page.lastSentSearchQuery = query
                backend.action("search", {
                    "query": searchField.text
                })
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        ActionButton {
            text: page.st.searchBusy ? "Searching…" : "Search"
            primary: true
            onClicked: {
                if (searchField.text.trim().length === 0)
                    return
                backend.action("search", {
                    "query": searchField.text
                })
            }
        }
        Item {
            Layout.fillWidth: true
        }
        BusyIndicator {
            running: page.st.searchBusy || false
            implicitWidth: 28
            implicitHeight: 28
        }
    }
    ScrollView {
        id: moodsView
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        visible: searchField.text.trim().length === 0 &&
                 !page.categoryOpen
        ScrollBar.vertical.policy: ScrollBar.AsNeeded
        ColumnLayout {
            width: moodsView.availableWidth
            spacing: 25
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 10
                visible: (page.st.recentSearches || []).length > 0
                Text {
                    text: "Recent searches"
                    color: "white"
                    font.pixelSize: 21
                    font.weight: Font.Bold
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 10

                    Repeater {
                        model: page.st.recentSearches || []

                        delegate: Rectangle {
                            id: recentCard
                            required property var modelData

                            width: 240
                            height: 72
                            radius: 12
                            color: "#161616"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 30
                                spacing: 10

                                Item {
                                    Layout.preferredWidth: 48
                                    Layout.preferredHeight: 48

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: recentCard.modelData.kind === "artist" ? 24 : 8
                                        color: "#292929"
                                        visible: !recentCard.modelData.isQuery
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            source: recentCard.modelData.thumbnail || ""
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            visible: source.toString().length > 0
                                        }
                                    }

                                    Item {
                                        anchors.fill: parent
                                        visible: !!recentCard.modelData.isQuery

                                        Rectangle {
                                            width: 18
                                            height: 18
                                            radius: 9
                                            color: "transparent"
                                            border.width: 2
                                            border.color: "#9a9a9a"
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: -3
                                            anchors.verticalCenterOffset: -3
                                        }

                                        Rectangle {
                                            width: 11
                                            height: 2
                                            radius: 1
                                            color: "#9a9a9a"
                                            anchors.centerIn: parent
                                            anchors.horizontalCenterOffset: 10
                                            anchors.verticalCenterOffset: 10
                                            rotation: 45
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3

                                    Text {
                                        Layout.fillWidth: true
                                        text: recentCard.modelData.title || ""
                                        color: "white"
                                        font.pixelSize: 15
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: {
                                            var entry = recentCard.modelData
                                            if (entry.subtitle && entry.subtitle.length > 0)
                                                return entry.subtitle
                                            if (entry.isQuery)
                                                return "Search"

                                            var kind = entry.kind || ""
                                            return kind.length > 0
                                                    ? kind.charAt(0).toUpperCase() + kind.slice(1)
                                                    : ""
                                        }
                                        color: "#9a9a9a"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (recentCard.modelData.isQuery) {
                                        searchField.text = recentCard.modelData.title
                                        backend.action("search", {
                                            "query": recentCard.modelData.title,
                                            "submit": true
                                        })
                                    } else {
                                        page.openItem(recentCard.modelData.item)
                                    }
                                }
                            }

                            Rectangle {
                                width: 20
                                height: 20
                                radius: 10
                                color: "transparent"
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 5
                                anchors.rightMargin: 5
                                z: 2

                                Rectangle {
                                    width: 11
                                    height: 1.5
                                    radius: 1
                                    color: "#9a9a9a"
                                    anchors.centerIn: parent
                                    rotation: 45
                                }

                                Rectangle {
                                    width: 11
                                    height: 1.5
                                    radius: 1
                                    color: "#9a9a9a"
                                    anchors.centerIn: parent
                                    rotation: -45
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        backend.action("recentSearchRemove", {
                                            "kind": recentCard.modelData.kind,
                                            "id": recentCard.modelData.id,
                                            "title": recentCard.modelData.title
                                        })
                                    }
                                }
                            }
                        }
                    }
                }
                ActionButton {
                    text: "Clear history"
                    onClicked: backend.action("historyClear")
                }
            }
            Repeater {
                model: page.moodSections()
                delegate: ColumnLayout {
                    required property string modelData
                    readonly property string sectionName: modelData
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        text: modelData
                        color: "white"
                        font.pixelSize: 21
                        font.weight: Font.Bold
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: Math.max(1, Math.floor(
                            moodsView.availableWidth / 190
                        ))
                        columnSpacing: 12
                        rowSpacing: 12
                        Repeater {
                            model: page.moodsFor(sectionName)
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 108
                                radius: 12
                                color: page.moodColor(modelData.color)
                                clip: true
                                Rectangle {
                                    anchors.fill: parent
                                    color: "#18000000"
                                    radius: parent.radius
                                }
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 13
                                    text: modelData.title
                                    color: "white"
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (page.openMood)
                                            page.openMood(
                                                modelData.title,
                                                modelData.params
                                            )
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                visible: (page.st.moods || []).length === 0
                text: "Loading moods and genres…"
                color: "#777777"
                font.pixelSize: 14
            }
            Item {
                Layout.fillWidth: true
                implicitHeight: 15
            }
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 16
        visible: page.categoryOpen
        RowLayout {
            Layout.fillWidth: true
            ActionButton {
                text: "← Back"
                onClicked: {
                    if (page.closeMood)
                        page.closeMood()
                }
            }
            Text {
                Layout.fillWidth: true
                text: page.category.title || ""
                color: "white"
                font.pixelSize: 25
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
        }
        ListView {
            id: categoryShelves
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 24
            model: page.category.shelves || []
            delegate: ColumnLayout {
                required property var modelData
                width: ListView.view.width
                spacing: 10
                Text {
                    text: modelData.title || "More"
                    color: "white"
                    font.pixelSize: 20
                    font.weight: Font.Bold
                }
                Repeater {
                    model: modelData.items || []
                    delegate: TrackRow {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        entry: modelData
                        number: index
                        onActivated: page.openItem(modelData)
                        onMenuRequested: page.menuItem(modelData)
                    }
                }
            }
            Label {
                anchors.centerIn: parent
                visible: categoryShelves.count === 0
                text: "Loading category…"
                color: "#777777"
            }
            ScrollBar.vertical: ScrollBar {}
        }
    }
    ScrollView {
        id: groupedView
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        visible: searchField.text.trim().length > 0 &&
                 !page.categoryOpen && page.grouped
        ScrollBar.vertical.policy: ScrollBar.AsNeeded
        ColumnLayout {
            width: groupedView.availableWidth
            spacing: 18
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { "label": "All", "value": "all" },
                        { "label": "Songs", "value": "songs" },
                        { "label": "Artists", "value": "artists" },
                        { "label": "Albums", "value": "albums" },
                        { "label": "Playlists", "value": "playlists" }
                    ]
                    delegate: ActionButton {
                        required property var modelData
                        text: modelData.label
                        primary: (page.st.groupedFilter || "all") === modelData.value
                        onClicked: backend.action("groupedFilter", { "filter": modelData.value })
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 24
                visible: !page.st.groupedVisibleKind && !!page.st.groupedTop && !!page.st.groupedTop.title
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 8
                    Text {
                        text: "Top result"
                        color: "white"
                        font.pixelSize: 21
                        font.weight: Font.Bold
                    }
                    Loader {
                        id: topLoader
                        Layout.fillWidth: true
                        sourceComponent: topCard
                        Binding {
                            target: topLoader.item
                            property: "entry"
                            value: page.st.groupedTop || ({})
                            when: topLoader.item !== null
                        }
                    }
                }
                GroupSection {
                    heading: "Songs"
                    kindKey: "songs"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1.4
                    Layout.alignment: Qt.AlignTop
                    items: page.st.groupedSongs || []
                    busy: !!page.st.groupedSongsBusy
                    hasMore: !!page.st.groupedSongsContinuation
                    single: false
                }
            }
            GroupSection {
                heading: "Songs"
                kindKey: "songs"
                items: page.st.groupedSongs || []
                busy: !!page.st.groupedSongsBusy
                hasMore: !!page.st.groupedSongsContinuation
                single: page.st.groupedVisibleKind === "songs"
                visible: single
            }
            GroupSection {
                heading: "Artists"
                kindKey: "artists"
                items: page.st.groupedArtists || []
                busy: !!page.st.groupedArtistsBusy
                hasMore: !!page.st.groupedArtistsContinuation
                single: page.st.groupedVisibleKind === "artists"
                visible: (!page.st.groupedVisibleKind || single) && (items.length > 0 || busy)
            }
            GroupSection {
                heading: "Albums"
                kindKey: "albums"
                items: page.st.groupedAlbums || []
                busy: !!page.st.groupedAlbumsBusy
                hasMore: !!page.st.groupedAlbumsContinuation
                single: page.st.groupedVisibleKind === "albums"
                visible: (!page.st.groupedVisibleKind || single) && (items.length > 0 || busy)
            }
            GroupSection {
                heading: "Playlists"
                kindKey: "playlists"
                items: page.st.groupedPlaylists || []
                busy: !!page.st.groupedPlaylistsBusy
                hasMore: !!page.st.groupedPlaylistsContinuation
                single: page.st.groupedVisibleKind === "playlists"
                visible: (!page.st.groupedVisibleKind || single) && (items.length > 0 || busy)
            }
            Text {
                visible: !page.st.groupedSearchBusy && !(page.st.groupedSongs || []).length && !(page.st.groupedArtists || []).length && !(page.st.groupedAlbums || []).length && !(page.st.groupedPlaylists || []).length
                text: "No results"
                color: "#777777"
            }
            Item { implicitHeight: 15 }
        }
    }
    ListView {
        id: searchResults
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: searchField.text.trim().length > 0 &&
                 !page.categoryOpen && !page.grouped
        clip: true
        model: page.st.results || []
        spacing: 4
        delegate: TrackRow {
            required property var modelData
            required property int index
            width: ListView.view.width
            entry: modelData
            number: index
            onActivated: page.openItem(modelData)
            onMenuRequested: page.menuItem(modelData)
        }
        footer: ActionButton {
            text: "Load more"
            visible: !!page.st.continuation
            onClicked: backend.action("more")
        }
        ScrollBar.vertical: ScrollBar {}
        Label {
            anchors.centerIn: parent
            visible: parent.count === 0 && !page.st.searchBusy
            text: "No results"
            color: "#777777"
        }
    }
}
