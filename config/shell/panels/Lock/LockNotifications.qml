pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"

/**
 * The newest notifications, one card per app. Settings say how much of them anyone who
 * picks up the phone may read: "full", "apps" (who, not what) or "none". The lock's own
 * swipe area is above and below them, so it asks here what a tap is on.
 */
ColumnLayout {
    id: root

    // down to the words at the bottom; a big clock leaves less of it
    property real room: Infinity
    readonly property int most: Math.max(1, Math.min(4, Math.floor((room - 44 * s) / (68 * s))))
    readonly property string show: Config.ready ? Config.options.lock.notifications : "none"
    readonly property var apps: show === "none" ? [] : Notifications.appNameList
    readonly property real s: Appearance.effectiveScale
    spacing: 6 * s

    property Item held: null // under the finger
    // for LockContext.openAfter
    function under(at: point): Item {
        const item = root.childAt(at.x, at.y);
        return item?.opens ? item : null;
    }

    Repeater {
        model: root.apps.slice(0, root.most)
        Rectangle {
            id: card
            required property string modelData
            readonly property var group: Notifications.groupsByAppName[modelData]
            readonly property var last: group ? group.notifications[group.notifications.length - 1] : null
            readonly property int count: group?.notifications.length ?? 0

            readonly property int opens: last?.notificationId ?? 0

            Layout.fillWidth: true
            implicitHeight: 62 * root.s
            radius: Appearance.rounding.large
            color: Qt.rgba(0, 0, 0, root.held === card ? 0.62 : 0.42)
            Behavior on color { ColorAnimation { duration: 90 } }

            RowLayout {
                anchors { fill: parent; leftMargin: 12 * root.s; rightMargin: 16 * root.s }
                spacing: 12 * root.s
                NotificationAppIcon {
                    appIcon: card.group?.appIcon ?? ""
                    appName: card.modelData
                    summary: root.show === "full" ? card.last?.summary ?? "" : ""
                    // a picture can be a face or a photo
                    image: root.show === "full" ? card.last?.image ?? "" : ""
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        text: root.show === "full" ? card.last?.summary ?? "" : card.modelData
                        font.weight: Font.Medium
                        color: "white"
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.show === "full" ? (card.last?.body ?? "").replace(/<[^>]*>/g, "").replace(/\n/g, " ") : I18nService.tr("New notification")
                        textFormat: Text.PlainText
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Qt.rgba(1, 1, 1, 0.75)
                        elide: Text.ElideRight
                    }
                }
                StyledText {
                    visible: card.count > 1
                    text: card.count
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Qt.rgba(1, 1, 1, 0.75)
                }
            }
        }
    }
    StyledText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        readonly property int opens: -1
        topPadding: 12 * root.s
        bottomPadding: 14 * root.s
        visible: root.apps.length > root.most
        text: I18nService.tr("%1 more").arg(root.apps.length - root.most)
        font.pixelSize: Appearance.font.pixelSize.small
        color: Qt.rgba(1, 1, 1, 0.75)
    }
}
