import QtQuick
import QtQuick.Controls
import Velune 1.0

Popup {
    id: root

    property color panelColor: Theme.bgElevated
    property color panelBorderColor: Theme.borderDefault
    property int panelBorderWidth: 1
    property int cornerRadius: Metrics.radiusMenu
    property int contentPadding: Metrics.space4

    property int preferredPanelWidth: 320
    property int preferredPanelHeight: 240

    property bool closeOnEscape: true
    property bool closeOnOutsidePress: true

    default property alias contentData: content.data

    parent: Overlay.overlay

    width: preferredPanelWidth
    height: preferredPanelHeight

    padding: 0

    modal: false
    dim: false
    focus: true

    closePolicy: (closeOnEscape ? Popup.CloseOnEscape : Popup.NoAutoClose)
                 | (closeOnOutsidePress
                    ? Popup.CloseOnPressOutside
                    : Popup.NoAutoClose)

    background: Rectangle {
        color: root.panelColor
        radius: root.cornerRadius

        border.width: root.panelBorderWidth
        border.color: root.panelBorderColor
    }

    contentItem: Item {
        id: content

        anchors.fill: parent
        anchors.margins: root.contentPadding

        clip: false
    }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: Motion.popupEnter
                easing.type: Motion.easingDecelerate
            }

            NumberAnimation {
                property: "scale"
                from: Motion.popupInitialScale
                to: 1
                duration: Motion.popupEnter
                easing.type: Motion.easingDecelerate
            }
        }
    }

    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1
            to: 0
            duration: Motion.popupExit
            easing.type: Motion.easingAccelerate
        }
    }
}
