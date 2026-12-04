pragma Singleton

import QtQuick

QtObject {
    // Duration scale (milliseconds)
    readonly property int instant: 0
    readonly property int fast: 120
    readonly property int normal: 180
    readonly property int medium: 240
    readonly property int slow: 320
    readonly property int page: 360
    readonly property int lyrics: 420

    // Existing Velune interaction timings
    readonly property int hover: 130
    readonly property int navigation: 140
    readonly property int tooltipDelay: 700

    // Page transitions
    readonly property int pageEnter: 360
    readonly property int pageExit: 240
    readonly property int pageReplace: 180
    readonly property real pageSlideDistance: 24

    // Popup and dialog transitions
    readonly property int popupEnter: 180
    readonly property int popupExit: 120
    readonly property int dialogEnter: 240
    readonly property int dialogExit: 180
    readonly property real popupInitialScale: 0.96

    // Toast
    readonly property int toastEnter: 240
    readonly property int toastVisible: 4000
    readonly property int toastExit: 180

    // Loading and playback animations
    readonly property int equalizerFrame: 66
    readonly property int skeletonCycle: 1400
    readonly property int accentCrossfade: 600
    readonly property int lyricTransition: 420

    // Easing
    readonly property int easingStandard: Easing.OutCubic
    readonly property int easingDecelerate: Easing.OutCubic
    readonly property int easingAccelerate: Easing.InCubic
    readonly property int easingSpring: Easing.OutBack
    readonly property int easingLinear: Easing.Linear
    readonly property int easingSmooth: Easing.InOutCubic
}
