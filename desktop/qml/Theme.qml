pragma Singleton
import QtQuick

// Velune design tokens - dark theme.
// Values mirror the ShadeTube token set (assets/tokens/tokens.dark.json), re-expressed for QML.
QtObject {
    readonly property bool light: false

    // Background
    readonly property color bgBase: "#0F0D0B"
    readonly property color bgRaised: "#161311"
    readonly property color bgOverlay: "#211D19"
    readonly property color bgSunken: "#0A0908"
    readonly property color bgElevated: "#2A251F"
    readonly property color bgBackdrop: "#8C0F0D0B"

    // Foreground
    readonly property color fgPrimary: "#F3EDE4"
    readonly property color fgSecondary: "#A69E93"
    readonly property color fgTertiary: "#6B645B"
    readonly property color fgDisabled: "#4A453F"
    readonly property color fgInverse: "#0F0D0B"

    // Hairlines
    readonly property color hairSubtle: "#0FF3EDE4"
    readonly property color hairDefault: "#1AF3EDE4"
    readonly property color hairStrong: "#29F3EDE4"
    readonly property color hairControl: "#33F3EDE4"

    // Overlays
    readonly property color overlayHover: "#0DF3EDE4"
    readonly property color overlayPressed: "#17F3EDE4"
    readonly property color overlaySelected: "#0FF3EDE4"
    readonly property color scrim: "#8C0F0D0B"
    readonly property color scrimHeavy: "#CC0F0D0B"

    // Accent - "Volt"
    readonly property string accentName: "Volt"
    readonly property color accentBase: "#DDFF47"
    readonly property color accentOn: "#0F0D0B"
    readonly property color accentHover: "#E3FF66"
    readonly property color accentPressed: "#D5FF1E"
    readonly property color accentMuted: "#7F9716"
    readonly property color accentSubtle: "#5F7014"
    readonly property color accentGlow: "#2EDDFF47"
    readonly property color accentTint06: "#0FDDFF47"
    readonly property color accentTint12: "#1FDDFF47"
    readonly property color accentTint25: "#40DDFF47"
    readonly property color accentHeaderWash: "#1ADDFF47"

    // Status
    readonly property color error: "#FF5C5C"
    readonly property color warning: "#FFB547"
    readonly property color success: "#7CE0A6"
    readonly property color info: "#7CE0FF"
    readonly property color offline: "#A69E93"
    readonly property color youtube: "#FF3D3D"
    readonly property color spotify: "#1ED760"

    // Skeleton
    readonly property color skeletonBase: "#0FF3EDE4"
    readonly property color skeletonShine: "#1FF3EDE4"

    // Window chrome
    readonly property color captionHover: "#14F3EDE4"
    readonly property color closeHover: "#C42B1C"
    readonly property color closeHoverFg: "#FFFFFF"

    // Shadows (color carries the token opacity)
    readonly property color shadowCard: "#73000000"
    readonly property color shadowMenu: "#8C000000"
    readonly property color shadowDialog: "#99000000"
    readonly property color shadowToast: "#80000000"
    readonly property color shadowArt: "#80000000"
}
