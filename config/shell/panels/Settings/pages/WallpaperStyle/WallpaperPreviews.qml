import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The two wallpapers as they stand on the phone; a tap opens the choice for that one. */
RowLayout {
    id: root
    Layout.fillWidth: true
    spacing: 16 * Appearance.effectiveScale

    // what the desktop shows now, also when it moves
    readonly property string desktop: WallpaperEngineService.active ? `file://${WallpaperEngineService.screenshotPath}?v=${WallpaperEngineService.screenshotVersion}`
        : MpvpaperService.active ? MpvpaperService.livePreviewSource() : Config.options.appearance.background.wallpaperPath
    function choose(target) {
        GlobalStates.wallpaperSelectorTarget = target;
        GlobalStates.wallpaperSelectorOpen = true;
    }

    Item { Layout.fillWidth: true }
    WallpaperPreview {
        title: I18nService.tr("Desktop wallpaper")
        source: root.desktop
        onClicked: root.choose("desktop")
    }
    WallpaperPreview {
        title: I18nService.tr("Lock screen wallpaper")
        source: Config.options.lock.useSeparateWallpaper ? Config.options.lock.wallpaperPath : root.desktop
        locked: true
        onClicked: root.choose("lock")
    }
    Item { Layout.fillWidth: true }
}
