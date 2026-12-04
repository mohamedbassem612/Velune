import QtQuick
import QtQuick.Controls
import Velune 1.0

Menu {
    id: root

    property var selectedItem: ({})
    property int selectedQueue: -1
    property var st: ({})
    property var pb: ({})
    property real uiScale: 1.0

    property var openItemHandler: function(item) {}
    property var downloadItemsHandler: function(items) {}

    property var addPlaylistDialog: null
    property var playlistEditorDialog: null
    property var tagEditorDialog: null
    property var playlistTitleField: null
    property var tagTextField: null

    parent: Overlay.overlay
    scale: root.uiScale
    transformOrigin: Popup.TopLeft

    MenuItem {
        text: "Play"
        onTriggered: root.openItemHandler(root.selectedItem)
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
        onTriggered: root.downloadItemsHandler([root.selectedItem])
    }

    MenuItem {
        text: "Start radio"
        onTriggered: backend.action("radio", {
            "item": root.selectedItem
        })
    }

    MenuItem {
        text: "Add to playlist…"
        onTriggered: root.addPlaylistDialog.open()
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
            root.playlistTitleField.text = root.selectedItem.title || "";
            root.playlistEditorDialog.open();
        }
    }

    MenuItem {
        text: "Edit tags…"
        visible: root.selectedItem.kind === "playlist"
        onTriggered: {
            root.tagTextField.text = (root.selectedItem.tags || []).join(", ");
            root.tagEditorDialog.open();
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
