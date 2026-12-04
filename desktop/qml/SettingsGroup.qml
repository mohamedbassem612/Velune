import QtQuick
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: group
    property string title: ""
    property string description: ""
    default property alias content: body.data
    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 36
    color: Theme.bgRaised
    border.color: Theme.bgElevated
    radius: 16
    ColumnLayout {
        id: body
        x: 20
        y: 18
        width: parent.width - 40
        spacing: 14
        Text {
            text: group.title
            color: "white"
            font.pixelSize: 20
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        Text {
            text: group.description
            visible: text.length > 0
            color: Theme.fgSecondary
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            font.pixelSize: 12
        }
    }
}
