pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

/**
 * The phone's sensors, from net.hadess.SensorProxy (Eidolon's docs/SENSORS.md) through its
 * monitor-sensor. One is on only while something here wants it: that program claims it, and
 * lets go of it by ending. It waits for the service by itself, also after a restart.
 */
Singleton {
    id: root

    // set by who uses them (Binding), so that nothing here depends on them
    property bool wantAccel: false
    property bool wantLight: false
    property bool wantNear: false

    signal orientation(string way)   // normal, left-up, right-up, bottom-up: the edge that is up
    signal light(real lux)
    signal near(bool yes)

    Watch {
        what: "accel"
        wanted: root.wantAccel && ScreenPower.lit
        reading: /orientation(?: changed)?: ([a-z-]+)/
        onRead: value => root.orientation(value)
    }
    Watch {
        what: "light"
        wanted: root.wantLight && ScreenPower.lit
        reading: /(?:Light changed|\(value): ([0-9.]+)/
        onRead: value => root.light(parseFloat(value))
    }
    Watch {
        what: "proximity"
        wanted: root.wantNear   // also in the dark: it is what lights the screen
        reading: /(?:Proximity value changed|\(near): ([01])/
        onRead: value => root.near(value === "1")
    }

    component Watch: Scope {
        id: watch
        required property string what
        required property bool wanted
        required property var reading
        signal read(string value)

        onWantedChanged: { again.stop(); proc.running = wanted; }
        Component.onCompleted: proc.running = wanted
        Process {
            id: proc
            environment: ({ LC_ALL: "C" }) // a point in the numbers, whatever the language
            command: ["sh", "-c", `command -v monitor-sensor >/dev/null || exit 3; exec monitor-sensor --${watch.what}`]
            stdout: SplitParser {
                onRead: line => {
                    const m = line.match(watch.reading);
                    if (m && watch.wanted) watch.read(m[1]);
                }
            }
            // refused or without an answer; not installed (3) stays so
            onExited: exitCode => { if (watch.wanted && exitCode !== 3) again.restart(); }
        }
        Timer { id: again; interval: 30000; onTriggered: proc.running = watch.wanted }
    }
}
