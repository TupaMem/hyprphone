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
        SearchHandler { visible: false; searchString: "Brightness"; aliases: ["Screen", "Screen timeout", "Sleep", "Turn off", "Rotate", "Dark theme"] }

        SliderRow {
            symbol: "brightness_high"
            title: I18nService.tr("Brightness")
            value: root.monitor?.brightness ?? 0
            onMoved: value => root.monitor?.setBrightness(value)
        }
        ScreenTimeoutRow {}
        SwitchRow {
            symbol: "contrast"
            title: I18nService.tr("Dark theme")
            on: Config.ready && Config.options.appearance.background.darkmode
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
        symbol: "format_size"
        title: I18nService.tr("Size")
        SearchHandler { visible: false; searchString: "Interface size"; aliases: ["UI Scaling", "Scale", "Size", "Font size"] }

        SettingRow {
            symbol: "fit_screen"
            tappable: false
            title: I18nService.tr("Interface size")
            StyledStepper {
                from: 0.7
                to: 1.5
                stepSize: 0.05
                displayFactor: 100
                suffix: "%"
                value: Config.ready ? (Config.options.appearance.autoScale ? 1 : Config.options.appearance.globalScale) : 1
                onValueChanged: {
                    if (!Config.ready || Math.abs(value - Appearance.effectiveScale) < 0.001) return;
                    Config.options.appearance.globalScale = value;
                    Config.options.appearance.autoScale = false;
                }
            }
        }
    }

    DisplayEyeCare { Layout.fillWidth: true }
}
