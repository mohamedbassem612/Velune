import QtQuick
import Velune 1.0

ActionButton {
    id: control

    property string iconName: "more"
    property int iconSize: Metrics.iconGridSmallSize

    implicitWidth: Metrics.buttonIconOnlySize
    implicitHeight: Metrics.buttonIconOnlySize

    leftPadding: 0
    rightPadding: 0
    topPadding: 0
    bottomPadding: 0

    contentItem: GraphicIcon {
        name: control.iconName

        width: control.iconSize
        height: control.iconSize

        opacity: {
            if (!control.enabled)
                return Theme.disabledOpacity;

            return control.hovered ? 1.0 : 0.75;
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.fast
                easing.type: Motion.easingStandard
            }
        }
    }
}
