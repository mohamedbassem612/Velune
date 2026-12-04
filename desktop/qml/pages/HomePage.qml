import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ScrollView {
    id: page

    property var homeModel: []
    property var navigatePage
    property var openItem
    property var setSection
    property var setScope
    property var applyLibraryFilter
    property var setLibraryOverview

    clip: true
    contentWidth: availableWidth

    ColumnLayout {
        width: parent.width
        spacing: 26

        Text {
            text: "Welcome back"
            color: "white"
            font.pixelSize: 40
            font.weight: Font.Bold
            Layout.topMargin: 20
            font.letterSpacing: -1.6
        }

        Text {
            text: "Your music, right where you left it."
            color: "#818181"
            font.pixelSize: 14
            Layout.topMargin: -14
        }

        GridLayout {
            columns: 3
            rowSpacing: 12
            columnSpacing: 14
            Layout.fillWidth: true

            Repeater {
                model: 9

                delegate: Rectangle {
                    required property int index

                    property var entry: index === 0 ? ({
                        "title": "Liked songs",
                        "artwork": ""
                    }) : (page.homeModel || [])[index - 1] || ({
                        "title": index === 1 ? "Daily mix 1" : index === 2 ? "Daily mix 2" : "Your library",
                        "artwork": ""
                    })

                    Layout.fillWidth: true
                    Layout.preferredHeight: 82
                    radius: 13
                    color: quickHover.hovered ? "#242424" : "#141414"

                    Behavior on color {
                        ColorAnimation {
                            duration: 130
                        }
                    }

                    HoverHandler {
                        id: quickHover
                    }

                    TapHandler {
                        onTapped: {
                            if (index === 0) {
                                page.setSection("songs")
                                page.setScope("liked")
                                page.applyLibraryFilter()
                                page.navigatePage("Library")
                                page.setLibraryOverview(false)
                            } else if (entry.id) {
                                page.openItem(entry)
                            } else {
                                page.setScope("all")
                                page.applyLibraryFilter()
                                page.navigatePage("Library")
                            }
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 12

                        Artwork {
                            source: entry.artwork || ""
                            symbol: index === 0 ? "♥" : "♫"
                            Layout.preferredWidth: 61
                            Layout.preferredHeight: 61
                            color: index === 0 ? "#262626" : "#191919"
                        }

                        Text {
                            text: entry.title || ""
                            color: "white"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "▶"
                            color: "white"
                            visible: quickHover.hovered
                            Layout.rightMargin: 6
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                text: "Made for you"
                color: "white"
                font.pixelSize: 25
                font.weight: Font.Bold
            }

            Item {
                Layout.fillWidth: true
            }

            ActionButton {
                text: "View library  →"
                onClicked: page.navigatePage("Library")
            }
        }

        GridLayout {
            columns: 3
            columnSpacing: 22
            Layout.fillWidth: true

            Repeater {
                model: 3

                delegate: Rectangle {
                    required property int index

                    property var entry: (page.homeModel || [])[index] || ({
                        "title": ["Your favorites", "Rediscover your music", "Find your next favorite"][index],
                        "artist": ["All the songs you love", "Explore your library", "Search YouTube Music"][index]
                    })

                    Layout.fillWidth: true
                    Layout.preferredHeight: width + 68
                    radius: 18
                    color: cardHover.hovered ? "#1c1c1c" : "#111111"

                    Behavior on color {
                        ColorAnimation {
                            duration: 140
                        }
                    }

                    HoverHandler {
                        id: cardHover
                    }

                    TapHandler {
                        onTapped: entry.id
                            ? page.openItem(entry)
                            : page.navigatePage(index === 2 ? "Search" : "Library")
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        Artwork {
                            source: entry.artwork || ""
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            symbol: ["♥", "♫", "⌕"][index]

                            ActionButton {
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 12
                                text: "▶"
                                primary: true
                                radius: 26
                                implicitWidth: 48
                                implicitHeight: 48
                                opacity: cardHover.hovered ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 140
                                    }
                                }

                                onClicked: entry.id
                                    ? page.openItem(entry)
                                    : page.navigatePage(index === 2 ? "Search" : "Library")
                            }
                        }

                        Text {
                            text: entry.title || ""
                            color: "white"
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: entry.artist || ""
                            color: "#7d7d7d"
                            font.pixelSize: 12
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        Item {
            Layout.preferredHeight: 22
        }
    }
}
