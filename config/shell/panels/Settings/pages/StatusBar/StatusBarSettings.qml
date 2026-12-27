import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Status Bar")

    readonly property var bar: Config.options.statusBar
    readonly property bool m3: bar.moduleStyle === "m3"
    readonly property bool island: bar.centerModule === "pcIsland"
    // the background covers the wallpaper: text colour and gradient have nothing to do
    readonly property bool solid: bar.backgroundStyle === 1 || bar.backgroundStyle === 2
    function shows(module) { return bar.leftModules.includes(module) || bar.rightModules.includes(module); }

    SettingSection {
        symbol: "toolbar"
        title: I18nService.tr("Layout & Appearance")
        also: ["Top Bar"]

        ChoiceRow {
            symbol: "style"
            title: I18nService.tr("Style")
            choices: [{ value: "base", text: I18nService.tr("Base Style") }, { value: "m3", text: I18nService.tr("M3 Style") }]
            value: root.m3 ? "m3" : "base"
            onChosen: value => root.bar.moduleStyle = value
        }
        ChoiceRow {
            symbol: "rectangle"
            title: I18nService.tr("Background")
            choices: [{ value: 0, text: I18nService.tr("Off") }]
                .concat(root.m3 ? [] : [{ value: 3, text: I18nService.tr("Adaptive") }])
                .concat([{ value: 2, text: I18nService.tr("Hug") }, { value: 1, text: I18nService.tr("Full") }])
            value: root.bar.backgroundStyle
            onChosen: value => root.bar.backgroundStyle = value
        }
        SwitchRow {
            symbol: "rounded_corner"
            title: I18nService.tr("Rounded corners")
            visible: root.bar.backgroundStyle === 1 || (root.bar.backgroundStyle === 3 && !root.m3)
            on: root.bar.roundedCorners
            onFlip: root.bar.roundedCorners = !on
        }
        ChoiceRow {
            symbol: "format_color_text"
            title: I18nService.tr("Text color")
            visible: !root.m3
            enabled: !root.solid
            choices: [{ value: "adaptive", text: I18nService.tr("Adaptive") }, { value: "light", text: I18nService.tr("Light") }, { value: "dark", text: I18nService.tr("Dark") }]
            value: root.bar.textColorMode
            onChosen: value => root.bar.textColorMode = value
        }
        SwitchRow {
            symbol: "gradient"
            title: I18nService.tr("Use gradient")
            visible: !root.m3
            enabled: !root.solid
            on: root.bar.useGradient
            onFlip: root.bar.useGradient = !on
        }
        // These two are for a wide screen and a mouse; they show when they are on, to be put back
        SwitchRow {
            symbol: "visibility_off"
            title: I18nService.tr("Auto hide")
            property bool had: root.bar.autoHide
            visible: had
            on: root.bar.autoHide
            onFlip: { had = true; root.bar.autoHide = !on; }
        }
        ChoiceRow {
            symbol: "center_focus_strong"
            title: I18nService.tr("Layout Style")
            property bool had: root.bar.layoutStyle === "centered"
            visible: had && !root.m3
            choices: [{ value: "standard", text: I18nService.tr("Standard") }, { value: "centered", text: I18nService.tr("Centered (HUD)") }]
            value: root.bar.layoutStyle
            onChosen: value => { had = true; root.bar.layoutStyle = value; }
        }
    }

    ModuleList {}

    SettingSection {
        symbol: "more_horiz"
        title: I18nService.tr("Desktops")
        also: ["Workspaces", "Dots"]

        StepperRow {
            symbol: "grid_view"
            title: I18nService.tr("Workspace count")
            from: 1; to: 20
            value: Config.options.workspaces.max_shown
            onChanged: value => Config.options.workspaces.max_shown = Math.round(value)
        }
        ChoiceRow {
            symbol: "layers"
            title: I18nService.tr("Indicator Shape")
            visible: !root.m3 && !root.island
            choices: [{ value: "pill", text: I18nService.tr("Pill") }, { value: "unified", text: I18nService.tr("Unified") }]
            value: Config.options.workspaces.indicatorStyle
            onChosen: value => Config.options.workspaces.indicatorStyle = value
        }
        ChoiceRow {
            symbol: "format_list_numbered"
            title: I18nService.tr("Indicator Label")
            choices: [
                { value: "none", text: I18nService.tr("None") }, { value: "numeric", text: I18nService.tr("Numeric") },
                { value: "japanese", text: I18nService.tr("Japanese") }, { value: "roman", text: I18nService.tr("Roman") }
            ]
            value: Config.options.workspaces.indicatorLabel
            onChosen: value => Config.options.workspaces.indicatorLabel = value
        }
        ChoiceRow {
            symbol: "water_drop"
            title: I18nService.tr("Island Style")
            visible: root.bar.centerModule !== "clock" || !(root.m3 || root.bar.backgroundStyle === 2)
            choices: [{ value: "pill", text: I18nService.tr("Pill") }, { value: "waterdrop", text: I18nService.tr("Waterdrop") }]
            value: root.bar.islandStyle
            onChosen: value => root.bar.islandStyle = value
        }
        ChoiceRow {
            symbol: "graphic_eq"
            title: I18nService.tr("pC Visualizer")
            visible: root.island
            choices: [{ value: "dots", text: I18nService.tr("Dots") }, { value: "wave", text: I18nService.tr("Wave") }, { value: "none", text: I18nService.tr("None") }]
            value: root.bar.pcIsland.visualizerStyle
            onChosen: value => root.bar.pcIsland.visualizerStyle = value
        }
        SwitchRow {
            symbol: "play_circle"
            title: I18nService.tr("Media Buttons")
            visible: root.island
            on: root.bar.pcIsland.showMediaControls
            onFlip: root.bar.pcIsland.showMediaControls = !on
        }
    }

    SettingSection {
        symbol: "info"
        title: I18nService.tr("Status Icons")

        SwitchRow {
            symbol: "volume_up"
            title: I18nService.tr("Volume Indicator")
            on: root.bar.showVolumeIndicator
            onFlip: root.bar.showVolumeIndicator = !on
        }
        SwitchRow {
            symbol: "mic"
            title: I18nService.tr("Privacy Indicators")
            also: ["Camera"]
            note: I18nService.tr("Show Android-style green pill when microphone or camera is active.")
            on: Config.options.privacy.enable
            onFlip: Config.options.privacy.enable = !on
        }
        ChoiceRow {
            symbol: "mark_chat_unread"
            title: I18nService.tr("Notification Unread Badge Host")
            visible: Notifications.badgeHost !== "apps" && root.shows("distroIcon")
            choices: [{ value: "distroIcon", text: I18nService.tr("Distro Icon") }, { value: "statusIconsGroup", text: I18nService.tr("Status Icons") }]
            value: Config.options.notifications.hostModule
            onChosen: value => Config.options.notifications.hostModule = value
        }
        ChoiceRow {
            symbol: "inbox"
            title: I18nService.tr("Tray Style")
            visible: root.shows("sysTray")
            choices: [{ value: "all", text: I18nService.tr("All") }, { value: "adaptive", text: I18nService.tr("Adaptive") }, { value: "hide", text: I18nService.tr("Hide") }]
            value: root.bar.trayStyle
            onChosen: value => root.bar.trayStyle = value
        }
    }

    SettingSection {
        symbol: "speed"
        title: I18nService.tr("Network Speed")
        also: ["Speed Meter", "Bandwidth"]
        visible: root.shows("networkSpeed")

        SwitchRow {
            symbol: "speed"
            title: I18nService.tr("Show Network Speed")
            on: Config.options.bar.show_network_speed
            onFlip: Config.options.bar.show_network_speed = !on
        }
        ChoiceRow {
            symbol: "swap_vert"
            title: I18nService.tr("Starting Unit")
            enabled: Config.options.bar.show_network_speed
            choices: /*tr*/ ["B", "KB", "MB"].map(u => ({ value: u, text: I18nService.tr(u) }))
            value: Config.options.bar.network_speed_unit
            onChosen: value => Config.options.bar.network_speed_unit = value
        }
        StepperRow {
            symbol: "schedule"
            title: I18nService.tr("Update Interval")
            enabled: Config.options.bar.show_network_speed
            from: 1000; to: 10000; stepSize: 500
            displayFactor: 0.001
            decimals: 1
            suffix: " " + I18nService.tr("s")
            value: Config.options.bar.networkSpeedInterval
            onChanged: value => Config.options.bar.networkSpeedInterval = Math.round(value)
        }
    }

    SettingSection {
        symbol: "memory"
        title: I18nService.tr("System Monitor")
        visible: root.shows("systemMonitor")

        Part { title: I18nService.tr("CPU"); key: "showSystemMonitorCpu" }
        Part { title: I18nService.tr("RAM"); key: "showSystemMonitorRam" }
        Part { title: I18nService.tr("Swap"); key: "showSystemMonitorSwap" }
        Part { title: I18nService.tr("Temp"); key: "showSystemMonitorTemp" }
        Part { title: I18nService.tr("Text"); key: "showSystemMonitorText" }
        ChoiceRow {
            title: I18nService.tr("System Monitor Style")
            choices: [{ value: "outline", text: I18nService.tr("Outline") }, { value: "filled", text: I18nService.tr("Filled") }]
            value: root.bar.systemMonitorStyle
            onChosen: value => root.bar.systemMonitorStyle = value
        }
    }
    component Part: SwitchRow {
        property string key
        on: root.bar[key]
        onFlip: root.bar[key] = !on
    }
}
