import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Item {
    id: root

    property var st
    property var items: []
    property var sections: []
    property var filters: []
    property var sortOptions: []
    property string selectedSection: "playlists"
    property string selectedScope: "all"
    property string selectedSort: "recents"
    property string selectedView: "grid"
    property string searchText: ""
    property var searchChanged: function(text) {}
    property var libraryFilter: function(section, scope) {}
    property var openItem: function(item) {}
    property var playItems: function(items, index) {}
    property var menuItem: function(item) {}
    property var navigate: function(name) {}
    property var sortChanged: function(sort) {}
    property var viewChanged: function(view) {}
    property var createAction: function() {}
    property var importAction: function() {}
    property var refreshAction: function() {}
    property var playCollection: function(entry) {}

    property color primaryText: Theme.fgPrimary
    property color secondaryText: Theme.fgSecondary
    property color surfaceColor: Theme.bgSurface
    property color borderColor: Theme.borderDefault

    function field(object, key, fallback) {
        if (!object || object[key] === undefined || object[key] === null)
            return fallback
        return object[key]
    }

    function itemTitle(item) {
        return field(item, "title", field(item, "name", ""))
    }

    function itemSubtitle(item) {
        return gridSubtitle(item)
    }

    readonly property bool isHistory: selectedSection === "history"
    readonly property string effectiveView: isHistory ? "list" : selectedView

    function kindOf(item) { return field(item, "kind", "") }
    function isArtist(item) { return kindOf(item) === "artist" }
    function isPinned(item) { return !!field(item, "bookmarked", false) || kindOf(item) === "auto" }
    function creatorOf(item) { return field(item, "artist", field(item, "creator", "")) }
    function yearOf(item) {
        const year = Number(field(item, "year", 0))
        return year > 0 ? String(year) : ""
    }
    function songsText(item) {
        const count = Number(field(item, "songCount", 0))
        return count > 0 ? count + (count === 1 ? " song" : " songs") : ""
    }
    function joinDot(parts) {
        return parts.filter(function(part) { return part && String(part).length > 0 }).join(" \u00b7 ")
    }

    // ShadeTube's cell lines: the grid card's line and the list row's second line.
    function gridSubtitle(item) {
        const kind = kindOf(item)
        if (kind === "artist")
            return "Artist"
        if (kind === "album")
            return joinDot([yearOf(item), "Album", creatorOf(item)])
        if (isHistory || kind === "song")
            return creatorOf(item)
        const songs = songsText(item)
        return songs.length > 0 ? songs : (creatorOf(item) || "Playlist")
    }

    function listSubtitle(item) {
        const kind = kindOf(item)
        if (kind === "artist")
            return "Artist"
        if (kind === "album")
            return joinDot(["Album", creatorOf(item), yearOf(item)])
        if (isHistory || kind === "song")
            return creatorOf(item)
        return joinDot(["Playlist", creatorOf(item), songsText(item)])
    }

    function relativeTime(ms) {
        const minutes = Math.floor((Date.now() - ms) / 60000)
        if (minutes < 1)
            return "just now"
        if (minutes < 60)
            return minutes + " min ago"
        const hours = Math.floor(minutes / 60)
        if (hours < 24)
            return hours + (hours === 1 ? " hour ago" : " hours ago")
        const days = Math.floor(hours / 24)
        if (days === 1)
            return "yesterday"
        if (days < 30)
            return days + " days ago"
        return new Date(ms).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
    }

    // The list's right-hand column: when it was last played / added, for those sorts.
    function metaText(item) {
        const time = Number(field(item, "metaTime", 0))
        if (time <= 0)
            return ""
        return selectedSort === "recents"
               ? relativeTime(time)
               : new Date(time).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
    }

    function sortLabel(value) {
        if (value === "added")
            return "Recently added"
        if (value === "alpha")
            return "Alphabetical"
        if (value === "creator")
            return selectedSection === "albums" ? "Artist" : "Creator"
        return "Recently played"
    }

    // Creator is not offered on Artists (an artist has no creator).
    function sortChoices() {
        const values = selectedSection === "artists"
                       ? ["recents", "added", "alpha"]
                       : ["recents", "added", "alpha", "creator"]
        return values.map(function(value) {
            return { "value": value, "label": sortLabel(value) }
        })
    }

    // "12 ITEMS" / "3 / 12 ITEMS" while the search narrows them.
    function countText() {
        const shown = visibleItems().length
        const total = Math.max(shown, Number(field(st, "libraryTotal", shown)))
        if (total <= 0)
            return ""
        const one = selectedSection === "albums" ? "album"
                    : selectedSection === "artists" ? "artist"
                    : selectedSection === "history" ? "song" : "item"
        const all = total + " " + one + (total === 1 ? "" : "s")
        return (shown === total ? all : shown + " / " + all).toUpperCase()
    }

    function itemArtwork(item) {
        return field(item, "artwork", field(item, "artworkSource", ""))
    }

    function visibleItems() {
        const result = []
        for (let i = 0; i < items.length; ++i) {
            const item = items[i]
            if (!item)
                continue
            result.push({
                "data": item,
                "sourceIndex": i
            })
        }
        return result
    }

    function applySection(section) {
        if (section === selectedSection)
            return
        selectedSection = section
        libraryFilter(section, selectedScope)
    }

    // The controller keeps one sort and one view per tab; selectedSort / selectedView follow what it reports.
    function selectSort(sort) {
        sortChanged(sort)
    }

    function selectView(view) {
        viewChanged(view)
    }

    Component.onCompleted: {
        let known = false
        for (let i = 0; i < sections.length; ++i) {
            if (root.field(sections[i], "value", "") === root.selectedSection)
                known = true
        }
        if (!known && sections.length > 0) {
            root.selectedSection = root.field(sections[0], "value", "playlists")
            root.libraryFilter(root.selectedSection, root.selectedScope)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        anchors.topMargin: 28
        anchors.bottomMargin: 16
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: "Your Library"
                color: root.primaryText
                font.pixelSize: 38
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
        }

        Item { Layout.preferredHeight: 18 }

        RowLayout {
            Layout.fillWidth: true
            spacing: 26

            Repeater {
                model: root.sections

                delegate: Item {
                    required property var modelData

                    implicitWidth: tabLabel.implicitWidth
                    implicitHeight: 34

                    property bool active: root.selectedSection ===
                                          root.field(modelData, "value", "")

                    Text {
                        id: tabLabel
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 9
                        text: root.field(modelData, "title",
                                         root.field(modelData, "label", ""))
                        color: parent.active ? root.primaryText : root.secondaryText
                        font.pixelSize: 15
                        font.weight: parent.active ? Font.DemiBold : Font.Normal
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 2
                        radius: 1
                        color: root.primaryText
                        visible: parent.active
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.applySection(
                            root.field(modelData, "value", ""))
                    }
                }
            }

            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: root.borderColor
        }

        Item { Layout.preferredHeight: 16 }

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            TextField {
                id: searchField

                Layout.preferredWidth: 320
                Layout.preferredHeight: 38
                placeholderText: "Search in Your Library"
                color: root.primaryText
                text: root.searchText
                leftPadding: 16
                rightPadding: 16
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: true
                font.pixelSize: 13

                background: Rectangle {
                    radius: height / 2
                    color: "transparent"
                    border.color: root.borderColor
                    border.width: 1
                }

                onTextChanged: {
                    root.searchText = text
                    root.searchChanged(text)
                }
            }

            Text {
                text: root.countText()
                color: root.secondaryText
                font.pixelSize: 11
                font.letterSpacing: 1
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: !root.isHistory
                text: "SORT"
                color: root.secondaryText
                font.pixelSize: 11
                font.letterSpacing: 1
            }

            ActionButton {
                id: sortButton

                visible: !root.isHistory
                text: root.sortLabel(root.selectedSort) + "  \u25be"
                onClicked: sortMenu.popup(sortButton, 0, sortButton.height + 6)
            }

            Menu {
                id: sortMenu

                Repeater {
                    model: root.sortChoices()

                    delegate: MenuItem {
                        required property var modelData

                        text: modelData.label
                        checkable: true
                        checked: modelData.value === root.selectedSort
                        onTriggered: root.selectSort(modelData.value)
                    }
                }
            }

            Rectangle {
                visible: !root.isHistory
                Layout.preferredWidth: 74
                Layout.preferredHeight: 34
                radius: height / 2
                color: "transparent"
                border.color: root.borderColor
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 2

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: height / 2
                        color: root.selectedView === "grid"
                               ? root.primaryText : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "\u25a6"
                            font.pixelSize: 14
                            color: root.selectedView === "grid"
                                   ? Theme.fgInverse : root.secondaryText
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectView("grid")
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: height / 2
                        color: root.selectedView === "list"
                               ? root.primaryText : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "\u2261"
                            font.pixelSize: 14
                            color: root.selectedView === "list"
                                   ? Theme.fgInverse : root.secondaryText
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectView("list")
                        }
                    }
                }
            }
        }

        Item { Layout.preferredHeight: 18 }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            GridView {
                id: gridView

                anchors.fill: parent
                visible: root.effectiveView === "grid"
                clip: true
                cellWidth: Math.max(150, Math.floor(width / Math.max(2, Math.floor(width / 190))))
                cellHeight: cellWidth + 76
                model: root.visibleItems()

                delegate: Item {
                    required property var modelData
                    required property int index

                    width: gridView.cellWidth
                    height: gridView.cellHeight

                    property var entry: modelData.data

                    MediaCard {
                        anchors.fill: parent
                        anchors.margins: 2
                        entry: parent.entry
                        title: root.itemTitle(parent.entry)
                        subtitle: root.gridSubtitle(parent.entry)
                        artworkSource: root.itemArtwork(parent.entry)
                        placeholderSymbol: root.kindOf(parent.entry) === "auto" ? "\u2665" : "\u266b"
                        circularArtwork: root.isArtist(parent.entry)
                        showPlayButton: !root.isArtist(parent.entry)
                        pinned: root.isPinned(parent.entry)
                        onActivated: root.openItem(parent.entry)
                        onPlayRequested: root.playCollection(parent.entry)
                        onMenuRequested: root.menuItem(parent.entry)
                    }
                }
            }

            ListView {
                id: listView

                anchors.fill: parent
                visible: root.effectiveView === "list"
                clip: true
                spacing: 0
                model: root.visibleItems()

                delegate: Rectangle {
                    id: listRow

                    required property var modelData
                    required property int index

                    width: listView.width
                    height: 64
                    radius: 6
                    color: listMouse.containsMouse ? Theme.hoverOverlay : "transparent"

                    property var entry: modelData.data
                    readonly property bool playable: !root.isArtist(entry)
                                                     && !root.isHistory
                                                     && root.kindOf(entry) !== "song"

                    RowLayout {
                        z: 1 // above the row's MouseArea so the play button gets its own clicks
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 12
                        spacing: 14

                        Item {
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 48

                            Rectangle {
                                anchors.fill: parent
                                radius: root.isArtist(entry) ? width / 2 : 6
                                color: root.surfaceColor
                                clip: true

                                Artwork {
                                    anchors.fill: parent
                                    source: root.itemArtwork(entry)
                                    symbol: root.kindOf(entry) === "auto" ? "\u2665" : "\u266b"
                                    radius: parent.radius
                                }
                            }

                            ActionButton {
                                anchors.centerIn: parent
                                width: 32
                                height: 32
                                implicitWidth: 32
                                implicitHeight: 32
                                radius: 16
                                text: "\u25b6"
                                primary: true
                                visible: listRow.playable && listMouse.containsMouse
                                onClicked: root.playCollection(entry)
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: root.itemTitle(entry)
                                color: root.primaryText
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5
                                visible: subtitleText.text.length > 0 || root.isPinned(entry)

                                GraphicIcon {
                                    visible: root.isPinned(entry)
                                    name: "pin"
                                    width: 12
                                    height: 12
                                }

                                Text {
                                    id: subtitleText
                                    Layout.fillWidth: true
                                    text: root.listSubtitle(entry)
                                    color: root.secondaryText
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Text {
                            visible: text.length > 0
                            text: root.metaText(entry)
                            color: root.secondaryText
                            opacity: 0.7
                            font.pixelSize: 12
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 70
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: root.borderColor
                        opacity: 0.5
                    }

                    MouseArea {
                        id: listMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        propagateComposedEvents: true
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton)
                                root.menuItem(entry)
                            else
                                root.openItem(entry)
                        }
                    }
                }
            }

            ColumnLayout {
                anchors.centerIn: parent
                visible: root.visibleItems().length === 0
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.searchText.length > 0
                          ? "No matches in your library"
                          : "Nothing here yet"
                    color: root.primaryText
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.searchText.length > 0
                          ? "Try a different search"
                          : "Playlists, albums and artists you save will show up here"
                    color: root.secondaryText
                    font.pixelSize: 13
                }
            }
        }
    }
}
