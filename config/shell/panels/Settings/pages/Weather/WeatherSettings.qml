import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Weather")
    readonly property var weather: Config.options.weather

    SettingSection {
        symbol: "cloud"
        title: I18nService.tr("Forecast")
        also: ["Climate"]

        SwitchRow {
            symbol: "cloud"
            title: I18nService.tr("Enable Weather Service")
            note: I18nService.tr("Fetch weather data for the notification center, desktop widget, and lock screen.")
            on: root.weather.enable
            onFlip: root.weather.enable = !on
        }
        SwitchRow {
            symbol: "date_range"
            title: I18nService.tr("Show Daily Forecast")
            note: I18nService.tr("Display weather forecast for the upcoming days.")
            enabled: root.weather.enable
            on: root.weather.showDailyForecast
            onFlip: root.weather.showDailyForecast = !on
        }
        ChoiceRow {
            symbol: "device_thermostat"
            title: I18nService.tr("Temperature Unit")
            enabled: root.weather.enable
            choices: [{ value: "C", text: "°C" }, { value: "F", text: "°F" }]
            value: root.weather.unit
            onChosen: value => root.weather.unit = value
        }
    }
    SettingSection {
        symbol: "location_on"
        title: I18nService.tr("Location Settings")

        SwitchRow {
            symbol: "my_location"
            title: I18nService.tr("Find the place by itself")
            enabled: root.weather.enable
            on: root.weather.autoLocation
            onFlip: root.weather.autoLocation = !on
        }
        InputRow {
            symbol: "location_city"
            title: I18nService.tr("City name")
            visible: !root.weather.autoLocation
            enabled: root.weather.enable
            text: root.weather.location
            onEntered: text => root.weather.location = text
        }
    }
    SettingSection {
        symbol: "cloud_sync"
        title: I18nService.tr("Source")

        ChoiceRow {
            symbol: "dns"
            title: I18nService.tr("Weather Provider")
            enabled: root.weather.enable
            choices: [{ value: "open-meteo", text: "Open-Meteo" }, { value: "wttr.in", text: "wttr.in" }]
            value: root.weather.provider
            onChosen: value => root.weather.provider = value
        }
        PickRow {
            symbol: "schedule"
            title: I18nService.tr("Update Interval")
            enabled: root.weather.enable
            options: [15, 30, 60, 120, 240].map(m => ({ value: m, text: DateTime.duration(m * 60) }))
            value: root.weather.updateInterval
            valueText: DateTime.duration(value * 60)
            onPicked: value => root.weather.updateInterval = value
        }
    }
}
