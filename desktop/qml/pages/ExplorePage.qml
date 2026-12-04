import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: page

    property var st: ({})
    property var openItem
    property var menuItem

    spacing: 18

    Text {
        text: "Explore"
        color: "white"
        font.pixelSize: 36
        font.weight: Font.Bold
        Layout.topMargin: 15
    }

    RowLayout {
        Text {
            text: "Discover something new"
            color: "#888888"
            Layout.fillWidth: true
        }

        ActionButton {
            text: "Refresh"
            onClicked: backend.action("explore")
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: page.st.results || []

        delegate: TrackRow {
            required property var modelData
            required property int index

            width: ListView.view.width
            entry: modelData
            number: index

            onActivated: page.openItem(modelData)
            onMenuRequested: page.menuItem(modelData)
        }

        ScrollBar.vertical: ScrollBar {
        }
    }
}
