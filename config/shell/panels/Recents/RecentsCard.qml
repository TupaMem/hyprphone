import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../core/functions/tasks.js" as Rules
import "../../services"
import "../../widgets"

/**
 * Hyprphone: one desktop as a card, all its windows where they stand on it. At scale 1 it
 * covers the real desktop exactly. The parent places it; `scale` is the card's own size.
 * Thrown up, a card with one app goes as a whole; of several, the window under the finger
 * goes and the others take its place.
 */
Item {
    id: root

    // the task (services/Tasks) and its windows (hyprctl clients)
    required property string task
    required property var windows
    // the screen's area below the status bar, in logical px
    required property real areaTop
    property real factor: 1
    property real titleOpacity: 0
    property bool wanted: true
    property bool live: true
    // it rests in Recents: windows glide to a new place instead of being there at once
    property bool settled: false

    // these windows were thrown away
    signal thrown(var addresses)
    readonly property alias whole: whole
    Throw {
        id: whole
        height: root.height
        onGone: root.thrown(root.windows.map(w => w.address))
    }
    // what a finger at this point throws, its own window first
    function grip(x: real, y: real): var {
        const hit = root.windowAt(x, y)?.address ?? "", all = Rules.together(root.windows, hit);
        if (all.length === root.windows.length) return [whole];
        const found = [];
        for (let i = 0; i < pictures.count; i++) {
            const p = pictures.itemAt(i);
            if (p && all.includes(p.modelData)) p.modelData === hit ? found.unshift(p.flight) : found.push(p.flight);
        }
        return found;
    }
    // the on-screen keyboard belongs to the window used last, and goes with it
    readonly property var typing: {
        for (let i = 0; i < pictures.count; i++) if (pictures.itemAt(i)?.modelData === root.main?.address) return pictures.itemAt(i).flight;
        return null;
    }

    component Move: NumberAnimation {
        duration: 380
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
    }

    // Hyprland's decoration.rounding in config/hypr/nandoroid/phone.lua
    readonly property real windowRounding: 22

    readonly property bool picturesReady: {
        for (let i = 0; i < pictures.count; i++)
            if (!(pictures.itemAt(i)?.hasContent)) return false;
        return pictures.count > 0;
    }
    // the window used last
    readonly property var main: [...root.windows].sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0] ?? null

    // the apps on the card, the one used last first
    readonly property var apps: [...new Set([root.main?.class, ...root.windows.map(w => w.class)])].filter(c => !!c)
    function appName(id: string): string {
        if (id === "org.quickshell") return I18nService.tr(root.windows.find(w => w.class === id)?.title ?? ""); // Settings, System Monitor
        return TaskbarApps.resolveEntry(id)?.name ?? root.windows.find(w => w.class === id)?.title ?? id;
    }

    readonly property string name: root.apps.slice(0, 2).map(root.appName).join(" + ")

    function windowAt(x: real, y: real): var {
        const wx = x / root.factor, wy = y / root.factor + root.areaTop;
        const hits = root.windows.filter(w => wx >= w.at[0] && wx < w.at[0] + w.size[0] && wy >= w.at[1] && wy < w.at[1] + w.size[1]);
        // floating windows are above tiled ones
        return hits.find(w => w.floating) ?? hits[0] ?? root.main;
    }

    transform: Translate { y: whole.value }

    Repeater {
        id: pictures
        // addresses, so that a card keeps its pictures when the window list is read again
        model: ScriptModel { values: root.windows.map(w => w.address) }

        WindowPicture {
            id: picture
            required property string modelData
            windowData: root.windows.find(w => w.address === modelData) ?? null
            visible: !!windowData
            // on the desktop, in logical px
            property real deskX: windowData?.at[0] ?? 0
            property real deskY: windowData?.at[1] ?? 0
            property real deskW: windowData?.size[0] ?? 0
            property real deskH: windowData?.size[1] ?? 0
            Behavior on deskX { enabled: root.settled; Move {} }
            Behavior on deskY { enabled: root.settled; Move {} }
            Behavior on deskW { enabled: root.settled; Move {} }
            Behavior on deskH { enabled: root.settled; Move {} }
            x: deskX * root.factor
            y: (deskY - root.areaTop) * root.factor
            z: flight.value !== 0 ? 2 : windowData?.floating ? 1 : 0
            width: deskW * root.factor
            height: deskH * root.factor
            transform: Translate { y: flight.value }
            opacity: flight.shown
            readonly property alias flight: flight
            Throw {
                id: flight
                height: picture.height
                solid: 0.4
                onGone: root.thrown([picture.modelData])
            }
            cornerRadius: root.windowRounding * root.factor
            wanted: root.wanted
            live: root.live
        }
    }

    RowLayout {
        anchors.bottom: parent.top
        anchors.bottomMargin: 10 * Appearance.effectiveScale
        anchors.horizontalCenter: parent.horizontalCenter
        opacity: root.titleOpacity
        visible: opacity > 0
        spacing: 8 * Appearance.effectiveScale

        Repeater {
            model: ScriptModel { values: root.apps.slice(0, 3) }
            Image {
                required property string modelData
                Layout.preferredWidth: 28 * Appearance.effectiveScale
                Layout.preferredHeight: 28 * Appearance.effectiveScale
                sourceSize: Qt.size(96, 96)
                mipmap: true
                asynchronous: true
                source: Quickshell.iconPath(AppSearch.guessIcon(modelData), "application-x-executable")
            }
        }
        StyledText {
            Layout.maximumWidth: root.width - 60 * Appearance.effectiveScale
            elide: Text.ElideRight
            text: root.name
            color: "white"
            font.pixelSize: Math.round(15 * Appearance.effectiveScale)
            font.weight: Font.Medium
        }
    }
}
