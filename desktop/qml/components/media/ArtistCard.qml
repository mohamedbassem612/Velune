import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Item {
    id: card

    // Artist data
    property var artist: ({})

    property string title: artist.name
                           || artist.title
                           || "Unknown artist"

    property string subtitle: artist.subtitle
                              || artist.disambiguation
                              || artist.type
                              || "Artist"

    property url artworkSource: artist.artwork
                                 || artist.thumbnail
                                 || backend.artwork(artist)
                                 || ""

    property string placeholderSymbol: "♫"

    // Appearance
    property bool selected: false
    property bool showMenuButton: false

    readonly property bool hovered: hoverHandler.hovered

    // Events
    signal activated()
    signal menuRequested()

    implicitWidth: Metrics.mediaCardArtistCircleSize

    implicitHeight: implicitWidth
                    + Metrics.space2
                    + Theme.fontBody * Theme.lineHeightBody
                    + Metrics.space1
                    + Theme.fontSecondary * Theme.lineHeightBody

    activeFocusOnTab: true

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item {
            id: artworkFrame

            Layout.fillWidth: true
            Layout.preferredHeight: width

            clip: true

            Artwork {
                id: artwork

                anchors.fill: parent

                source: card.artworkSource
                symbol: card.placeholderSymbol
                radius: Metrics.radiusCircle
            }

            Rectangle {
                anchors.fill: parent

                radius: Metrics.radiusCircle

                color: "transparent"

                border.width: card.selected || card.hovered || card.activeFocus
                              ? 2
                              : 0

                border.color: Theme.borderStrong

                Behavior on border.color {
                    ColorAnimation {
                        duration: Motion.fast
                        easing.type: Motion.easingStandard
                    }
                }

                Behavior on border.width {
                    NumberAnimation {
                        duration: Motion.fast
                        easing.type: Motion.easingStandard
                    }
                }
            }

            IconButton {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Metrics.space2

                z: 2

                visible: card.showMenuButton && card.hovered

                iconName: "more"
                hint: "Artist options"

                onClicked: card.menuRequested()
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: Metrics.space2

            text: card.title
            color: Theme.fgPrimary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontBody
            font.weight: Theme.weightSemiBold

            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter

            maximumLineCount: 1
            elide: Text.ElideRight
        }

        Text {
            Layout.fillWidth: true
            Layout.topMargin: Metrics.space1

            visible: card.subtitle.length > 0

            text: card.subtitle
            color: Theme.fgSecondary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSecondary
            font.weight: Theme.weightRegular

            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter

            maximumLineCount: 1
            elide: Text.ElideRight
        }
    }

    HoverHandler {
        id: hoverHandler

        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton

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

    Keys.onSpacePressed: function(event) {
        card.activated()
        event.accepted = true
    }

    Accessible.role: Accessible.Button
    Accessible.name: card.title
    Accessible.description: card.subtitle
    Accessible.onPressAction: card.activated()
}
