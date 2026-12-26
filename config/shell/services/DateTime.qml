pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

/**
 * Provides current date and time using Quickshell's native C++ SystemClock
 * with declarative QML property bindings.
 */
Singleton {
    id: root

    property var clock: SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    readonly property date now: clock.date ?? new Date()
    readonly property int hours: (clock.date ?? new Date()).getHours()
    readonly property int minutes: (clock.date ?? new Date()).getMinutes()
    readonly property int seconds: (clock.date ?? new Date()).getSeconds()

    readonly property string currentDate: I18nService.dateLine(clock.date ?? new Date(), I18nService.tr(Config.dateFormat))

    readonly property string currentTime: {
        const h = root.hours
        const m = root.minutes
        const is24 = Config.ready && Config.options.time ? Config.options.time.timeStyle === "24H" : true

        if (is24) {
            return h.toString().padStart(2, "0") + ":" + m.toString().padStart(2, "0")
        } else {
            const upper = Config.ready && Config.options.time ? Config.options.time.timeStyle === "12H_PM" : true
            const ap = h >= 12 ? (upper ? "PM" : "pm") : (upper ? "AM" : "am")
            const h12 = h % 12 || 12
            return h12.toString().padStart(2, "0") + ":" + m.toString().padStart(2, "0") + " " + ap
        }
    }

    readonly property string time12h: {
        const h = root.hours
        const m = root.minutes
        const h12 = h % 12 || 12
        return h12.toString().padStart(2, "0") + ":" + m.toString().padStart(2, "0") + " " + (h >= 12 ? "pm" : "am")
    }

    // "2 d 3 h 5 min"; what is zero is left out
    function duration(seconds: real): string {
        const d = Math.floor(seconds / 86400), h = Math.floor(seconds % 86400 / 3600), m = Math.floor(seconds % 3600 / 60);
        const parts = [];
        if (d > 0) parts.push(I18nService.tr("%1 d").arg(d));
        if (h > 0) parts.push(I18nService.tr("%1 h").arg(h));
        if (m > 0 || parts.length === 0) parts.push(I18nService.tr("%1 min").arg(m));
        return parts.join(" ");
    }

    // When something came, for a list: "now", "5 min", "3 h", "yesterday", then the date
    function ago(timestamp: var): string {
        if (!timestamp) return "";
        const then = new Date(timestamp), now = new Date(), ms = now.getTime() - then.getTime();
        if (ms < 60000) return I18nService.tr("Now");
        if (then.toDateString() === now.toDateString())
            return ms < 3600000 ? I18nService.tr("%1 min").arg(Math.floor(ms / 60000)) : I18nService.tr("%1 h").arg(Math.floor(ms / 3600000));
        if (then.toDateString() === new Date(now.getTime() - 86400000).toDateString()) return I18nService.tr("Yesterday");
        return I18nService.date(then, I18nService.tr("MMMM d"));
    }

    // Uptime calculation from /proc/uptime
    property string uptime: duration(0)

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            fileUptime.reload()
            const text = fileUptime.text()
            const secs = Number(text.split(" ")[0] ?? 0)
            root.uptime = root.duration(secs);
        }
    }

    FileView {
        id: fileUptime
        path: "/proc/uptime"
    }
}
