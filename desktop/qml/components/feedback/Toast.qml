import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property string message: ""
    property string title: ""
    property string type: "info"
    property string actionText: ""
    property string actionId: ""

    property int toastWidth: Metrics.toastWidth
    property int toastHeight: Metrics.toastHeight
    property int horizontalPadding: Metrics.toastPaddingX

    property bool showCloseButton: true

    signal actionTriggered(string actionId)
    signal dismissed()

    implicitWidth: toastWidth
    implicitHeight: toastHeight

    radius: Metrics.radiusToast
    color: Theme.bgElevated

    border.width: 1
    border.color: Theme.borderDefault

    opacity: 1

    function dismiss() {
        root.dismissed()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        spacing: Metrics.space3

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Metrics.space1
            Layout.preferredHeight: parent.height * 0.55

            radius: Metrics.radiusCircle
            color: {
                switch (root.type) {
                case "success": return Theme.statusSuccess
                case "warning": return Theme.statusWarning
                case "error": return Theme.statusError
                case "offline": return Theme.statusOffline
                default: return Theme.statusInfo
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Metrics.space1

            Text {
                Layout.fillWidth: true

                visible: root.title.length > 0
                text: root.title

                color: Theme.fgPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightSemiBold

                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true

                text: root.message

                color: Theme.fgSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSecondary
                font.weight: Theme.weightRegular

                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Text {
                Layout.alignment: Qt.AlignLeft

                visible: root.actionText.length > 0
                text: root.actionText

                color: Theme.accentBase
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSecondary
                font.weight: Theme.weightMedium

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        root.actionTriggered(root.actionId)
                        root.dismiss()
                    }
                }
            }
        }

        ToolButton {
            Layout.alignment: Qt.AlignTop

            visible: root.showCloseButton
            width: Metrics.buttonIconOnlySmall
            height: Metrics.buttonIconOnlySmall
            padding: 0

            text: "×"

            font.pixelSize: Theme.fontTitle
            font.weight: Theme.weightRegular

            contentItem: Text {
                text: parent.text
                color: parent.hovered
                    ? Theme.fgPrimary
                    : Theme.fgTertiary

                font: parent.font
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            background: Rectangle {
                radius: Metrics.radiusCircle
                color: parent.hovered
                    ? Theme.hoverOverlay
                    : "transparent"
            }

            onClicked: root.dismiss()
        }
    }

    enter: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: Motion.toastEnter
                easing.type: Motion.easingDecelerate
            }

            NumberAnimation {
                property: "y"
                from: root.y + Metrics.space2
                to: root.y
                duration: Motion.toastEnter
                easing.type: Motion.easingDecelerate
            }
        }
    }

    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1
            to: 0
            duration: Motion.toastExit
            easing.type: Motion.easingAccelerate
        }
    }
}
