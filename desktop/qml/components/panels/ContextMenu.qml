import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Popup {
    id: root

    property var menuItems: []
    property int itemHeight: Metrics.contextMenuItemHeight
    property int menuWidth: Metrics.contextMenuWidth
    property int paddingX: Metrics.contextMenuPaddingX
    property int paddingY: Metrics.contextMenuPaddingY

    signal itemTriggered(string action)

    parent: Overlay.overlay

    width: menuWidth
    height: menuColumn.implicitHeight + paddingY * 2

    padding: 0
    margins: Metrics.space2

    modal: false
    dim: false
    focus: true

    closePolicy: Popup.CloseOnEscape
                 | Popup.CloseOnPressOutside

    background: Rectangle {
        color: Theme.bgElevated
        radius: Metrics.radiusMenu
        border.width: 1
        border.color: Theme.borderDefault

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, parent.radius - 1)
            color: "transparent"
        }
    }

    contentItem: ColumnLayout {
        id: menuColumn

        spacing: 0

        Repeater {
            model: root.menuItems

            delegate: Item {
                id: menuItem

                required property var modelData
                required property int index

                Layout.fillWidth: true
                Layout.preferredHeight: modelData.separator
                    ? Metrics.contextMenuSeparatorHeight
                    : root.itemHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: root.paddingX
                    anchors.rightMargin: root.paddingX
                    anchors.topMargin: modelData.separator ? 0 : 2
                    anchors.bottomMargin: modelData.separator ? 0 : 2

                    visible: modelData.separator === true
                    height: Metrics.space1
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.borderSubtle
                }

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: root.paddingX
                    anchors.rightMargin: root.paddingX

                    visible: modelData.separator !== true

                    Rectangle {
                        anchors.fill: parent
                        radius: Metrics.radiusControl
                        color: mouseArea.containsMouse
                            ? Theme.hoverOverlay
                            : "transparent"
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Metrics.space2
                        anchors.rightMargin: Metrics.space2
                        spacing: Metrics.space3

                        Text {
                            Layout.fillWidth: true

                            text: modelData.text || ""
                            color: modelData.enabled === false
                                ? Theme.fgDisabled
                                : Theme.fgPrimary

                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontBody
                            font.weight: Theme.weightRegular

                            elide: Text.ElideRight
                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            visible: Boolean(modelData.shortcut)
                            text: modelData.shortcut || ""

                            color: Theme.fgTertiary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontCaption

                            verticalAlignment: Text.AlignVCenter
                        }

                        Text {
                            visible: Boolean(modelData.checked)
                            text: "✓"

                            color: Theme.accentBase
                            font.pixelSize: Theme.fontBody
                            font.weight: Theme.weightSemiBold

                            verticalAlignment: Text.AlignVCenter
                        }
                    }

                    MouseArea {
                        id: mouseArea

                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: modelData.enabled !== false

                        cursorShape: enabled
                            ? Qt.PointingHandCursor
                            : Qt.ArrowCursor

                        onClicked: {
                            if (modelData.action !== undefined
                                    && modelData.action !== "") {
                                root.itemTriggered(String(modelData.action))
                            }

                            if (modelData.closeOnTrigger !== false)
                                root.close()
                        }
                    }
                }
            }
        }
    }

    enter: Transition {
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
