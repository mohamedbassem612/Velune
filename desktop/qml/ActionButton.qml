import QtQuick
import QtQuick.Controls
import Velune 1.0

Button {
    id: control

    // Public API — kept compatible with existing usages.
    property bool primary: false
    property bool selected: false
    property string hint: ""
    property int radius: Metrics.radiusControl
    property color normalColor: "transparent"

    hoverEnabled: true

    leftPadding: Metrics.buttonPaddingX
    rightPadding: Metrics.buttonPaddingX
    topPadding: 8
    bottomPadding: 8

    implicitWidth: Math.max(
        Metrics.buttonIconOnlySize,
        contentItem
            ? contentItem.implicitWidth + leftPadding + rightPadding
            : Metrics.buttonIconOnlySize
    )

    implicitHeight: Math.max(
        Metrics.buttonSecondaryHeight,
        contentItem
            ? contentItem.implicitHeight + topPadding + bottomPadding
            : Metrics.buttonSecondaryHeight
    )

    font.pixelSize: Theme.fontBody
    font.weight: Theme.weightMedium

    readonly property color resolvedBackground: {
        if (control.primary) {
            if (!control.enabled)
                return Theme.bgControl;

            if (control.down)
                return Theme.accentPressed;

            if (control.hovered)
                return Theme.accentHover;

            return Theme.accentBase;
        }

        if (control.down)
            return Theme.bgPressed;

        if (control.hovered)
            return Theme.bgElevated;

        if (control.selected)
            return Theme.selectedBackground;

        return control.normalColor;
    }

    readonly property color resolvedForeground: {
        if (!control.enabled)
            return Theme.fgDisabled;

        if (control.primary)
            return Theme.accentOn;

        if (control.selected || control.hovered)
            return Theme.fgPrimary;

        return Theme.fgSecondary;
    }

    background: Rectangle {
        radius: control.radius
        color: control.resolvedBackground

        border.width: control.activeFocus ? 1 : 0
        border.color: Theme.borderStrong

        Behavior on color {
            ColorAnimation {
                duration: Motion.hover
                easing.type: Motion.easingStandard
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Motion.fast
                easing.type: Motion.easingStandard
            }
        }
    }

    contentItem: Text {
        text: control.text
        color: control.resolvedForeground
        font: control.font

        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter

        elide: Text.ElideRight

        Behavior on color {
            ColorAnimation {
                duration: Motion.fast
                easing.type: Motion.easingStandard
            }
        }
    }

    ToolTip.visible: control.hovered
                     && control.enabled
                     && control.hint.length > 0

    ToolTip.text: control.hint
    ToolTip.delay: Motion.tooltipDelay

    Accessible.name: control.hint.length > 0
                     ? control.hint
                     : control.text
}
