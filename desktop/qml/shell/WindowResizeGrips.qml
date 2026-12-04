import QtQuick
import QtQuick.Window
import Velune 1.0

Item {
    id: root

    property var appWindow: null
    property real gripEdge: 8
    property real gripCorner: 16

    anchors.fill: parent
    z: 1000

    component ResizeGrip: Item {
        id: grip

        property int edges: 0
        property alias cursor: gripHover.cursorShape

        enabled: root.appWindow
                 && root.appWindow.visibility === Window.Windowed
        visible: enabled

        HoverHandler {
            id: gripHover
        }

        DragHandler {
            target: null
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active)
                root.appWindow.startSystemResize(grip.edges)
        }
    }

    ResizeGrip {
        edges: Qt.LeftEdge
        cursor: Qt.SizeHorCursor
        x: 0
        y: root.gripCorner
        width: root.gripEdge
        height: root.height - 2 * root.gripCorner
    }

    ResizeGrip {
        edges: Qt.RightEdge
        cursor: Qt.SizeHorCursor
        x: root.width - root.gripEdge
        y: root.gripCorner
        width: root.gripEdge
        height: root.height - 2 * root.gripCorner
    }

    ResizeGrip {
        edges: Qt.TopEdge
        cursor: Qt.SizeVerCursor
        x: root.gripCorner
        y: 0
        width: root.width - 2 * root.gripCorner
        height: root.gripEdge
    }

    ResizeGrip {
        edges: Qt.BottomEdge
        cursor: Qt.SizeVerCursor
        x: root.gripCorner
        y: root.height - root.gripEdge
        width: root.width - 2 * root.gripCorner
        height: root.gripEdge
    }

    ResizeGrip {
        edges: Qt.LeftEdge | Qt.TopEdge
        cursor: Qt.SizeFDiagCursor
        x: 0
        y: 0
        width: root.gripCorner
        height: root.gripCorner
    }

    ResizeGrip {
        edges: Qt.RightEdge | Qt.BottomEdge
        cursor: Qt.SizeFDiagCursor
        x: root.width - root.gripCorner
        y: root.height - root.gripCorner
        width: root.gripCorner
        height: root.gripCorner
    }

    ResizeGrip {
        edges: Qt.RightEdge | Qt.TopEdge
        cursor: Qt.SizeBDiagCursor
        x: root.width - root.gripCorner
        y: 0
        width: root.gripCorner
        height: root.gripCorner
    }

    ResizeGrip {
        edges: Qt.LeftEdge | Qt.BottomEdge
        cursor: Qt.SizeBDiagCursor
        x: 0
        y: root.height - root.gripCorner
        width: root.gripCorner
        height: root.gripCorner
    }
}
