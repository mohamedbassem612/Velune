import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: page

    property var st: ({})
    property real uiScale: 1.0
    property var menuItem
    property var openItem

    property alias searchInput: searchField

    function focusSearch() {
        searchField.forceActiveFocus()
    }

    spacing: 16

    Text {
        text: "Search"
        color: "white"
        font.pixelSize: 36
        font.weight: Font.Bold
        Layout.topMargin: 15
    }

    TextField {
        id: searchField

        Layout.fillWidth: true
        implicitHeight: 54
        placeholderText: "Songs, artists, albums, playlists"
        color: "white"
        font.pixelSize: 17
        selectByMouse: true
        leftPadding: 20

        background: Rectangle {
            color: "#161616"
            radius: 13
            border.width: searchField.activeFocus ? 1 : 0
            border.color: "#606060"
        }

        onAccepted: backend.action("search", {
            "query": text,
            "filter": searchFilter.currentValue,
            "source": searchSource.currentValue
        })

        onTextEdited: suggestionTimer.restart()

        Timer {
            id: suggestionTimer
            interval: 220

            onTriggered: backend.action("suggest", {
                "query": searchField.text
            })
        }
    }

    RowLayout {
        ComboBox {
            id: searchFilter

            popup.scale: page.uiScale
            popup.transformOrigin: Popup.TopLeft
            textRole: "label"
            valueRole: "value"

            model: [{
                "label": "Songs",
                "value": "songs"
            }, {
                "label": "All",
                "value": "all"
            }, {
                "label": "Albums",
                "value": "albums"
            }, {
                "label": "Artists",
                "value": "artists"
            }, {
                "label": "Playlists",
                "value": "playlists"
            }, {
                "label": "Videos",
                "value": "videos"
            }]

            onActivated: backend.action("search", {
                "query": searchField.text,
                "filter": currentValue
            })
        }

        ComboBox {
            id: searchSource

            popup.scale: page.uiScale
            popup.transformOrigin: Popup.TopLeft
            textRole: "label"
            valueRole: "value"

            model: [{
                "label": "Online",
                "value": "online"
            }, {
                "label": "My library",
                "value": "library"
            }, {
                "label": "Offline",
                "value": "offline"
            }]

            onActivated: backend.action("search", {
                "query": searchField.text,
                "source": currentValue
            })
        }

        ActionButton {
            text: page.st.searchBusy ? "Searching…" : "Search"
            primary: true

            onClicked: backend.action("search", {
                "query": searchField.text,
                "filter": searchFilter.currentValue,
                "source": searchSource.currentValue
            })
        }

        Item {
            Layout.fillWidth: true
        }

        BusyIndicator {
            running: page.st.searchBusy || false
            implicitWidth: 28
            implicitHeight: 28
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 5
        visible: searchField.text.length === 0

        Repeater {
            model: page.st.history || []

            delegate: ActionButton {
                required property string modelData

                text: modelData

                onClicked: {
                    searchField.text = modelData
                    backend.action("search", {
                        "query": modelData
                    })
                }

                onPressAndHold: backend.action("historyRemove", {
                    "query": modelData
                })
            }
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 5
        visible: searchField.activeFocus && searchField.text.length > 0

        Repeater {
            model: ((page.st.suggestions || {}).queries || []).slice(0, 5)

            delegate: ActionButton {
                required property string modelData

                text: modelData

                onClicked: {
                    searchField.text = modelData
                    backend.action("search", {
                        "query": modelData
                    })
                }
            }
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: page.st.results || []
        spacing: 4

        delegate: TrackRow {
            required property var modelData
            required property int index

            width: ListView.view.width
            entry: modelData
            number: index

            onActivated: page.openItem(modelData)
            onMenuRequested: page.menuItem(modelData)
        }

        footer: ActionButton {
            text: "Load more"
            visible: !!page.st.continuation

            onClicked: backend.action("more")
        }

        ScrollBar.vertical: ScrollBar {
        }

        Label {
            anchors.centerIn: parent
            visible: parent.count === 0 && !page.st.searchBusy
            text: "Search for something you love"
            color: "#777777"
        }
    }
}
