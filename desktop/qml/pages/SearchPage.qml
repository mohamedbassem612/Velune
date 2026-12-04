import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0
ColumnLayout {
    id: page
    property var st: ({})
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
                "filter": searchFilter.currentValue,
                "source": searchSource.currentValue
            })
        }
        onTextEdited: suggestionTimer.restart()
        Timer {
            id: suggestionTimer
            interval: 220
            onTriggered: {
                if (searchField.text.trim().length > 0)
                    backend.action("suggest", {
                        "query": searchField.text
                    })
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        ComboBox {
            id: searchFilter
            popup.scale: page.uiScale
            popup.transformOrigin: Popup.TopLeft
            textRole: "label"
            valueRole: "value"
            model: [
                { "label": "Songs", "value": "songs" },
                { "label": "All", "value": "all" },
                { "label": "Albums", "value": "albums" },
                { "label": "Artists", "value": "artists" },
                { "label": "Playlists", "value": "playlists" },
                { "label": "Videos", "value": "videos" }
            ]
            onActivated: {
                if (searchField.text.trim().length > 0)
                    backend.action("search", {
                        "query": searchField.text,
                        "filter": currentValue
                    })
            }
        }
        ComboBox {
            id: searchSource
            popup.scale: page.uiScale
            popup.transformOrigin: Popup.TopLeft
            textRole: "label"
            valueRole: "value"
            model: [
                { "label": "Online", "value": "online" },
                { "label": "My library", "value": "library" },
                { "label": "Offline", "value": "offline" }
            ]
            onActivated: {
                if (searchField.text.trim().length > 0)
                    backend.action("search", {
                        "query": searchField.text,
                        "source": currentValue
                    })
            }
        }
        ActionButton {
            text: page.st.searchBusy ? "Searching…" : "Search"
            primary: true
            onClicked: {
                if (searchField.text.trim().length === 0)
                    return
                backend.action("search", {
                    "query": searchField.text,
                    "filter": searchFilter.currentValue,
                    "source": searchSource.currentValue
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
    Flow {
        Layout.fillWidth: true
        spacing: 5
        visible: !page.categoryOpen &&
                 searchField.activeFocus &&
                 searchField.text.length > 0
        Repeater {
            model: ((page.st.suggestions || {}).queries || []).slice(0, 5)
            delegate: ActionButton {
                required property string modelData
                text: modelData
                onClicked: {
                    searchField.text = modelData
                    backend.action("search", {
                        "query": modelData,
                        "filter": searchFilter.currentValue,
                        "source": searchSource.currentValue
                    })
                }
            }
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
                visible: (page.st.history || []).length > 0
                Text {
                    text: "Recent searches"
                    color: "white"
                    font.pixelSize: 21
                    font.weight: Font.Bold
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 7
                    Repeater {
                        model: page.st.history || []
                        delegate: ActionButton {
                            required property string modelData
                            text: modelData
                            onClicked: {
                                searchField.text = modelData
                                backend.action("search", {
                                    "query": modelData,
                                    "filter": searchFilter.currentValue,
                                    "source": searchSource.currentValue
                                })
                            }
                            onPressAndHold: backend.action("historyRemove", {
                                "query": modelData
                            })
                        }
                    }
                }
                ActionButton {
                    text: "Clear history"
                    visible: (page.st.history || []).length > 0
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
    ListView {
        id: searchResults
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: searchField.text.trim().length > 0 &&
                 !page.categoryOpen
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
