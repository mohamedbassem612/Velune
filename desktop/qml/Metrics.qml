pragma Singleton
import QtQuick

// Velune design tokens - spacing, radii and component sizes.
QtObject {
    // Spacing scale (4pt base)
    readonly property int unit: 4
    readonly property int s0: 0
    readonly property int s1: 4
    readonly property int s2: 8
    readonly property int s3: 12
    readonly property int s4: 16
    readonly property int s5: 20
    readonly property int s6: 24
    readonly property int s7: 28
    readonly property int s8: 32
    readonly property int s9: 40
    readonly property int s10: 48
    readonly property int s11: 56
    readonly property int s12: 64
    readonly property int pageX: 48
    readonly property int pageTop: 36
    readonly property int sidebarX: 16
    readonly property int sidebarTop: 24
    readonly property int sectionGap: 32
    readonly property int cardGap: 16
    readonly property int gridGap: 12
    readonly property int rowPadX: 12

    // Radii
    readonly property int radiusSurface: 2
    readonly property int radiusArt: 2
    readonly property int radiusField: 2
    readonly property int radiusControl: 999
    readonly property int radiusCircle: 9999
    readonly property int radiusBadge: 2
    readonly property int radiusTooltip: 2
    readonly property int radiusMenu: 2
    readonly property int radiusDialog: 2
    readonly property int radiusToast: 2
    readonly property int radiusScrollbarThumb: 1

    // Window
    readonly property int windowMinWidth: 960
    readonly property int windowMinHeight: 600
    readonly property int windowDefaultWidth: 1440
    readonly property int windowDefaultHeight: 900

    // Title bar
    readonly property int titleBarHeight: 40
    readonly property int captionButtonWidth: 40
    readonly property int captionButtonHeight: 28
    readonly property int captionIcon: 12
    readonly property int dragAreaInset: 16
    readonly property int logoMark: 18

    // Sidebar
    readonly property int sidebarWidth: 240
    readonly property int navItemHeight: 36
    readonly property int navItemPadX: 12
    readonly property int navIcon: 18
    readonly property int playlistItemHeight: 30

    // Player bar
    readonly property int playerBarHeight: 88
    readonly property int playerPadX: 20
    readonly property int playerArtThumb: 56
    readonly property int playButton: 48
    readonly property int transportButton: 36
    readonly property int transportIcon: 18
    readonly property int utilityButton: 32
    readonly property int utilityIcon: 16
    readonly property int seekTrackHeight: 2
    readonly property int seekHandle: 8
    readonly property int seekHoverTrackHeight: 4
    readonly property int volumeKnob: 36
    readonly property int sourceBadgeHeight: 18

    // Mini player
    readonly property int miniWidth: 360
    readonly property int miniHeight: 120
    readonly property int miniArt: 88
    readonly property int miniPlayButton: 40
    readonly property int miniPadding: 16

    // Buttons
    readonly property int buttonPrimaryHeight: 40
    readonly property int buttonSecondaryHeight: 40
    readonly property int buttonGhostHeight: 36
    readonly property int buttonPadX: 18
    readonly property int buttonIconOnly: 40
    readonly property int buttonIconOnlySm: 32
    readonly property int buttonIconOnlyLg: 48
    readonly property int buttonIcon: 16

    // Track row
    readonly property int trackRowHeight: 56
    readonly property int trackRowArt: 40
    readonly property int trackNumCol: 40
    readonly property int trackAlbumCol: 260
    readonly property int trackDateCol: 140
    readonly property int trackDurationCol: 72
    readonly property int trackColGap: 16
    readonly property int trackPadX: 12

    // Media cards
    readonly property int artistCircle: 160
    readonly property int categoryTileW: 200
    readonly property int categoryTileH: 120
    readonly property int cardTitleGap: 10
    readonly property int cardHoverPlayButton: 48

    // Detail header
    readonly property int detailCover: 232
    readonly property int detailCoverGap: 32
    readonly property int detailTitleSize: 88
    readonly property int detailActionRowGap: 14
    readonly property int detailActionRowTop: 28

    // Now playing
    readonly property int nowPlayingArtColumn: 520
    readonly property int nowPlayingArt: 440
    readonly property int nowPlayingQueuePanel: 320
    readonly property int nowPlayingLyricsPadX: 64

    // Queue panel
    readonly property int queuePanelWidth: 320
    readonly property int queueRowHeight: 56
    readonly property int queueArt: 36
    readonly property int queueDragHandle: 12

    // Inputs
    readonly property int inputHeight: 40
    readonly property int searchHeight: 48
    readonly property int inputPadX: 16
    readonly property int inputIconSize: 18

    // Toggles and small controls
    readonly property int toggleW: 40
    readonly property int toggleH: 22
    readonly property int toggleKnob: 16
    readonly property int toggleKnobInset: 3
    readonly property int checkbox: 18
    readonly property int radio: 18
    readonly property int sliderTrackHeight: 2
    readonly property int sliderHoverTrackHeight: 4
    readonly property int sliderHandle: 12
    readonly property int chipHeight: 30
    readonly property int chipPadX: 12
    readonly property int tabHeight: 36
    readonly property int tabUnderline: 2
    readonly property int segmentedHeight: 32
    readonly property int segmentedPadX: 12
    readonly property int avatarSm: 20
    readonly property int avatarMd: 32
    readonly property int avatarLg: 40
    readonly property int explicitBadgeH: 14
    readonly property int explicitBadgePadX: 4

    // Scrollbar, tooltip, menu, toast, dialog
    readonly property int scrollbarWidth: 6
    readonly property int scrollbarThumbMinLength: 32
    readonly property int scrollbarInset: 2
    readonly property int tooltipHeight: 28
    readonly property int tooltipPadX: 10
    readonly property int menuWidth: 240
    readonly property int menuItemHeight: 34
    readonly property int menuPadY: 6
    readonly property int menuPadX: 12
    readonly property int toastWidth: 360
    readonly property int toastHeight: 56
    readonly property int toastPadX: 16
    readonly property int dialogWidth: 480
    readonly property int dialogPadding: 28

    // Icons
    readonly property int iconBase: 24
    readonly property int iconPadding: 2
    readonly property int iconSmall: 20
    readonly property int iconTiny: 16
    readonly property real iconStrokeWidth: 1.75
}
