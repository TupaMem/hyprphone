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
    readonly property var night: Config.options.nightMode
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
        SwitchRow {
            symbol: "brightness_auto"
            title: I18nService.tr("Automatic brightness")
            also: ["Adaptive brightness", "Light sensor", "Ambient light"]
            note: PhoneControls.reason("light") || I18nService.tr("Follows the light around you and learns from the slider.")
            enabled: PhoneControls.available("light")
            on: Config.options.screen.autoBrightness && PhoneControls.available("light")
            onFlip: Config.options.screen.autoBrightness = !Config.options.screen.autoBrightness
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
        SettingRow {
            symbol: "lock"
            title: I18nService.tr("Lock screen")
            note: SettingsPages.about({ id: "lock" })
            leads: true
            onTapped: SettingsPages.open("lock", "")
        }
        SwitchRow {
            symbol: "contrast"
            title: I18nService.tr("Dark theme")
            note: !root.night.autoDark ? "" : on ? I18nService.tr("On until %1").arg(NightTime.offAt) : I18nService.tr("Turns on at %1").arg(NightTime.onAt)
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
        also: ["Blue light", "Schedule"]

        SwitchRow {
            symbol: "nightlight"
            title: I18nService.tr("Night Light")
            note: !root.night.autoLight ? I18nService.tr("Reduce eye strain by displaying warmer colors.")
                : on ? I18nService.tr("On until %1").arg(NightTime.offAt) : I18nService.tr("Turns on at %1").arg(NightTime.onAt)
            on: Hyprsunset.active
            onFlip: Hyprsunset.toggle()
        }
        WarmthRow {
            title: I18nService.tr("Color Temperature")
            also: ["Strength", "Warmth", "Intensity"]
        }
        SwitchRow {
            symbol: "schedule"
            title: I18nService.tr("Turn on at night by itself")
            also: ["Schedule", "Sunset", "Automatic"]
            note: I18nService.tr("Slowly, over half an hour. What you switch by hand stays until the next change.")
            on: root.night.autoLight
            onFlip: NightTime.followLight(!on)
        }
        SwitchRow {
            symbol: "contrast"
            title: I18nService.tr("Dark theme at night, light by day")
            also: ["Schedule", "Automatic"]
            on: root.night.autoDark
            onFlip: NightTime.followDark(!on)
        }
        ChoiceRow {
            visible: root.night.autoLight || root.night.autoDark
            symbol: "routine"
            title: I18nService.tr("When it is night")
            note: !NightTime.bySun ? "" : NightTime.placeKnown ? I18nService.tr("From %1 to %2, by the place of the weather").arg(NightTime.from).arg(NightTime.to)
                : I18nService.tr("The place is not known yet. Until then: from %1 to %2").arg(NightTime.from).arg(NightTime.to)
            choices: [{ value: "sun", text: I18nService.tr("Sunset to sunrise") }, { value: "own", text: I18nService.tr("My hours") }]
            value: root.night.hours
            onChosen: value => NightTime.setHours(value)
        }
        SettingRow {
            visible: (root.night.autoLight || root.night.autoDark) && NightTime.bySun && !NightTime.placeKnown
            symbol: "location_on"
            title: I18nService.tr("Set the place")
            leads: true
            onTapped: SettingsPages.open("weather", "Location Settings")
        }
        TimeRow {
            visible: (root.night.autoLight || root.night.autoDark) && !NightTime.bySun
            symbol: "wb_twilight"
            title: I18nService.tr("Night begins")
            time: root.night.from
            onChanged: time => NightTime.setFrom(time)
        }
        TimeRow {
            visible: (root.night.autoLight || root.night.autoDark) && !NightTime.bySun
            symbol: "wb_sunny"
            title: I18nService.tr("Night ends")
            time: root.night.to
            onChanged: time => NightTime.setTo(time)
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
