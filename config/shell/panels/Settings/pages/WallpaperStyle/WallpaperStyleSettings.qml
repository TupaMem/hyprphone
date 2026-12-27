import "../../../../core"
import "../../../../core/functions" as Functions
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

/** How the shell looks: wallpapers, colours, fonts. */
SettingPage {
    id: root
    title: I18nService.tr("Customize")
    readonly property var background: Config.options.appearance.background
    readonly property var fonts: Config.options.appearance.fonts

    SettingSection {
        symbol: "wallpaper"
        title: I18nService.tr("Wallpaper")
        also: ["Background"]

        WallpaperPreviews { Layout.bottomMargin: 10 * Appearance.effectiveScale }
        SwitchRow {
            symbol: "sync"
            title: I18nService.tr("Use same wallpaper for lock screen")
            on: !Config.options.lock.useSeparateWallpaper
            onFlip: {
                Config.options.lock.useSeparateWallpaper = on;
                if (!on) return;
                // the same from now on; of a moving one, its picture
                Wallpapers.selectForLockscreen(WallpaperEngineService.active ? "file://" + WallpaperEngineService.screenshotPath
                    : MpvpaperService.active ? "file://" + MpvpaperService.framePath : root.background.wallpaperPath, false);
            }
        }
        PickRow {
            symbol: "animation"
            title: I18nService.tr("Wallpaper transition")
            options: [
                { text: I18nService.tr("Random"), value: "random" }, { text: I18nService.tr("None"), value: "" },
                { text: I18nService.tr("Material Shape"), value: "materialshape" }, { text: I18nService.tr("Circle"), value: "circleSelect" },
                { text: I18nService.tr("Circle Pit"), value: "circlePit" }, { text: I18nService.tr("Magic"), value: "magic" },
                { text: I18nService.tr("Doom"), value: "Doom" }, { text: I18nService.tr("Peel"), value: "Peel" },
                { text: I18nService.tr("Fade"), value: "transition" }, { text: I18nService.tr("Pixelate"), value: "pixelate" },
                { text: I18nService.tr("Stripes"), value: "stripes" }, { text: I18nService.tr("CRT"), value: "crt" },
                { text: I18nService.tr("Dissolve"), value: "dissolve" }, { text: I18nService.tr("Glitch"), value: "glitch" },
                { text: I18nService.tr("Ripple"), value: "ripple" }, { text: I18nService.tr("Shatter"), value: "shatter" }
            ]
            value: root.background.wallpaperTransition
            onPicked: value => root.background.wallpaperTransition = value
        }
        SwitchRow {
            symbol: "auto_mode"
            title: I18nService.tr("Desktop wallpaper slideshow")
            also: ["Auto Cycle", "Wallpaper Slideshow"]
            on: root.background.autoCycleEnabled
            onFlip: Wallpapers.setAutoCycle(!on)
        }
        StepperRow {
            symbol: "schedule"
            title: I18nService.tr("Interval")
            visible: root.background.autoCycleEnabled
            from: 1; to: 120
            suffix: " " + I18nService.tr("min")
            value: root.background.autoCycleInterval
            onChanged: value => Wallpapers.setAutoCycleInterval(Math.round(value))
        }
        SettingRow {
            symbol: "folder_open"
            title: I18nService.tr("Source folder")
            visible: root.background.autoCycleEnabled
            note: root.background.autoCycleDirectory ? Functions.FileUtils.shortenHomePath(root.background.autoCycleDirectory) : I18nService.tr("Not selected")
            leads: true
            onTapped: folderPicker.running = true
        }
    }

    ColorSection {}

    SettingSection {
        symbol: "font_download"
        title: I18nService.tr("Typography")
        also: ["Font", "Typeface"]

        FontRow { title: I18nService.tr("Main Font"); emptyIsDefault: false; value: root.fonts.main; onPicked: value => root.fonts.main = value }
        FontRow { title: I18nService.tr("Title Font"); emptyIsDefault: false; symbol: "title"; value: root.fonts.title; onPicked: value => root.fonts.title = value }
        FontRow { title: I18nService.tr("Numbers Font"); emptyIsDefault: false; symbol: "123"; value: root.fonts.numbers; onPicked: value => root.fonts.numbers = value }
        FontRow { title: I18nService.tr("Monospace Font"); emptyIsDefault: false; symbol: "code"; fonts: SystemFonts.mono; value: root.fonts.monospace; onPicked: value => root.fonts.monospace = value }
        SettingRow {
            symbol: "refresh"
            title: I18nService.tr("Look for new fonts")
            onTapped: SystemFonts.fetchAndCache()
        }
    }

    Process {
        id: folderPicker
        command: ["zenity", "--file-selection", "--directory", "--title=" + I18nService.tr("Select Wallpaper Folder"), "--modal"]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "") Wallpapers.setAutoCycleDirectory(text.trim())
        }
    }
}
