import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../../widgets"

/**
 * Hyprphone: one desktop as a card, all its windows where they stand on it. At scale 1 it
 * covers the real desktop exactly. The parent places it; `scale` is the card's own size.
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

    // moved up by a finger that throws the card away
    readonly property real lift: fly.value
    property bool closing: false
    Spring { id: fly; damping: 0.8 }
    onLiftChanged: MotionLog.note("throw", lift)
    function hold(at: real): void {
        if (!fly.held) { root.closing = false; fly.grab(at, false); }
        fly.hold(at);
    }
    // let go at `speed` px per second: on out of sight, or back
    function letGo(speed: real, away: bool): void {
        fly.release(speed);
        root.closing = away;
        fly.response = away ? 0.6 : 0.36;
        fly.glideTo(away ? -root.height * 1.3 : 0);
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

    function windowAt(x: real, y: real): var {
        const wx = x / root.factor, wy = y / root.factor + root.areaTop;
        const hits = root.windows.filter(w => wx >= w.at[0] && wx < w.at[0] + w.size[0] && wy >= w.at[1] && wy < w.at[1] + w.size[1]);
        // floating windows are above tiled ones
        return hits.find(w => w.floating) ?? hits[0] ?? root.main;
    }

    transform: Translate { y: root.lift }
    opacity: 1 - Math.min(1, -root.lift / (root.height * 0.9))

    Repeater {
        id: pictures
        // addresses, so that a card keeps its pictures when the window list is read again
        model: ScriptModel { values: root.windows.map(w => w.address) }

        WindowPicture {
            required property string modelData
            windowData: root.windows.find(w => w.address === modelData) ?? null
            visible: !!windowData
            x: (windowData?.at[0] ?? 0) * root.factor
            y: ((windowData?.at[1] ?? 0) - root.areaTop) * root.factor
            z: windowData?.floating ? 1 : 0
            width: (windowData?.size[0] ?? 0) * root.factor
            height: (windowData?.size[1] ?? 0) * root.factor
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
            text: root.apps.slice(0, 2).map(root.appName).join(" + ")
            color: "white"
            font.pixelSize: Math.round(15 * Appearance.effectiveScale)
            font.weight: Font.Medium
        }
    }
}
