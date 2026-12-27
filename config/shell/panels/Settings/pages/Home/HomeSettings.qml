import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Home screen")
    readonly property var dock: Config.options.dock

    SettingSection {
        symbol: "bottom_panel_open"
        title: I18nService.tr("Dock")
        also: ["Taskbar", "App Dock", "Pinned Apps"]

        SwitchRow {
            symbol: "visibility"
            title: I18nService.tr("Enable Dock")
            on: root.dock.enable
            onFlip: root.dock.enable = !on
        }
        SwitchRow {
            symbol: "mobile"
            title: I18nService.tr("Show Only in Desktop")
            enabled: root.dock.enable
            on: root.dock.showOnlyInDesktop
            onFlip: {
                root.dock.showOnlyInDesktop = !on;
                // there is nothing to adapt to with the desktop alone
                if (root.dock.showOnlyInDesktop && root.dock.autoHide && root.dock.autoHideMode === 0) root.dock.autoHideMode = 1;
            }
        }
        ChoiceRow {
            symbol: "visibility_off"
            title: I18nService.tr("Auto Hide")
            enabled: root.dock.enable
            choices: [{ value: -1, text: I18nService.tr("Off") }]
                .concat(root.dock.showOnlyInDesktop ? [] : [{ value: 0, text: I18nService.tr("Adaptive") }])
                .concat([{ value: 1, text: I18nService.tr("Always") }])
            value: root.dock.autoHide ? root.dock.autoHideMode : -1
            onChosen: value => {
                root.dock.autoHide = value !== -1;
                if (value !== -1) root.dock.autoHideMode = value;
            }
        }
        ChoiceRow {
            symbol: "layers"
            title: I18nService.tr("Background")
            enabled: root.dock.enable
            choices: [{ value: 0, text: I18nService.tr("None") }, { value: 1, text: I18nService.tr("Floating") }, { value: 2, text: I18nService.tr("Attached") }]
            value: root.dock.backgroundStyle
            onChosen: value => root.dock.backgroundStyle = value
        }
        SwitchRow {
            symbol: "rounded_corner"
            title: I18nService.tr("Rounded Corner")
            visible: root.dock.enable && root.dock.backgroundStyle === 2
            on: root.dock.attachedRoundCorner ?? (root.dock.attachedCornerRadius ?? 18) > 0
            onFlip: root.dock.attachedRoundCorner = !on
        }
        SwitchRow {
            symbol: "palette"
            title: I18nService.tr("Themed Icons")
            enabled: root.dock.enable
            on: root.dock.monochromeIcons
            onFlip: root.dock.monochromeIcons = !on
        }
        StepperRow {
            symbol: "open_in_full"
            title: I18nService.tr("Scale")
            enabled: root.dock.enable
            from: 0.5; to: 1.5; stepSize: 0.05
            displayFactor: 100
            suffix: "%"
            value: root.dock.scale
            onChanged: value => root.dock.scale = value
        }
        SwitchRow {
            symbol: "apps"
            title: I18nService.tr("Show App Launcher")
            enabled: root.dock.enable
            on: root.dock.showLauncher
            onFlip: root.dock.showLauncher = !on
        }
        SwitchRow {
            symbol: "grid_view"
            title: I18nService.tr("Show Recents Button")
            enabled: root.dock.enable
            on: root.dock.showOverview
            onFlip: root.dock.showOverview = !on
        }
        SwitchRow {
            symbol: "photo_library"
            title: I18nService.tr("Show Screenshots Button")
            enabled: root.dock.enable
            on: root.dock.showScreenshots
            onFlip: root.dock.showScreenshots = !on
        }
    }

    SettingSection {
        symbol: "apps"
        title: I18nService.tr("Launcher")
        also: ["App Launcher", "Drawer"]

        SwitchRow {
            symbol: "category"
            title: I18nService.tr("Enable App Grouping")
            on: Config.options.search.enableGrouping
            onFlip: Config.options.search.enableGrouping = !on
        }
        SwitchRow {
            symbol: "timeline"
            title: I18nService.tr("App Usage Tracking")
            note: I18nService.tr("Prioritize frequently used apps in search results.")
            on: Config.options.search.enableUsageTracking
            onFlip: Config.options.search.enableUsageTracking = !on
        }
        ShapeRow {
            symbol: "interests"
            title: I18nService.tr("Icon Shapes")
            also: ["App Icons"]
            shapes: ["None", "Square", "Circle", "Diamond", "Pill", "Clover4Leaf", "Burst", "Heart", "Flower", "Arch", "Fan", "Gem", "Sunny", "VerySunny", "Slanted", "Arrow", "SemiCircle", "Oval", "ClamShell", "Pentagon", "Ghostish", "Clover8Leaf", "SoftBurst", "Boom", "SoftBoom", "Puffy", "PuffyDiamond", "Bun", "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided", "PixelCircle", "PixelTriangle", "Triangle"]
            value: Config.options.search.iconShape
            onChosen: value => Config.options.search.iconShape = value
        }
    }

    SearchPrefixes {}
}
