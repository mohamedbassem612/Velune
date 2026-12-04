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
        const count = Number(field(item, "songCount", 0))
        if (count > 0)
            return count + (count === 1 ? " song" : " songs")
        return field(item, "artist", field(item, "subtitle", field(item, "creator", "")))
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

    function selectSort(sort) {
        selectedSort = sort
        sortChanged(sort)
    }

    function selectView(view) {
        selectedView = view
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

            ActionButton {
                text: "Import"
                onClicked: root.importAction()
            }

            ActionButton {
                text: "+ New playlist"
                primary: true
                onClicked: root.createAction()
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
                text: {
                    const count = root.visibleItems().length
                    return count + " " + (count === 1 ? "ITEM" : "ITEMS")
                }
                color: root.secondaryText
                font.pixelSize: 11
                font.letterSpacing: 1
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "SORT"
                color: root.secondaryText
                font.pixelSize: 11
                font.letterSpacing: 1
            }

            ComboBox {
                id: sortBox

                Layout.preferredWidth: 176
                Layout.preferredHeight: 34
                model: root.sortOptions
                textRole: "title"
                font.pixelSize: 13

                delegate: ItemDelegate {
                    required property var modelData
                    width: sortBox.width
                    text: root.field(modelData, "title",
                                     root.field(modelData, "label", ""))
                }

                onActivated: function(index) {
                    if (index < 0 || index >= root.sortOptions.length)
                        return
                    root.selectSort(
                        root.field(root.sortOptions[index], "value", ""))
                }

                Component.onCompleted: {
                    for (let i = 0; i < root.sortOptions.length; ++i) {
                        if (root.field(root.sortOptions[i], "value", "") ===
                                root.selectedSort) {
                            currentIndex = i
                            break
                        }
                    }
                }
            }

            Rectangle {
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
                            text: "▦"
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
                            text: "≡"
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
                visible: root.selectedView === "grid"
                clip: true
                cellWidth: Math.max(150, Math.floor(width / Math.max(2, Math.floor(width / 190))))
                cellHeight: cellWidth + 52
                model: root.visibleItems()

                delegate: Item {
                    required property var modelData
                    required property int index

                    width: gridView.cellWidth
                    height: gridView.cellHeight

                    property var entry: modelData.data
                    property int sourceIndex: modelData.sourceIndex

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: width
                            radius: 7
                            color: root.surfaceColor
                            clip: true

                            Artwork {
                                anchors.fill: parent
                                source: root.itemArtwork(entry)
                                symbol: "♫"
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 7
                                color: rowMouse.containsMouse
                                       ? Theme.hoverOverlay : "transparent"
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.itemTitle(entry)
                            color: root.primaryText
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.itemSubtitle(entry)
                            visible: text.length > 0
                            color: root.secondaryText
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton)
                                root.menuItem(entry)
                            else
                                root.openItem(entry)
                        }
                    }
                }
            }

            ListView {
                id: listView

                anchors.fill: parent
                visible: root.selectedView === "list"
                clip: true
                spacing: 2
                model: root.visibleItems()

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    width: listView.width
                    height: 60
                    radius: 6
                    color: listMouse.containsMouse ? root.surfaceColor : "transparent"

                    property var entry: modelData.data
                    property int sourceIndex: modelData.sourceIndex

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            radius: 5
                            color: root.surfaceColor
                            clip: true

                            Artwork {
                                anchors.fill: parent
                                source: root.itemArtwork(entry)
                                symbol: "♫"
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

                            Text {
                                Layout.fillWidth: true
                                text: root.itemSubtitle(entry)
                                visible: text.length > 0
                                color: root.secondaryText
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                    }

                    MouseArea {
                        id: listMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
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
