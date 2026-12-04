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
    property bool toastVisible: false
    property real toastMaxWidth: 600
    property int toastBottomMargin: 146

    signal contextMenuItemTriggered(string action)
    signal panelClosed()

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

    Rectangle {
        id: toast

        visible: root.toastVisible && root.toastMessage.length > 0

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.toastBottomMargin

        width: Math.min(
                   root.toastMaxWidth,
                   toastText.implicitWidth + Metrics.space10
               )
        height: toastText.implicitHeight + Metrics.space7

        color: Theme.bgElevated
        radius: Metrics.radiusToast
        border.width: 1
        border.color: Theme.borderDefault

        z: 50

        Text {
            id: toastText

            anchors.centerIn: parent
            width: parent.width - Metrics.space9

            text: root.toastMessage
            wrapMode: Text.WordWrap

            color: Theme.fgPrimary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontBody
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
