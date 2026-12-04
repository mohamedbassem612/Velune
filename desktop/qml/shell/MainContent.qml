import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

Rectangle {
    id: root

    property string pageKey: ""
    property string pageTitle: ""
    property string pageSubtitle: ""

    property int horizontalPadding: Metrics.pageHorizontalPadding
    property int verticalPadding: Metrics.pageTopPadding
    property int contentSpacing: Metrics.sectionSpacing

    default property alias content: contentHost.data

    color: Theme.bgBase

    Item {
        id: contentHost
        anchors.fill: parent
        opacity: 1.0
    }

    onPageKeyChanged: pageTransition.restart()

    SequentialAnimation {
        id: pageTransition

        NumberAnimation {
            target: contentHost
            property: "opacity"
            to: 0.0
            duration: Motion.fast
            easing.type: Motion.easingStandard
        }

        NumberAnimation {
            target: contentHost
            property: "opacity"
            to: 1.0
            duration: Motion.page
            easing.type: Motion.easingStandard
        }
    }
}
