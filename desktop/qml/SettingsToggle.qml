import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

RowLayout {
    id: row
    property string text: ""
    property string description: ""
    property bool checked: false
    signal toggled(bool value)
    Layout.fillWidth: true
    spacing: 24
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text {
            text: row.text
            color: row.enabled ? Theme.fgPrimary : Theme.accentBase
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        Text {
            text: row.description
            visible: text.length > 0
            color: Theme.fgSecondary
            font.pixelSize: 12
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
    Switch {
        checked: row.checked
        Accessible.name: row.text
        onClicked: row.toggled(checked)
    }
}
