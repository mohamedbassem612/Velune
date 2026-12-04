import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property var entry: ({})
    property int number: -1
    property bool current: false
    property bool liked: entry.liked === true

    property bool showAlbum: false
    property bool showDateAdded: false
    property bool showLikeButton: true
    property bool showMenuButton: true

    property string albumText: entry.album || entry.albumTitle || ""
    property string dateAddedText: entry.dateAdded || ""

    readonly property string displayTitle:
        entry.title || entry.name || "Untitled"

    readonly property string displayArtist: {
        if (entry.artist)
            return entry.artist

        if (entry.subtitle)
            return entry.subtitle

        if (entry.artists && entry.artists.length > 0) {
            return entry.artists.map(function(a) {
                return typeof a === "string" ? a : (a.name || "")
            }).filter(function(a) {
                return a.length > 0
            }).join(", ")
        }

        return ""
    }

    readonly property string displayDuration: {
        const seconds = Number(entry.duration || 0)

        if (!seconds || seconds < 0)
            return ""

        const minutes = Math.floor(seconds / 60)
        const remaining = Math.floor(seconds % 60)

        return minutes + ":" + String(remaining).padStart(2, "0")
    }

    signal activated()
    signal menuRequested()
    signal likeRequested(bool liked)

    implicitWidth: 600
    implicitHeight: Metrics.trackRowHeight

    color: current
        ? Theme.selectedBackground
        : hoverHandler.hovered
            ? Theme.hoverOverlay
            : "transparent"

    Behavior on color {
        ColorAnimation {
            duration: Motion.hover
            easing.type: Motion.easingStandard
        }
    }

    HoverHandler {
        id: hoverHandler
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: root.activated()
    }

    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: root.menuRequested()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Metrics.trackRowPaddingX
        anchors.rightMargin: Metrics.trackRowPaddingX
        spacing: Metrics.trackRowColumnGap

        Text {
            Layout.preferredWidth: Metrics.trackRowNumberColumnWidth
            horizontalAlignment: Text.AlignHCenter

            text: root.current
                ? "♫"
                : root.number >= 0
                    ? String(root.number + 1)
                    : ""

            color: root.current
                ? Theme.accentBase
                : Theme.fgTertiary

            font.pixelSize: Theme.fontSecondary
            font.weight: root.current
                ? Theme.weightSemiBold
                : Theme.weightRegular

            elide: Text.ElideRight
        }

        Item {
            Layout.preferredWidth: Metrics.trackRowArtworkSize
            Layout.preferredHeight: Metrics.trackRowArtworkSize

            Rectangle {
                anchors.fill: parent
                radius: Metrics.radiusArtwork
                color: Theme.bgSurface

                Image {
                    anchors.fill: parent
                    source: root.entry.artwork
                        || root.entry.thumbnail
                        || root.entry.cover
                        || ""

                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    visible: status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    text: "♪"
                    color: Theme.fgTertiary
                    font.pixelSize: Theme.fontTitle
                    visible: !parent.children[0].visible
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 80
            spacing: 3

            Text {
                Layout.fillWidth: true
                text: root.displayTitle
                color: root.current
                    ? Theme.accentBase
                    : Theme.fgPrimary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightMedium

                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Text {
                Layout.fillWidth: true
                text: root.displayArtist
                color: Theme.fgSecondary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSecondary

                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }

        Text {
            Layout.preferredWidth: Metrics.trackRowAlbumColumnWidth
            visible: root.showAlbum

            text: root.albumText
            color: Theme.fgSecondary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSecondary

            elide: Text.ElideRight
        }

        Text {
            Layout.preferredWidth: Metrics.trackRowDateColumnWidth
            visible: root.showDateAdded

            text: root.dateAddedText
            color: Theme.fgTertiary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSecondary

            elide: Text.ElideRight
        }

        Text {
            Layout.preferredWidth: Metrics.trackRowDurationColumnWidth

            text: root.displayDuration
            color: Theme.fgTertiary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSecondary

            horizontalAlignment: Text.AlignRight
        }

        ToolButton {
            Layout.preferredWidth: Metrics.buttonIconOnlySmall
            Layout.preferredHeight: Metrics.buttonIconOnlySmall

            visible: root.showLikeButton
            opacity: hoverHandler.hovered || root.current ? 1 : 0

            text: root.liked ? "♥" : "♡"

            palette.buttonText: root.liked
                ? Theme.accentBase
                : Theme.fgSecondary

            background: Rectangle {
                radius: Metrics.radiusControl
                color: parent.hovered
                    ? Theme.hoverOverlay
                    : "transparent"
            }

            onClicked: root.likeRequested(!root.liked)
        }

        ToolButton {
            Layout.preferredWidth: Metrics.buttonIconOnlySmall
            Layout.preferredHeight: Metrics.buttonIconOnlySmall

            visible: root.showMenuButton
            opacity: hoverHandler.hovered || activeFocus ? 1 : 0

            text: "⋯"

            palette.buttonText: Theme.fgSecondary

            background: Rectangle {
                radius: Metrics.radiusControl
                color: parent.hovered
                    ? Theme.hoverOverlay
                    : "transparent"
            }

            onClicked: root.menuRequested()
        }
    }
}
