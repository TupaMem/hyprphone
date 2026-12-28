import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The greeting, the date and a quote on the desktop. */
SettingSection {
    id: root
    symbol: "waving_hand"
    title: I18nService.tr("At a Glance")
    also: ["Greeting", "Quote"]
    readonly property var glance: Config.options.appearance.atAGlance

    SwitchRow {
        symbol: "visibility"
        title: I18nService.tr("Show on desktop")
        on: root.glance.show
        onFlip: root.glance.show = !on
    }
    SwitchRow {
        symbol: "waving_hand"
        title: I18nService.tr("Show Greeting")
        visible: root.glance.show
        on: root.glance.showGreeting
        onFlip: root.glance.showGreeting = !on
    }
    SwitchRow {
        symbol: "calendar_month"
        title: I18nService.tr("Show Date")
        visible: root.glance.show
        on: root.glance.showDate
        onFlip: root.glance.showDate = !on
    }
    SwitchRow {
        symbol: "format_quote"
        title: I18nService.tr("Show Quotes")
        visible: root.glance.show
        on: root.glance.showQuote
        onFlip: root.glance.showQuote = !on
    }
    ChoiceRow {
        symbol: "format_align_center"
        title: I18nService.tr("Alignment")
        visible: root.glance.show
        choices: ["left", "center", "right"].map(a => ({ value: a, symbol: "format_align_" + a }))
        value: root.glance.alignment
        onChosen: value => root.glance.alignment = value
    }
    FontRow {
        title: I18nService.tr("Font Family")
        visible: root.glance.show
        value: root.glance.fontFamily
        onPicked: value => root.glance.fontFamily = value
    }
    StepperRow {
        symbol: "format_size"
        title: I18nService.tr("Font Size")
        visible: root.glance.show
        from: 12; to: 72
        value: root.glance.fontSize
        onChanged: value => root.glance.fontSize = Math.round(value)
    }
    ColorRow {
        title: I18nService.tr("Greeting Color")
        visible: root.glance.show && root.glance.showGreeting
        value: root.glance.greetingColorStyle
        onChosen: value => root.glance.greetingColorStyle = value
    }
    ColorRow {
        title: I18nService.tr("Date Color")
        visible: root.glance.show && root.glance.showDate
        value: root.glance.dateColorStyle
        onChosen: value => root.glance.dateColorStyle = value
    }
    ColorRow {
        title: I18nService.tr("Quote Color")
        visible: root.glance.show && root.glance.showQuote
        value: root.glance.quoteColorStyle
        onChosen: value => root.glance.quoteColorStyle = value
    }
    SettingRow {
        symbol: "restart_alt"
        title: I18nService.tr("Reset Position")
        visible: root.glance.show
        onTapped: {
            HomeWidgets.toUsualPlace(HomeWidgets.all.find(w => w.key === "atAGlance"));
            SnackbarService.show(I18nService.tr("Back in its usual place"));
        }
    }
}
