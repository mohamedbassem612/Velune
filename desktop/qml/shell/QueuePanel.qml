import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property var queueModel: null
    property string currentTrackId: ""
    property string title: "Queue"
    property bool showHistory: false

    signal trackRequested(string trackId)
    signal removeRequested(string trackId)
    signal clearRequested()
    signal closeRequested()

    color: Theme.bgSurface
    implicitWidth: Metrics.queuePanelWidth

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Metrics.space4
            Layout.rightMargin: Metrics.space3
            Layout.topMargin: Metrics.space4
            Layout.bottomMargin: Metrics.space3

            Text {
                Layout.fillWidth: true
                text: root.title
                color: Theme.fgPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontTitle
                font.weight: Theme.weightSemiBold
                elide: Text.ElideRight
            }

            ToolButton {
                text: "⋯"
                onClicked: menu.open()

                contentItem: Text {
                    text: parent.text
                    color: parent.hovered
                           ? Theme.fgPrimary
                           : Theme.fgSecondary
                    font.pixelSize: Theme.fontBodyLarge
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    color: parent.hovered
                           ? Theme.hoverOverlay
                           : "transparent"
                    radius: Metrics.radiusCircle
                }

                Menu {
                    id: menu

                    MenuItem {
                        text: "Clear queue"
                        onTriggered: root.clearRequested()
                    }

                    MenuItem {
                        text: root.showHistory
                              ? "Show queue"
                              : "Show history"
                        onTriggered: root.showHistory = !root.showHistory
                    }
                }
            }

            ToolButton {
                text: "×"
                onClicked: root.closeRequested()

                contentItem: Text {
                    text: parent.text
                    color: parent.hovered
                           ? Theme.fgPrimary
                           : Theme.fgSecondary
                    font.pixelSize: Theme.fontBodyLarge
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    color: parent.hovered
                           ? Theme.hoverOverlay
                           : "transparent"
                    radius: Metrics.radiusCircle
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.borderSubtle
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Metrics.space4
            Layout.rightMargin: Metrics.space4
            Layout.topMargin: Metrics.space3
            Layout.bottomMargin: Metrics.space3
            spacing: Metrics.space2

            Text {
                Layout.fillWidth: true
                text: root.showHistory ? "Recently played" : "Up next"
                color: Theme.fgSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSecondary
                font.weight: Theme.weightSemiBold
            }

            Text {
                text: root.queueModel
                      ? root.queueModel.count + " tracks"
                      : "0 tracks"
                color: Theme.fgTertiary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSmall
            }
        }

        ListView {
            id: queueList

            Layout.fillWidth: true
            Layout.fillHeight: true

            clip: true
            spacing: Metrics.space1

            model: root.queueModel

            delegate: MediaTrackRow {
                required property var modelData

                width: queueList.width
                track: modelData
                selected: String(modelData.id) === root.currentTrackId

                onClicked: root.trackRequested(String(modelData.id))
            }

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
            }

            EmptyState {
                anchors.centerIn: parent
                visible: queueList.count === 0
                width: parent.width - Metrics.space6

                title: root.showHistory
                       ? "No listening history"
                       : "Your queue is empty"

                description: root.showHistory
                             ? "Tracks you play will appear here"
                             : "Add tracks to keep the music going"

                iconName: "playlist"
            }
        }
    }
}
