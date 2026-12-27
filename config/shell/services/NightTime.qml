pragma Singleton

import QtQuick
import "../core"
import "../core/functions/night.js" as Night

/**
 * hyprphone: when it is night, and what turns on and off with it: the night light and the
 * dark theme. Night is from sunset to sunrise where the weather knows the place, or between
 * two times of the clock.
 *
 * What is switched by hand, from wherever, stays that way until the next change of the
 * night. The time of the hand is kept in the config, so a restart or a long sleep in between
 * changes nothing: what was missed is made up for, what was chosen is not undone.
 */
QtObject {
    id: root

    readonly property var options: Config.options.nightMode
    readonly property bool bySun: options.hours === "sun"
    readonly property bool placeKnown: Weather.place !== null
    readonly property var _hours: ({ kind: options.hours, from: options.from, to: options.to })

    // the clock ticks on after a suspend, so the first minute awake puts all right
    readonly property int _minute: DateTime.minutes
    property double now: Date.now()
    on_MinuteChanged: { root.now = Date.now(); root.settle(); }

    // core/functions/night.js, look()
    readonly property var night: Night.look(root.now, root._hours, Weather.place)
    readonly property string from: root.clock(night.from)
    readonly property string to: root.clock(night.to)
    // "07:10", for the settings and the tile: when it changes by itself
    readonly property string onAt: root.clock(night.onAt)
    readonly property string offAt: root.clock(night.offAt)

    // how much of the night light there is to be now, 0 to 1
    readonly property real strength: options.autoLight ? Night.strength(root.now, root.night, options.lightHandAt) : 1

    function clock(ms: real): string { const d = new Date(ms); return DateTime.clockText(d.getHours(), d.getMinutes()); }

    // ── What follows the night ──
    property bool _busy: true // it is us or the start, not a hand
    readonly property bool lightOn: Hyprsunset.active
    readonly property bool dark: Config.options.appearance.background.darkmode
    onLightOnChanged: if (!_busy) options.lightHandAt = Date.now()
    onDarkChanged: if (!_busy) options.darkHandAt = Date.now()

    function settle(): void {
        if (!root._started) return;
        root._busy = true;
        if (options.autoLight && Night.follows(night, options.lightHandAt) && root.lightOn !== night.inside) Hyprsunset.toggle(night.inside);
        if (options.autoDark && Night.follows(night, options.darkHandAt) && root.dark !== night.inside) Wallpapers.toggleDarkMode();
        root._busy = false;
    }

    // Newly asked to follow, or the night itself has changed: at once, whatever was before
    function _anew(): void {
        if (!Config.ready) return;
        root.now = Date.now();
        options.lightHandAt = 0;
        options.darkHandAt = 0;
        Qt.callLater(root.settle);
    }
    function followLight(on: bool): void { options.autoLight = on; if (on) { options.lightHandAt = 0; root.settle(); } }
    function followDark(on: bool): void { options.autoDark = on; if (on) { options.darkHandAt = 0; root.settle(); } }
    function setHours(kind: string): void { options.hours = kind; root._anew(); }
    function setFrom(time: string): void { options.from = time; root._anew(); }
    function setTo(time: string): void { options.to = time; root._anew(); }

    property bool _started: false
    function _start(): void {
        if (!Config.ready || root._started) return;
        root._started = true;
        root.settle();
    }
    readonly property bool _ready: Config.ready
    on_ReadyChanged: Qt.callLater(root._start)
    Component.onCompleted: Qt.callLater(root._start)
    onPlaceKnownChanged: Qt.callLater(root.settle)
}
