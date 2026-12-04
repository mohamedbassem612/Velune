pragma Singleton

import QtQml

QtObject {
    // Base spacing unit
    readonly property int unit: 4

    // Spacing scale
    readonly property int space0: 0
    readonly property int space1: 4
    readonly property int space2: 8
    readonly property int space3: 12
    readonly property int space4: 16
    readonly property int space5: 20
    readonly property int space6: 24
    readonly property int space7: 28
    readonly property int space8: 32
    readonly property int space9: 40
    readonly property int space10: 48
    readonly property int space11: 56
    readonly property int space12: 64

    // General layout spacing
    readonly property int pageHorizontalPadding: 48
    readonly property int pageTopPadding: 36
    readonly property int sidebarHorizontalPadding: 16
    readonly property int sidebarTopPadding: 24
    readonly property int sectionSpacing: 32
    readonly property int cardSpacing: 16
    readonly property int gridSpacing: 12
    readonly property int rowHorizontalPadding: 12

    // Window
    readonly property int windowDefaultWidth: 1440
    readonly property int windowDefaultHeight: 900
    readonly property int windowMinWidth: 960
    readonly property int windowMinHeight: 600

    // Title bar
    readonly property int titleBarHeight: 40
    readonly property int titleBarCaptionButtonWidth: 40
    readonly property int titleBarCaptionButtonHeight: 28
    readonly property int titleBarCaptionIconSize: 12
    readonly property int titleBarDragAreaInset: 16
    readonly property int titleBarLogoSize: 18

    // Sidebar
    readonly property int sidebarWidth: 240
    readonly property int sidebarNavItemHeight: 36
    readonly property int sidebarNavItemPaddingX: 12
    readonly property int sidebarNavIconSize: 18
    readonly property int sidebarPlaylistItemHeight: 30

    // Player bar
    readonly property int playerBarHeight: 88
    readonly property int playerBarPaddingX: 20
    readonly property int playerArtworkSize: 56
    readonly property int playerPlayButtonSize: 48
    readonly property int playerTransportButtonSize: 36
    readonly property int playerTransportIconSize: 18
    readonly property int playerUtilityButtonSize: 32
    readonly property int playerUtilityIconSize: 16
    readonly property int playerSeekTrackHeight: 2
    readonly property int playerSeekHandleSize: 8
    readonly property int playerSeekHoverTrackHeight: 4
    readonly property int playerVolumeKnobSize: 36
    readonly property int playerVolumeIndicatorWidth: 2
    readonly property int playerVolumeIndicatorHeight: 12
    readonly property int playerSourceBadgeHeight: 18

    // Mini player
    readonly property int miniPlayerWidth: 360
    readonly property int miniPlayerHeight: 120
    readonly property int miniPlayerArtworkSize: 88
    readonly property int miniPlayerPlayButtonSize: 40
    readonly property int miniPlayerPadding: 16

    // Play buttons
    readonly property int playButtonSmall: 36
    readonly property int playButtonMedium: 48
    readonly property int playButtonLarge: 56
    readonly property int playButtonIconSmall: 14
    readonly property int playButtonIconMedium: 16
    readonly property int playButtonIconLarge: 20

    // General buttons
    readonly property int buttonPrimaryHeight: 40
    readonly property int buttonSecondaryHeight: 40
    readonly property int buttonGhostHeight: 36
    readonly property int buttonPaddingX: 18
    readonly property int buttonIconOnlySize: 40
    readonly property int buttonIconOnlySmall: 32
    readonly property int buttonIconOnlyLarge: 48
    readonly property int buttonIconSize: 16

    // Track rows
    readonly property int trackRowHeight: 56
    readonly property int trackRowArtworkSize: 40
    readonly property int trackRowNumberColumnWidth: 40
    readonly property int trackRowAlbumColumnWidth: 260
    readonly property int trackRowDateColumnWidth: 140
    readonly property int trackRowDurationColumnWidth: 72
    readonly property int trackRowColumnGap: 16
    readonly property int trackRowPaddingX: 12

    // Media cards
    readonly property int mediaCardArtistCircleSize: 160
    readonly property int mediaCardCategoryWidth: 200
    readonly property int mediaCardCategoryHeight: 120
    readonly property int mediaCardGap: 16
    readonly property int mediaCardTitleGap: 10
    readonly property int mediaCardHoverPlayButtonSize: 48

    // Detail pages
    readonly property int detailHeaderCoverSize: 232
    readonly property int detailHeaderCoverGap: 32
    readonly property int detailHeaderTitleSize: 88
    readonly property int detailHeaderActionGap: 14
    readonly property int detailHeaderActionTop: 28

    // Now playing
    readonly property int nowPlayingArtworkColumnWidth: 520
    readonly property int nowPlayingArtworkSize: 440
    readonly property int nowPlayingQueueWidth: 320
    readonly property int nowPlayingLyricsPaddingX: 64

    // Queue panel
    readonly property int queuePanelWidth: 320
    readonly property int queueRowHeight: 56
    readonly property int queueArtworkSize: 36
    readonly property int queueDragHandleSize: 12

    // Inputs
    readonly property int inputHeight: 40
    readonly property int searchInputHeight: 48
    readonly property int inputPaddingX: 16
    readonly property int inputIconSize: 18

    // Toggle
    readonly property int toggleWidth: 40
    readonly property int toggleHeight: 22
    readonly property int toggleKnobSize: 16
    readonly property int toggleKnobInset: 3

    // Checkbox and radio
    readonly property int checkboxSize: 18
    readonly property int radioSize: 18

    // Sliders
    readonly property int sliderTrackHeight: 2
    readonly property int sliderHoverTrackHeight: 4
    readonly property int sliderHandleSize: 12

    // Chips
    readonly property int chipHeight: 30
    readonly property int chipPaddingX: 12

    // Tabs
    readonly property int tabHeight: 36
    readonly property int tabUnderlineHeight: 2

    // Segmented controls
    readonly property int segmentedControlHeight: 32
    readonly property int segmentedControlPaddingX: 12

    // Avatars
    readonly property int avatarSmall: 20
    readonly property int avatarMedium: 32
    readonly property int avatarLarge: 40

    // Explicit badge
    readonly property int explicitBadgeHeight: 14
    readonly property int explicitBadgePaddingX: 4

    // Scrollbar
    readonly property int scrollbarWidth: 6
    readonly property int scrollbarThumbMinLength: 32
    readonly property int scrollbarInset: 2

    // Tooltip
    readonly property int tooltipHeight: 28
    readonly property int tooltipPaddingX: 10

    // Context menu
    readonly property int contextMenuWidth: 240
    readonly property int contextMenuItemHeight: 34
    readonly property int contextMenuPaddingY: 6
    readonly property int contextMenuPaddingX: 12
    readonly property int contextMenuSeparatorHeight: 1

    // Toast
    readonly property int toastWidth: 360
    readonly property int toastHeight: 56
    readonly property int toastPaddingX: 16

    // Dialog
    readonly property int dialogWidth: 480
    readonly property int dialogPadding: 28

    // Icon grid
    readonly property int iconGridBaseSize: 24
    readonly property int iconGridPadding: 2
    readonly property int iconGridSmallSize: 20
    readonly property int iconGridTinySize: 16
    readonly property real iconGridStrokeWidth: 1.75

    // Corner radii
    readonly property int radiusSurface: 2
    readonly property int radiusArtwork: 2
    readonly property int radiusField: 2
    readonly property int radiusControl: 999
    readonly property int radiusCircle: 9999
    readonly property int radiusBadge: 2
    readonly property int radiusTooltip: 2
    readonly property int radiusMenu: 2
    readonly property int radiusDialog: 2
    readonly property int radiusToast: 2
    readonly property int radiusScrollbarThumb: 1
    readonly property int radiusNone: 0
}
