import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Battery")

    readonly property real s: Appearance.effectiveScale

    function duration(seconds) {
        const h = Math.floor(seconds / 3600), m = Math.floor(seconds % 3600 / 60);
        return h > 0 ? I18nService.tr("%1 h %2 min").arg(h).arg(m) : I18nService.tr("%1 min").arg(m);
    }
    readonly property string about: !Battery.available ? I18nService.tr("The phone does not report its battery")
        : Battery.isCharging ? (Battery.timeToFull > 0 ? I18nService.tr("Full in %1").arg(duration(Battery.timeToFull)) : I18nService.tr("Charging"))
        : Battery.isPluggedIn ? I18nService.tr("Plugged in")
        : Battery.timeToEmpty > 0 ? I18nService.tr("%1 left").arg(duration(Battery.timeToEmpty)) : I18nService.tr("On battery")

    Component.onCompleted: PhoneControls.refresh()

    // the charge, as a filled card
    Rectangle {
        id: card
        Layout.fillWidth: true
        Layout.bottomMargin: 12 * root.s
        implicitHeight: 120 * root.s
        radius: 28 * root.s
        color: Appearance.m3colors.m3surfaceContainerHigh
        clip: true
        readonly property bool low: Battery.isLow && !Battery.isCharging
        Rectangle {
            visible: Battery.available
            width: Math.max(2 * radius, parent.width * Battery.percentage)
            height: parent.height
            radius: parent.radius
            color: card.low ? Appearance.m3colors.m3errorContainer : Appearance.m3colors.m3primaryContainer
        }
        ColumnLayout {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 22 * root.s }
            spacing: 0
            StyledText {
                text: Battery.available ? Battery.percentageText : "–"
                font.pixelSize: 44 * root.s
                font.weight: Font.Medium
                color: !Battery.available ? Appearance.colors.colSubtext : card.low ? Appearance.m3colors.m3onErrorContainer : Appearance.m3colors.m3onPrimaryContainer
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: root.about
                color: !Battery.available ? Appearance.colors.colSubtext : card.low ? Appearance.m3colors.m3onErrorContainer : Appearance.m3colors.m3onPrimaryContainer
            }
        }
    }

    SettingSection {
        symbol: "battery_saver"
        title: I18nService.tr("Saving")
        SearchHandler { visible: false; searchString: "Battery saver"; aliases: ["Battery", "Power", "Power saver", "Charge"] }

        SwitchRow {
            readonly property string reason: PhoneControls.reason("saver")
            symbol: "battery_plus"
            title: I18nService.tr("Battery saver")
            note: reason
            enabled: reason === ""
            on: PhoneControls.isOn("saver")
            onFlip: PhoneControls.toggle("saver")
        }
        ScreenTimeoutRow {}
        ChoiceRow {
            symbol: "battery_alert"
            title: I18nService.tr("Warn when low")
            choices: [10, 15, 20, 30].map(v => ({ value: v, text: `${v}%` }))
            value: Config.ready ? Config.options.battery.low : 20
            onChosen: value => Config.options.battery.low = value
        }
    }

    SettingSection {
        visible: Battery.available
        symbol: "monitor_heart"
        title: I18nService.tr("Condition")
        SearchHandler { visible: false; searchString: "Battery health"; aliases: ["Condition", "Cycles", "Capacity"] }

        Fact { visible: Battery.health > 0; title: I18nService.tr("Health"); value: `${Math.round(Battery.health)}%` }
        Fact { visible: Battery.cycles > 0; title: I18nService.tr("Charge cycles"); value: Battery.cycles }
        Fact { visible: Battery.energyFull > 0; title: I18nService.tr("Full charge"); value: `${I18nService.amount(Battery.energyFull, 1, /*tr*/ "Wh")}` }
        Fact { visible: Math.abs(Battery.energyRate) > 0.01; title: Battery.isCharging ? I18nService.tr("Charging with") : I18nService.tr("Using"); value: `${I18nService.amount(Math.abs(Battery.energyRate), 1, /*tr*/ "W")}` }
        Fact { visible: Battery.voltage > 0; title: I18nService.tr("Voltage"); value: `${I18nService.amount(Battery.voltage, 2, /*tr*/ "V")}` }
    }

    component Fact: SettingRow {
        id: fact
        property string value
        tappable: false
        StyledText { text: fact.value; color: Appearance.colors.colSubtext }
    }
}
