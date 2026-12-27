import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick

SettingPage {
    title: I18nService.tr("Lock screen")
    note: I18nService.tr("Opens with the password of your user account; digits only make it a PIN.")

    SettingSection {
        symbol: "lock_clock"
        title: I18nService.tr("Locking")
        SwitchRow {
            symbol: "lock"
            title: I18nService.tr("Lock automatically")
            also: ["PIN", "Password"]
            note: I18nService.tr("When the screen turns off and at the start. Lock once by hand first and see that your password opens it.")
            on: Config.options.lock.auto
            onFlip: Config.options.lock.auto = !Config.options.lock.auto
        }
        SettingRow {
            symbol: "screen_lock_portrait"
            title: I18nService.tr("Lock now")
            onTapped: Session.lock()
        }
    }
    SettingSection {
        symbol: "visibility"
        title: I18nService.tr("What it shows")
        ChoiceRow {
            symbol: "notifications"
            title: I18nService.tr("Notifications")
            also: ["Privacy", "Lock notifications"]
            choices: [
                { value: "full", text: I18nService.tr("All") },
                { value: "apps", text: I18nService.tr("Without text") },
                { value: "none", text: I18nService.tr("None") }
            ]
            value: Config.options.lock.notifications
            onChosen: value => Config.options.lock.notifications = value
        }
        SwitchRow {
            symbol: "music_note"
            title: I18nService.tr("Media player")
            on: Config.options.lock.showMediaCard
            onFlip: Config.options.lock.showMediaCard = !Config.options.lock.showMediaCard
        }
        SettingRow {
            symbol: "wallpaper"
            title: I18nService.tr("Lock screen wallpaper")
            leads: true
            onTapped: SettingsPages.open("customize", "Wallpaper")
        }
    }
}
