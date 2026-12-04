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
    property string selectedSort: "recent"
    property string selectedView: "grid"
    property string searchText: ""

    property var libraryFilter: function(section, scope) {}
    property var openItem: function(item) {}
    property var playItems: function(items, index) {}
    property var menuItem: function(item) {}
    property var navigate: function(name) {}
    property var sortChanged: function(sort) {}
    property var viewChanged: function(view) {}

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
        return field(item, "subtitle",
                     field(item, "artist",
                           field(item, "creator", "")))
    }

    function itemArtwork(item) {
        return field(item, "artwork", field(item, "artworkSource", ""))
    }

    function visibleItems() {
        const result = []
        const query = searchText.trim().toLowerCase()

        for (let i = 0; i < items.length; ++i) {
            const item = items[i]
            if (!item)
                continue

            if (query.length > 0) {
                const title = itemTitle(item).toString().toLowerCase()
                const subtitle = itemSubtitle(item).toString().toLowerCase()
                if (!title.includes(query) && !subtitle.includes(query))
                    continue
            }

            result.push({
                "data": item,
                "sourceIndex": i
            })
        }

        return result
    }

    function applyFilter(section, scope) {
        selectedSection = section
        selectedScope = scope
        libraryFilter(section, scope)
    }

    function selectSort(sort) {
        selectedSort = sort
        sortChanged(sort)
    }

    function selectView(view) {
        selectedView = view
        viewChanged(view)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 20

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ActionButton {
                text: "Back"
                onClicked: root.navigate("LibraryOverview")
            }

            Text {
                Layout.fillWidth: true
                text: "Library"
                color: root.primaryText
                font.pixelSize: 28
                font.weight: Font.Bold
            }

            ActionButton {
                text: "Grid"
                selected: root.selectedView === "grid"
                onClicked: root.selectView("grid")
            }

            ActionButton {
                text: "List"
                selected: root.selectedView === "list"
                onClicked: root.selectView("list")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: root.sections

                delegate: ActionButton {
                    required property var modelData
                    text: root.field(modelData, "title",
                                     root.field(modelData, "label", ""))
                    selected: root.selectedSection ===
                              root.field(modelData, "value", "")
                    visible: text.length > 0

                    onClicked: {
                        const id = root.field(modelData, "value", "")
                        root.applyFilter(id, root.selectedScope)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: root.filters

                delegate: ActionButton {
                    required property var modelData
                    text: root.field(modelData, "title",
                                     root.field(modelData, "label", ""))
                    selected: root.selectedScope ===
                              root.field(modelData, "value", "")
                    visible: text.length > 0

                    onClicked: {
                        const id = root.field(modelData, "value", "")
                        root.applyFilter(root.selectedSection, id)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            TextField {
                id: searchField
                Layout.fillWidth: true
                placeholderText: "Search your library"
                text: root.searchText
                onTextChanged: root.searchText = text
            }

            ComboBox {
                id: sortBox
                Layout.preferredWidth: 180
                model: root.sortOptions
                textRole: "title"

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
                        root.field(root.sortOptions[index], "value", "")
                    )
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

            Text {
                text: root.visibleItems().length + " items"
                color: root.secondaryText
                font.pixelSize: 12
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            GridView {
                id: gridView
                anchors.fill: parent
                visible: root.selectedView === "grid"
                clip: true

                cellWidth: Math.max(160, Math.floor(width / 5))
                cellHeight: 230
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
                        anchors.margins: 8
                        spacing: 7

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 155

                            Rectangle {
                                anchors.fill: parent
                                radius: 9
                                color: root.surfaceColor
                                border.color: root.borderColor
                                clip: true

                                Artwork {
                                    anchors.fill: parent
                                    source: root.itemArtwork(entry)
                                    symbol: "♫"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: function(mouse) {
                                        if (mouse.button === Qt.RightButton)
                                            root.menuItem(entry)
                                        else
                                            root.openItem(entry)
                                    }
                                }
                            }

                            ActionButton {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 6
                                text: "Play"
                                primary: true
                                visible: root.field(entry, "playable", true)
                                onClicked: root.playItems(
                                    root.items, sourceIndex
                                )
                            }

                            ActionButton {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                anchors.margins: 6
                                text: "More"
                                onClicked: root.menuItem(entry)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.itemTitle(entry)
                            color: root.primaryText
                            font.pixelSize: 14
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
                    height: 68
                    radius: 6
                    color: "transparent"

                    property var entry: modelData.data
                    property int sourceIndex: modelData.sourceIndex

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton)
                                root.menuItem(entry)
                            else
                                root.openItem(entry)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 12

                        Artwork {
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 48
                            source: root.itemArtwork(entry)
                            symbol: "♫"
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            Text {
                                Layout.fillWidth: true
                                text: root.itemTitle(entry)
                                color: root.primaryText
                                font.pixelSize: 14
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

                        ActionButton {
                            text: "Play"
                            primary: true
                            visible: root.field(entry, "playable", true)
                            onClicked: root.playItems(
                                root.items, sourceIndex
                            )
                        }

                        ActionButton {
                            text: "More"
                            onClicked: root.menuItem(entry)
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
                    text: "No matching items"
                    color: root.primaryText
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.searchText.length > 0
                          ? "Try another search"
                          : "Items in this section will appear here"
                    color: root.secondaryText
                    font.pixelSize: 13
                }

                ActionButton {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Clear search"
                    visible: root.searchText.length > 0
                    onClicked: root.searchText = ""
                }
            }
        }
    }
}
