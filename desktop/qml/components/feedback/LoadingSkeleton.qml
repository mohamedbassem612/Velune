import QtQuick
import QtQuick.Controls
import Velune 1.0

Item {
    id: root

    property color baseColor: Theme.skeletonBase
    property color shineColor: Theme.skeletonShine

    property int cornerRadius: Metrics.radiusControl
    property bool animated: true

    property int animationDuration: Motion.skeletonCycle

    implicitWidth: 160
    implicitHeight: 20

    Rectangle {
        id: skeleton

        anchors.fill: parent
        radius: root.cornerRadius
        color: root.baseColor
        clip: true

        Rectangle {
            id: shine

            width: parent.width * 0.4
            height: parent.height * 2

            y: -parent.height * 0.5
            x: -width

            rotation: 15
            transformOrigin: Item.Center

            gradient: Gradient {
                orientation: Gradient.Horizontal

                GradientStop {
                    position: 0
                    color: "transparent"
                }

                GradientStop {
                    position: 0.5
                    color: root.shineColor
                }

                GradientStop {
                    position: 1
                    color: "transparent"
                }
            }

            visible: root.animated

            SequentialAnimation on x {
                running: root.animated && root.visible
                loops: Animation.Infinite

                NumberAnimation {
                    from: -shine.width
                    to: skeleton.width + shine.width
                    duration: root.animationDuration
                    easing.type: Motion.easingLinear
                }
            }
        }
    }
}
