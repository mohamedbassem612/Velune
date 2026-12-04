import QtQuick
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: control

    property string title: ""
    property bool dividerAfter: false

    property int itemSpacing: Metrics.space1
    property int titleSpacing: Metrics.space2
    property int topInset: 0
    property int bottomInset: Metrics.space2

    default property alias content: items.data

    spacing: 0

    RowLayout {
        visible: control.title.length > 0

        Layout.fillWidth: true
        Layout.topMargin: control.topInset
        Layout.bottomMargin: control.titleSpacing

        spacing: Metrics.space2

        Text {
            Layout.fillWidth: true

            text: control.title
            color: Theme.fgTertiary

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSecondary
            font.weight: Theme.weightSemiBold

            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
        }
    }

    ColumnLayout {
        id: items

        Layout.fillWidth: true

        spacing: control.itemSpacing
    }

    Rectangle {
        visible: control.dividerAfter

        Layout.fillWidth: true
        Layout.topMargin: control.bottomInset

        implicitHeight: 1
        color: Theme.borderSubtle
    }
}
