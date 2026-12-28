pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../core"
import "../core/functions/quickToggles.js" as Tiles

/**
 * What the quick settings can show and do, apart from how it looks: one Toggle per tile
 * type, the user's list from config.json and the edits to it. The tiles in
 * panels/QuickSettings/phone only draw this.
 *
 * To add a tile: a Toggle below, and its type in Tiles.PHONE_DEFAULT if it is there from
 * the start (then raise LAYOUT_VERSION and teach Tiles.migrate about it).
 */
Singleton {
    id: root

    component Toggle: QtObject {
        required property string type
        property string key // the English name, by which the search knows it
        readonly property string name: I18nService.tr(key)
        property string icon
        property string iconOff: icon
        property bool on: false
        property bool busy: false
        // Why it cannot be used now; "" when it can. Such a tile stays visible and says why.
        property string reason: ""
        readonly property bool available: reason === ""
        // A desktop tool that is not installed: not offered at all
        property bool hidden: false
        property string status: on ? I18nService.tr("On") : I18nService.tr("Off")
        readonly property string statusText: available ? status : reason
        // Page opened by a long press or a tap on the wide tile, "" when there is none
        property string page: ""
        // The panel closes before `run`, for things that act on the screen behind it
        property bool closesPanel: false
        property var run: () => {}
    }

    component ControlToggle: Toggle {
        required property string control
        on: PhoneControls.isOn(control)
        busy: PhoneControls.isBusy(control)
        reason: PhoneControls.reason(control)
        run: () => PhoneControls.toggle(control)
    }

    function get(type: string): var { return root.byType[type] ?? null; }

    readonly property var byType: {
        const map = {};
        for (const t of root.all) map[t.type] = t;
        return map;
    }

    readonly property list<Toggle> all: [
        // ── Connections ──
        Toggle {
            type: "wifi"; key: /*tr*/ "Wi-Fi"
            icon: "wifi"; iconOff: "wifi_off"
            on: Network.wifiEnabled
            status: on ? (Network.networkName || I18nService.tr("On")) : I18nService.tr("Off")
            page: "wifi"
            run: () => Network.toggleWifi()
        },
        ControlToggle {
            type: "mobileData"; control: "data"; key: /*tr*/ "Mobile data"
            icon: "signal_cellular_alt"; iconOff: "signal_cellular_off"
            status: on ? (MobileNetwork.tech || PhoneControls.detail("data") || I18nService.tr("On")) : I18nService.tr("Off")
        },
        Toggle {
            type: "bluetooth"; key: /*tr*/ "Bluetooth"
            icon: "bluetooth"; iconOff: "bluetooth_disabled"
            on: BluetoothStatus.enabled
            reason: BluetoothStatus.available ? "" : I18nService.tr("No Bluetooth adapter")
            status: BluetoothStatus.connected ? I18nService.trn("%1 connected", "%1 connected", BluetoothStatus.activeDeviceCount)
                : on ? I18nService.tr("On") : I18nService.tr("Off")
            page: "bluetooth"
            run: () => BluetoothStatus.toggle()
        },
        ControlToggle {
            type: "hotspot"; control: "hotspot"; key: /*tr*/ "Hotspot"
            icon: "wifi_tethering"; iconOff: "wifi_tethering_off"
            status: on ? (PhoneControls.detail("hotspot") || I18nService.tr("On")) : I18nService.tr("Off")
            page: "hotspot"
        },
        ControlToggle {
            type: "airplane"; control: "airplane"; key: /*tr*/ "Airplane mode"
            icon: "flight"; iconOff: "flight"
        },

        // Drawn by PhoneMedia instead of an icon and a name; those are for the list of
        // tiles that can be added.
        Toggle {
            type: "media"; key: /*tr*/ "Media player"
            icon: "play_circle"
            on: MprisController.isPlaying
            run: () => MprisController.togglePlaying()
        },

        // ── Phone ──
        ControlToggle {
            type: "autoRotate"; control: "rotate"; key: /*tr*/ "Auto-rotate"
            icon: "screen_rotation"; iconOff: "screen_lock_portrait"
            on: AutoRotate.active
            run: () => AutoRotate.toggle()
        },
        ControlToggle {
            type: "flashlight"; control: "flashlight"; key: /*tr*/ "Flashlight"
            icon: "flashlight_on"; iconOff: "flashlight_off"
        },
        ControlToggle {
            type: "batterySaver"; control: "saver"; key: /*tr*/ "Battery saver"
            icon: "battery_saver"; iconOff: "battery_saver"
        },
        Toggle {
            type: "dnd"; key: /*tr*/ "Do not disturb"
            icon: Notifications.mode === 1 ? "vibration" : "do_not_disturb_on"
            iconOff: "do_not_disturb_off"
            on: Notifications.mode > 0
            status: Notifications.mode === 2 ? I18nService.tr("On") : Notifications.mode === 1 ? I18nService.tr("Silent") : I18nService.tr("Off")
            page: "notificationMode"
            run: () => { Notifications.mode = Notifications.mode === 0 ? 2 : 0 }
        },
        Toggle {
            type: "darkMode"; key: /*tr*/ "Dark theme"
            icon: "contrast"
            on: Config.options.appearance.background.darkmode
            status: !Config.options.nightMode.autoDark ? (on ? I18nService.tr("On") : I18nService.tr("Off"))
                : on ? I18nService.tr("Until %1").arg(NightTime.offAt) : I18nService.tr("From %1").arg(NightTime.onAt)
            run: () => Wallpapers.toggleDarkMode()
        },
        Toggle {
            type: "nightLight"; key: /*tr*/ "Night light"
            icon: "bedtime"
            on: Hyprsunset.active
            status: !Config.options.nightMode.autoLight ? (on ? I18nService.tr("On") : I18nService.tr("Off"))
                : on ? I18nService.tr("Until %1").arg(NightTime.offAt) : I18nService.tr("From %1").arg(NightTime.onAt)
            page: "nightLight"
            run: () => Hyprsunset.toggle()
        },
        Toggle {
            type: "caffeine"; key: /*tr*/ "Keep awake"
            icon: "coffee"
            on: Config.options.quickSettings.caffeineActive
            run: () => { Config.options.quickSettings.caffeineActive = !Config.options.quickSettings.caffeineActive }
        },
        Toggle {
            type: "screenSnip"; key: /*tr*/ "Screenshot"
            icon: "screenshot"
            status: ""
            closesPanel: true
            run: () => Screenshot.fullScreen(0)
        },
        Toggle {
            type: "screenRecord"; key: /*tr*/ "Screen record"
            icon: on ? "stop_circle" : "screen_record"; iconOff: "screen_record"
            on: ScreenRecord.active
            status: on ? I18nService.tr("Tap to save") : I18nService.tr("Start")
            closesPanel: !on
            run: () => { if (ScreenRecord.active) ScreenRecord.stop(); else RegionService.recordFullscreenWithSound(); }
        },

        // ── Not in the default list ──
        Toggle {
            type: "audioOutput"; key: /*tr*/ "Sound"
            icon: "volume_up"; iconOff: "volume_off"
            on: !Audio.muted
            status: Audio.muted ? I18nService.tr("Muted") : I18nService.tr("On")
            page: "audioOutput"
            run: () => Audio.toggleMute()
        },
        Toggle {
            type: "audioInput"; key: /*tr*/ "Microphone"
            icon: "mic"; iconOff: "mic_off"
            on: !Audio.microphoneMuted
            status: Audio.microphoneMuted ? I18nService.tr("Muted") : I18nService.tr("On")
            page: "audioInput"
            run: () => Audio.toggleMicMute()
        },
        Toggle {
            type: "powerProfile"; key: /*tr*/ "Power profile"
            icon: PowerProfileService.currentProfile === "performance" ? "local_fire_department"
                : PowerProfileService.currentProfile === "balanced" ? "balance" : "eco"
            on: PowerProfileService.currentProfile !== "daily"
            reason: PowerProfileService.useCustomProfile ? "" : PhoneControls.reason("saver")
            status: PowerProfileService.currentProfile === "performance" ? I18nService.tr("Performance")
                : PowerProfileService.currentProfile === "balanced" ? I18nService.tr("Balanced") : I18nService.tr("Power Saving")
            page: "powerProfile"
            run: () => PowerProfileService.cycle()
        },
        Toggle {
            type: "musicRecognition"; key: /*tr*/ "Identify music"
            icon: "music_note"
            on: SongRec.running
            status: on ? I18nService.tr("Listening...") : I18nService.tr("Start")
            run: () => SongRec.toggleRunning()
        },
        Toggle {
            type: "colorPicker"; key: /*tr*/ "Color Picker"
            icon: "colorize"
            status: ""
            closesPanel: true
            run: () => Quickshell.execDetached(["hyprpicker", "-a"])
        },
        Toggle {
            type: "gameMode"; key: /*tr*/ "Game Mode"
            icon: "gamepad"
            on: GameMode.active
            run: () => GameMode.toggle()
        },
        Toggle {
            type: "warp"; key: /*tr*/ "WARP VPN"
            icon: "cloud"; iconOff: "cloud_off"
            hidden: !Network.warpCLIInstalled
            on: Network.warpConnected
            run: () => Network.toggleWarp()
        },
        Toggle {
            type: "easyEffects"; key: /*tr*/ "EasyEffects"
            icon: "graphic_eq"
            hidden: !EasyEffects.available
            on: EasyEffects.active
            run: () => EasyEffects.toggle()
        }
    ]

    // ── The user's list ──
    readonly property var list: Tiles.copy(Config.options.quickSettings.toggles).filter(t => {
        const toggle = root.byType[t.type];
        return toggle && !toggle.hidden;
    })
    readonly property var unused: root.all.filter(t => !t.hidden && !root.list.some(l => l.type === t.type)).map(t => t.type)

    // Edits go to the saved list, which may hold types this version does not know:
    // those stay where they are.
    function save(list): void { Config.options.quickSettings.toggles = list; }
    function add(type: string): void { save(Tiles.add(Config.options.quickSettings.toggles, type)); }
    function remove(type: string): void { save(Tiles.remove(Config.options.quickSettings.toggles, type)); }
    function resize(type: string): void { save(Tiles.resize(Config.options.quickSettings.toggles, type)); }
    // before/at the place another tile has now
    function moveTo(type: string, target: string): void {
        const saved = Tiles.copy(Config.options.quickSettings.toggles);
        save(Tiles.move(saved, type, Tiles.indexOf(saved, target)));
    }
    function reset(): void { save(Tiles.copy(Tiles.PHONE_DEFAULT)); }

    // ── Older configs ──
    readonly property int savedVersion: Config.ready ? Config.options.quickSettings.layoutVersion : Tiles.LAYOUT_VERSION
    // later, not inside the change: migrate() writes the version it reacts to
    onSavedVersionChanged: Qt.callLater(root.migrate)
    Component.onCompleted: Qt.callLater(root.migrate)

    function migrate(): void {
        const qs = Config.options.quickSettings;
        if (!Config.ready || qs.layoutVersion >= Tiles.LAYOUT_VERSION) return;
        const before = Tiles.copy(qs.toggles);
        const after = Tiles.migrate(before);
        if (!Tiles.same(before, after)) {
            qs.togglesBefore = before;
            qs.toggles = after;
        }
        // CPU and memory graphs were on by default; Settings can bring them back
        qs.showPerformanceStats = false;
        qs.layoutVersion = Tiles.LAYOUT_VERSION;
    }
}
