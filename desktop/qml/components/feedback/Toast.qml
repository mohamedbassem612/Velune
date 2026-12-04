import QtQuick
import QtQuick.Controls
import Velune 1.0

Rectangle {
    id: root

    property string message: ""
    property string title: ""
    property string type: "info"
    property string actionText: ""
    property string actionId: ""

    property real toastWidth: Metrics.toastWidth
    property real toastHeight: Metrics.toastHeight
    property real horizontalPadding: Metrics.toastPaddingX
    property bool showCloseButton: true

    signal actionTriggered(string actionId)
    signal dismissed()

    function dismiss() {
        if (state === "hidden")
            return

        state = "hidden"
        dismissed()
    }

    width: toastWidth
    height: toastHeight

    radius: Metrics.radiusToast
    color: Theme.bgSurface
    border.width: 1
    border.color: accentColor

    opacity: 1
    scale: 1
    visible: opacity > 0

    transformOrigin: Item.Center

    readonly property color accentColor: {
        switch (type) {
        case "success":
            return Theme.statusSuccess
        case "warning":
            return Theme.statusWarning
        case "error":
            return Theme.statusError
        default:
            return Theme.statusInfo
        }
    }

    states: [
        State {
            name: "hidden"

            PropertyChanges {
                target: root
                opacity: 0
                scale: 0.96
            }
        }
    ]

    transitions: [
        Transition {
            to: "hidden"

            ParallelAnimation {
                NumberAnimation {
                    target: root
                    properties: "opacity,scale"
                    duration: Motion.toastExit
                    easing.type: Easing.OutCubic
                }
            }
        }
    ]

    Behavior on opacity {
        NumberAnimation {
            duration: Motion.toastExit
            easing.type: Easing.OutCubic
        }
    }

    Behavior on scale {
        NumberAnimation {
            duration: Motion.toastExit
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        width: 4
        radius: 2
        color: root.accentColor

        anchors {
            left: parent.left
            top: parent.top
            bottom: parent.bottom
            leftMargin: 1
            topMargin: Metrics.space2
            bottomMargin: Metrics.space2
        }
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        spacing: Metrics.space3

        Item {
            width: Metrics.space7
            height: parent.height

            Text {
                anchors.centerIn: parent

                text: {
                    switch (root.type) {
                    case "success": return "✓"
                    case "warning": return "!"
                    case "error": return "×"
                    default: return "i"
                    }
                }

                color: root.accentColor
                font.pixelSize: Theme.fontTitle
                font.weight: Theme.weightBold
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter

            width: parent.width
                   - Metrics.space7
                   - (root.showCloseButton ? Metrics.space7 : 0)
                   - (root.actionText.length > 0 ? Metrics.toastWidth * 0.22 : 0)
                   - Metrics.space3 * 2

            spacing: Metrics.space1

            Text {
                width: parent.width
                visible: root.title.length > 0

                text: root.title
                color: Theme.fgPrimary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightSemiBold

                elide: Text.ElideRight
            }

            Text {
                width: parent.width

                text: root.message
                color: Theme.fgSecondary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody

                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        Item {
            width: root.actionText.length > 0
                   ? Metrics.toastWidth * 0.22 : 0
            height: parent.height
            visible: root.actionText.length > 0

            Text {
                id: actionLabel

                anchors.centerIn: parent

                text: root.actionText
                color: Theme.accentBase

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightSemiBold

                elide: Text.ElideRight

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        root.actionTriggered(root.actionId)
                    }
                }
            }
        }

        Item {
            width: root.showCloseButton ? Metrics.space6 : 0
            height: parent.height
            visible: root.showCloseButton

            Text {
                anchors.centerIn: parent

                text: "×"
                color: Theme.fgSecondary
                font.pixelSize: Theme.fontTitle

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor

                    onClicked: root.dismiss()
                }
            }
        }
    }

    Component.onCompleted: {
        state = ""
    }
}
