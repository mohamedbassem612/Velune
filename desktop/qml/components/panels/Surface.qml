import QtQuick
import Velune 1.0

Rectangle {
    id: root

    default property alias contentData: content.data

    property color surfaceColor: Theme.bgRaised
    property color surfaceBorderColor: Theme.borderSubtle
    property int surfaceBorderWidth: 1

    property int cornerRadius: Metrics.radiusSurface
    property int padding: Metrics.space4

    property bool clipContent: false

    implicitWidth: 240
    implicitHeight: 120

    color: surfaceColor
    radius: cornerRadius
    clip: clipContent

    border.width: surfaceBorderWidth
    border.color: surfaceBorderColor

    Item {
        id: content

        anchors.fill: parent
        anchors.margins: root.padding
    }
}
