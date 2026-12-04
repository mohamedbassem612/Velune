import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property string trackTitle: ""
    property string artistName: ""
    property string artworkSource: ""
    property string elapsedText: "0:00"
    property string durationText: "0:00"

    property real progress: 0.0
    property real volume: 0.7

    property bool playing: false
    property bool liked: false
    property bool shuffleEnabled: false
    property bool repeatEnabled: false

    signal previousRequested()
    signal playPauseRequested()
    signal nextRequested()
    signal seekRequested(real position)
    signal volumeRequested(real value)
    signal likeRequested()
    signal shuffleRequested()
    signal repeatRequested()
    signal queueRequested()
    signal devicesRequested()

    implicitHeight: Metrics.playerBarHeight
    color: Theme.bgSurface

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: Theme.borderSubtle
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Metrics.playerBarPaddingX
        anchors.rightMargin: Metrics.playerBarPaddingX
        spacing: Metrics.space4

        RowLayout {
            Layout.preferredWidth: Metrics.nowPlayingArtworkColumnWidth
            Layout.minimumWidth: Metrics.nowPlayingArtworkColumnWidth
            spacing: Metrics.space3

            Rectangle {
                Layout.preferredWidth: Metrics.miniPlayerArtworkSize
                Layout.preferredHeight: Metrics.miniPlayerArtworkSize
                radius: Metrics.radiusArtwork
                color: Theme.bgElevated
                clip: true

                Image {
                    anchors.fill: parent
                    source: root.artworkSource
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: root.artworkSource.length === 0
                    text: "♪"
                    color: Theme.fgTertiary
                    font.pixelSize: Theme.fontTitle
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Metrics.space1

                Text {
                    Layout.fillWidth: true
                    text: root.trackTitle
                    color: Theme.fgPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSecondary
                    font.weight: Theme.weightMedium
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    text: root.artistName
                    color: Theme.fgSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSmall
                    elide: Text.ElideRight
                }
            }

            ToolButton {
                Layout.preferredWidth: Metrics.buttonIconOnlySmall
                Layout.preferredHeight: Metrics.buttonIconOnlySmall
                text: root.liked ? "♥" : "♡"
                onClicked: root.likeRequested()

                contentItem: Text {
                    text: parent.text
                    color: root.liked ? Theme.accentBase : Theme.fgSecondary
                    font.pixelSize: Theme.fontBodyLarge
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    color: parent.hovered ? Theme.hoverOverlay : "transparent"
                    radius: Metrics.radiusCircle
                }
            }
        }

        Item {
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.maximumWidth: 560
            spacing: Metrics.space2

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Metrics.space3

                ToolButton {
                    text: "⇄"
                    checkable: true
                    checked: root.shuffleEnabled
                    onClicked: root.shuffleRequested()

                    contentItem: Text {
                        text: parent.text
                        color: parent.checked ? Theme.accentBase : Theme.fgSecondary
                        font.pixelSize: Theme.fontBodyLarge
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        color: parent.hovered ? Theme.hoverOverlay : "transparent"
                        radius: Metrics.radiusCircle
                    }
                }

                ToolButton {
                    text: "|◀"
                    onClicked: root.previousRequested()

                    contentItem: Text {
                        text: parent.text
                        color: parent.hovered ? Theme.fgPrimary : Theme.fgSecondary
                        font.pixelSize: Theme.fontBodyLarge
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        color: parent.hovered ? Theme.hoverOverlay : "transparent"
                        radius: Metrics.radiusCircle
                    }
                }

                ToolButton {
                    Layout.preferredWidth: Metrics.playerPlayButtonSize
                    Layout.preferredHeight: Metrics.playerPlayButtonSize
                    text: root.playing ? "Ⅱ" : "▶"
                    onClicked: root.playPauseRequested()

                    contentItem: Text {
                        text: parent.text
                        color: Theme.fgInverse
                        font.pixelSize: Theme.fontBodyLarge
                        font.weight: Theme.weightBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        color: parent.hovered ? Theme.accentHover : Theme.accentBase
                        radius: Metrics.radiusCircle
                    }
                }

                ToolButton {
                    text: "▶|"
                    onClicked: root.nextRequested()

                    contentItem: Text {
                        text: parent.text
                        color: parent.hovered ? Theme.fgPrimary : Theme.fgSecondary
                        font.pixelSize: Theme.fontBodyLarge
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        color: parent.hovered ? Theme.hoverOverlay : "transparent"
                        radius: Metrics.radiusCircle
                    }
                }

                ToolButton {
                    text: "↻"
                    checkable: true
                    checked: root.repeatEnabled
                    onClicked: root.repeatRequested()

                    contentItem: Text {
                        text: parent.text
                        color: parent.checked ? Theme.accentBase : Theme.fgSecondary
                        font.pixelSize: Theme.fontBodyLarge
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    background: Rectangle {
                        color: parent.hovered ? Theme.hoverOverlay : "transparent"
                        radius: Metrics.radiusCircle
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Metrics.space2

                Text {
                    text: root.elapsedText
                    color: Theme.fgTertiary
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSmall
                }

                Slider {
                    id: seekSlider
                    Layout.fillWidth: true
                    from: 0
                    to: 1
                    value: root.progress
                    onMoved: root.seekRequested(value)

                    background: Rectangle {
                        x: seekSlider.leftPadding
                        y: seekSlider.topPadding
                           + seekSlider.availableHeight / 2
                           - height / 2
                        width: seekSlider.availableWidth
                        height: Metrics.playerSeekTrackHeight
                        radius: Metrics.radiusCircle
                        color: Theme.borderDefault

                        Rectangle {
                            width: parent.width * seekSlider.visualPosition
                            height: parent.height
                            radius: parent.radius
                            color: Theme.accentBase
                        }
                    }

                    handle: Rectangle {
                        x: seekSlider.leftPadding
                           + seekSlider.visualPosition
                           * (seekSlider.availableWidth - width)
                        y: seekSlider.topPadding
                           + seekSlider.availableHeight / 2
                           - height / 2
                        width: Metrics.playerSeekHandleSize
                        height: Metrics.playerSeekHandleSize
                        radius: Metrics.radiusCircle
                        color: Theme.fgPrimary
                    }
                }

                Text {
                    text: root.durationText
                    color: Theme.fgTertiary
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSmall
                }
            }
        }

        Item {
            Layout.fillWidth: true
        }

        RowLayout {
            Layout.preferredWidth: Metrics.nowPlayingArtworkColumnWidth
            Layout.minimumWidth: Metrics.nowPlayingArtworkColumnWidth
            spacing: Metrics.space2

            ToolButton {
                text: "▤"
                onClicked: root.queueRequested()

                contentItem: Text {
                    text: parent.text
                    color: parent.hovered ? Theme.fgPrimary : Theme.fgSecondary
                    font.pixelSize: Theme.fontBodyLarge
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    color: parent.hovered ? Theme.hoverOverlay : "transparent"
                    radius: Metrics.radiusCircle
                }
            }

            ToolButton {
                text: "⌁"
                onClicked: root.devicesRequested()

                contentItem: Text {
                    text: parent.text
                    color: parent.hovered ? Theme.fgPrimary : Theme.fgSecondary
                    font.pixelSize: Theme.fontBodyLarge
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    color: parent.hovered ? Theme.hoverOverlay : "transparent"
                    radius: Metrics.radiusCircle
                }
            }

            Slider {
                id: volumeSlider
                Layout.fillWidth: true
                from: 0
                to: 1
                value: root.volume
                onMoved: root.volumeRequested(value)

                background: Rectangle {
                    x: volumeSlider.leftPadding
                    y: volumeSlider.topPadding
                       + volumeSlider.availableHeight / 2
                       - height / 2
                    width: volumeSlider.availableWidth
                    height: Metrics.sliderTrackHeight
                    radius: Metrics.radiusCircle
                    color: Theme.borderDefault

                    Rectangle {
                        width: parent.width * volumeSlider.visualPosition
                        height: parent.height
                        radius: parent.radius
                        color: Theme.fgSecondary
                    }
                }

                handle: Rectangle {
                    x: volumeSlider.leftPadding
                       + volumeSlider.visualPosition
                       * (volumeSlider.availableWidth - width)
                    y: volumeSlider.topPadding
                       + volumeSlider.availableHeight / 2
                       - height / 2
                    width: Metrics.sliderHandleSize
                    height: Metrics.sliderHandleSize
                    radius: Metrics.radiusCircle
                    color: Theme.fgPrimary
                }
            }
        }
    }
}
