import QtQuick

ActionButton {
    id: control
    property string iconName: "more"
    implicitWidth: 40
    contentItem: GraphicIcon {
        name: control.iconName
        opacity: control.enabled ? (control.hovered ? 1 : 0.75) : 0.35
    }
}
