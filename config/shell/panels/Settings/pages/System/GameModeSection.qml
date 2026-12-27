import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** What the game mode switches on with it, and puts back after it. */
SettingSection {
    id: root
    symbol: "gamepad"
    title: I18nService.tr("Game Mode")
    also: ["Gaming"]
    readonly property var game: Config.options.gameModeState

    // Turned on or off while the mode runs, it takes effect at once: `now` switches the
    // thing on, `before` keeps how it stood, `after` puts that back.
    function flip(key: string, before: string, state: var, now: var, after: var): void {
        const on = !root.game[key];
        root.game[key] = on;
        if (!GameMode.active) return;
        if (on) { root.game[before] = state; now(); }
        else after(root.game[before]);
    }

    SwitchRow {
        symbol: "notifications_off"
        title: I18nService.tr("Auto Do Not Disturb")
        on: root.game.autoDnd
        onFlip: root.flip("autoDnd", "prevSilent", Notifications.silent, () => Notifications.silent = true, was => Notifications.silent = was ?? false)
    }
    SwitchRow {
        symbol: "coffee"
        title: I18nService.tr("Keep Awake")
        on: root.game.keepAwake
        onFlip: root.flip("keepAwake", "prevCaffeine", Config.options.quickSettings.caffeineActive,
            () => Config.options.quickSettings.caffeineActive = true, was => Config.options.quickSettings.caffeineActive = was ?? false)
    }
    SwitchRow {
        symbol: "local_fire_department"
        title: I18nService.tr("Performance Mode")
        on: root.game.autoPerformance
        onFlip: root.flip("autoPerformance", "prevPowerProfile", PowerProfileService.currentProfile,
            () => PowerProfileService.setProfile("performance"), was => PowerProfileService.setProfile(was ?? "daily"))
    }
}
