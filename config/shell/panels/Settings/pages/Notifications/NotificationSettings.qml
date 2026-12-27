import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

SettingPage {
    title: I18nService.tr("Notifications")

    SettingSection {
        symbol: "swipe_down"
        title: I18nService.tr("Shade")
        also: ["Notification Center", "Swipe down"]

        ChoiceRow {
            symbol: "swipe_down"
            title: I18nService.tr("Swipe down from the top")
            also: ["Two swipes", "Quick Settings"]
            note: value === "twoSwipes"
                ? I18nService.tr("The first swipe shows notifications and the first two rows of tiles, the second all tiles")
                : I18nService.tr("Notifications on the left half, quick settings on the right half")
            choices: [
                { value: "split", text: I18nService.tr("Two halves") },
                { value: "twoSwipes", text: I18nService.tr("Two swipes") }
            ]
            value: Config.options.phone.shade
            onChosen: value => Config.options.phone.shade = value
        }
        SwitchRow {
            symbol: "music_note"
            title: I18nService.tr("Show Media Card")
            on: Config.options.media.showMediaCard
            onFlip: Config.options.media.showMediaCard = !on
        }
        SwitchRow {
            symbol: "cloud"
            title: I18nService.tr("Show Weather Card")
            note: enabled ? "" : I18nService.tr("Enable Weather Service first")
            enabled: Config.options.weather.enable
            on: enabled && Config.options.weather.showInNotificationCenter
            onFlip: Config.options.weather.showInNotificationCenter = !on
        }
        SwitchRow {
            symbol: "monitoring"
            title: I18nService.tr("Show Performance Stats")
            on: Config.options.quickSettings.showPerformanceStats
            onFlip: Config.options.quickSettings.showPerformanceStats = !on
        }
    }

    SettingSection {
        symbol: "notifications"
        title: I18nService.tr("New notifications")

        StepperRow {
            symbol: "timer"
            title: I18nService.tr("Notification Duration")
            also: ["Pop-up", "Heads-up"]
            from: 1; to: 10
            suffix: " " + I18nService.tr("s")
            value: Config.options.notifications.popup_ms / 1000
            onChanged: value => Config.options.notifications.popup_ms = value * 1000
        }
        SwitchRow {
            symbol: "mark_chat_unread"
            title: I18nService.tr("Icons of new notifications")
            note: I18nService.tr("In the status bar")
            visible: Notifications.badgeHost === "apps"
            on: Config.options.notifications.counterStyle !== "hidden"
            onFlip: Config.options.notifications.counterStyle = on ? "hidden" : "counter"
        }
        ChoiceRow {
            symbol: "mark_chat_unread"
            title: I18nService.tr("Notification Counter")
            visible: Notifications.badgeHost !== "apps"
            choices: [
                { value: "counter", text: I18nService.tr("Counter") },
                { value: "simple", text: I18nService.tr("Simple") },
                { value: "hidden", text: I18nService.tr("Hidden") }
            ]
            value: Config.options.notifications.counterStyle
            onChosen: value => Config.options.notifications.counterStyle = value
        }
        SettingRow {
            symbol: "music_note"
            title: I18nService.tr("Notification Sound")
            leads: true
            onTapped: SettingsPages.open("audio", "Notification Sound")
        }
        SettingRow {
            symbol: "lock"
            title: I18nService.tr("Notifications on the lock screen")
            leads: true
            onTapped: SettingsPages.open("lock", "Notifications")
        }
    }
}
