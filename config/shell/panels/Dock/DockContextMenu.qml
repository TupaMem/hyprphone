import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"


/**
 * DockContextMenu.qml
 * What can be done with an app: the menu of its icon in the dock and in the drawer.
 * Optimized for stability with reordering buttons.
 */
PanelWindow {
    id: root
    visible: false
    
    anchors { top: true; bottom: true; left: true; right: true }
    
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nandoroid:dock-context-menu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    
    property var appToplevel: null
    property string appId: appToplevel ? appToplevel.appId : ""
    
    // hyprphone: the drawer has the same menu, without the places in the dock
    property bool inDock: false
    readonly property real solid: PhoneConfig.enabled ? 1 : 0.98
    readonly property bool isShell: TaskbarApps.isShell(appId)
    // a finger needs 48 px, and closed it has to be seen what a line does
    readonly property real rowHeight: (PhoneConfig.enabled ? 48 : 32) * Appearance.effectiveScale
    readonly property real rowIcon: (PhoneConfig.enabled ? 22 : 18) * Appearance.effectiveScale
    readonly property real rowPadding: (PhoneConfig.enabled ? 16 : 8) * Appearance.effectiveScale
    readonly property real rowText: PhoneConfig.enabled ? Appearance.font.pixelSize.normal : Appearance.font.pixelSize.small
    readonly property real menuWidth: PhoneConfig.enabled ? 260 * Appearance.effectiveScale : Appearance.sizes.contextMenuWidth

    readonly property bool isPinned: appId !== "" && TaskbarApps.pinVersion >= 0 && TaskbarApps.isPinned(appId)
    property int windowCount: (appToplevel && appToplevel.toplevels) ? appToplevel.toplevels.length : 0
    
    property bool isLauncher: false
    readonly property var desktopEntry: isLauncher ? null : (appId ? TaskbarApps.getDesktopEntry(appId) : null)

    property real targetX: 0
    property real targetY: 0
    property real _mouseX: 0
    property real _mouseY: 0

    color: "transparent"

    MouseArea { anchors.fill: parent; onPressed: root.close() }

    Rectangle {
        id: menuContainer
        x: root.targetX; y: root.targetY
        implicitWidth: root.menuWidth
        transformOrigin: !PhoneConfig.enabled ? Item.Center : root.above ? Item.Bottom : Item.Top
        implicitHeight: menuLayout.implicitHeight + 12 * Appearance.effectiveScale
        radius: PhoneConfig.enabled ? Appearance.rounding.large : Appearance.rounding.small
        color: PhoneConfig.enabled ? Appearance.m3colors.m3surfaceContainerHighest : Appearance.colors.colLayer0
        opacity: root.visible ? root.solid : 0
        scale: root.visible ? 1 : 0.95
        visible: opacity > 0

        Behavior on opacity { NumberAnimation { duration: root.isClosing ? Appearance.animation.elementMoveExit.duration : Appearance.animation.elementMoveEnter.duration; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: root.isClosing ? Appearance.animation.elementMoveExit.duration : Appearance.animation.elementMoveEnter.duration; easing.type: Easing.OutBack } }

        StyledRectangularShadow {
            target: menuContainer
            z: -1
        }

        MouseArea { anchors.fill: parent; onPressed: (mouse) => mouse.accepted = true }

        ColumnLayout {
            id: menuLayout
            anchors.fill: parent; anchors.margins: 4 * Appearance.effectiveScale; spacing: 1 * Appearance.effectiveScale

            // --- APP MODE ---
            ColumnLayout {
                visible: !root.isLauncher
                Layout.fillWidth: true; spacing: 1 * Appearance.effectiveScale
                
                // Reordering Row
                RowLayout {
                    visible: !PhoneConfig.enabled
                    Layout.fillWidth: true; Layout.margins: 0; spacing: 1 * Appearance.effectiveScale
                    
                    RippleButton {
                        Layout.fillWidth: true; Layout.preferredHeight: 24 * Appearance.effectiveScale
                        buttonRadius: Appearance.rounding.verysmall; colBackground: "transparent"
                        contentItem: Item {
                            anchors.fill: parent
                            MaterialSymbol { 
                                text: "arrow_back"; iconSize: 18 * Appearance.effectiveScale; color: Appearance.colors.colOnLayer0; 
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left; anchors.leftMargin: 16 * Appearance.effectiveScale
                            }
                        }
                        onClicked: TaskbarApps.moveApp(root.appId, -1)
                    }
                    
                    Rectangle { Layout.preferredWidth: Math.max(1, 1 * Appearance.effectiveScale); Layout.preferredHeight: 16 * Appearance.effectiveScale; color: Appearance.colors.colOutlineVariant; opacity: 0.1 }
                    
                    RippleButton {
                        Layout.fillWidth: true; Layout.preferredHeight: 24 * Appearance.effectiveScale
                        buttonRadius: Appearance.rounding.verysmall; colBackground: "transparent"
                        contentItem: Item {
                            anchors.fill: parent
                            MaterialSymbol { 
                                text: "arrow_forward"; iconSize: 18 * Appearance.effectiveScale; color: Appearance.colors.colOnLayer0; 
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right; anchors.rightMargin: 16 * Appearance.effectiveScale
                            }
                        }
                        onClicked: TaskbarApps.moveApp(root.appId, 1)
                    }
                }

                Divider { visible: !PhoneConfig.enabled }

                // Header
                RowLayout {
                    Layout.fillWidth: true; Layout.leftMargin: root.rowPadding; Layout.rightMargin: root.rowPadding - (infoButton.visible ? 8 * Appearance.effectiveScale : 0); Layout.topMargin: 4 * Appearance.effectiveScale; Layout.bottomMargin: 4 * Appearance.effectiveScale; spacing: root.rowPadding / (PhoneConfig.enabled ? 4 / 3 : 1)
                    Layout.minimumHeight: PhoneConfig.enabled ? root.rowHeight : 0
                    Item {
                        Layout.preferredWidth: PhoneConfig.enabled ? 28 * Appearance.effectiveScale : 20 * Appearance.effectiveScale; Layout.preferredHeight: Layout.preferredWidth
                        IconImage {
                            anchors.fill: parent
                            source: root.appId ? Quickshell.iconPath(AppSearch.guessIcon(root.appId), "application-x-executable") : ""
                        }
                    }
                    StyledText {
                        text: root.appName
                        font.pixelSize: root.rowText
                        font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer0
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    // hyprphone: Android keeps "App info" in the same corner
                    RippleButton {
                        id: infoButton
                        visible: PhoneConfig.enabled && root.desktopEntry !== null
                        implicitWidth: root.rowHeight; implicitHeight: root.rowHeight
                        buttonRadius: height / 2; colBackground: "transparent"
                        onClicked: { AppInfo.show(root.desktopEntry); root.close() }
                        contentItem: Item {
                            MaterialSymbol { anchors.centerIn: parent; text: "info"; iconSize: root.rowIcon; color: Appearance.colors.colOnLayer0 }
                        }
                    }
                }

                Divider {}

                // hyprphone: its place in the dock, for a thumb; stays open for more steps
                RowLayout {
                    visible: PhoneConfig.enabled && root.inDock
                    Layout.fillWidth: true; spacing: 0
                    StyledText {
                        text: I18nService.tr("Move"); font.pixelSize: root.rowText
                        color: Appearance.colors.colOnLayer0
                        Layout.fillWidth: true; Layout.leftMargin: root.rowPadding
                    }
                    MoveButton { step: -1; symbol: "arrow_back" }
                    MoveButton { step: 1; symbol: "arrow_forward" }
                }

                // Jump List
                Repeater {
                    model: (root.desktopEntry && root.desktopEntry.actions) ? root.desktopEntry.actions : []
                    delegate: MenuItem {
                        menuText: modelData.name; menuIcon: modelData.icon || "bolt"
                        isXdgIcon: modelData.icon !== undefined && modelData.icon !== ""
                        onClicked: { LauncherSearch.launchApp(root.desktopEntry, modelData); root.leave() }
                    }
                }

                MenuItem {
                    // hyprphone: a tap on the icon already opens an app that is not running
                    visible: root.appId !== "" && !root.isShell && (!root.desktopEntry || !root.desktopEntry.actions || root.desktopEntry.actions.length === 0)
                        && (!PhoneConfig.enabled || root.windowCount > 0)
                    menuText: I18nService.tr("New Window"); menuIcon: "add_box"
                    onClicked: { 
                        if (root.desktopEntry) LauncherSearch.launchApp(root.desktopEntry);
                        else Quickshell.execDetached([root.appId]);
                        root.leave();
                    }
                }

                Divider { visible: !PhoneConfig.enabled }

                MenuItem {
                    visible: !root.isShell
                    menuText: root.isPinned ? I18nService.tr("Unpin from Dock") : I18nService.tr("Pin to Dock")
                    menuIcon: root.isPinned ? "keep_off" : "keep"
                    onClicked: { TaskbarApps.togglePin(root.appId); root.close() }
                }

                Divider { visible: root.windowCount > 0 }

                MenuItem {
                    visible: root.windowCount > 0
                    menuText: root.windowCount > 1 ? I18nService.tr("Close All Windows") : I18nService.tr("Close Window"); menuIcon: "close"
                    onClicked: { TaskbarApps.closeWindows(root.appToplevel); root.close() }
                }

                MenuItem {
                    visible: root.windowCount > 0 && !root.isShell
                    menuText: I18nService.tr("Force Close"); menuIcon: "gavel"
                    onClicked: { TaskbarApps.forceStop(root.appId); root.close() }
                }
            }

            // --- LAUNCHER MODE ---
            ColumnLayout {
                visible: root.isLauncher
                Layout.fillWidth: true; spacing: 1 * Appearance.effectiveScale
                MenuItem {
                    menuText: I18nService.tr("Restart Shell"); menuIcon: "refresh"
                    onClicked: { Quickshell.execDetached([Directories.home.replace("file://", "") + "/.config/quickshell/nandoroid/scripts/restartshell.sh"]); root.close() }
                }
                MenuItem {
                    menuText: I18nService.tr("Restart Fix"); menuIcon: "build"
                    onClicked: { Quickshell.execDetached([Directories.home.replace("file://", "") + "/.config/quickshell/nandoroid/scripts/restart_fix.sh"]); root.close() }
                }
                MenuItem {
                    menuText: I18nService.tr("Settings"); menuIcon: "settings"
                    onClicked: { GlobalStates.activateSettings(); root.close() }
                }
                MenuItem {
                    menuText: I18nService.tr("System Monitor"); menuIcon: "monitoring"
                    onClicked: { GlobalStates.activateSystemMonitor(); root.close() }
                }
                Divider {}
                // hyprphone: nothing here restarts the phone by one tap
                MenuItem { visible: PhoneConfig.enabled; menuText: I18nService.tr("Power menu"); menuIcon: "power_settings_new"; onClicked: { GlobalStates.sessionOpen = true; root.close() } }
                MenuItem { visible: !PhoneConfig.enabled; menuText: I18nService.tr("Lock Session"); menuIcon: "lock"; onClicked: { Session.lock(); root.close() } }
                MenuItem { visible: !PhoneConfig.enabled; menuText: I18nService.tr("Logout"); menuIcon: "logout"; onClicked: { Session.logout(); root.close() } }
                MenuItem { visible: !PhoneConfig.enabled; menuText: I18nService.tr("Reboot"); menuIcon: "restart_alt"; onClicked: { Session.reboot(); root.close() } }
                MenuItem { visible: !PhoneConfig.enabled; menuText: I18nService.tr("Power Off"); menuIcon: "power_settings_new"; onClicked: { Session.poweroff(); root.close() } }
            }
        }
    }

    readonly property string appName: isShell ? (appToplevel.toplevels[0]?.title ?? "") : desktopEntry ? desktopEntry.name
        : appId ? appId.charAt(0).toUpperCase() + appId.slice(1) : I18nService.tr("Application")

    component Divider: Rectangle {
        Layout.fillWidth: true; Layout.preferredHeight: Math.max(1, 1 * Appearance.effectiveScale); Layout.margins: 4 * Appearance.effectiveScale
        color: Appearance.colors.colOutlineVariant; opacity: 0.1
    }

    component MoveButton: RippleButton {
        id: mover
        required property int step
        required property string symbol
        implicitWidth: 64 * Appearance.effectiveScale; implicitHeight: root.rowHeight
        buttonRadius: height / 2; colBackground: "transparent"
        enabled: root.visible && TaskbarApps.apps.length > 0 && TaskbarApps.canMove(root.appId, step)
        onClicked: TaskbarApps.moveApp(root.appId, step)
        contentItem: Item {
            MaterialSymbol { anchors.centerIn: parent; text: mover.symbol; iconSize: 24 * Appearance.effectiveScale; color: Appearance.colors.colOnLayer0 }
        }
    }

    component MenuItem : RippleButton {
        id: itemRoot
        property string menuText: ""; property string menuIcon: ""
        property bool isXdgIcon: false
        Layout.fillWidth: true; Layout.preferredHeight: root.rowHeight
        buttonRadius: Appearance.rounding.verysmall; colBackground: "transparent"
        contentItem: RowLayout {
            anchors.fill: parent; anchors.leftMargin: root.rowPadding; anchors.rightMargin: root.rowPadding; spacing: root.rowPadding
            Item {
                Layout.preferredWidth: root.rowIcon; Layout.preferredHeight: root.rowIcon
                MaterialSymbol {
                    anchors.fill: parent
                    visible: !itemRoot.isXdgIcon
                    text: itemRoot.menuIcon; iconSize: root.rowIcon
                    fill: (itemRoot.menuIcon === "power_settings_new" || itemRoot.menuIcon === "logout" || itemRoot.menuIcon === "restart_alt") ? 1 : 0
                    color: (itemRoot.menuIcon === "close" || itemRoot.menuIcon === "gavel" || itemRoot.menuIcon === "power_settings_new" || itemRoot.menuIcon === "logout" || itemRoot.menuIcon === "restart_alt") ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                }
                IconImage {
                    anchors.fill: parent
                    visible: itemRoot.isXdgIcon
                    source: itemRoot.isXdgIcon ? (Quickshell.iconPath(itemRoot.menuIcon, "application-x-executable") || "") : ""
                }
            }
            StyledText {
                text: itemRoot.menuText; font.pixelSize: root.rowText; elide: Text.ElideRight
                color: (itemRoot.menuIcon === "close" || itemRoot.menuIcon === "gavel" || itemRoot.menuIcon === "power_settings_new" || itemRoot.menuIcon === "logout" || itemRoot.menuIcon === "restart_alt") ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                Layout.fillWidth: true
            }
        }
    }

    property bool isClosing: false
    Timer {
        id: hideTimer; interval: Appearance.animation.elementMoveExit.duration
        onTriggered: { root.visible = false; root.isClosing = false; GlobalStates.dockMenuOpen = false }
    }

    function openAt(mouseX, mouseY, appData = null) {
        hideTimer.stop();
        isClosing = false;
        appToplevel = appData;
        isLauncher = (appData === null);
        root._mouseX = mouseX; root._mouseY = mouseY;
        root.visible = true;
        GlobalStates.dockMenuOpen = true;
        
        Qt.callLater(() => {
            if (!root.visible) return;
            menuContainer.opacity = root.solid; menuContainer.scale = 1;
            if (PhoneConfig.enabled && appData) return; // openFor has placed it
            const screenWidth = root.screen.width;
            const screenHeight = root.screen.height;
            const menuWidth = Appearance.sizes.contextMenuWidth;
            const menuHeight = menuLayout.implicitHeight + 12 * Appearance.effectiveScale;
            root.targetX = Math.min(root._mouseX, screenWidth - menuWidth - 10 * Appearance.effectiveScale);
            if (root._mouseY + menuHeight > screenHeight - 10 * Appearance.effectiveScale) root.targetY = root._mouseY - menuHeight;
            else root.targetY = root._mouseY;
            root.targetY = Math.max(10 * Appearance.effectiveScale, root.targetY);
        });
    }

    // hyprphone: beside the icon it belongs to: above it in the lower half of the screen,
    // below it in the upper, and never past the edges
    property bool above: false
    function openFor(icon: rect, appData: var): void {
        root.openAt(0, 0, appData);
        const gap = 8 * Appearance.effectiveScale;
        root.above = icon.y > root.screen.height / 2;
        root.targetX = Qt.binding(() => Math.max(gap, Math.min(icon.x + icon.width / 2 - root.menuWidth / 2, root.screen.width - root.menuWidth - gap)));
        // the height is known once the rows are there, and changes when a window closes
        root.targetY = Qt.binding(() => root.above ? icon.y - menuContainer.height - gap : icon.y + icon.height + gap);
    }
    // something was started: the drawer goes too
    function leave(): void {
        root.close();
        GlobalStates.launcherOpen = false;
    }

    // hyprphone: Back
    Connections {
        target: GlobalStates
        function onDockMenuOpenChanged() { if (!GlobalStates.dockMenuOpen) root.close(); }
    }

    function close() {
        if (!visible || isClosing) return;
        isClosing = true;
        menuContainer.opacity = 0; menuContainer.scale = 0.95;
        hideTimer.restart();
    }

    HyprlandFocusGrab {
        active: root.visible && !root.isClosing
        windows: [root]
        onCleared: root.close()
    }
}
