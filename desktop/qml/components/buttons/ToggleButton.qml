import QtQuick
import QtQuick.Controls
import Velune 1.0

Switch {
    id: control

    property string hint: ""

    hoverEnabled: true

    padding: 0

    implicitWidth: Metrics.toggleWidth
    implicitHeight: Metrics.toggleHeight

    readonly property color resolvedTrackColor: {
        if (!control.enabled)
            return Theme.bgControl;

        if (control.checked) {
            if (control.pressed)
                return Theme.accentPressed;

            if (control.hovered)
                return Theme.accentHover;

            return Theme.accentBase;
        }

        if (control.pressed)
            return Theme.bgPressed;

        if (control.hovered)
            return Theme.bgPressed;

        return Theme.bgElevated;
    }

    readonly property color resolvedKnobColor: {
        if (!control.enabled)
            return Theme.fgDisabled;

        if (control.checked)
            return Theme.accentOn;

        return Theme.fgPrimary;
    }

    indicator: Rectangle {
        x: (control.width - width) / 2
        y: (control.height - height) / 2

        width: Metrics.toggleWidth
        height: Metrics.toggleHeight

        radius: Metrics.radiusControl
        color: control.resolvedTrackColor

        border.width: control.activeFocus ? 1 : 0
        border.color: Theme.borderStrong

        Rectangle {
            id: knob

            width: Metrics.toggleKnobSize
            height: Metrics.toggleKnobSize

            y: (parent.height - height) / 2

            x: control.checked
               ? parent.width - width - Metrics.toggleKnobInset
               : Metrics.toggleKnobInset

            radius: Metrics.radiusCircle
            color: control.resolvedKnobColor

            Behavior on x {
                NumberAnimation {
                    duration: Motion.normal
                    easing.type: Motion.easingSpring
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Motion.fast
                    easing.type: Motion.easingStandard
                }
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Motion.hover
                easing.type: Motion.easingStandard
            }
        }
    }

    contentItem: Item {
        implicitWidth: 0
        implicitHeight: 0
    }

    ToolTip.visible: control.hovered
                     && control.enabled
                     && control.hint.length > 0

    ToolTip.text: control.hint
    ToolTip.delay: Motion.tooltipDelay

    Accessible.name: control.hint.length > 0
                     ? control.hint
                     : "Toggle"

    Accessible.description: control.checked
                             ? "On"
                             : "Off"
}
