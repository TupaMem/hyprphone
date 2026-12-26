import QtQuick
import Quickshell
import Quickshell.Widgets
import "../../core"
import "../../core/functions/NotificationUtils.js" as NotificationUtils
import "../../services"
import "../../widgets"

/**
 * hyprphone: the icons of the apps with something new, beside the clock as on Android; a
 * dot stands for those that do not fit. They go when the shade is opened.
 */
Row {
    id: root
    property real room: 0 // px it may take
    property color color
    readonly property bool shown: Config.ready && Config.options.notifications.counterStyle !== "hidden" && Notifications.newApps.length > 0
    readonly property real size: 17 * Appearance.effectiveScale
    readonly property int fit: Math.max(1, Math.floor((room + spacing) / (size + spacing)))
    readonly property int most: Math.min(4, Notifications.newApps.length > fit ? fit - 1 : fit)

    visible: shown
    spacing: 5 * Appearance.effectiveScale

    Repeater {
        model: ScriptModel { values: root.shown ? Notifications.newApps.slice(0, root.most) : [] }
        Item {
            id: mark
            required property string modelData
            readonly property var last: Notifications.groupsByAppName[modelData]?.notifications.slice(-1)[0] ?? null
            // the app's own icon rather than one for this message
            readonly property string icon: last?.isRestartRequired ? "" : Notifications.entryOf(last)?.icon || Notifications.iconOf(last)
            readonly property string source: icon === "" ? "" : /^\/|:/.test(icon) ? Quickshell.iconPath(icon) : Quickshell.iconPath(icon, true)
            width: root.size
            height: root.size
            IconImage {
                anchors.fill: parent
                visible: mark.source !== ""
                source: mark.source
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: mark.source === ""
                text: mark.last?.isRestartRequired ? "restart_alt" : NotificationUtils.findSuitableIconForApp(mark.modelData) || NotificationUtils.findSuitableMaterialSymbol(mark.last?.summary ?? "")
                iconSize: root.size
                fill: 1
                color: root.color
            }
        }
    }
    Rectangle {
        visible: Notifications.newApps.length > root.most
        anchors.verticalCenter: parent.verticalCenter
        width: 4 * Appearance.effectiveScale
        height: width
        radius: width / 2
        color: root.color
    }
}
