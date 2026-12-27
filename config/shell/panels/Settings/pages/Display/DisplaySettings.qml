import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Display")

    readonly property var monitor: Brightness.monitors[0] ?? null
    readonly property var rotate: QuickToggles.get("autoRotate")
    Component.onCompleted: { PhoneControls.refresh(); Brightness.refresh(); }

    SettingSection {
        symbol: "brightness_6"
        title: I18nService.tr("Screen")
        SliderRow {
            symbol: "brightness_high"
            title: I18nService.tr("Brightness")
            value: root.monitor?.brightness ?? 0
            onMoved: value => root.monitor?.setBrightness(value)
        }
        ChoiceRow {
            symbol: "mobile_off"
            title: I18nService.tr("Turn the screen off after")
            also: ["Screen timeout", "Sleep", "Turn off"]
            note: PhoneControls.reason("sleep")
            choices: [
                { value: 15, text: I18nService.tr("%1 s").arg(15) },
                { value: 30, text: I18nService.tr("%1 s").arg(30) },
                { value: 60, text: I18nService.tr("%1 min").arg(1) },
                { value: 120, text: I18nService.tr("%1 min").arg(2) },
                { value: 300, text: I18nService.tr("%1 min").arg(5) },
                { value: 0, text: I18nService.tr("Never") }
            ]
            value: Config.options.screen.offAfter
            onChosen: value => Config.options.screen.offAfter = value
        }
        SwitchRow {
            symbol: "contrast"
            title: I18nService.tr("Dark theme")
            on: Config.options.appearance.background.darkmode
            onFlip: Wallpapers.toggleDarkMode()
        }
        SwitchRow {
            symbol: "screen_rotation"
            title: I18nService.tr("Auto-rotate")
            note: root.rotate.reason
            enabled: root.rotate.available
            on: root.rotate.on
            onFlip: root.rotate.run()
        }
    }

    SettingSection {
        symbol: "bedtime"
        title: I18nService.tr("Eye Care")

        SwitchRow {
            symbol: "nightlight"
            title: I18nService.tr("Night Light")
            note: I18nService.tr("Reduce eye strain by displaying warmer colors.")
            on: Hyprsunset.active
            onFlip: Hyprsunset.toggle()
        }
        StepperRow {
            symbol: "thermostat"
            title: I18nService.tr("Color Temperature")
            enabled: Hyprsunset.active
            from: 1200; to: 6500; stepSize: 100
            suffix: "K"
            value: Config.options.nightMode.colorTemperature
            onChanged: value => Config.options.nightMode.colorTemperature = value
        }
    }

    SettingSection {
        symbol: "format_size"
        title: I18nService.tr("Size")

        StepperRow {
            symbol: "fit_screen"
            title: I18nService.tr("Interface size")
            also: ["UI Scaling", "Scale", "Font size"]
            from: 0.7; to: 1.5; stepSize: 0.05
            displayFactor: 100
            suffix: "%"
            value: Config.options.appearance.autoScale ? 1 : Config.options.appearance.globalScale
            onChanged: value => {
                Config.options.appearance.globalScale = value;
                Config.options.appearance.autoScale = false;
            }
        }
    }

    // The panel has round corners of its own. Drawn ones only show here to be switched off.
    SettingSection {
        id: corners
        property bool had: Config.options.appearance.screenCorners.mode > 0
        visible: had
        symbol: "rounded_corner"
        title: I18nService.tr("Rounded screen corners")

        ChoiceRow {
            title: I18nService.tr("Drawn over the picture")
            choices: [{ value: 0, text: I18nService.tr("Off") }, { value: 1, text: I18nService.tr("Adaptive") }, { value: 2, text: I18nService.tr("Always") }]
            value: Config.options.appearance.screenCorners.mode
            onChosen: value => { corners.had = true; Config.options.appearance.screenCorners.mode = value; }
        }
        StepperRow {
            visible: Config.options.appearance.screenCorners.mode > 0
            title: I18nService.tr("Corner radius")
            from: 0; to: 100
            suffix: "px"
            value: Config.options.appearance.screenCorners.radius
            onChanged: value => Config.options.appearance.screenCorners.radius = Math.round(value)
        }
    }
}
