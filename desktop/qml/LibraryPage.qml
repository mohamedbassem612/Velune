import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: library
    property var playlists: []
    property bool refreshing: false
    signal openPlaylist(var item)
    signal playlistMenu(var item)
    signal browse(bool liked)
    signal createPlaylist()
    signal importAudio()
    signal refresh()
    spacing: 0

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 15
        spacing: 8
        Text {
            text: "Your library"
            color: "white"
            font.pixelSize: 36
            font.weight: Font.Bold
            Layout.fillWidth: true
        }
        IconButton {
            iconName: "library"
            hint: "Browse songs, albums and artists"
            onClicked: library.browse(false)
        }
        IconButton {
            iconName: "plus"
            hint: "New playlist"
            onClicked: library.createPlaylist()
        }
        IconButton {
            iconName: "import"
            hint: "Import audio"
            onClicked: library.importAudio()
        }
        IconButton {
            iconName: "refresh"
            hint: library.refreshing ? "Refreshing library…" : "Refresh library"
            enabled: !library.refreshing
            onClicked: library.refresh()
        }
    }
    GridView {
        id: cards
        objectName: "libraryPlaylistGrid"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.topMargin: 72
        Layout.bottomMargin: 24
        clip: true
        // Around 200 px per cover, with four columns at the reference window size.
        property int columns: Math.max(2, Math.floor(width / 230))
        cellWidth: width / columns
        cellHeight: cellWidth + 8
        model: [{id: "auto:liked", title: "Liked", kind: "auto"}].concat(library.playlists)
        keyNavigationEnabled: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            width: cards.cellWidth
            height: cards.cellHeight
            readonly property bool liked: modelData.id === "auto:liked"
            function activate() {
                if (liked) library.browse(true);
                else library.openPlaylist(modelData);
            }
            Rectangle {
                id: cover
                width: parent.width - 36
                height: width
                anchors.horizontalCenter: parent.horizontalCenter
                radius: 30
                color: tile.liked ? Theme.bgElevated : "#303030"
                Image {
                    id: artwork
                    anchors.fill: parent
                    source: tile.liked ? "" : (tile.modelData.artwork || "")
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: Math.ceil(width * 2)
                    sourceSize.height: Math.ceil(height * 2)
                }
                // Paint only the corners so covers keep their rounded silhouette on Qt 6.4.
                Canvas {
                    anchors.fill: parent
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        ctx.fillStyle = Theme.bgBase;
                        var r = cover.radius, w = width, h = height;
                        ctx.beginPath(); ctx.moveTo(0, r); ctx.lineTo(0, 0); ctx.lineTo(r, 0);
                        ctx.quadraticCurveTo(0, 0, 0, r); ctx.fill();
                        ctx.beginPath(); ctx.moveTo(w-r, 0); ctx.lineTo(w, 0); ctx.lineTo(w, r);
                        ctx.quadraticCurveTo(w, 0, w-r, 0); ctx.fill();
                        ctx.beginPath(); ctx.moveTo(w, h-r); ctx.lineTo(w, h); ctx.lineTo(w-r, h);
                        ctx.quadraticCurveTo(w, h, w, h-r); ctx.fill();
                        ctx.beginPath(); ctx.moveTo(r, h); ctx.lineTo(0, h); ctx.lineTo(0, h-r);
                        ctx.quadraticCurveTo(0, h, r, h); ctx.fill();
                    }
                }
                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    spacing: 14
                    visible: artwork.status !== Image.Ready
                    GraphicIcon {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 42
                        Layout.preferredHeight: 42
                        name: tile.liked ? "heart" : "playlist"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: tile.modelData.title || "Playlist"
                        color: "white"
                        font.pixelSize: 22
                        horizontalAlignment: Text.AlignHCenter
                        maximumLineCount: 2
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: hover.hovered || (cards.activeFocus && cards.currentIndex === tile.index) ? 2 : 0
                    border.color: Theme.fgSecondary
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { cards.currentIndex = tile.index; tile.activate(); } }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    enabled: !tile.liked
                    onTapped: library.playlistMenu(tile.modelData)
                }
                IconButton {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    visible: !tile.liked && (hover.hovered || hovered || (cards.activeFocus && cards.currentIndex === tile.index))
                    iconName: "more"
                    normalColor: "#dd151515"
                    hint: "Playlist options"
                    onClicked: library.playlistMenu(tile.modelData)
                }
                ToolTip.visible: hover.hovered
                ToolTip.text: tile.modelData.title || "Playlist"
                ToolTip.delay: 700
            }
            Text {
                anchors.top: cover.bottom
                anchors.topMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                width: cover.width
                visible: artwork.status === Image.Ready
                text: tile.modelData.title || "Playlist"
                color: Theme.fgPrimary
                font.pixelSize: 14
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }
            Accessible.role: Accessible.Button
            Accessible.name: tile.modelData.title || "Playlist"
            Accessible.onPressAction: tile.activate()
        }
        Keys.onReturnPressed: {
            if (currentItem) currentItem.activate();
        }
        Keys.onEnterPressed: {
            if (currentItem) currentItem.activate();
        }
        ScrollBar.vertical: ScrollBar {}
    }
}
