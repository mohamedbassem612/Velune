import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: page

    property var st: ({})
    property string section: "songs"
    property string scope: "all"
    property bool grid: false
    property real uiScale: 1.0
    property var songId

    property var setLibraryOverview
    property var setSection
    property var setScope
    property var libraryFilter
    property var openItem
    property var menuItem
    property var createPlaylist
    property var importLibrary

    spacing: 14

    RowLayout {
        Layout.topMargin: 15

        IconButton {
            iconName: "back"
            hint: "Back to playlists"
            onClicked: page.setLibraryOverview(true)
        }

        Text {
            text: "Your library"
            color: "white"
            font.pixelSize: 36
            font.weight: Font.Bold
        }

        Item {
            Layout.fillWidth: true
        }

        ActionButton {
            text: "+ Playlist"
            onClicked: page.createPlaylist()
        }

        ActionButton {
            text: "Import"
            onClicked: page.importLibrary()
        }

        ActionButton {
            text: "↻"
            hint: "Refresh library"
            onClicked: backend.action("refresh")
        }
    }

    RowLayout {
        Repeater {
            model: ["songs", "albums", "artists", "playlists", "history", "top", "cached"]

            delegate: ActionButton {
                required property string modelData

                text: modelData.charAt(0).toUpperCase() + modelData.slice(1)
                selected: page.section === modelData

                onClicked: {
                    page.setSection(modelData)
                    page.libraryFilter()
                }
            }
        }

        Item {
            Layout.fillWidth: true
        }
    }

    RowLayout {
        ComboBox {
            popup.scale: page.uiScale
            popup.transformOrigin: Popup.TopLeft
            textRole: "label"
            valueRole: "value"

            model: [{
                "label": "All",
                "value": "all"
            }, {
                "label": "Liked",
                "value": "liked"
            }, {
                "label": "Offline",
                "value": "offline"
            }, {
                "label": "Fully offline",
                "value": "fullOffline"
            }]

            onActivated: {
                page.setScope(currentValue)
                page.libraryFilter()
            }

            Component.onCompleted: currentIndex = page.scope === "liked" ? 1 : 0
        }

        ComboBox {
            popup.scale: page.uiScale
            popup.transformOrigin: Popup.TopLeft
            textRole: "label"
            valueRole: "value"

            model: [{
                "label": "Recently added",
                "value": "added"
            }, {
                "label": "Title",
                "value": "name"
            }, {
                "label": "Artist",
                "value": "artist"
            }, {
                "label": "Most played",
                "value": "playTime"
            }, {
                "label": "Duration",
                "value": "duration"
            }]

            onActivated: backend.action("library", {
                "sort": currentValue
            })
        }

        ActionButton {
            text: "↑↓"
            property bool descending: true
            hint: "Reverse sort"

            onClicked: {
                descending = !descending
                backend.action("library", {
                    "descending": descending
                })
            }
        }

        Item {
            Layout.fillWidth: true
        }

        Text {
            text: (page.st.library || []).length + " items"
            color: "#737373"
            font.pixelSize: 12
        }

        ActionButton {
            text: page.grid ? "☷" : "▦"
            hint: "Toggle layout"
            onClicked: backend.action("preferences", {
                "view": page.grid ? "list" : "grid"
            })
        }
    }

    Loader {
        Layout.fillWidth: true
        Layout.fillHeight: true
        sourceComponent: page.grid ? libraryGrid : libraryList
    }

    Component {
        id: libraryList

        ListView {
            clip: true
            model: page.st.library || []
            spacing: 3

            delegate: TrackRow {
                required property var modelData
                required property int index

                width: ListView.view.width
                entry: modelData
                number: index
                current: page.songId === modelData.id

                onActivated: page.openItem(modelData)
                onMenuRequested: page.menuItem(modelData)
            }

            ScrollBar.vertical: ScrollBar {
            }

            Label {
                visible: parent.count === 0
                anchors.centerIn: parent
                color: "#777777"
                text: "Your library is ready for music. Import audio or sign in."
                wrapMode: Text.WordWrap
            }
        }
    }

    Component {
        id: libraryGrid

        GridView {
            id: libraryGridView

            clip: true
            model: page.st.library || []
            cellWidth: width / Math.max(3, Math.floor(width / 200))
            cellHeight: cellWidth + 55

            delegate: Item {
                required property var modelData

                width: libraryGridView.cellWidth
                height: libraryGridView.cellHeight

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Artwork {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        source: modelData.artwork || ""

                        TapHandler {
                            onTapped: page.openItem(modelData)
                        }

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: page.menuItem(modelData)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true

                        Text {
                            text: modelData.title || ""
                            color: "white"
                            font.pixelSize: 13
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        ActionButton {
                            text: "···"
                            implicitWidth: 30
                            implicitHeight: 26
                            onClicked: page.menuItem(modelData)
                        }
                    }
                }
            }

            ScrollBar.vertical: ScrollBar {
            }
        }
    }
}
