pragma Singleton

import QtQuick

QtObject {
    // Window and surfaces
    readonly property color windowBackground: "#050505"

    readonly property color bgBase: "#050505"
    readonly property color bgRaised: "#111111"
    readonly property color bgSurface: "#191919"
    readonly property color bgControl: "#202020"
    readonly property color bgElevated: "#242424"
    readonly property color bgPressed: "#333333"

    // Foreground
    readonly property color fgPrimary: "#EEEEEE"
    readonly property color fgSecondary: "#B7B7B7"
    readonly property color fgTertiary: "#AAAAAA"
    readonly property color fgDisabled: "#666666"
    readonly property color fgInverse: "#050505"

    // Accent
    readonly property color accentBase: "#FFFFFF"
    readonly property color accentOn: "#050505"
    readonly property color accentHover: "#DEDEDE"
    readonly property color accentPressed: "#BCBCBC"
    readonly property color accentMuted: "#777777"

    // Selection and interaction
    readonly property color selectedBackground: "#1C1C1C"
    readonly property color hoverOverlay: Qt.rgba(1, 1, 1, 0.06)
    readonly property color pressedOverlay: Qt.rgba(1, 1, 1, 0.10)
    readonly property color selectedOverlay: Qt.rgba(1, 1, 1, 0.07)

    // Borders and separators
    readonly property color borderSubtle: Qt.rgba(1, 1, 1, 0.07)
    readonly property color borderDefault: Qt.rgba(1, 1, 1, 0.11)
    readonly property color borderStrong: Qt.rgba(1, 1, 1, 0.17)
    readonly property color borderControl: Qt.rgba(1, 1, 1, 0.22)

    // Overlays
    readonly property color scrim: Qt.rgba(0, 0, 0, 0.60)
    readonly property color scrimHeavy: Qt.rgba(0, 0, 0, 0.85)

    // Status colors
    readonly property color statusError: "#FF5C5C"
    readonly property color statusWarning: "#FFB547"
    readonly property color statusSuccess: "#7CE0A6"
    readonly property color statusInfo: "#7CE0FF"
    readonly property color statusOffline: "#A0A0A0"

    // Loading and skeleton
    readonly property color skeletonBase: Qt.rgba(1, 1, 1, 0.06)
    readonly property color skeletonShine: Qt.rgba(1, 1, 1, 0.12)

    // Window chrome
    readonly property color captionHover: Qt.rgba(1, 1, 1, 0.08)
    readonly property color closeButtonHover: "#C42B1C"
    readonly property color closeButtonHoverText: "#FFFFFF"

    // Typography
    readonly property string fontFamily: "Inter"
    readonly property string systemFontFamily: "Sans Serif"
    readonly property string monoFontFamily: "JetBrains Mono"

    // Font weights
    readonly property int weightLight: 300
    readonly property int weightRegular: 400
    readonly property int weightMedium: 500
    readonly property int weightSemiBold: 600
    readonly property int weightBold: 700
    readonly property int weightExtraBold: 800

    // Typography scale
    readonly property int fontHero: 96
    readonly property int fontDisplayXL: 88
    readonly property int fontDisplayL: 64
    readonly property int fontDisplayM: 56
    readonly property int fontDisplayS: 36
    readonly property int fontHeadline: 28
    readonly property int fontTitle: 22
    readonly property int fontSectionTitle: 18
    readonly property int fontBodyLarge: 15
    readonly property int fontBody: 14
    readonly property int fontSecondary: 13
    readonly property int fontCaption: 12
    readonly property int fontSmall: 11

    // Typography line heights
    readonly property real lineHeightHero: 0.92
    readonly property real lineHeightDisplay: 1.0
    readonly property real lineHeightHeadline: 1.1
    readonly property real lineHeightTitle: 1.2
    readonly property real lineHeightBody: 1.3
    readonly property real lineHeightBodyLarge: 1.5

    // Opacity
    readonly property real disabledOpacity: 0.38
    readonly property real dimPastOpacity: 0.35
    readonly property real dimFutureOpacity: 0.22
}
