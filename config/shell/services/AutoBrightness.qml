pragma Singleton
import QtQuick
import Quickshell
import "../core"
import "../core/functions/autoBrightness.js" as Auto

/**
 * Brightness by the light around. The slider goes on working: what is chosen there holds until
 * the light is another one, and moves the whole curve from then on (screen.autoBias).
 *
 * The level goes to hyprphone-screen, which gets there slowly, gives way to a finger on the
 * slider, and never lights a screen that is dark or changes one that is dimmed. Colours (the
 * night light) are not touched.
 */
Singleton {
    id: root

    readonly property bool wanted: PhoneConfig.enabled && Config.ready && Config.options.screen.autoBrightness
    readonly property real bias: Config.ready ? Config.options.screen.autoBias : 0

    property var _light: Auto.start()
    property real _sent: -1
    function _forget(): void { root._light = Auto.start(); root._sent = -1; settle.stop(); after.stop(); }
    onWantedChanged: root._forget()

    function _plan(): void {
        const ms = Auto.wait(root._light, Date.now());
        if (ms < 0) settle.stop();
        else { settle.interval = ms; settle.restart(); }
    }
    function _apply(): void {
        const level = Auto.level(root._light.ambient, root.bias);
        if (root._sent > 0 && Math.abs(level / root._sent - 1) < 0.03) return;
        root._sent = level;
        Quickshell.execDetached([ScreenPower.screen, "level", level.toFixed(4)]);
        after.restart();
    }

    Binding { target: Sensors; property: "wantLight"; value: root.wanted }
    Connections {
        target: Sensors
        enabled: root.wanted
        function onLight(lux: real): void {
            if (Auto.reading(root._light, lux, Date.now())) root._apply();
            root._plan();
        }
    }
    Timer { id: settle; onTriggered: { if (Auto.settle(root._light, Date.now())) root._apply(); root._plan(); } }
    Timer { id: after; interval: 1300; onTriggered: Brightness.refresh() } // the slider shows where it went

    // the light after the dark may be any
    Connections {
        target: ScreenPower
        function onLitChanged(): void { root._forget(); }
    }

    // A finger on the slider: many levels, the last one counts
    Connections {
        target: Brightness
        enabled: root.wanted
        function onChosen(level: real): void {
            settle.stop();
            after.stop();
            Auto.hold(root._light, Date.now());
            root._sent = level;
            learn.restart();
        }
    }
    Timer {
        id: learn
        interval: 800
        onTriggered: if (root._light.ambient >= 0) Config.options.screen.autoBias = Auto.biasFor(root._light.ambient, root._sent)
    }
}
