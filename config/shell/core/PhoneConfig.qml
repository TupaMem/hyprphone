pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

/**
 * Hyprphone: portrait, touch-first layout tokens.
 * Raw logical pixels; multiply by Appearance.effectiveScale when used for sizes.
 */
Singleton {
    id: root

    readonly property bool enabled: true
    readonly property var screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    readonly property real screenWidth: screen ? screen.width : 480
    readonly property real screenHeight: screen ? screen.height : 960
    readonly property bool portrait: screenHeight >= screenWidth

    // Touch-first dimensions (logical px)
    // the sides, for Back; BACK_EDGE in touch/src/gestures.rs is the same as a fraction
    readonly property real edgeWidth: 20
    readonly property int launcherColumns: 4
    readonly property real sheetCornerRadius: 28

    // Extra class scope: panels are full-bleed sheets instead of sidebars
    readonly property bool fullBleedSheets: true

    // Front camera punch hole, top centre, in logical px (not scaled by the UI
    // scale). OnePlus 13: LineageOS device/oneplus/dodge
    // config_mainBuiltInDisplayCutout is a 84 px circle centred 80 px from the
    // top, and Android's status bar there is 160 px; at Hyprland scale 3 that
    // is a 28 px hole centred at y = 27 and a 53 px bar.
    readonly property real cameraCutoutWidth: 28
    readonly property real cameraCutoutBottom: 41
    // Free space kept on both sides of the hole between workspace dots
    readonly property real cameraCutoutPadding: 6
    // Status bar height: the island (cameraCutoutBottom + 4, from y = 1) plus a hair,
    // thinner than Android's 53 px
    readonly property real statusBarHeight: 48
    // Workspace dots in the island: close to the hole's size so they read as
    // part of one row with it and are big enough to tap
    readonly property real workspaceDotSize: 20
    readonly property real workspaceDotSpacing: 8
}
