import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

RowLayout {
    id: row
    property string text: ""
    property var choices: []
    property var values: choices
    property var value
    signal selected(var value)
    Layout.fillWidth: true
    spacing: 24
    Text {
        text: row.text
        color: Theme.fgPrimary
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }
    ComboBox {
        model: row.choices
        popup.scale: Window.window && Window.window.uiScale ? Window.window.uiScale : 1
        popup.transformOrigin: Popup.TopLeft
        Layout.preferredWidth: 205
        currentIndex: Math.max(0, row.values.indexOf(row.value))
        Accessible.name: row.text
        onActivated: row.selected(row.values[currentIndex])
    }
}
