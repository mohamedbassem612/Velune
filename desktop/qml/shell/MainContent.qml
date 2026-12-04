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

    default property alias content: pageContent.data

    color: Theme.bgBase

    onPageKeyChanged: pageTransition.restart()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        ColumnLayout {
            id: pageHeader

            visible: root.pageTitle.length > 0
                     || root.pageSubtitle.length > 0

            Layout.fillWidth: true
            Layout.leftMargin: root.horizontalPadding
            Layout.rightMargin: root.horizontalPadding
            Layout.topMargin: root.verticalPadding
            Layout.bottomMargin: Metrics.space4

            spacing: Metrics.space2

            Text {
                Layout.fillWidth: true

                visible: root.pageTitle.length > 0
                text: root.pageTitle

                color: Theme.fgPrimary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontTitle
                font.weight: Theme.weightSemiBold

                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true

                visible: root.pageSubtitle.length > 0
                text: root.pageSubtitle

                color: Theme.fgSecondary

                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSecondary
                font.weight: Theme.weightRegular

                wrapMode: Text.WordWrap
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignLeft
            }
        }

        ScrollView {
            id: scrollView

            Layout.fillWidth: true
            Layout.fillHeight: true

            clip: true

            leftPadding: root.horizontalPadding
            rightPadding: root.horizontalPadding
            topPadding: Metrics.space2
            bottomPadding: root.verticalPadding

            ScrollBar.vertical.policy: ScrollBar.AsNeeded

            ColumnLayout {
                id: pageContent

                width: scrollView.availableWidth
                spacing: root.contentSpacing

                opacity: 1.0
            }
        }
    }

    SequentialAnimation {
        id: pageTransition

        NumberAnimation {
            target: pageContent
            property: "opacity"
            to: 0.0
            duration: Motion.fast
            easing.type: Motion.easingStandard
        }

        NumberAnimation {
            target: pageContent
            property: "opacity"
            to: 1.0
            duration: Motion.page
            easing.type: Motion.easingStandard
        }
    }
}
