import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Widgets")
    readonly property var looks: Config.options.appearance

    // a widget is moved by hand on the desktop; -1 puts it back to its usual place
    component WidgetRow: SwitchRow {
        id: row
        property var config
        on: config.showOnDesktop
        onFlip: config.showOnDesktop = !on
        PhoneRoundButton {
            visible: row.on && (row.config.desktopX !== -1 || row.config.desktopY !== -1)
            symbol: "restart_alt"
            filled: false
            onClicked: {
                row.config.desktopX = -1;
                row.config.desktopY = -1;
                SnackbarService.show(I18nService.tr("Back in its usual place"));
            }
        }
    }

    ClockSection {}
    GlanceSection {}

    SettingSection {
        symbol: "widgets"
        title: I18nService.tr("More widgets")

        WidgetRow { symbol: "play_circle"; title: I18nService.tr("Media Player"); config: root.looks.mediaWidget }
        WidgetRow { symbol: "monitoring"; title: I18nService.tr("Resources"); also: ["System Monitor"]; config: root.looks.systemMonitor }
        WidgetRow {
            symbol: "partly_cloudy_day"
            title: I18nService.tr("Weather")
            note: enabled ? "" : I18nService.tr("Enable Weather Service first")
            enabled: Config.options.weather.enable
            config: root.looks.weatherWidget
        }
        WidgetRow { symbol: "payments"; title: I18nService.tr("Currency Tracker"); also: ["Rates", "Money"]; config: root.looks.currencyWidget }
        WidgetRow { symbol: "hub"; title: I18nService.tr("GitHub"); config: root.looks.githubWidget }
    }

    VisualizerSection {}
}
