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
    // 0 folded to the first tiles, 1 all of it
    property real unfold: 1
    // how much higher it is unfolded
    readonly property real stretch: sheet.stretch + footer.height

    implicitHeight: sheet.implicitHeight + footer.height * unfold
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
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; bottomMargin: footer.height * root.unfold }
        contentHeight: sheet.height
        onContentHeightChanged: if (root.unfold < 1) contentY = 0
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        clip: interactive

        QsSheet {
            id: sheet
            width: flick.width
            height: implicitHeight
            editMode: root.editMode
            unfold: root.unfold
            onOpenPage: page => {
                // from the folded shade: a page needs the room
                if (GlobalStates.notificationCenterOpen) GlobalStates.showQuickSettings();
                root.page = page;
            }
            onCloseThen: action => root.closeThen(action)
        }
    }

    QsFooter {
        id: footer
        anchors { left: parent.left; right: parent.right; top: flick.bottom; leftMargin: 14 * Appearance.effectiveScale; rightMargin: 14 * Appearance.effectiveScale }
        opacity: root.unfold
        visible: opacity > 0
        editMode: root.editMode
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
    Component { id: soundPage; AudioPanel { isSink: true; panelTitle: /*tr*/ "Audio Output"; panelIcon: "volume_up" } }
    Component { id: microphonePage; AudioPanel { isSink: false; panelTitle: /*tr*/ "Audio Input"; panelIcon: "mic" } }
    Component { id: nightPage; NightModePanel {} }
    Component { id: powerPage; PowerProfilePanel { currentMode: PowerProfileService.currentProfile; onSetProfile: id => PowerProfileService.setProfile(id) } }
    Component { id: notificationPage; NotificationModePanel {} }
    Component { id: hotspotPage; HotspotPage {} }
}
