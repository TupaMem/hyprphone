import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Qt.labs.folderlistmodel
import "../core"
import "../core/functions" as Functions
import "../services"


/**
 * DesktopContextMenu.qml
 * The menu of the empty home screen: wallpapers, widgets, settings.
 * Uses PanelWindow pattern for better focus and auto-close behavior.
 */
PanelWindow {
    id: root
    visible: false
    
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "nandoroid:desktop-context-menu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    
    property real targetX: 0
    property real targetY: 0
    property real _mouseX: 0
    property real _mouseY: 0
    
    property int currentAnimDuration: Appearance.animation.elementMoveEnter.duration
    property var currentAnimEasing: Appearance.animationCurves.expressiveDefaultSpatial
    
    color: "transparent"

    // Click outside to close
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: root.close()
    }

    // Wallpaper folder images
    FolderListModel {
        id: wallpaperFolder
        folder: {
            const wallPath = Config.options?.appearance?.background?.wallpaperPath ?? ""
            if (!wallPath || wallPath.length === 0) return ""
            const lastSlash = wallPath.lastIndexOf("/")
            return "file://" + wallPath.substring(0, lastSlash)
        }
        showDirs: false
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]
    }

    property int carouselExtraCount: 5
    property var randomWallpapers: {
        const current = Functions.FileUtils.trimFileProtocol(Config.options?.appearance?.background?.wallpaperPath ?? "")
        let all = []
        for (let i = 0; i < wallpaperFolder.count; i++) {
            const fp = Functions.FileUtils.trimFileProtocol(wallpaperFolder.get(i, "filePath").toString())
            if (fp !== current) all.push(fp)
        }
        for (let i = all.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            let temp = all[i];
            all[i] = all[j];
            all[j] = temp;
        }
        return all.slice(0, carouselExtraCount)
    }

    property var carouselModel: {
        const current = Functions.FileUtils.trimFileProtocol(Config.options?.appearance?.background?.wallpaperPath ?? "")
        if (!current || current.length === 0) return randomWallpapers
        return [current, ...randomWallpapers]
    }

    Rectangle {
        id: menuContainer
        x: root.targetX
        y: root.targetY
        implicitWidth: 348 * Appearance.effectiveScale
        implicitHeight: menuLayout.implicitHeight + (12 * Appearance.effectiveScale)
        
        radius: Appearance.rounding.normal
        color: "transparent"
        
        // Glassmorphism effect
        opacity: (root.visible && !root.isClosing) ? 0.98 : 0
        scale: (root.visible && !root.isClosing) ? 1 : 0.95
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.currentAnimDuration
                easing.bezierCurve: root.currentAnimEasing
            }
        }
        
        Behavior on scale {
            NumberAnimation {
                duration: root.currentAnimDuration
                easing.bezierCurve: root.currentAnimEasing
            }
        }

        // Prevent clicks on the menu from closing it
        MouseArea {
            anchors.fill: parent
            onPressed: (mouse) => mouse.accepted = true
        }

        ColumnLayout {
            id: menuLayout
            anchors.fill: parent
            anchors.margins: 6 * Appearance.effectiveScale
            spacing: 4 * Appearance.effectiveScale

            // --- Wallpaper carousel (same card as menu, ala upstream end4) ---
            Rectangle {
                id: carouselWrapper
                visible: !(Config.options?.appearance?.background?.liveWallpaperPath ?? "")
                Layout.fillWidth: true
                Layout.preferredHeight: 160 * Appearance.effectiveScale
                radius: Appearance.rounding.extraLarge
                color: Appearance.colors.colLayer0
                clip: true

                Carousel {
                    id: wallpaperCarousel
                    anchors.fill: parent
                    anchors.margins: 10 * Appearance.effectiveScale
                    model: root.carouselModel
                    isOpen: root.visible
                    showFooter: true
                    onWallpaperSelected: (path) => {
                        root._pendingWallpaper = path
                        root.close()
                    }
                    onOpenMoreWallpapers: {
                        GlobalStates.wallpaperSelectorOpen = true
                        root.close()
                    }
                }
            }

            MenuItem {
                menuText: I18nService.tr("Widgets")
                menuIcon: "widgets"
                onClicked: {
                    // nothing there to move: straight to the list
                    GlobalStates.widgetsEditing = true;
                    GlobalStates.widgetsAdding = !HomeWidgets.all.some(w => HomeWidgets.shown(w));
                    root.close()
                }
            }

            MenuItem {
                menuText: I18nService.tr("Display settings")
                menuIcon: "monitor"
                onClicked: {
                    SettingsPages.open("display", "");
                    root.close()
                }
            }

            MenuItem {
                menuText: I18nService.tr("Customize")
                menuIcon: "palette"
                onClicked: {
                    SettingsPages.open("customize", "");
                    root.close()
                }
            }
        }
    }

    // Helper component for menu items
    component MenuItem : SegmentedWrapper {
        id: itemRoot
        property string menuText: ""
        property string menuIcon: ""
        
        Layout.fillWidth: true
        Layout.preferredHeight: Appearance.sizes.contextMenuItemHeight + (12 * Appearance.effectiveScale)
        
        // Expose implicitWidth so the parent layout can calculate dynamic width correctly
        implicitWidth: contentButton.implicitWidth
        
        orientation: Qt.Vertical
        maxRadius: Appearance.rounding.normal
        smallRadius: Appearance.rounding.verysmall
        
        color: Appearance.colors.colLayer0
        hasShadow: true
        
        signal clicked()
        
        content: RippleButton {
            id: contentButton
            anchors.fill: parent
            
            buttonRadius: 0
            topLeftRadius: itemRoot.rTopLeft
            topRightRadius: itemRoot.rTopRight
            bottomLeftRadius: itemRoot.rBottomLeft
            bottomRightRadius: itemRoot.rBottomRight
            
            colBackground: "transparent"
            
            onClicked: itemRoot.clicked()
            
            // Define padding for the content
            leftPadding: 12 * Appearance.effectiveScale
            rightPadding: 12 * Appearance.effectiveScale
            
            // Explicitly calculate implicit width to ensure parent layout sizes correctly
            implicitWidth: leftPadding + rightPadding + contentRow.implicitWidth
            
            contentItem: RowLayout {
            id: contentRow
            spacing: 12 * Appearance.effectiveScale
            
            MaterialSymbol {
                text: itemRoot.menuIcon
                iconSize: Appearance.sizes.iconSize * 0.9
                color: Appearance.colors.colOnLayer0
            }
            
            StyledText {
                text: itemRoot.menuText
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
                Layout.fillWidth: true
            }
        }
    }
}

    // Animation state
    property bool isClosing: false
    property string _pendingWallpaper: ""

    Timer {
        id: hideTimer
        interval: Appearance.animation.elementMoveExit.duration + 50
        onTriggered: {
            if (root._pendingWallpaper) {
                Wallpapers.select(root._pendingWallpaper, Appearance.m3colors.darkmode)
                root._pendingWallpaper = ""
            }
            root.visible = false;
            root.isClosing = false;
            GlobalStates.desktopContextMenuOpen = false;
        }
    }

    function openAt(x, y) {
        root._mouseX = x
        root._mouseY = y
        hideTimer.stop();
        wallpaperCarousel.currentIndex = 0;
        
        // Ensure enter animation parameters
        root.currentAnimDuration = Appearance.animation.elementMoveEnter.duration;
        root.currentAnimEasing = Appearance.animationCurves.expressiveDefaultSpatial;
        
        // Target calculation
        const screenWidth = root.screen.width;
        const screenHeight = root.screen.height;
        const menuWidth = menuContainer.implicitWidth;
        const menuHeight = menuLayout.implicitHeight + (12 * Appearance.effectiveScale);
        
        // Constrain to screen
        root.targetX = Math.min(root._mouseX, screenWidth - menuWidth - 10 * Appearance.effectiveScale);
        if (root._mouseY + menuHeight > screenHeight - 10 * Appearance.effectiveScale) {
            root.targetY = root._mouseY - menuHeight;
        } else {
            root.targetY = root._mouseY;
        }
        root.targetY = Math.max(10 * Appearance.effectiveScale, root.targetY);
        
        root.isClosing = false;
        root.visible = true;
        GlobalStates.desktopContextMenuOpen = true;
    }

    // hyprphone: Back
    Connections {
        target: GlobalStates
        function onDesktopContextMenuOpenChanged() { if (!GlobalStates.desktopContextMenuOpen) root.close(); }
    }

    function close() {
        if (!root.visible || root.isClosing) return
        
        // Ensure exit animation parameters FIRST
        root.currentAnimDuration = Appearance.animation.elementMoveExit.duration;
        root.currentAnimEasing = Appearance.animationCurves.emphasizedAccel;
        
        // Trigger bindings to evaluate to 0
        root.isClosing = true;
        hideTimer.start();
    }

    signal menuClosed()
    onVisibleChanged: {
        if (!visible) {
            menuClosed();
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        active: root.visible
        windows: [root]
        onCleared: root.close()
    }
}
