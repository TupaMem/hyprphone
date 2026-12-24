import QtQuick
import Quickshell
import "../../core"
import "../../widgets/phone"

/** Wallpapers for the desktop and the lock screen, as a sheet over the whole screen. */
Variants {
    model: Quickshell.screens

    TopSheet {
        id: sheet
        name: "wallpaperselector"
        open: GlobalStates.wallpaperSelectorOpen && GlobalStates.activeScreen === modelData
        contentHeight: roomHeight
        onDismissed: GlobalStates.wallpaperSelectorOpen = false

        // made on demand: the previews are not worth keeping
        Loader {
            anchors.fill: parent
            active: sheet.visible
            focus: true
            sourceComponent: WallpaperSelectorContent {
                onClosed: GlobalStates.wallpaperSelectorOpen = false
            }
        }
    }
}
