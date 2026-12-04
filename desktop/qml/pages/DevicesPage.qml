import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: page

    property var st: ({})
    property var pb: ({})

    spacing: 18

    Text {
        text: "Available devices"
        color: "white"
        font.pixelSize: 36
        font.weight: Font.Bold
        Layout.topMargin: 15
    }

    Text {
        text: "Keep your devices on the same network to listen together."
        color: "#818181"
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 95
        radius: 15
        color: "#161616"

        RowLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 18

            Text {
                text: "▣"
                color: "white"
                font.pixelSize: 32
            }

            ColumnLayout {
                Layout.fillWidth: true

                Text {
                    text: "This computer"
                    color: "white"
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }

                Text {
                    text: page.st.local ? "Selected for playback" : "Move playback here"
                    color: "#888888"
                    font.pixelSize: 12
                }
            }

            ActionButton {
                text: page.st.local ? "Selected" : "Listen here"
                selected: page.st.local || false
                onClicked: backend.action("local")
            }
        }
    }

    RowLayout {
        Text {
            text: "On your network"
            color: "white"
            font.pixelSize: 20
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }

        ActionButton {
            text: "Refresh"
            onClicked: backend.action("discover")
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        model: page.st.devices || []
        clip: true
        spacing: 10

        delegate: Rectangle {
            required property var modelData

            width: ListView.view.width
            height: 85
            radius: 14
            color: "#121212"

            RowLayout {
                anchors.fill: parent
                anchors.margins: 18

                Text {
                    text: "▯"
                    color: "#bbbbbb"
                    font.pixelSize: 32
                }

                ColumnLayout {
                    Layout.fillWidth: true

                    Text {
                        text: modelData.name
                        color: "white"
                        font.pixelSize: 16
                    }

                    Text {
                        text: modelData.renderer ? (page.pb.playing ? "Playing here" : "Playback paused here") :
                              modelData.connected ? "In this session" :
                              modelData.playingHere ? "Playing here" :
                              modelData.playbackHere ? "Playback paused here" :
                              modelData.hasPlayback ? "In a playback session" : modelData.host
                        color: "#777777"
                        font.pixelSize: 12
                    }
                }

                ActionButton {
                    text: modelData.renderer ? "Selected" :
                          modelData.playbackHere ? "Play on this computer" : "Transfer playback"
                    selected: modelData.renderer || false

                    onClicked: backend.action(modelData.connected ? "output" : modelData.playbackHere ? "takePlayback" : "connect", {
                        "id": modelData.id
                    })
                }
            }
        }

        Label {
            visible: parent.count === 0
            anchors.centerIn: parent
            text: "Open Velune on another device to see it here."
            color: "#777777"
        }
    }

    ActionButton {
        visible: page.st.hasTarget || false
        text: "Disconnect session"
        onClicked: backend.action("disconnect")
    }
}
