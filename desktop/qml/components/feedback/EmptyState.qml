import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Item {
    id: root

    property string title: ""
    property string description: ""
    property string iconText: ""
    property string actionText: ""

    property int contentSpacing: Metrics.space3
    property int maximumTextWidth: 420

    signal actionTriggered()

    implicitWidth: 480
    implicitHeight: contentColumn.implicitHeight

    ColumnLayout {
        id: contentColumn

        anchors.centerIn: parent
        width: Math.min(root.width, root.maximumTextWidth)

        spacing: root.contentSpacing

        Text {
            Layout.alignment: Qt.AlignHCenter

            visible: root.iconText.length > 0
            text: root.iconText

            color: Theme.fgTertiary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontDisplayM

            horizontalAlignment: Text.AlignHCenter
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter

            visible: root.title.length > 0
            text: root.title

            color: Theme.fgPrimary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontTitle
            font.weight: Theme.weightSemiBold

            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter

            visible: root.description.length > 0
            text: root.description

            color: Theme.fgSecondary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontBody

            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        Button {
            Layout.alignment: Qt.AlignHCenter

            visible: root.actionText.length > 0
            text: root.actionText

            implicitHeight: Metrics.buttonSecondaryHeight
            leftPadding: Metrics.buttonPaddingX
            rightPadding: Metrics.buttonPaddingX

            contentItem: Text {
                text: parent.text

                color: parent.enabled
                    ? Theme.accentOn
                    : Theme.fgDisabled

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontBody
                font.weight: Theme.weightMedium

                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            background: Rectangle {
                radius: Metrics.radiusControl
                color: parent.enabled
                    ? (parent.down
                       ? Theme.accentPressed
                       : parent.hovered
                         ? Theme.accentHover
                         : Theme.accentBase)
                    : Theme.bgControl
            }

            onClicked: root.actionTriggered()
        }
    }
}
