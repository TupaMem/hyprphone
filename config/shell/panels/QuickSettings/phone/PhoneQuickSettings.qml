import QtQuick
import "../../../core"
import "../../../core/functions" as Functions
import "../../../services"
import ".."

/**
 * The quick settings panel: a sheet from the top with QsSheet on it, and the pages that
 * open over it (Wi-Fi, Bluetooth, sound...).
 */
Item {
    id: root
    signal closed()

    // height of the screen, and of the status bar that stays visible above
    property real screenHeight: 0
    property real barHeight: 0
    readonly property bool editMode: GlobalStates.quickSettingsEditMode
    property string page: ""

    implicitHeight: Math.min(screenHeight, barHeight + sheet.implicitHeight + footer.height + handle.height)
    focus: true

    function close() { root.closed(); }
    function closeThen(action) {
        root.close();
        Functions.General.delayedAction(320, action);
    }

    Keys.onEscapePressed: root.page !== "" ? root.page = "" : root.editMode ? GlobalStates.quickSettingsEditMode = false : root.close()

    Connections {
        target: GlobalStates
        function onQuickSettingsOpenChanged() {
            if (GlobalStates.quickSettingsOpen) root.forceActiveFocus();
            else root.page = "";
        }
    }
    Connections {
        target: PhoneControls
        function onFailed(name, message) { SnackbarService.show(message !== "" ? message : I18nService.tr("That did not work")); }
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colLayer0
        bottomLeftRadius: PhoneConfig.sheetCornerRadius * Appearance.effectiveScale
        bottomRightRadius: bottomLeftRadius
        // a tap between the tiles does nothing, rather than reach the scrim and close
        MouseArea { anchors.fill: parent }
    }

    // Scrolls only when it does not fit, as a long list in edit mode may not
    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: root.barHeight; bottom: footer.top }
        contentHeight: sheet.height
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        clip: interactive

        QsSheet {
            id: sheet
            width: flick.width
            height: implicitHeight
            editMode: root.editMode
            onOpenPage: page => root.page = page
            onCloseThen: action => root.closeThen(action)
        }
    }

    QsFooter {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: handle.top; leftMargin: 14 * Appearance.effectiveScale; rightMargin: 14 * Appearance.effectiveScale }
        editMode: root.editMode
        onSettings: root.closeThen(() => GlobalStates.activateSettings())
        onPower: root.closeThen(() => { GlobalStates.sessionOpen = true; })
    }

    // Swipe up here to put the panel away
    Item {
        id: handle
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 22 * Appearance.effectiveScale
        Rectangle {
            anchors.centerIn: parent
            width: 40 * Appearance.effectiveScale
            height: 4 * Appearance.effectiveScale
            radius: height / 2
            color: Appearance.colors.colOutlineVariant
        }
        MouseArea {
            anchors.fill: parent
            anchors.topMargin: -12 * Appearance.effectiveScale
            preventStealing: true
            property real fromY: 0
            onPressed: mouse => fromY = mapToItem(null, 0, mouse.y).y
            onPositionChanged: mouse => { if (pressed && fromY - mapToItem(null, 0, mouse.y).y > 40 * Appearance.effectiveScale) root.close(); }
            onClicked: root.close()
        }
    }

    // ── Pages ──
    readonly property var pages: ({
        wifi: wifiPage, bluetooth: bluetoothPage, audioOutput: soundPage, audioInput: microphonePage,
        nightLight: nightPage, powerProfile: powerPage, notificationMode: notificationPage, hotspot: hotspotPage
    })
    Loader {
        id: pageLoader
        anchors.fill: parent
        anchors.topMargin: root.barHeight
        active: root.page !== ""
        sourceComponent: root.pages[root.page] ?? null
        onActiveChanged: if (!active) root.forceActiveFocus()
        Connections {
            target: pageLoader.item
            function onDismiss() { root.page = ""; }
        }
    }
    Component { id: wifiPage; WifiPanel {} }
    Component { id: bluetoothPage; BluetoothPanel {} }
    Component { id: soundPage; AudioPanel { isSink: true; panelTitle: "Audio Output"; panelIcon: "volume_up" } }
    Component { id: microphonePage; AudioPanel { isSink: false; panelTitle: "Audio Input"; panelIcon: "mic" } }
    Component { id: nightPage; NightModePanel {} }
    Component { id: powerPage; PowerProfilePanel { currentMode: PowerProfileService.currentProfile; onSetProfile: id => PowerProfileService.setProfile(id) } }
    Component { id: notificationPage; NotificationModePanel {} }
    Component { id: hotspotPage; HotspotPage {} }
}
