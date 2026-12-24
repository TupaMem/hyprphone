import "../core"
import "../core/functions/NotificationUtils.js" as NotificationUtils
import Qt5Compat.GraphicalEffects
import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Services.Notifications

/**
 * App icon component for notifications.
 * 100% Adapted from the 'ii' source port.
 */
MaterialShape { // App icon
    id: root
    property var appIcon: ""
    // empty when the theme has no such icon: a symbol stands in, not the "missing" picture
    readonly property string appIconSource: !appIcon ? ""
        : /^\/|:/.test(appIcon) ? Quickshell.iconPath(appIcon) : Quickshell.iconPath(appIcon, true)
    property var appName: ""
    property var summary: ""
    property var urgency: NotificationUrgency.Normal
    property bool isUrgent: urgency === NotificationUrgency.Critical
    property bool isRestart: false
    property var image: ""
    // Image source can be a transient file (e.g. hints images under /tmp) that
    // is already gone after a restart — fall back to the app icon instead.
    property bool brokenImage: false
    onImageChanged: brokenImage = false
    // notify-send -i names a theme icon as the image too; an unknown one loads without an error
    readonly property string imageIcon: /^image:\/\/icon\/([^?]*)/.exec(image)?.[1] ?? ""
    readonly property bool hasImage: image != "" && !brokenImage
        && (imageIcon === "" || imageIcon.startsWith("/") || Quickshell.iconPath(imageIcon, true) !== "")
    property real materialIconScale: 0.57
    property real appIconScale: 0.8
    property real smallAppIconScale: 0.49
    property real materialIconSize: implicitSize * materialIconScale
    property real appIconSize: implicitSize * appIconScale
    property real smallAppIconSize: implicitSize * smallAppIconScale

    implicitSize: 38 * Appearance.effectiveScale
    property list<var> urgentShapes: [
        MaterialShape.Shape.VerySunny,
        MaterialShape.Shape.SoftBurst,
    ]
    
    shape: isRestart ? MaterialShape.Shape.Squircle : (isUrgent ? urgentShapes[Math.floor(Math.random() * urgentShapes.length)] : MaterialShape.Shape.Circle)

    color: isRestart ? Appearance.colors.colWarning : (isUrgent ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer)
    
    Loader {
        id: materialSymbolLoader
        active: (root.appIconSource === "" || root.isRestart) && !root.hasImage
        anchors.fill: parent
        z: 10
        sourceComponent: MaterialSymbol {
            text: {
                if (root.isRestart) return "restart_alt";
                const nameIcon = NotificationUtils.findSuitableIconForApp(root.appName);
                if (nameIcon) return nameIcon;
                const defaultIcon = NotificationUtils.findSuitableMaterialSymbol("")
                const guessedIcon = NotificationUtils.findSuitableMaterialSymbol(root.summary)
                return (root.urgency == NotificationUrgency.Critical && guessedIcon === defaultIcon) ?
                    "priority_high" : guessedIcon
            }
            anchors.fill: parent
            color: isRestart ? Appearance.colors.colOnWarning : (isUrgent ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer)
            iconSize: root.materialIconSize
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
    
    Loader {
        id: appIconLoader
        active: !root.isRestart && !root.hasImage && root.appIconSource !== ""
        anchors.centerIn: parent
        sourceComponent: IconImage {
            id: appIconImage
            implicitSize: root.appIconSize
            asynchronous: true
            source: root.appIconSource
        }
    }
    
    Loader {
        id: notifImageLoader
        active: root.hasImage
        anchors.fill: parent
        sourceComponent: Item {
            anchors.fill: parent
            Image {
                id: notifImage
                anchors.fill: parent
                readonly property int size: parent.width

                source: root.image
                fillMode: Image.PreserveAspectCrop
                cache: false
                antialiasing: true
                asynchronous: true
                visible: false

                onStatusChanged: if (status === Image.Error) root.brokenImage = true

                width: size
                height: size
                sourceSize.width: size
                sourceSize.height: size
            }

            Rectangle {
                id: maskItem
                width: notifImage.size
                height: notifImage.size
                radius: Appearance.rounding.full
                visible: false
            }

            OpacityMask {
                anchors.fill: parent
                source: notifImage
                maskSource: maskItem
            }

            Loader {
                id: notifImageAppIconLoader
                active: root.appIconSource !== ""
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                sourceComponent: IconImage {
                    implicitSize: root.smallAppIconSize
                    asynchronous: true
                    source: root.appIconSource
                }
            }
        }
    }
}
