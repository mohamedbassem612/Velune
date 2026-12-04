pragma Singleton
import QtQuick

// Velune design tokens - typography.
QtObject {
    readonly property string displayFamily: "Bricolage Grotesque"
    readonly property string uiFamily: "Bricolage Grotesque"
    readonly property string monoFamily: "JetBrains Mono"

    readonly property int heroSize: 96
    readonly property int displayXLSize: 88
    readonly property int displayLSize: 64
    readonly property int displayMSize: 56
    readonly property int displaySSize: 36
    readonly property int headlineSize: 28
    readonly property int titleSize: 22
    readonly property int sectionTitleSize: 18
    readonly property int bodyLSize: 15
    readonly property int bodySize: 14
    readonly property int secondarySize: 13
    readonly property int captionSize: 12
    readonly property int smallSize: 11
    readonly property int monoLabelSize: 10
    readonly property int monoMetaSize: 11
    readonly property int monoDurationSize: 12
    readonly property int monoBadgeSize: 9
    readonly property int lyricActiveSize: 44

    readonly property int weightLight: 300
    readonly property int weightRegular: 400
    readonly property int weightMedium: 500
    readonly property int weightSemibold: 600
    readonly property int weightBold: 700
    readonly property int weightBlack: 800
}
