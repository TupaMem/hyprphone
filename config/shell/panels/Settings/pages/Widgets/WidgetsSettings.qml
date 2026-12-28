import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Widgets")
    note: I18nService.tr("Hold a widget on the home screen to move it, change its size or remove it.")
    readonly property var looks: Config.options.appearance

    // what HomeWidgets.qml has for all of them: shown or not, the usual place, the size
    component WidgetRow: SwitchRow {
        id: row
        property string key
        readonly property var info: HomeWidgets.all.find(w => w.key === key)
        readonly property var config: HomeWidgets.config(info)
        on: config.showOnDesktop
        onFlip: HomeWidgets.show(info, !on)
        PhoneRoundButton {
            visible: row.on && (row.config.desktopX !== -1 || row.config.desktopY !== -1)
            symbol: "restart_alt"
            filled: false
            onClicked: {
                HomeWidgets.toUsualPlace(row.info);
                SnackbarService.show(I18nService.tr("Back in its usual place"));
            }
        }
    }
    component SizeRow: ChoiceRow {
        required property WidgetRow of
        symbol: "open_in_full"
        title: I18nService.tr("Size")
        visible: of.on && of.enabled
        choices: of.info.sizes.map(size => ({ value: size, text: size.replace("x", " × ") }))
        value: HomeWidgets.size(of.info)
        onChosen: value => HomeWidgets.setSize(of.info, value)
    }

    ClockSection {}
    GlanceSection {}

    SettingSection {
        symbol: "widgets"
        title: I18nService.tr("More widgets")

        WidgetRow { id: media; symbol: "play_circle"; title: I18nService.tr("Media Player"); key: "mediaWidget" }
        SizeRow { of: media }
        ChoiceRow {
            symbol: "album"
            title: I18nService.tr("Widget Style")
            visible: media.on
            choices: [{ value: "default", text: I18nService.tr("Default") }, { value: "art", text: I18nService.tr("Album Art") }]
            value: media.config.style
            onChosen: value => media.config.style = value
        }

        WidgetRow { id: resources; symbol: "monitoring"; title: I18nService.tr("Resources"); also: ["System Monitor"]; key: "systemMonitor" }
        SizeRow { of: resources }

        WidgetRow {
            id: weather
            symbol: "partly_cloudy_day"
            title: I18nService.tr("Weather")
            note: enabled ? "" : I18nService.tr("Enable Weather Service first")
            enabled: Config.options.weather.enable
            key: "weatherWidget"
        }
        SizeRow { of: weather }

        WidgetRow { id: currency; symbol: "payments"; title: I18nService.tr("Currency Tracker"); also: ["Rates", "Money"]; key: "currencyWidget" }
        SizeRow { of: currency }
        InputRow {
            symbol: "paid"
            title: I18nService.tr("Main currency")
            visible: currency.on
            text: currency.config.baseCurrency
            placeholder: "RUB"
            onEntered: text => { if (/^\s*[a-z]{3,5}\s*$/i.test(text)) currency.config.baseCurrency = text.trim().toUpperCase(); }
        }
        InputRow {
            readonly property var keys: ["quote1", "quote2", "quote3", "quote4"]
            symbol: "currency_exchange"
            title: I18nService.tr("Rates to show")
            note: I18nService.tr("Up to four codes")
            visible: currency.on
            text: keys.map(k => currency.config[k]).join(", ")
            placeholder: "USD, EUR, CNY, JPY"
            // fewer than four leave the rest as they were
            onEntered: text => (text.toUpperCase().match(/[A-Z]{3,5}/g) ?? []).slice(0, 4).forEach((code, i) => currency.config[keys[i]] = code)
        }

        WidgetRow { id: github; symbol: "hub"; title: I18nService.tr("GitHub"); key: "githubWidget" }
        SizeRow { of: github }
        InputRow {
            symbol: "person"
            title: I18nService.tr("Username")
            visible: github.on
            text: Config.options.github.githubUsername
            placeholder: "octocat"
            onEntered: text => Config.options.github.githubUsername = text.trim()
        }
        InputRow {
            symbol: "key"
            title: I18nService.tr("Personal access token")
            visible: github.on
            secret: true
            text: Config.options.github.githubToken
            placeholder: "ghp_xxxxxxxxxxxx"
            onEntered: text => Config.options.github.githubToken = text.trim()
        }
    }

    VisualizerSection {}
}
