import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ApplicationWindow {
    id: root

    visible: true
    width: 1440
    height: 1000
    minimumWidth: 1000
    minimumHeight: 700

    title: "Velune - Component Gallery"
    color: Theme.windowBackground

    ScrollView {
        anchors.fill: parent
        clip: true

        ColumnLayout {
            width: root.width
            spacing: Metrics.space6

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Metrics.space4
            }

            Text {
                Layout.leftMargin: Metrics.pageHorizontalPadding

                text: "Component Gallery"
                color: Theme.fgPrimary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontDisplayM
                font.weight: Theme.weightBold
            }

            Text {
                Layout.leftMargin: Metrics.pageHorizontalPadding

                text: "Visual and runtime checks for the seven reusable components"
                color: Theme.fgSecondary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
            }

            // 1. MediaTrackRow

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                padding: Metrics.space4

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Metrics.space3

                    Text {
                        text: "1. MediaTrackRow"
                        color: Theme.fgPrimary
                        font.pixelSize: Theme.fontTitle
                        font.weight: Theme.weightSemiBold
                    }

                    MediaTrackRow {
                        Layout.fillWidth: true

                        entry: ({
                            title: "Midnight City",
                            artist: "M83",
                            album: "Hurry Up, We're Dreaming",
                            duration: 243,
                            dateAdded: "Dec 4, 2026",
                            liked: true
                        })

                        number: 1
                        current: true
                        liked: true

                        onActivated: console.log("MediaTrackRow activated")
                        onMenuRequested: console.log("MediaTrackRow menu requested")
                        onLikeRequested: function(liked) {
                            console.log("MediaTrackRow like requested:", liked)
                        }
                    }
                }
            }

            // 2. Surface

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                surfaceColor: Theme.bgSurface
                padding: Metrics.space4

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Metrics.space2

                    Text {
                        text: "2. Surface"
                        color: Theme.fgPrimary
                        font.pixelSize: Theme.fontTitle
                        font.weight: Theme.weightSemiBold
                    }

                    Text {
                        text: "Surface content is rendered inside its padded container."
                        color: Theme.fgSecondary
                        font.pixelSize: Theme.fontBody
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // 3. ContextMenu

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                padding: Metrics.space4

                ColumnLayout {
                    anchors.fill: parent

                    Text {
                        text: "3. ContextMenu"
                        color: Theme.fgPrimary
                        font.pixelSize: Theme.fontTitle
                        font.weight: Theme.weightSemiBold
                    }

                    Text {
                        text: "The context menu is opened automatically for inspection."
                        color: Theme.fgSecondary
                        font.pixelSize: Theme.fontBody
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // 4. PopupPanel

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                padding: Metrics.space4

                ColumnLayout {
                    anchors.fill: parent

                    Text {
                        text: "4. PopupPanel"
                        color: Theme.fgPrimary
                        font.pixelSize: Theme.fontTitle
                        font.weight: Theme.weightSemiBold
                    }

                    Text {
                        text: "The popup panel is opened automatically for inspection."
                        color: Theme.fgSecondary
                        font.pixelSize: Theme.fontBody
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // 5. Toast

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                padding: Metrics.space4

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Metrics.space3

                    Text {
                        text: "5. Toast"
                        color: Theme.fgPrimary
                        font.pixelSize: Theme.fontTitle
                        font.weight: Theme.weightSemiBold
                    }

                    Toast {
                        Layout.fillWidth: true

                        title: "Download complete"
                        message: "Midnight City was added to your downloads."
                        type: "success"
                        actionText: "Open downloads"
                        actionId: "open-downloads"

                        onActionTriggered: function(actionId) {
                            console.log("Toast action:", actionId)
                        }

                        onDismissed: console.log("Toast dismissed")
                    }

                    Toast {
                        Layout.fillWidth: true

                        title: "Connection warning"
                        message: "The music service is currently unavailable."
                        type: "warning"
                    }

                    Toast {
                        Layout.fillWidth: true

                        message: "Something went wrong while loading the library."
                        type: "error"
                    }
                }
            }

            // 6. LoadingSkeleton

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                padding: Metrics.space4

                ColumnLayout {
                    anchors.fill: parent
                    spacing: Metrics.space3

                    Text {
                        text: "6. LoadingSkeleton"
                        color: Theme.fgPrimary
                        font.pixelSize: Theme.fontTitle
                        font.weight: Theme.weightSemiBold
                    }

                    LoadingSkeleton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                    }

                    LoadingSkeleton {
                        Layout.preferredWidth: 220
                        Layout.preferredHeight: 16
                    }

                    LoadingSkeleton {
                        Layout.preferredWidth: 140
                        Layout.preferredHeight: 16
                    }
                }
            }

            // 7. EmptyState

            Surface {
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                padding: Metrics.space4

                EmptyState {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    height: 260

                    iconText: "♫"
                    title: "Nothing here yet"
                    description: "Your downloaded tracks will appear here."
                    actionText: "Explore music"

                    onActionTriggered: {
                        console.log("EmptyState action triggered")
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Metrics.space6
            }
        }
    }

    ContextMenu {
        id: demoContextMenu

        x: 940
        y: 100

        menuItems: [
            {
                text: "Play next",
                shortcut: "N",
                action: "play-next"
            },
            {
                text: "Add to queue",
                action: "add-to-queue"
            },
            {
                separator: true
            },
            {
                text: "Add to favorites",
                checked: true,
                action: "favorite"
            },
            {
                text: "Disabled action",
                enabled: false,
                action: "disabled"
            }
        ]

        onItemTriggered: function(action) {
            console.log("ContextMenu action:", action)
        }

        Component.onCompleted: open()
    }

    PopupPanel {
        id: demoPopupPanel

        x: 940
        y: 400

        preferredPanelWidth: 320
        preferredPanelHeight: 180

        Text {
            anchors.fill: parent

            text: "PopupPanel\n\nThis is a sample popup panel."
            color: Theme.fgPrimary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontBody

            wrapMode: Text.WordWrap
        }

        Component.onCompleted: open()
    }

    Component.onCompleted: {
        console.log("Velune Component Gallery loaded")
        console.log("All seven component instances created")
    }
}
