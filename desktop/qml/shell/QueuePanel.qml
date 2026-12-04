import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property var pb: ({})
    property var st: ({})
    property var song: ({})
    property bool showRecent: false
    property bool trackMenuVisible: false

    property var menuItemHandler: null
    property var playItemsHandler: null

    readonly property int nextIndex: Math.max(0, (pb.index ?? -1) + 1)
    readonly property var upcoming: (pb.queue || []).slice(nextIndex)

    color: Theme.bgSurface
    border.width: 1
    border.color: Theme.borderDefault
    radius: Metrics.radiusSurface

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && !root.trackMenuVisible
        onActivated: root.visible = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Metrics.space3
        spacing: Metrics.space4

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.space3

            Repeater {
                model: ["Queue", "Recently played"]

                delegate: ActionButton {
                    id: queueTab

                    required property int index
                    required property string modelData

                    text: modelData
                    selected: root.showRecent === (index === 1)
                    font.bold: true
                    padding: Metrics.space1

                    onClicked: root.showRecent = index === 1

                    background: Item {
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 2
                            color: Theme.accentBase
                            visible: queueTab.selected
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }

            ActionButton {
                text: "×"
                hint: "Close queue"
                font.pixelSize: Theme.fontDisplayS
                implicitWidth: Metrics.buttonIconOnlySize
                onClicked: root.visible = false
            }
        }

        ListView {
            id: queueList

            Layout.fillWidth: true
            Layout.fillHeight: true

            clip: true
            model: root.showRecent
                   ? (root.st.recentlyPlayed || [])
                   : root.upcoming

            onModelChanged: positionViewAtBeginning()

            header: Column {
                width: queueList.width
                spacing: Metrics.space2

                Text {
                    visible: !root.showRecent
                    text: "Now playing"
                    color: Theme.fgPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSectionTitle
                    font.weight: Theme.weightSemiBold
                    topPadding: Metrics.space3
                }

                QueueTrack {
                    visible: !root.showRecent && !!root.song.id
                    width: parent.width
                    entry: root.song
                    current: true

                    onActivated: {
                        backend.action(root.pb.playing ? "pause" : "resume")
                    }

                    onMenuRequested: {
                        if (root.menuItemHandler)
                            root.menuItemHandler(root.song, root.pb.index)
                    }
                }

                Text {
                    visible: !root.showRecent && !root.song.id
                    text: "No song playing"
                    color: Theme.fgSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBody
                    bottomPadding: Metrics.space3
                }

                RowLayout {
                    width: parent.width
                    height: Metrics.queueRowHeight

                    Text {
                        Layout.fillWidth: true
                        text: root.showRecent ? "Recently played" : "Next up"
                        color: Theme.fgPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSectionTitle
                        font.weight: Theme.weightSemiBold
                    }

                    ActionButton {
                        visible: !root.showRecent
                                 && (root.pb.queue || []).length > 0
                        text: "Clear"
                        hint: "Clear queue"

                        onClicked: {
                            backend.action("command", {"name": "clear"})
                        }
                    }
                }
            }

            delegate: QueueTrack {
                required property var modelData
                required property int index

                width: queueList.width
                entry: modelData

                onActivated: {
                    if (root.showRecent) {
                        if (root.playItemsHandler)
                            root.playItemsHandler([modelData], 0)
                    } else {
                        backend.action("command", {
                            "name": "seek",
                            "index": root.nextIndex + index,
                            "position": 0
                        })
                    }
                }

                onMenuRequested: {
                    if (root.menuItemHandler) {
                        root.menuItemHandler(
                            modelData,
                            root.showRecent ? -1 : root.nextIndex + index
                        )
                    }
                }
            }

            footer: Text {
                width: queueList.width
                visible: queueList.count === 0
                text: root.showRecent
                      ? "No recently played songs"
                      : "No more songs in the queue"
                color: Theme.fgTertiary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                wrapMode: Text.WordWrap
                padding: Metrics.space1
            }

            ScrollBar.vertical: ScrollBar {}
        }
    }

    component QueueTrack: Rectangle {
        id: queueTrack

        property var entry: ({})
        property bool current: false

        signal activated()
        signal menuRequested()

        implicitHeight: Metrics.queueRowHeight
        radius: Metrics.radiusControl
        color: queueHover.hovered ? Theme.hoverOverlay : "transparent"

        HoverHandler {
            id: queueHover
        }

        TapHandler {
            onTapped: queueTrack.activated()
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: queueTrack.menuRequested()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Metrics.space1
            anchors.rightMargin: Metrics.space1
            spacing: Metrics.space3

            Artwork {
                source: queueTrack.entry.artwork
                        || backend.artwork(queueTrack.entry)

                Layout.preferredWidth: Metrics.queueArtworkSize
                Layout.preferredHeight: Metrics.queueArtworkSize
                radius: Metrics.radiusArtwork
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Metrics.space1

                Text {
                    Layout.fillWidth: true
                    text: queueTrack.entry.title || "Untitled"
                    color: queueTrack.current
                           ? Theme.accentBase
                           : Theme.fgPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: queueTrack.entry.artist
                          || (queueTrack.entry.artists || []).map(function(a) {
                              return typeof a === "string" ? a : a.name || ""
                          }).join(", ")
                    color: Theme.fgSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSecondary
                    elide: Text.ElideRight
                }
            }

            ActionButton {
                text: "···"
                hint: "More"
                implicitWidth: Metrics.buttonIconOnlySize
                opacity: queueHover.hovered || hovered || activeFocus ? 1 : 0
                onClicked: queueTrack.menuRequested()
            }
        }
    }
}
