import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property var st: ({})
    property var pb: ({})
    property var song: ({})
    property real playbackPosition: 0
    property real viewWidth: 1440
    property bool queueOpen: false
    property var timeFormatter: null

    signal likeRequested()
    signal shuffleRequested()
    signal previousRequested()
    signal playPauseRequested()
    signal nextRequested()
    signal repeatRequested()
    signal seekRequested(real position)
    signal lyricsRequested()
    signal queueRequested()
    signal devicesRequested()
    signal volumeRequested(real value)

    anchors.left: parent ? parent.left : undefined
    anchors.right: parent ? parent.right : undefined
    anchors.bottom: parent ? parent.bottom : undefined

    height: 128
    radius: 24
    color: Theme.bgSurface

    function formatTime(value) {
        return root.timeFormatter
                ? root.timeFormatter(value)
                : "0:00"
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 28
        color: parent.color
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 28
        anchors.rightMargin: 28
        spacing: 20

        RowLayout {
            Layout.preferredWidth: Math.max(270, root.viewWidth * 0.27)
            spacing: 15

            Artwork {
                source: root.song.artwork || ""
                visible: !(root.st.preferences || {}).hidePlayerArtwork
                Layout.preferredWidth: 76
                Layout.preferredHeight: 76
                radius: 13
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 7

                Text {
                    text: root.song.title || "No song playing"
                    color: Theme.fgPrimary
                    font.pixelSize: 14
                    font.weight: Theme.weightSemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: root.song.artist || "Choose something to listen to"
                    color: Theme.fgSecondary
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            ActionButton {
                text: root.song.liked ? "♥" : "♡"
                enabled: !!root.song.id
                hint: "Like song"
                onClicked: root.likeRequested()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 15

                ActionButton {
                    text: "⤨"
                    selected: root.pb.shuffle || false
                    hint: "Shuffle"
                    onClicked: root.shuffleRequested()
                }

                ActionButton {
                    text: "◀│"
                    hint: "Previous"
                    onClicked: root.previousRequested()
                }

                ActionButton {
                    text: root.pb.playing ? "Ⅱ" : "▶"
                    hint: "Play or pause"
                    primary: true
                    radius: 28
                    implicitWidth: 55
                    implicitHeight: 55
                    font.pixelSize: 21
                    onClicked: root.playPauseRequested()
                }

                ActionButton {
                    text: "│▶"
                    hint: "Next"
                    onClicked: root.nextRequested()
                }

                ActionButton {
                    text: root.pb.repeat === 1 ? "↻¹" : "↻"
                    selected: (root.pb.repeat || 0) !== 0
                    hint: "Repeat"
                    onClicked: root.repeatRequested()
                }
            }

            RowLayout {
                spacing: 10
                Layout.fillWidth: true

                Text {
                    text: root.formatTime(
                              seek.pressed
                              ? seek.value
                              : root.playbackPosition)
                    color: Theme.fgTertiary
                    font.pixelSize: 10
                }

                Slider {
                    id: seek

                    Layout.fillWidth: true

                    from: 0
                    to: Math.max(1, root.pb.duration || 0)

                    enabled: (root.pb.duration || 0) > 0
                             && (!root.st.hasTarget || root.st.connected)

                    property bool dragged: false
                    property string trackAtPress: ""
                    property real requestedPosition: 0

                    Binding on value {
                        when: !seek.pressed
                        value: root.playbackPosition
                        restoreMode: Binding.RestoreNone
                    }

                    onPressedChanged: {
                        if (pressed) {
                            dragged = false
                            trackAtPress = root.song.id || ""
                        } else if (dragged
                                   && trackAtPress === root.song.id) {
                            root.seekRequested(requestedPosition)
                        }
                    }

                    onMoved: {
                        if (pressed) {
                            dragged = true
                            requestedPosition = value
                        } else {
                            root.seekRequested(value)
                        }
                    }

                    implicitHeight: 22

                    background: Rectangle {
                        x: seek.leftPadding
                        y: seek.topPadding
                           + seek.availableHeight / 2
                           - height / 2
                        width: seek.availableWidth
                        height: 3
                        radius: 2
                        color: Theme.borderDefault

                        Rectangle {
                            width: seek.visualPosition * parent.width
                            height: parent.height
                            radius: 2
                            color: Theme.fgPrimary
                        }
                    }

                    handle: Rectangle {
                        x: seek.leftPadding
                           + seek.visualPosition
                           * (seek.availableWidth - width)
                        y: seek.topPadding
                           + seek.availableHeight / 2
                           - height / 2
                        width: 10
                        height: 10
                        radius: 5
                        color: Theme.fgPrimary
                        visible: seek.hovered || seek.pressed
                    }
                }

                Text {
                    text: root.formatTime(root.pb.duration || 0)
                    color: Theme.fgTertiary
                    font.pixelSize: 10
                }
            }
        }

        RowLayout {
            spacing: 1
            Layout.preferredWidth: root.viewWidth < 1250 ? 205 : 265
            Layout.alignment: Qt.AlignRight

            ActionButton {
                text: "≋"
                hint: "Lyrics"
                onClicked: root.lyricsRequested()
            }

            ActionButton {
                text: "☷"
                hint: "Queue"
                selected: root.queueOpen
                onClicked: root.queueRequested()
            }

            ActionButton {
                text: "▣"
                hint: root.st.connected
                      ? root.st.renderer
                      : "Available devices"
                onClicked: root.devicesRequested()
            }

            ActionButton {
                text: volume.value === 0 ? "◌" : "◖"
                hint: "Mute"
                enabled: !root.st.hasTarget
                         || (root.pb.deviceVolume || {}).remoteControllable !== false

                onClicked: {
                    root.volumeRequested(
                        volume.value === 0 ? 75 : 0)
                }
            }

            Slider {
                id: volume

                enabled: !root.st.hasTarget
                         || (root.pb.deviceVolume || {}).remoteControllable !== false

                Layout.fillWidth: true
                implicitHeight: 28

                from: 0
                to: 100

                property bool sendPending: false
                property int lastSent: -1

                Binding on value {
                    when: !volumeArea.pressed
                          && !volumeSend.running
                          && !volumeSettle.running

                    value: (root.pb.deviceVolume || {}).level === undefined
                           ? 75
                           : root.pb.deviceVolume.level

                    restoreMode: Binding.RestoreNone
                }

                function send() {
                    const level = Math.round(value)

                    if (level === lastSent)
                        return

                    lastSent = level
                    root.volumeRequested(level)
                }

                onMoved: send()

                Timer {
                    id: volumeSend
                    interval: 50

                    onTriggered: {
                        if (volume.sendPending) {
                            volume.sendPending = false
                            volume.send()
                            volumeSend.start()
                        }
                    }
                }

                Timer {
                    id: volumeSettle
                    interval: 400
                }

                MouseArea {
                    id: volumeArea

                    anchors.fill: parent
                    enabled: volume.enabled
                    preventStealing: true
                    cursorShape: Qt.PointingHandCursor

                    function setFromPointer(x) {
                        const handleWidth = volume.handle
                                             ? volume.handle.width : 0

                        const travel = Math.max(
                                           1,
                                           volume.availableWidth - handleWidth)

                        const fraction = Math.max(
                                            0,
                                            Math.min(
                                                1,
                                                (x - volume.leftPadding
                                                 - handleWidth / 2) / travel))

                        volume.value = volume.from
                                       + fraction * (volume.to - volume.from)

                        if (volumeSend.running) {
                            volume.sendPending = true
                        } else {
                            volume.send()
                            volumeSend.start()
                        }
                    }

                    onPressed: mouse => {
                        volume.lastSent = -1
                        setFromPointer(mouse.x)
                    }

                    onPositionChanged: mouse => {
                        if (pressed)
                            setFromPointer(mouse.x)
                    }

                    onReleased: {
                        volume.sendPending = false
                        volume.send()
                        volumeSettle.restart()
                    }

                    onCanceled: {
                        volume.sendPending = false
                        volumeSettle.restart()
                    }
                }
            }
        }
    }
}
