pragma Singleton
import QtQuick
import Quickshell
import "../core"

/**
 * hyprphone: the card that shows a level while it changes (panels/OSD). Its state is here,
 * because the lock screen draws the card itself.
 */
Singleton {
    id: root

    property string indicator: "volume"
    property bool shown: false
    // all levels instead of the one
    property bool unfolded: false
    // a finger is on it: it stays
    property bool held: false

    // long enough to reach for the slider
    readonly property int stay: Config.ready && Config.options.osd?.timeout ? Config.options.osd.timeout : PhoneConfig.enabled ? 3000 : 2000

    function show(what: string): void {
        // a cable or a new level elsewhere does not take the card from under the finger
        if (root.shown && (root.held || root.unfolded) && what !== root.indicator) return;
        root.indicator = what;
        root.shown = true;
        root._wait();
    }
    // a slider on the screen moves the level itself: no card for that
    property double _quietUntil: 0
    function quiet(): void { root._quietUntil = Date.now() + 600; }
    function wanted(): bool { return Date.now() > root._quietUntil; }

    function hide(): void {
        root.shown = false;
        root.held = false;
        waiting.stop();
    }
    // folded only when it is out of sight
    onShownChanged: if (shown) unfolded = false
    onUnfoldedChanged: _wait()
    onHeldChanged: _wait()

    function _wait(): void {
        if (root.shown && !root.held) waiting.restart();
        else waiting.stop();
    }
    Timer {
        id: waiting
        interval: root.unfolded ? Math.max(6000, root.stay) : root.stay
        onTriggered: root.hide()
    }
}
