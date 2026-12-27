import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

import "../../../../core/functions" as Functions

SettingPage {
    id: root
    title: I18nService.tr("Screenshots")
    readonly property var shot: Config.options.screenshot
    function path(text) { return Functions.FileUtils.expandHomePath(Functions.FileUtils.trimFileProtocol(text)); }

    SettingSection {
        symbol: "photo_camera"
        title: I18nService.tr("After a screenshot")

        SwitchRow {
            symbol: "save"
            title: I18nService.tr("Auto Save Screenshots")
            note: I18nService.tr("Automatically save screenshots to the storage folder.")
            on: root.shot.autoSave
            onFlip: root.shot.autoSave = !on
        }
        SwitchRow {
            symbol: "content_copy"
            title: I18nService.tr("Auto Copy to Clipboard")
            note: I18nService.tr("Automatically copy the screenshot to your clipboard.")
            on: root.shot.autoCopy
            onFlip: root.shot.autoCopy = !on
        }
        SwitchRow {
            symbol: "visibility"
            title: I18nService.tr("Show Android-style Preview")
            note: I18nService.tr("Display a floating preview overlay after capturing.")
            on: root.shot.showPreview
            onFlip: root.shot.showPreview = !on
        }
    }
    SettingSection {
        symbol: "folder_open"
        title: I18nService.tr("Folders")

        InputRow {
            symbol: "photo_library"
            title: I18nService.tr("Screenshot Path")
            text: Functions.FileUtils.shortenHomePath(root.shot.savePath)
            placeholder: I18nService.tr("Enter screenshot directory path")
            onEntered: text => root.shot.savePath = root.path(text)
        }
        InputRow {
            symbol: "videocam"
            title: I18nService.tr("Recording Path")
            also: ["Screen Record", "Recording"]
            text: Functions.FileUtils.shortenHomePath(root.shot.recordPath)
            placeholder: I18nService.tr("Enter recording directory path")
            onEntered: text => root.shot.recordPath = root.path(text)
        }
    }
    SettingSection {
        symbol: "tune"
        title: I18nService.tr("Selecting and editing")

        SwitchRow {
            symbol: "grid_view"
            title: I18nService.tr("Region Selector: Window Snapping")
            note: I18nService.tr("Enable automatic window detection and snapping when selecting a region.")
            on: Config.options.regionSelector.targetRegions.windows
            onFlip: Config.options.regionSelector.targetRegions.windows = !on
        }
        SwitchRow {
            symbol: "edit"
            title: I18nService.tr("Use Satty for Annotation")
            note: I18nService.tr("Use Satty (modern GTK4) instead of Swappy (classic GTK3) for editing.")
            on: Config.options.regionSelector.annotation.useSatty
            onFlip: Config.options.regionSelector.annotation.useSatty = !on
        }
    }
}
