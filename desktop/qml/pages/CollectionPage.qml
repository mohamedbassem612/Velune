import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: root

    property var collectionItems: []
    property string collectionTitle: "Collection"
    property bool collectionBusy: false

    property var playItems: null
    property var downloadItems: null
    property var menuItem: null

    property var shuffleAction: null
    property var saveAction: null
    property var sortAction: null
    property var searchAction: null
    property var backAction: null

    spacing: 12

    function hasCallback(callback) {
        return typeof callback === "function"
    }

    function playAll() {
        if (hasCallback(playItems) && collectionItems.length > 0)
            playItems(collectionItems, 0)
    }

    function shuffleAll() {
        if (hasCallback(shuffleAction) && collectionItems.length > 0)
            shuffleAction(collectionItems)
    }

    function downloadAll() {
        if (hasCallback(downloadItems) && collectionItems.length > 0)
            downloadItems(collectionItems)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        ActionButton {
            text: "Back"
            enabled: root.hasCallback(root.backAction)
            onClicked: root.backAction()
        }

        Label {
            Layout.fillWidth: true
            text: root.collectionTitle || "Collection"
            elide: Text.ElideRight
            font.pixelSize: 22
            font.bold: true
            color: "white"
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        ActionButton {
            text: "Play all"
            primary: true
            enabled: root.collectionItems.length > 0
                     && root.hasCallback(root.playItems)
            onClicked: root.playAll()
        }

        ActionButton {
            text: "Shuffle"
            enabled: root.collectionItems.length > 0
                     && root.hasCallback(root.shuffleAction)
            onClicked: root.shuffleAll()
        }

        ActionButton {
            text: "Download all"
            enabled: root.collectionItems.length > 0
                     && !root.collectionBusy
                     && root.hasCallback(root.downloadItems)
            onClicked: root.downloadAll()
        }

        Item {
            Layout.fillWidth: true
        }

        BusyIndicator {
            running: root.collectionBusy
            visible: running
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        ActionButton {
            text: "Save"
            enabled: root.hasCallback(root.saveAction)
            onClicked: root.saveAction(root.collectionItems)
        }

        ActionButton {
            text: "Sort"
            enabled: root.hasCallback(root.sortAction)
            onClicked: root.sortAction(root.collectionItems)
        }

        ActionButton {
            text: "Search"
            enabled: root.hasCallback(root.searchAction)
            onClicked: root.searchAction(root.collectionItems)
        }
    }

    ListView {
        id: tracksView

        Layout.fillWidth: true
        Layout.fillHeight: true

        clip: true
        spacing: 2
        model: root.collectionItems

        ScrollBar.vertical: ScrollBar {}

        delegate: TrackRow {
            required property var modelData
            required property int index

            width: ListView.view.width

            entry: modelData
            number: index

            onActivated: {
                if (root.hasCallback(root.playItems))
                    root.playItems(root.collectionItems, index)
            }

            onMenuRequested: {
                if (root.hasCallback(root.menuItem))
                    root.menuItem(modelData)
            }
        }

        footer: Item {
            width: tracksView.width
            height: root.collectionBusy ? 56 : 0

            BusyIndicator {
                anchors.centerIn: parent
                running: root.collectionBusy
                visible: running
            }
        }

        Label {
            anchors.centerIn: parent
            visible: tracksView.count === 0 && !root.collectionBusy
            text: "This collection is empty"
            color: "white"
            opacity: 0.65
        }
    }
}
