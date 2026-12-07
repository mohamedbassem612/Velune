import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Item {
    id: card

    // Data
    property var entry: ({})

    property string title: entry.title
                           || entry.name
                           || "Untitled"

    property string subtitle: {
        if (entry.artist)
            return entry.artist;

        if (entry.subtitle)
            return entry.subtitle;

        if (entry.artists && entry.artists.length > 0) {
            return entry.artists.map(function (artist) {
                return typeof artist === "string"
                        ? artist
                        : artist.name || "";
            }).filter(function (name) {
                return name.length > 0;
            }).join(", ");
        }

        return entry.kind || "";
    }

    property url artworkSource: entry.artwork || ""
    property string placeholderSymbol: "♫"

    // Appearance
    property bool circularArtwork: false
    property bool selected: false
    property bool showPlayButton: true
    property bool showMenuButton: false
    property bool pinned: false

    property int artworkRadius: circularArtwork
                                ? Metrics.radiusCircle
                                : Metrics.radiusArtwork

    property int playButtonSize: Metrics.mediaCardHoverPlayButtonSize

    readonly property bool hovered: hoverHandler.hovered

    // Events
    signal activated()
    signal playRequested()
    signal menuRequested()

    implicitWidth: Metrics.mediaCardCategoryWidth
    implicitHeight: implicitWidth + 76

    activeFocusOnTab: true

    Rectangle {
        id: cardBackground

        anchors.fill: parent

        radius: Metrics.radiusSurface

        color: card.hovered
               ? Theme.bgRaised
               : "transparent"

        border.width: card.selected ? 1 : 0
        border.color: Theme.borderStrong

        Behavior on color {
            ColorAnimation {
                duration: Motion.hover
                easing.type: Motion.easingStandard
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Motion.fast
                easing.type: Motion.easingStandard
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Metrics.space2

        spacing: Metrics.mediaCardTitleGap

        Item {
            id: artworkFrame

            Layout.fillWidth: true
            Layout.preferredHeight: width

            clip: true

            Rectangle {
                anchors.fill: parent
                radius: card.artworkRadius
                color: Theme.bgSurface
            }

            Artwork {
                id: artwork

                anchors.fill: parent

                source: card.artworkSource
                symbol: card.placeholderSymbol
                radius: card.artworkRadius

                scale: card.hovered ? 1.025 : 1.0

                Behavior on scale {
                    NumberAnimation {
                        duration: Motion.medium
                        easing.type: Motion.easingStandard
                    }
                }
            }

            Rectangle {
                anchors.fill: parent

                radius: card.artworkRadius

                color: Theme.hoverOverlay
                opacity: card.hovered ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.hover
                        easing.type: Motion.easingStandard
                    }
                }
            }

            ActionButton {
                id: playButton

                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Metrics.space3

                width: card.playButtonSize
                height: card.playButtonSize

                implicitWidth: card.playButtonSize
                implicitHeight: card.playButtonSize

                radius: Metrics.radiusCircle

                text: "▶"
                primary: true

                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightBold

                visible: card.showPlayButton
                         && card.hovered

                opacity: visible ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.fast
                        easing.type: Motion.easingStandard
                    }
                }

                onClicked: card.playRequested()
            }

            IconButton {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Metrics.space2

                visible: card.showMenuButton
                         && card.hovered

                opacity: visible ? 1 : 0

                iconName: "more"
                hint: "More options"

                onClicked: card.menuRequested()

                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.fast
                        easing.type: Motion.easingStandard
                    }
                }
            }

            Rectangle {
                anchors.fill: parent

                radius: card.artworkRadius

                color: "transparent"

                border.width: card.selected ? 2 : 0
                border.color: Theme.borderStrong
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Metrics.space1

            Text {
                Layout.fillWidth: true

                text: card.title

                color: Theme.fgPrimary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightSemiBold

                maximumLineCount: 1
                elide: Text.ElideRight

                verticalAlignment: Text.AlignVCenter
            }

            RowLayout {
                Layout.fillWidth: true
                visible: card.subtitle.length > 0 || card.pinned
                spacing: Metrics.space1

                GraphicIcon {
                    visible: card.pinned
                    name: "pin"
                    width: 12
                    height: 12
                }

                Text {
                    Layout.fillWidth: true

                    text: card.subtitle

                    color: Theme.fgSecondary

                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSecondary
                    font.weight: Theme.weightRegular

                    maximumLineCount: 2
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                }
            }
        }
    }

    HoverHandler {
        id: hoverHandler

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        onTapped: card.activated()
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: card.menuRequested()
    }

    Keys.onReturnPressed: function(event) {
        card.activated()
        event.accepted = true
    }

    Keys.onEnterPressed: function(event) {
        card.activated()
        event.accepted = true
    }

    Accessible.role: Accessible.Button
    Accessible.name: card.title
    Accessible.description: card.subtitle
    Accessible.onPressAction: card.activated()
}
