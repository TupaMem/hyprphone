import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import "../../../widgets/phone"

/** Night light: on or off, how warm, and whether it comes with the night by itself. */
QsPage {
    id: root
    title: I18nService.tr("Night Light")
    action: I18nService.tr("Settings")
    onActed: { root.dismiss(); GlobalStates.quickSettingsOpen = false; SettingsPages.open("display", "Eye Care"); }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 2 * root.s
        SwitchRow {
            symbol: "nightlight"
            title: Hyprsunset.active ? I18nService.tr("On") : I18nService.tr("Off")
            note: !Config.options.nightMode.autoLight ? "" : on ? I18nService.tr("On until %1").arg(NightTime.offAt) : I18nService.tr("Turns on at %1").arg(NightTime.onAt)
            on: Hyprsunset.active
            onFlip: Hyprsunset.toggle()
        }
        WarmthRow {}
        SwitchRow {
            symbol: "schedule"
            title: I18nService.tr("Turn on at night by itself")
            note: NightTime.bySun && NightTime.placeKnown ? I18nService.tr("Sunset to sunrise") : `${NightTime.from} – ${NightTime.to}`
            on: Config.options.nightMode.autoLight
            onFlip: NightTime.followLight(!on)
        }
    }
}
