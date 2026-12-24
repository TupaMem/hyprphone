import QtQuick
import "../../../core"
import "../../../core/functions" as Functions
import "../../../services"
import ".."

/**
 * The quick settings panel: the scrolling part (QsSheet), the buttons below it, and the
 * pages that open over both (Wi-Fi, Bluetooth, sound...).
 */
Item {
    id: root
    signal closed()

    readonly property bool editMode: GlobalStates.quickSettingsEditMode
    property string page: ""

    implicitHeight: sheet.implicitHeight + footer.height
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

    // Scrolls only when it does not fit, as a long list in edit mode may not
    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: footer.top }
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
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14 * Appearance.effectiveScale; rightMargin: 14 * Appearance.effectiveScale }
        editMode: root.editMode
        onNotifications: GlobalStates.showNotifications()
        onSettings: root.closeThen(() => GlobalStates.activateSettings())
        onPower: root.closeThen(() => { GlobalStates.sessionOpen = true; })
    }

    // ── Pages ──
    readonly property var pages: ({
        wifi: wifiPage, bluetooth: bluetoothPage, audioOutput: soundPage, audioInput: microphonePage,
        nightLight: nightPage, powerProfile: powerPage, notificationMode: notificationPage, hotspot: hotspotPage
    })
    Loader {
        id: pageLoader
        anchors.fill: parent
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
