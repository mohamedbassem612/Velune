import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Item {
    id: root

    anchors.fill: parent

    property var contextMenuItems: []
    property point contextMenuPosition: Qt.point(0, 0)

    property bool contextMenuRequested: false

    property bool panelRequested: false
    property int panelWidth: 320
    property int panelHeight: 240
    property string panelColor: Theme.bgElevated

    property string toastMessage: ""
    property string toastTitle: ""
    property string toastType: "info"
    property string toastActionText: ""
    property string toastActionId: ""

    property bool toastRequested: false

    signal contextMenuItemTriggered(string action)
    signal panelClosed()
    signal toastActionTriggered(string actionId)
    signal toastDismissed()

    function showContextMenu(items, position) {
        contextMenuItems = items
        contextMenuPosition = position
        contextMenuRequested = true
        contextMenu.open()
    }

    function showPanel() {
        panelRequested = true
        popupPanel.open()
    }

    function showToast(message, type, title, actionText, actionId) {
        toastMessage = message || ""
        toastType = type || "info"
        toastTitle = title || ""
        toastActionText = actionText || ""
        toastActionId = actionId || ""
        toastRequested = true
        toast.visible = true
        toast.state = ""
    }

    function dismissToast() {
        toast.dismiss()
    }

    ContextMenu {
        id: contextMenu

        menuItems: root.contextMenuItems

        x: root.contextMenuPosition.x
        y: root.contextMenuPosition.y

        onItemTriggered: function(action) {
            root.contextMenuItemTriggered(action)
        }

        onClosed: {
            root.contextMenuRequested = false
        }
    }

    PopupPanel {
        id: popupPanel

        preferredPanelWidth: root.panelWidth
        preferredPanelHeight: root.panelHeight
        panelColor: root.panelColor

        onClosed: {
            root.panelRequested = false
            root.panelClosed()
        }
    }

    Item {
        id: toastLayer

        anchors.right: parent.right
        anchors.bottom: parent.bottom

        anchors.rightMargin: Metrics.space4
        anchors.bottomMargin: Metrics.space4

        width: toast.width
        height: toast.height

        Toast {
            id: toast

            message: root.toastMessage
            title: root.toastTitle
            type: root.toastType
            actionText: root.toastActionText
            actionId: root.toastActionId

            onActionTriggered: function(actionId) {
                root.toastActionTriggered(actionId)
            }

            onDismissed: {
                root.toastRequested = false
                root.toastDismissed()
            }
        }
    }
}
