pragma Singleton
import QtQuick

// Velune design tokens - motion.
QtObject {
    // Durations (ms)
    readonly property int instant: 0
    readonly property int fast: 120
    readonly property int normal: 180
    readonly property int medium: 240
    readonly property int slow: 320
    readonly property int page: 360
    readonly property int lyrics: 420
    readonly property int equalizerFrame: 66
    readonly property int skeletonCycle: 1400
    readonly property int accentCrossfade: 600
    readonly property int toast: 4000

    // Easings as bezier splines for Easing.Bezier
    readonly property var standard: [0.2, 0.0, 0.0, 1.0]
    readonly property var decelerate: [0.0, 0.0, 0.0, 1.0]
    readonly property var accelerate: [0.3, 0.0, 1.0, 1.0]
    readonly property var spring: [0.34, 1.56, 0.64, 1.0]
    readonly property var linear: [0.0, 0.0, 1.0, 1.0]

    // Common combinations
    readonly property int hoverDuration: fast
    readonly property int pressDuration: instant
    readonly property int pageDuration: page
}
