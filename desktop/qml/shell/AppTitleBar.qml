import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property var appWindow: null
    property string currentPage: "Home"

    readonly property bool maximized: appWindow
        ? appWindow.visibility === Window.Maximized
        : false

    readonly property bool canResize: appWindow
        ? appWindow.visibility === Window.Windowed
        : false

    signal homeRequested()

    width: parent ? parent.width : 0
    height: Metrics.titleBarHeight

    color: Theme.bgBase
    border.color: Theme.borderSubtle
    border.width: 1

    function toggleMaximized() {
        if (!appWindow)
            return

        if (maximized)
            appWindow.showNormal()
        else
            appWindow.showMaximized()
    }

    function minimizeWindow() {
        if (appWindow)
            appWindow.showMinimized()
    }

    function closeWindow() {
        if (appWindow)
            appWindow.close()
    }

    // Main title bar content

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Branding

        RowLayout {
            Layout.leftMargin: Metrics.space4
            Layout.rightMargin: Metrics.space4
            Layout.alignment: Qt.AlignVCenter

            spacing: Metrics.space2

            Rectangle {
                Layout.preferredWidth: Metrics.titleBarLogoSize
                Layout.preferredHeight: Metrics.titleBarLogoSize

                radius: Metrics.radiusControl
                color: Theme.accentBase

                Text {
                    anchors.centerIn: parent

                    text: "V"
                    color: Theme.accentOn

                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontTitle
                    font.weight: Theme.weightBold
                }
            }

            Text {
                text: "Velune"
                color: Theme.fgPrimary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightSemiBold
            }
        }

        // Home button

        Rectangle {
            Layout.preferredHeight: Metrics.titleBarCaptionButtonHeight
            Layout.preferredWidth: Metrics.buttonIconOnlySize

            radius: Metrics.radiusControl
            color: homeMouseArea.containsMouse
                ? Theme.captionHover
                : Theme.bgBase

            Behavior on color {
                ColorAnimation {
                    duration: Motion.hover
                }
            }

            Text {
                anchors.centerIn: parent

                text: "⌂"
                color: Theme.fgSecondary

                font.family: Theme.fontFamily
                font.pixelSize: Metrics.titleBarCaptionIconSize
            }

            MouseArea {
                id: homeMouseArea

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onClicked: root.homeRequested()
            }

            ToolTip.visible: homeMouseArea.containsMouse
            ToolTip.text: "Home"
            ToolTip.delay: Motion.tooltipDelay
        }

        // Page title and drag area

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Text {
                anchors.centerIn: parent

                text: root.currentPage
                color: Theme.fgSecondary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightMedium

                elide: Text.ElideRight
            }

            DragHandler {
                target: null

                onActiveChanged: {
                    if (active && root.appWindow)
                        root.appWindow.startSystemMove()
                }
            }

            TapHandler {
                onDoubleTapped: root.toggleMaximized()
            }
        }

        // Window controls

        Row {
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: Metrics.space1

            spacing: 0

            // Minimize

            Rectangle {
                width: Metrics.titleBarCaptionButtonWidth
                height: Metrics.titleBarCaptionButtonHeight

                color: minimizeMouseArea.containsMouse
                    ? Theme.captionHover
                    : Theme.bgBase

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.hover
                    }
                }

                Text {
                    anchors.centerIn: parent

                    text: "—"
                    color: Theme.fgSecondary

                    font.family: Theme.systemFontFamily
                    font.pixelSize: Metrics.titleBarCaptionIconSize
                }

                MouseArea {
                    id: minimizeMouseArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: root.minimizeWindow()
                }

                ToolTip.visible: minimizeMouseArea.containsMouse
                ToolTip.text: "Minimize"
                ToolTip.delay: Motion.tooltipDelay
            }

            // Maximize / Restore

            Rectangle {
                width: Metrics.titleBarCaptionButtonWidth
                height: Metrics.titleBarCaptionButtonHeight

                color: maximizeMouseArea.containsMouse
                    ? Theme.captionHover
                    : Theme.bgBase

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.hover
                    }
                }

                Text {
                    anchors.centerIn: parent

                    text: root.maximized ? "❐" : "□"
                    color: Theme.fgSecondary

                    font.family: Theme.systemFontFamily
                    font.pixelSize: Metrics.titleBarCaptionIconSize
                }

                MouseArea {
                    id: maximizeMouseArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: root.toggleMaximized()
                }

                ToolTip.visible: maximizeMouseArea.containsMouse
                ToolTip.text: root.maximized ? "Restore" : "Maximize"
                ToolTip.delay: Motion.tooltipDelay
            }

            // Close

            Rectangle {
                width: Metrics.titleBarCaptionButtonWidth
                height: Metrics.titleBarCaptionButtonHeight

                color: closeMouseArea.containsMouse
                    ? Theme.closeButtonHover
                    : Theme.bgBase

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.hover
                    }
                }

                Text {
                    anchors.centerIn: parent

                    text: "×"

                    color: closeMouseArea.containsMouse
                        ? Theme.closeButtonHoverText
                        : Theme.fgSecondary

                    font.family: Theme.systemFontFamily
                    font.pixelSize: Metrics.titleBarCaptionIconSize
                }

                MouseArea {
                    id: closeMouseArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: root.closeWindow()
                }

                ToolTip.visible: closeMouseArea.containsMouse
                ToolTip.text: "Close"
                ToolTip.delay: Motion.tooltipDelay
            }
        }
    }

    // Window resize handles

    MouseArea {
        visible: root.canResize
        z: 10

        width: Metrics.space1
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        cursorShape: Qt.SizeHorCursor

        onPressed: {
            if (root.appWindow)
                root.appWindow.startSystemResize(Qt.LeftEdge)
        }
    }

    MouseArea {
        visible: root.canResize
        z: 10

        width: Metrics.space1
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        cursorShape: Qt.SizeHorCursor

        onPressed: {
            if (root.appWindow)
                root.appWindow.startSystemResize(Qt.RightEdge)
        }
    }

    MouseArea {
        visible: root.canResize
        z: 10

        height: Metrics.space1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top

        cursorShape: Qt.SizeVerCursor

        onPressed: {
            if (root.appWindow)
                root.appWindow.startSystemResize(Qt.TopEdge)
        }
    }

    MouseArea {
        visible: root.canResize
        z: 10

        height: Metrics.space1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        cursorShape: Qt.SizeVerCursor

        onPressed: {
            if (root.appWindow)
                root.appWindow.startSystemResize(Qt.BottomEdge)
        }
    }

    // Top-left corner

    MouseArea {
        visible: root.canResize
        z: 11

        width: Metrics.space2
        height: Metrics.space2

        anchors.left: parent.left
        anchors.top: parent.top

        cursorShape: Qt.SizeFDiagCursor

        onPressed: {
            if (root.appWindow)
                root.appWindow.startSystemResize(
                    Qt.LeftEdge | Qt.TopEdge
                )
        }
    }

    // Top-right corner

    MouseArea {
        visible: root.canResize
        z: 11

        width: Metrics.space2
        height: Metrics.space2

        anchors.right: parent.right
        anchors.top: parent.top

        cursorShape: Qt.SizeBDiagCursor

        onPressed: {
            if (root.appWindow)
                root.appWindow.startSystemResize(
                    Qt.RightEdge | Qt.TopEdge
                )
        }
    }
}
