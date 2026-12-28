import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"
import "../../widgets/phone"

/**
 * Notifications: the date line, what is playing, the notifications grouped by app, and
 * the buttons at the bottom. The sheet is as high as the notifications need; from there
 * on they scroll. A notification is swiped away to either side.
 */
FocusScope {
    id: root
    signal closed()

    readonly property real s: Appearance.effectiveScale
    readonly property bool empty: Notifications.list.length === 0
    readonly property real side: 14 * s
    // the date line gives way to the one of the quick settings above
    property real headerShown: 1
    // and the player to the tile that is one
    property real playerShown: 1

    implicitHeight: top.implicitHeight + (empty ? nothing.height : list.contentHeight) + footer.height + 44 * s
    focus: true
    Keys.onEscapePressed: root.closed()

    Connections {
        target: GlobalStates
        function onNotificationCenterOpenChanged() { if (GlobalStates.notificationCenterOpen) root.forceActiveFocus(); }
    }

    ColumnLayout {
        id: top
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: root.side; rightMargin: root.side; topMargin: 8 * root.s }
        spacing: 12 * root.s

        SheetHeader {
            Layout.fillWidth: true
            Layout.leftMargin: 6 * root.s
            Layout.rightMargin: 6 * root.s
            showWeather: Config.options.weather.showInNotificationCenter
            Layout.preferredHeight: implicitHeight * root.headerShown
            opacity: root.headerShown
            visible: root.headerShown > 0
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 124 * root.s * root.playerShown
            opacity: root.playerShown
            clip: root.playerShown < 1
            visible: Config.options.media.showMediaCard && MprisController.activePlayer !== null && root.playerShown > 0
            radius: Appearance.rounding.extraLarge
            color: Appearance.colors.colLayer3
            PhoneMedia {
                anchors.fill: parent
                onOpenApp: { root.closed(); Functions.General.delayedAction(320, () => MprisController.raisePlayer()); }
            }
        }
    }

    NotificationListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: top.bottom; bottom: footer.top; leftMargin: root.side; rightMargin: root.side; topMargin: 12 * root.s; bottomMargin: 12 * root.s }
        clip: true
        interactive: contentHeight > height + 1
        opacity: clearing.running ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }

    Column {
        id: nothing
        visible: root.empty
        anchors { horizontalCenter: parent.horizontalCenter; top: top.bottom }
        topPadding: 36 * root.s
        bottomPadding: 28 * root.s
        spacing: 8 * root.s
        MaterialSymbol {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "notifications"
            iconSize: 40 * root.s
            color: Appearance.colors.colOutline
        }
        StyledText {
            text: I18nService.tr("No notifications")
            font.pixelSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colSubtext
        }
    }

    // the list fades first, then goes
    Timer { id: clearing; interval: 220; onTriggered: Notifications.discardAllNotifications() }

    RowLayout {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: root.side; rightMargin: root.side }
        spacing: 8 * root.s

        PhoneRoundButton {
            readonly property var dnd: QuickToggles.get("dnd")
            symbol: dnd.on ? dnd.icon : dnd.iconOff
            toggled: dnd.on
            onClicked: dnd.run()
        }
        PhoneRoundButton {
            symbol: "toggle_on"
            onClicked: GlobalStates.showQuickSettings()
        }
        Item { Layout.fillWidth: true }
        RippleButton {
            id: clear
            visible: !root.empty
            implicitWidth: clearText.implicitWidth + 40 * root.s
            implicitHeight: 48 * root.s
            buttonRadius: height / 2
            focusPolicy: Qt.NoFocus
            colBackground: Appearance.colors.colLayer3
            onClicked: clearing.restart()
            contentItem: Item {
                StyledText {
                    id: clearText
                    anchors.centerIn: parent
                    text: I18nService.tr("Clear all")
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer3
                }
            }
        }
    }
}
