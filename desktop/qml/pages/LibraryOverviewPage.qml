import QtQuick
import QtQuick.Layouts
import Velune 1.0

Item {
    id: root

    property var st
    property var overview: ({})
    property var sections: []
    property var items: []

    property var openItem: function(item) {}
    property var playItems: function(items, index) {}
    property var menuItem: function(item) {}
    property var navigate: function(name) {}
    property var libraryFilter: function(section, scope) {}
    property var createAction: function() {}
    property var importAction: function() {}
    property var refreshAction: function() {}

    property real horizontalPadding: Metrics.pageHorizontalPadding
    property real sectionSpacing: Metrics.sectionSpacing

    function value(object, key, fallback) {
        if (!object || object[key] === undefined || object[key] === null)
            return fallback
        return object[key]
    }

    function sectionCount(section) {
        return value(section, "count",
                     value(section, "items", []).length)
    }

    function openSection(section) {
        if (!section)
            return

        const sectionId = value(section, "id", "playlists")
        const scope = value(section, "scope", "all")

        libraryFilter(sectionId, scope)
        navigate("LibraryShade")
    }

    function playSection(section) {
        if (!section)
            return
        const data = value(section, "items", [])
        if (data.length > 0)
            playItems(data, 0)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        anchors.topMargin: Metrics.pageTopPadding
        spacing: root.sectionSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.space3

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Metrics.space1

                Text {
                    text: root.value(root.overview, "title", "Your Library")
                    color: Theme.fgPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontDisplayM
                    font.weight: Theme.weightBold
                }

                Text {
                    text: root.value(root.overview, "subtitle", "")
                    visible: text.length > 0
                    color: Theme.fgSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontBody
                }
            }

            ActionButton {
                text: "New playlist"
                onClicked: root.createAction()
            }

            ActionButton {
                text: "Import audio"
                onClicked: root.importAction()
            }

            ActionButton {
                text: "Refresh"
                onClicked: root.refreshAction()
            }

            ActionButton {
                text: "Browse all"
                visible: root.items.length > 0
                onClicked: root.navigate("LibraryShade")
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.space2

            Repeater {
                model: root.value(root.overview, "actions", [])

                delegate: ActionButton {
                    required property var modelData
                    text: root.value(modelData, "title", "")
                    visible: text.length > 0
                    onClicked: {
                        if (modelData.page)
                            root.navigate(modelData.page)
                    }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: contentColumn
                width: parent.width
                spacing: root.sectionSpacing

                Repeater {
                    model: root.sections

                    delegate: ColumnLayout {
                        id: sectionDelegate

                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        spacing: Metrics.space3

                        visible: root.sectionCount(modelData) > 0

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.fillWidth: true
                                text: root.value(sectionDelegate.modelData,
                                                 "title", "")
                                color: Theme.fgPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSectionTitle
                                font.weight: Theme.weightSemiBold
                            }

                            ActionButton {
                                text: "See all"
                                visible: root.value(
                                    sectionDelegate.modelData,
                                    "showAll", true
                                )
                                onClicked: root.openSection(
                                    sectionDelegate.modelData
                                )
                            }
                        }

                        Flickable {
                            Layout.fillWidth: true
                            implicitHeight: cards.implicitHeight
                            contentWidth: cards.implicitWidth
                            contentHeight: height
                            clip: true
                            flickableDirection: Flickable.HorizontalFlick

                            Row {
                                id: cards
                                spacing: Metrics.cardSpacing

                                Repeater {
                                    model: root.value(
                                        sectionDelegate.modelData,
                                        "items", []
                                    )

                                    delegate: Item {
                                        required property var modelData
                                        required property int index

                                        width: 176
                                        height: 232

                                        ColumnLayout {
                                            anchors.fill: parent
                                            spacing: Metrics.space2

                                            AlbumCard {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 176

                                                album: modelData
                                                artworkSource: root.value(
                                                    modelData, "artwork", ""
                                                )
                                                showPlayButton: true
                                                showMenuButton: true

                                                onActivated: root.openItem(modelData)
                                                onPlayRequested: {
                                                    const list = root.value(
                                                        sectionDelegate.modelData,
                                                        "items", []
                                                    )
                                                    root.playItems(list, index)
                                                }
                                                onMenuRequested: root.menuItem(modelData)
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: root.value(modelData, "title",
                                                                 root.value(modelData, "name", ""))
                                                color: Theme.fgPrimary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontBody
                                                font.weight: Theme.weightMedium
                                                elide: Text.ElideRight
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: root.value(modelData, "subtitle",
                                                                 root.value(modelData, "artist", ""))
                                                visible: text.length > 0
                                                color: Theme.fgSecondary
                                                font.family: Theme.fontFamily
                                                font.pixelSize: Theme.fontCaption
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Metrics.space4
                }
            }
        }
    }
}
