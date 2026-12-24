import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingSection {
    symbol: "lock"
    title: I18nService.tr("Lockscreen")

    SearchHandler { visible: false; searchString: "Lockscreen"; aliases: ["Lock", "Lock Screen", "PIN", "Password"] }

    SwitchRow {
        symbol: "lock_clock"
        title: I18nService.tr("Lock automatically")
        note: I18nService.tr("When the screen turns off and at the start. Lock once by hand first and see that your password opens it.")
        on: Config.ready && Config.options.lock.auto
        onFlip: Config.options.lock.auto = !Config.options.lock.auto
    }
    ChoiceRow {
        symbol: "notifications"
        title: I18nService.tr("Notifications on the lock screen")
        choices: [
            { value: "full", text: I18nService.tr("All") },
            { value: "apps", text: I18nService.tr("Without text") },
            { value: "none", text: I18nService.tr("None") }
        ]
        value: Config.ready ? Config.options.lock.notifications : "full"
        onChosen: value => Config.options.lock.notifications = value
    }
    SwitchRow {
        symbol: "music_note"
        title: I18nService.tr("Show Media Controls")
        on: Config.ready && Config.options.lock.showMediaCard
        onFlip: Config.options.lock.showMediaCard = !Config.options.lock.showMediaCard
    }
}
