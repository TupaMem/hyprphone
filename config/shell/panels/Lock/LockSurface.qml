pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"
import "../../widgets/phone"
import "../Alarm"
import "../OSD"
import "../Session"
import "../StatusBar"

/**
 * The lock screen: clock, player and notifications; a swipe up (or a key) brings the PIN
 * pad, which follows the finger, a swipe down puts it away.
 */
FocusScope {
    id: root

    readonly property real s: Appearance.effectiveScale
    readonly property real side: 16 * s
    property bool entering: false
    // 0 the clock .. 1 the keys
    property real shown: swipe.dragging ? swipe.at : entering ? 1 : 0
    Behavior on shown { enabled: !swipe.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    function enter(): void {
        if (LockContext.openWithoutPassword) LockContext.submit();
        else root.entering = true;
    }

    // put away the keys: what was tapped is not wanted any more
    onEnteringChanged: {
        LockContext.entering = entering;
        if (!entering) LockContext.openAfter = 0;
    }

    focus: true
    Component.onCompleted: forceActiveFocus()
    // a keyboard plugged into the phone
    Keys.onPressed: event => {
        if (AlarmService.ringing) return;
        if (event.key === Qt.Key_Escape) { LockContext.clear(); root.entering = false; }
        else if (event.key === Qt.Key_Backspace) LockContext.backspace();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.entering ? LockContext.submit() : root.enter();
        else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32) { root.entering = true; LockContext.type(event.text); }
        else return;
        event.accepted = true;
    }

    // back to the clock when nothing happens
    Timer {
        interval: 30000
        running: root.entering && LockContext.currentText === "" && !LockContext.checking
        onTriggered: root.entering = false
    }

    Image {
        anchors.fill: parent
        source: Wallpapers.getWallpaperPath(Config.options.lock.useSeparateWallpaper && Config.options.lock.wallpaperPath !== "" ? "lockscreen" : "desktop")
        sourceSize: Qt.size(0, Math.round(height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
    }
    // white text has to read on any wallpaper
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.45) }
            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.25) }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.5) }
        }
    }
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.45 * root.shown }

    MouseArea {
        id: swipe
        anchors.fill: parent
        property real fromY: 0
        property bool dragging: false
        property real at: 0
        function under(mouse): Item { return root.shown > 0 ? null : notifications.under(mapToItem(notifications, mouse.x, mouse.y)); }
        onPressed: mouse => { fromY = mouse.y; notifications.held = under(mouse); }
        onPositionChanged: mouse => {
            const up = (fromY - mouse.y) / (root.height * 0.3);
            if (!dragging && Math.abs(fromY - mouse.y) < 12 * root.s) return;
            at = Math.max(0, Math.min(1, (root.entering ? 1 : 0) + up));
            dragging = true;
            notifications.held = null;
        }
        onReleased: mouse => {
            if (!dragging) {
                // a notification: the PIN, then its app
                const card = notifications.held;
                notifications.held = null;
                if (card && card === under(mouse)) {
                    LockContext.openAfter = card.opens;
                    root.enter();
                }
                return;
            }
            const open = root.entering ? at > 0.7 : at > 0.3;
            if (open && !root.entering) root.enter();
            else if (!open) root.entering = false;
            dragging = false;
        }
        onCanceled: { dragging = false; notifications.held = null; }
    }

    // The status bar is not above a session lock
    RowLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 18 * root.s; rightMargin: 18 * root.s }
        height: Appearance.sizes.statusBarHeightCurrent
        spacing: 6 * root.s
        MaterialSymbol { text: "lock"; iconSize: 17 * root.s; fill: 1; color: "white" }
        StyledText {
            opacity: root.shown
            text: DateTime.currentTime
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.Medium
            color: "white"
        }
        Item { Layout.fillWidth: true }
        MaterialSymbol { visible: Notifications.silent; text: "notifications_paused"; iconSize: 17 * root.s; fill: 1; color: "white" }
        NetworkIcon { overrideBackground: Network.materialSymbolBackground; overrideForeground: Network.materialSymbol; iconSize: 17 * root.s; color: "white" }
        StyledText {
            visible: MobileNetwork.registered && MobileNetwork.tech !== ""
            text: MobileNetwork.tech
            font.pixelSize: Appearance.font.pixelSize.smallest
            font.weight: Font.Medium
            color: "white"
        }
        MaterialSymbol { visible: MobileNetwork.available; text: MobileNetwork.materialSymbol; iconSize: 17 * root.s; fill: 1; color: "white" }
        BatteryIndicator { visible: Battery.available; color: "white" }
    }

    Item {
        id: rest
        anchors.fill: parent
        opacity: 1 - root.shown * 1.6
        visible: opacity > 0
        transform: Translate { y: -root.shown * 80 * root.s }

        ColumnLayout {
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: root.side; rightMargin: root.side; topMargin: 96 * root.s }
            spacing: 0

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: DateTime.currentTime
                font.pixelSize: 104 * root.s
                font.family: Appearance.font.family.lockscreenTimeFont
                font.weight: Font.Medium
                color: "white"
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: I18nService.dateLine(DateTime.clock.date, "dddd, d MMMM")
                font.pixelSize: Appearance.font.pixelSize.large
                font.family: Appearance.font.family.lockscreenDateFont
                color: "white"
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 36 * root.s
                visible: Config.options.lock.showMediaCard && MprisController.activePlayer !== null
                implicitHeight: 124 * root.s
                radius: Appearance.rounding.extraLarge
                color: Appearance.colors.colLayer3
                PhoneMedia { anchors.fill: parent }
            }
            LockNotifications {
                id: notifications
                Layout.fillWidth: true
                Layout.topMargin: 12 * root.s
            }
        }

        RowLayout {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24 * root.s; bottomMargin: 34 * root.s }
            LockButton {
                readonly property var light: QuickToggles.get("flashlight")
                symbol: light.on ? light.icon : light.iconOff
                lit: light.on
                opacity: light.available ? 1 : 0
                enabled: light.available
                onClicked: light.run()
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: LockContext.fingerprint ? I18nService.tr("Fingerprint, or swipe up") : I18nService.tr("Swipe up to unlock")
                color: Qt.rgba(1, 1, 1, 0.85)
            }
            LockButton {
                symbol: "power_settings_new"
                onClicked: GlobalStates.sessionOpen = true
            }
        }
    }

    LockEntry {
        anchors.fill: parent
        opacity: Math.max(0, root.shown * 1.6 - 0.6)
        visible: opacity > 0
        transform: Translate { y: (1 - root.shown) * 160 * root.s }
    }

    // Layers of the shell stay below the lock, so the power menu, a ringing alarm and the
    // volume come here
    Rectangle {
        anchors.fill: parent
        visible: GlobalStates.sessionOpen
        color: Qt.rgba(0, 0, 0, 0.5)
        MouseArea { anchors.fill: parent; onClicked: GlobalStates.sessionOpen = false }
        SessionContent {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: implicitHeight
            locked: true
            onClosed: GlobalStates.sessionOpen = false
        }
    }
    Loader {
        active: AlarmService.ringing
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 72 * root.s }
        sourceComponent: AlarmCard { isLockscreen: true; width: root.width - 2 * root.side }
        onLoaded: item.forceActiveFocus()
        onActiveChanged: if (!active) root.forceActiveFocus()
    }
    OsdCard { anchors.fill: parent }

    component LockButton: RippleButton {
        id: button
        property string symbol
        property bool lit: false
        implicitWidth: 56 * root.s
        implicitHeight: 56 * root.s
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus
        colBackground: lit ? "white" : Qt.rgba(0, 0, 0, 0.42)
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: button.symbol
                iconSize: 26 * root.s
                fill: button.lit ? 1 : 0
                color: button.lit ? "black" : "white"
            }
        }
    }
}
