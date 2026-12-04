import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property string currentPage: "Home"
    property string statusText: "This computer"
    property string accountText: "Sign in"
    property bool loginPending: false

    signal navigationRequested(string page)
    signal loginRequested()
    signal settingsRequested()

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

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Metrics.space3
            Layout.bottomMargin: Metrics.space6

            spacing: Metrics.space3

            Image {
                source: "qrc:/assets/velune.svg"
                sourceSize.width: 34
                sourceSize.height: 34
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
            }

            Text {
                text: "velune"
                color: Theme.fgPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontDisplayS
                font.weight: Theme.weightSemiBold
                Layout.fillWidth: true
                verticalAlignment: Text.AlignVCenter
            }
        }

        SidebarSection {
            Layout.fillWidth: true
            itemSpacing: Metrics.space1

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
                text: "Search"
                iconName: "search"
                hint: "Search"
                selected: root.currentPage === "Search"
                onClicked: root.navigationRequested("Search")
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
                text: "Library"
                iconName: "library"
                hint: "Library"
                selected: root.currentPage === "Library"
                onClicked: root.navigationRequested("Library")
            }

            NavigationItem {
                Layout.fillWidth: true
                text: "Downloads"
                iconName: "download"
                hint: "Downloads"
                selected: root.currentPage === "Downloads"
                onClicked: root.navigationRequested("Downloads")
            }

            NavigationItem {
                Layout.fillWidth: true
                text: "Available devices"
                iconName: "devices"
                hint: "Available devices"
                selected: root.currentPage === "Available devices"
                onClicked: root.navigationRequested("Available devices")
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

        RowLayout {
            Layout.fillWidth: true
            spacing: Metrics.space2

            Rectangle {
                Layout.preferredWidth: Metrics.space2
                Layout.preferredHeight: Metrics.space2
                radius: Metrics.radiusCircle
                color: Theme.fgSecondary
            }

            Text {
                Layout.fillWidth: true
                text: root.statusText
                color: Theme.fgSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSecondary
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
        }

        NavigationItem {
            Layout.fillWidth: true
            text: "Settings"
            iconName: "settings"
            hint: "Settings"
            selected: root.currentPage === "Settings"
            onClicked: root.settingsRequested()
        }

        ActionButton {
            Layout.fillWidth: true
            text: root.accountText
            onClicked: root.loginRequested()
        }
    }
}
