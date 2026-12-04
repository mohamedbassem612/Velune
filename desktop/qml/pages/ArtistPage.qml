import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Item {
    id: root

    property var artist: ({})
    property var collectionItems: []

    property var albums: []
    property var related: []

    property var playItems: null
    property var menuItem: null
    property var openItem: null
    property var navigate: null

    readonly property string artistName:
        artist && artist.name ? String(artist.name) : (artist && artist.title ? String(artist.title) : "Artist")

    readonly property string artistArtwork:
        artist && artist.artwork ? String(artist.artwork) : ""

    readonly property int trackCount:
        collectionItems && collectionItems.length
            ? collectionItems.length : 0

    function playAll() {
        if (trackCount > 0 && playItems)
            playItems(collectionItems, 0)
    }

    function shuffleAll() {
        if (trackCount === 0 || !playItems)
            return

        var shuffled = collectionItems.slice()

        for (var i = shuffled.length - 1; i > 0; --i) {
            var j = Math.floor(Math.random() * (i + 1))
            var temp = shuffled[i]
            shuffled[i] = shuffled[j]
            shuffled[j] = temp
        }

        playItems(shuffled, 0)
    }

    ScrollView {
        id: scrollView
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            id: pageContent
            width: scrollView.availableWidth
            spacing: Metrics.sectionSpacing

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 270
                color: Theme.bgBase
                clip: true

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Metrics.pageHorizontalPadding
                    spacing: Metrics.detailHeaderCoverGap

                    Artwork {
                        Layout.preferredWidth: 220
                        Layout.preferredHeight: 220
                        Layout.alignment: Qt.AlignVCenter
                        source: root.artistArtwork
                        symbol: "♫"
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Metrics.space3

                        Label {
                            text: "ARTIST"
                            color: Theme.fgSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontCaption
                            font.weight: Theme.weightSemiBold
                        }

                        Label {
                            Layout.fillWidth: true
                            text: root.artistName
                            color: Theme.fgPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontDisplayL
                            font.weight: Theme.weightBold
                            elide: Text.ElideRight
                            wrapMode: Text.Wrap
                        }

                        Label {
                            Layout.fillWidth: true
                            text: root.trackCount > 0
                                  ? root.trackCount + " popular tracks"
                                  : "Artist"
                            color: Theme.fgSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontBody
                        }

                        RowLayout {
                            Layout.topMargin: Metrics.space3
                            spacing: Metrics.space2

                            ActionButton {
                                text: "Play"
                                primary: true
                                selected: false
                                radius: Metrics.radiusControl
                                hint: "Play popular tracks"
                                enabled: root.trackCount > 0
                                onClicked: root.playAll()
                            }

                            ActionButton {
                                text: "Shuffle"
                                primary: false
                                selected: false
                                radius: Metrics.radiusControl
                                hint: "Shuffle popular tracks"
                                enabled: root.trackCount > 0
                                onClicked: root.shuffleAll()
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                id: popularTracksSection
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding
                spacing: Metrics.space3
                visible: root.trackCount > 0

                RowLayout {
                    Layout.fillWidth: true

                    Label {
                        text: "Popular"
                        color: Theme.fgPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSectionTitle
                        font.weight: Theme.weightBold
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Label {
                        text: root.trackCount + " tracks"
                        color: Theme.fgTertiary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontCaption
                    }
                }

                ColumnLayout {
                    id: trackList
                    Layout.fillWidth: true
                    spacing: 0

                    Repeater {
                        model: root.collectionItems

                        TrackRow {
                            required property var modelData
                            required property int index

                            Layout.fillWidth: true
                            entry: modelData
                            number: index + 1
                            current: false

                            onActivated: {
                                if (root.playItems)
                                    root.playItems(root.collectionItems, index)
                            }

                            onMenuRequested: {
                                if (root.menuItem)
                                    root.menuItem(modelData)
                            }
                        }
                    }
                }
            }

            EmptyState {
                Layout.fillWidth: true
                Layout.preferredHeight: 180
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding

                visible: root.trackCount === 0
                title: "No popular tracks"
                description: "Tracks for this artist will appear here when available."
                iconText: "♫"
                actionText: ""
            }

            ColumnLayout {
                id: albumsSection
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding
                spacing: Metrics.space3

                visible: root.albums && root.albums.length > 0

                Label {
                    text: "Albums"
                    color: Theme.fgPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSectionTitle
                    font.weight: Theme.weightBold
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.floor(width / 190))
                    columnSpacing: Metrics.gridSpacing
                    rowSpacing: Metrics.gridSpacing

                    Repeater {
                        model: root.albums

                        AlbumCard {
                            required property var modelData

                            Layout.fillWidth: true
                            album: modelData
                            artworkSource: modelData.artwork
                            selected: false
                            showPlayButton: true
                            showMenuButton: true

                            onActivated: {
                                if (root.openItem)
                                    root.openItem(modelData)
                            }

                            onPlayRequested: {
                                if (root.playItems)
                                    root.playItems([modelData], 0)
                            }

                            onMenuRequested: {
                                if (root.menuItem)
                                    root.menuItem(modelData)
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                id: relatedSection
                Layout.fillWidth: true
                Layout.leftMargin: Metrics.pageHorizontalPadding
                Layout.rightMargin: Metrics.pageHorizontalPadding
                spacing: Metrics.space3

                visible: root.related && root.related.length > 0

                Label {
                    text: "Fans also like"
                    color: Theme.fgPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSectionTitle
                    font.weight: Theme.weightBold
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: Math.max(1, Math.floor(width / 170))
                    columnSpacing: Metrics.gridSpacing
                    rowSpacing: Metrics.gridSpacing

                    Repeater {
                        model: root.related

                        ArtistCard {
                            required property var modelData

                            Layout.fillWidth: true
                            artist: modelData
                            artworkSource: modelData.artwork
                            showMenuButton: true

                            onActivated: {
                                if (root.openItem)
                                    root.openItem(modelData)
                            }

                            onMenuRequested: {
                                if (root.menuItem)
                                    root.menuItem(modelData)
                            }
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Metrics.space8
            }
        }
    }
}
