import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import "../../../Lock"
import QtQuick
import QtQuick.Layouts

SettingPage {
    id: root
    title: I18nService.tr("Lock screen")
    note: I18nService.tr("Opens with the password of your user account; digits only make it a PIN.")

    readonly property real s: Appearance.effectiveScale
    Component.onCompleted: { LockContext.lookAgain(); AppSleep.lookAgain(); }

    // the switch of the whole page
    SwitchRow {
        Layout.bottomMargin: 12 * root.s
        implicitHeight: 96 * root.s
        maxRadius: Appearance.rounding.panel
        color: on ? Appearance.m3colors.m3primaryContainer : Appearance.m3colors.m3surfaceContainerHigh
        symbol: "lock"
        title: I18nService.tr("Use the lock screen")
        also: ["Lock automatically", "PIN", "Password", "Screen lock"]
        note: LockContext.cannotUnlock && !on ? I18nService.tr("Set a password first: run passwd in a terminal")
            : I18nService.tr("Comes when the screen turns off and when the phone starts.")
        enabled: on || !LockContext.cannotUnlock
        on: Config.options.lock.auto
        onFlip: Config.options.lock.auto = !Config.options.lock.auto
    }

    SettingSection {
        symbol: "lock_clock"
        title: I18nService.tr("Locking")
        SettingRow {
            symbol: "screen_lock_portrait"
            title: I18nService.tr("Lock now")
            note: LockContext.openWithoutPassword ? I18nService.tr("There is no password: a swipe up opens it.") : I18nService.tr("Once by hand, to see that your password opens it.")
            onTapped: Session.lock()
        }
        SwitchRow {
            symbol: "bedtime"
            title: I18nService.tr("Apps sleep until it is opened")
            also: ["Battery", "Background apps", "Power saving"]
            note: AppSleep.available ? I18nService.tr("A look at the time wakes nothing else. Music, calls and alarms go on; messages in sleeping apps arrive after the unlock.")
                : I18nService.tr("Needs Eidolon's power service, which is missing or too old here.")
            enabled: AppSleep.available
            on: Config.options.lock.appsSleep && AppSleep.available
            onFlip: Config.options.lock.appsSleep = !Config.options.lock.appsSleep
        }
    }
    SettingSection {
        symbol: "visibility"
        title: I18nService.tr("What it shows")
        SettingRow {
            symbol: "palette"
            title: I18nService.tr("Look")
            note: I18nService.tr("Clock, weather, text, buttons, wallpaper")
            leads: true
            onTapped: SettingsPages.open("lockLook", "")
        }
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
    }
}
