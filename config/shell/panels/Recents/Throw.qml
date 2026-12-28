import QtQuick
import "../../services"
import "../../widgets"

/**
 * Hyprphone: a card, or one window on it, moved up by a finger that throws it away.
 */
Spring {
    id: root

    // of what is thrown: past it, it is out of sight
    required property real height
    property bool closing: false
    signal gone()

    // it fades on its way; not before this part of it, over another window it would be a mess
    property real solid: 0
    readonly property real shown: 1 - Math.max(0, Math.min(1, (-value / height - solid) / (0.9 - solid)))

    damping: 0.8
    function pull(at: real): void {
        if (!held) { closing = false; grab(at, false); }
        hold(at);
    }
    // let go at `speed` px per second: on out of sight, or back
    function letGo(speed: real, away: bool): void {
        release(speed);
        closing = away;
        response = away ? 0.6 : 0.36;
        glideTo(away ? -height * 1.3 : 0);
    }

    property bool sent: false
    onValueChanged: {
        MotionLog.note("throw", value);
        if (closing && !sent && value < -height) { sent = true; gone(); }
    }
    // an app that asks before it closes keeps its window
    property Timer asks: Timer {
        running: root.sent
        interval: 1500
        onTriggered: { root.sent = false; root.letGo(0, false); }
    }
}
