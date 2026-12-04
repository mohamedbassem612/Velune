import QtQuick
import QtQuick.Layouts
import Velune 1.0

ActionButton {
    id: control

    property string iconName: "home"
    property int iconSize: Metrics.sidebarNavIconSize

    implicitHeight: Metrics.sidebarNavItemHeight

    leftPadding: Metrics.sidebarNavItemPaddingX
    rightPadding: Metrics.sidebarNavItemPaddingX
    topPadding: 0
    bottomPadding: 0

    contentItem: RowLayout {
        spacing: Metrics.space3

        GraphicIcon {
            Layout.preferredWidth: control.iconSize
            Layout.preferredHeight: control.iconSize
            Layout.alignment: Qt.AlignVCenter

            name: control.iconName

            opacity: {
                if (!control.enabled)
                    return Theme.disabledOpacity;

                return control.selected || control.hovered
                        ? 1.0
                        : 0.65;
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Motion.fast
                    easing.type: Motion.easingStandard
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter

            text: control.text

            color: {
                if (!control.enabled)
                    return Theme.fgDisabled;

                return control.selected || control.hovered
                        ? Theme.fgPrimary
                        : Theme.fgSecondary;
            }

            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontBody
            font.weight: control.selected
                         ? Theme.weightSemiBold
                         : Theme.weightMedium

            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight

            Behavior on color {
                ColorAnimation {
                    duration: Motion.fast
                    easing.type: Motion.easingStandard
                }
            }
        }
    }

    Accessible.name: control.hint.length > 0
                     ? control.hint
                     : control.text
}
