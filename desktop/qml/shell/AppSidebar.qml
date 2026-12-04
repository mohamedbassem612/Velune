import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property string currentPage: "Home"

    property var libraryItems: [
        { text: "Playlists", iconName: "playlist", page: "Playlists" },
        { text: "Albums", iconName: "library", page: "Albums" },
        { text: "Artists", iconName: "library", page: "Artists" },
        { text: "Songs", iconName: "library", page: "Songs" }
    ]

    property var collectionItems: [
        { text: "Favorites", iconName: "heart", page: "Favorites" },
        { text: "Recently Played", iconName: "refresh", page: "Recently Played" },
        { text: "Downloads", iconName: "download", page: "Downloads" }
    ]

    signal navigationRequested(string page)

    color: Theme.bgBase

    implicitWidth: Metrics.sidebarWidth
    width: Metrics.sidebarWidth

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Metrics.sidebarHorizontalPadding
        anchors.rightMargin: Metrics.sidebarHorizontalPadding
        anchors.topMargin: Metrics.sidebarTopPadding
        anchors.bottomMargin: Metrics.space4

        spacing: Metrics.space4

        // Main navigation

        SidebarSection {
            Layout.fillWidth: true

            title: "DISCOVER"
            itemSpacing: Metrics.space1
            titleSpacing: Metrics.space2

            NavigationItem {
                Layout.fillWidth: true

                text: "Home"
                iconName: "home"
                hint: "Home"
                selected: root.currentPage === "Home"

                onClicked: root.navigationRequested("Home")
            }

            NavigationItem {
                Layout.fillWidth: true

                text: "Explore"
                iconName: "explore"
                hint: "Explore"
                selected: root.currentPage === "Explore"

                onClicked: root.navigationRequested("Explore")
            }

            NavigationItem {
                Layout.fillWidth: true

                text: "Search"
                iconName: "search"
                hint: "Search"
                selected: root.currentPage === "Search"

                onClicked: root.navigationRequested("Search")
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.borderSubtle
        }

        // Library navigation

        SidebarSection {
            Layout.fillWidth: true

            title: "YOUR LIBRARY"
            itemSpacing: Metrics.space1
            titleSpacing: Metrics.space2

            Repeater {
                model: root.libraryItems

                NavigationItem {
                    required property var modelData

                    Layout.fillWidth: true

                    text: modelData.text
                    iconName: modelData.iconName
                    hint: modelData.text
                    selected: root.currentPage === modelData.page

                    onClicked: root.navigationRequested(modelData.page)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.borderSubtle
        }

        // Collection navigation

        SidebarSection {
            Layout.fillWidth: true

            title: "COLLECTION"
            itemSpacing: Metrics.space1
            titleSpacing: Metrics.space2

            Repeater {
                model: root.collectionItems

                NavigationItem {
                    required property var modelData

                    Layout.fillWidth: true

                    text: modelData.text
                    iconName: modelData.iconName
                    hint: modelData.text
                    selected: root.currentPage === modelData.page

                    onClicked: root.navigationRequested(modelData.page)
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.borderSubtle
        }

        // Settings

        NavigationItem {
            Layout.fillWidth: true

            text: "Settings"
            iconName: "settings"
            hint: "Settings"
            selected: root.currentPage === "Settings"

            onClicked: root.navigationRequested("Settings")
        }
    }
}
