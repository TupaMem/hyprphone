import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("System")
    readonly property var time: Config.options.time

    SettingSection {
        symbol: "translate"
        title: I18nService.tr("Language & Localization")
        also: ["Language", "Translation"]

        PickRow {
            symbol: "language"
            title: I18nService.tr("UI Language")
            options: ["auto"].concat(I18nService.allAvailableLanguages.filter((c, i, all) => c !== "auto" && !c.startsWith("quotes_") && all.indexOf(c) === i))
                .map(c => ({ value: c, text: c === "auto" ? I18nService.tr("Auto (System)") : I18nService.languageName(c) }))
            value: Config.options.language.ui
            onPicked: value => Config.options.language.ui = value
        }
    }

    SettingSection {
        symbol: "schedule"
        title: I18nService.tr("Date & Time")

        ChoiceRow {
            symbol: "pace"
            title: I18nService.tr("Time Format")
            also: ["12H", "24H"]
            choices: [{ value: "24H", text: "24H" }, { value: "12H_pm", text: "12H pm" }, { value: "12H_PM", text: "12H PM" }]
            value: root.time.timeStyle
            onChosen: value => root.time.timeStyle = value
        }
        ChoiceRow {
            symbol: "calendar_month"
            title: I18nService.tr("Date Format")
            choices: [{ value: "DMY", text: "DD/MM/YYYY" }, { value: "MDY", text: "MM/DD/YYYY" }, { value: "YMD", text: "YYYY/MM/DD" }]
            value: root.time.dateStyle
            onChosen: value => root.time.dateStyle = value
        }
        ChoiceRow {
            symbol: "calendar_view_day"
            title: I18nService.tr("First Day of Week")
            choices: [
                { value: 1, text: I18nService.capital(I18nService.tr("Monday")) },
                { value: 6, text: I18nService.capital(I18nService.tr("Saturday")) },
                { value: 0, text: I18nService.capital(I18nService.tr("Sunday")) }
            ]
            value: root.time.firstDayOfWeek
            onChosen: value => root.time.firstDayOfWeek = value
        }
    }

    GameModeSection {}

    SettingSection {
        symbol: "monitoring"
        title: I18nService.tr("Performance")

        SwitchRow {
            symbol: "memory"
            title: I18nService.tr("Memory Saver")
            note: I18nService.tr("Unload heavy panels/pages when closed (slower reopen, lower memory).")
            on: Config.options.system.unloadInactivePanels
            onFlip: Config.options.system.unloadInactivePanels = !on
        }
        StepperRow {
            symbol: "speed"
            title: I18nService.tr("Update Interval")
            also: ["Refresh"]
            note: I18nService.tr("How often to refresh system data (statusbar, quick settings, desktop widget).")
            from: 1000; to: 10000; stepSize: 500
            displayFactor: 0.001
            decimals: 1
            suffix: " " + I18nService.tr("s")
            value: Config.options.appearance.systemMonitor.updateInterval
            onChanged: value => Config.options.appearance.systemMonitor.updateInterval = Math.round(value)
        }
    }

    DiskSection {}
}
