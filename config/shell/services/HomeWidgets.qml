pragma Singleton

import QtQuick
import Quickshell
import "../core"
import "../core/functions/widgetGrid.js" as Grid
import "."

/**
 * hyprphone: the widgets there are for the home screen and what can be set about all of them
 * in the same way: shown or not, and the size. The home screen (panels/Background) and
 * Settings > Widgets both go through here.
 *
 * A new widget: its look in widgets/, its settings in Config.qml (showOnDesktop, desktopX,
 * desktopY, sizeMode), a line below.
 *   id     its name in Config's widgetZ, the order in which widgets lie on each other
 *   x, y   its usual place, -1: the middle of the screen
 *   sizes  in cells, wide x high; without it the widget is pulled to any size
 *   page   where its settings are: the page, and the title there
 */
Singleton {
    id: root

    readonly property var all: [
        { id: "clockWrapper", key: "clock", title: /*tr*/ "Clock", source: "NandoClock.qml", x: -1, y: -1, page: ["widgets", "Clock"] },
        { id: "atAGlanceWrapper", key: "atAGlance", title: /*tr*/ "At a Glance", source: "AtAGlance.qml", x: 64, y: 64, page: ["widgets", "At a Glance"] },
        { id: "mediaWidgetWrapper", key: "mediaWidget", title: /*tr*/ "Media Player", source: "DesktopMediaWidget.qml", x: -1, y: -1, sizes: ["2x2", "3x2"], page: ["widgets", "Media Player"] },
        { id: "systemMonitorWrapper", key: "systemMonitor", title: /*tr*/ "Resources", source: "DesktopSystemMonitorWidget.qml", x: 30, y: 300, sizes: ["3x1", "1x3"], page: ["widgets", "Resources"] },
        { id: "weatherWidgetWrapper", key: "weatherWidget", title: /*tr*/ "Weather", source: "DesktopWeatherWidget.qml", x: 30, y: 420, sizes: ["1x1", "2x1", "3x1"], page: ["weather", ""] },
        { id: "currencyWidgetWrapper", key: "currencyWidget", title: /*tr*/ "Currency Tracker", source: "DesktopCurrencyWidget.qml", x: 30, y: 540, sizes: ["1x1", "2x1"], page: ["widgets", "Currency Tracker"] },
        { id: "githubWidgetWrapper", key: "githubWidget", title: /*tr*/ "GitHub", source: "DesktopGithubWidget.qml", x: 30, y: 660, sizes: ["2x1", "2x2"], page: ["widgets", "GitHub"] }
    ]

    function config(w: var): var { return Config.options.appearance[w.key]; }
    function switchOf(w: var): string { return w.key === "atAGlance" ? "show" : "showOnDesktop"; }

    // the weather is asked for only when that is allowed
    function ready(w: var): bool { return w.key !== "weatherWidget" || Config.options.weather.enable; }
    function shown(w: var): bool { return Config.ready && root.ready(w) && root.config(w)[root.switchOf(w)]; }
    function show(w: var, on: bool): void { root.config(w)[root.switchOf(w)] = on; }

    // to its usual place, or the nearest free one: HomeWidget.qml hears it
    signal putBack(var w)
    function toUsualPlace(w: var): void {
        const c = root.config(w);
        for (const k of ["desktopX", "desktopY", "desktopCenterX", "desktopCenterY", "desktopRightX"]) if (c[k] !== undefined) c[k] = -1;
        root.putBack(w);
    }

    function size(w: var): string {
        if (!w.sizes) return "";
        return w.key === "systemMonitor" ? (root.config(w).vertical ? "1x3" : "3x1") : root.config(w).sizeMode;
    }
    function setSize(w: var, size: string): void {
        if (root.size(w) === size) return;
        if (w.key === "systemMonitor") root.config(w).vertical = size === "1x3";
        else root.config(w).sizeMode = size;
    }
    function box(size: string): var { return Grid.box(size, Appearance.effectiveScale); }

    // What makes a clock of each style bigger, from and to; the second line goes along
    readonly property var clockSizes: ({
        digital: { fontSize: [48, 200], dateFontSize: [12, 80] },
        analog: { size: [120, 480] },
        stacked: { fontSize: [32, 160], labelFontSize: [16, 84] },
        text: { fontSize: [14, 120], dateFontSize: [8, 60] },
        pill: { size: [60, 300] },
        code: { fontSize: [12, 48] },
        pixel: { size: [50, 200] }
    })
}
