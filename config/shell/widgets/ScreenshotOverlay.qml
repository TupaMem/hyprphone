import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "."
import "../core"
import "../core/functions" as Functions
import "../services"

/**
 * The preview after a screenshot: the picture (a tap opens it in the gallery) and what can
 * be done with it. A swipe sideways puts it away; clicks beside it pass through.
 */
PanelWindow {
    id: root

    required property var targetScreen
    screen: targetScreen

    property string imagePath: ""
    property string displayPath: "" 
    // long enough to look at it and reach for a button
    readonly property int stay: PhoneConfig.enabled ? 8000 : 5000

    anchors {
        left: true
        bottom: true
    }

    implicitWidth: 450 * Appearance.effectiveScale
    implicitHeight: 550 * Appearance.effectiveScale + bottomInset
    // hyprphone: above the dock and the on-screen keyboard. It makes room for a dock that
    // comes back, but does not drop under the finger when the dock goes.
    property real bottomInset: 0
    readonly property real taken: Math.max(GlobalStates.dockInset, OnScreenKeyboard.height)
    onTakenChanged: if (visible) bottomInset = Math.max(bottomInset, taken)

    color: "transparent"
    visible: imagePath !== "" && !Screenshot.taking
    onVisibleChanged: GlobalStates.screenshotPreview = visible

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    // Fix: Mask ensures clicks pass through transparent areas
    mask: Region {
        item: swipeWrapper
    }

    onImagePathChanged: {
        if (imagePath !== "") {
            displayPath = "file://" + imagePath + "?" + new Date().getTime();
            bottomInset = taken;
            hideTimer.restart();
            comes.restart();
            Share.look();
        }
    }

    Timer {
        id: hideTimer
        interval: root.stay
        repeat: false
        onTriggered: root.imagePath = ""
    }

    // The window goes and leaves its picture to what was asked for
    function take(): string {
        const path = root.imagePath;
        root.imagePath = "";
        return path;
    }

    // ── Content Container ──
    Item {
        id: mainContent
        anchors.fill: parent
        anchors.margins: 24 * Appearance.effectiveScale
        anchors.bottomMargin: 24 * Appearance.effectiveScale + root.bottomInset

        // Hover detection localized to content only
        MouseArea {
            id: globalHoverArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onContainsMouseChanged: {
                if (containsMouse) hideTimer.stop();
                else if (root.visible) hideTimer.restart();
            }
        }

        // Swipe Wrapper that bounds the visual parts and handles dragging
        Item {
            id: swipeWrapper
            x: 0
            anchors.bottom: parent.bottom
            width: Math.max(actionPillIsland.width, thumbnailIsland.width)
            height: actionPillIsland.height + thumbnailIsland.height + thumbnailIsland.anchors.bottomMargin
            transformOrigin: Item.BottomLeft

            // the picture has just left the screen: it comes from there, larger
            ParallelAnimation {
                id: comes
                NumberAnimation { target: swipeWrapper; property: "scale"; from: 1.25; to: 1; duration: 320; easing.type: Easing.OutQuint }
                NumberAnimation { target: swipeWrapper; property: "opacity"; from: 0; to: 1; duration: 120 }
            }
            
            Behavior on x {
                enabled: !dragHandler.active && !destroyAnimation.running
                NumberAnimation { duration: 300; easing.type: Easing.OutQuint }
            }

            SequentialAnimation {
                id: destroyAnimation
                property bool left: true
                running: false
                NumberAnimation {
                    target: swipeWrapper
                    property: "x"
                    to: (root.width + 100 * Appearance.effectiveScale) * (destroyAnimation.left ? -1 : 1)
                    duration: 300
                    easing.type: Easing.InQuint
                }
                onFinished: {
                    root.imagePath = "";
                    swipeWrapper.x = 0;
                }
            }

            DragHandler {
                id: dragHandler
                target: swipeWrapper
                xAxis.enabled: true
                yAxis.enabled: false
                onActiveChanged: {
                    if (active) {
                        hideTimer.stop();
                    } else {
                        hideTimer.restart();
                        if (Math.abs(swipeWrapper.x) > 100 * Appearance.effectiveScale) {
                            destroyAnimation.left = swipeWrapper.x < 0;
                            destroyAnimation.running = true;
                        } else {
                            swipeWrapper.x = 0; // Bounce back
                        }
                    }
                }
            }

        // 1. Action Pill Island
        Rectangle {
            id: actionPillIsland
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            
            width: actionRow.implicitWidth + (16 * Appearance.effectiveScale)
            height: 48 * Appearance.effectiveScale + (16 * Appearance.effectiveScale)
            radius: height / 2
            
            color: Appearance.m3colors.m3surfaceContainerHigh

            StyledRectangularShadow {
                target: actionPillIsland
                z: -1
            }

            RowLayout {
                id: actionRow
                anchors.centerIn: parent
                spacing: 8 * Appearance.effectiveScale

                ActionCard {
                    btnIcon: "share"
                    label: I18nService.tr("Share")
                    onClicked: {
                        const path = root.take();
                        Share.show(path);
                    }
                }

                ActionCard {
                    btnIcon: "content_copy"
                    tooltip: I18nService.tr("Copy to clipboard")
                    visible: Config.ready && !Config.options.screenshot.autoCopy
                    onClicked: {
                        Screenshot.copy(root.take());
                        SnackbarService.show(I18nService.tr("Image copied to clipboard"));
                    }
                }

                ActionCard {
                    btnIcon: "save"
                    tooltip: I18nService.tr("Save to Gallery")
                    visible: Screenshot.isTemporary(root.imagePath)
                    onClicked: Screenshot.save(root.take())
                }

                ActionCard {
                    btnIcon: "edit"
                    tooltip: I18nService.tr("Annotate / Edit")
                    onClicked: Screenshot.edit(root.take())
                }

                ActionCard {
                    btnIcon: "delete"
                    tooltip: I18nService.tr("Delete")
                    isError: true
                    onClicked: {
                        if (Config.options.screenshot.autoCopy) Quickshell.execDetached(["wl-copy", "--clear"]);
                        Screenshot.remove(root.take());
                    }
                }
            }
        }

        // 2. Thumbnail Island
        Rectangle {
            id: thumbnailIsland
            anchors.bottom: actionPillIsland.top
            anchors.left: parent.left
            anchors.bottomMargin: 12 * Appearance.effectiveScale
            
            readonly property real islandPadding: 8 * Appearance.effectiveScale
            readonly property real screenAspect: (root.screen && root.screen.height > 0) ? (root.screen.width / root.screen.height) : (16/9)
            readonly property real maxImageDim: 300 * Appearance.effectiveScale
            readonly property real maxImgW: (screenAspect >= 1.0) ? maxImageDim : (maxImageDim * screenAspect)
            readonly property real maxImgH: (screenAspect >= 1.0) ? (maxImageDim / screenAspect) : maxImageDim
            readonly property real imgAspect: (previewImg.implicitWidth > 0) ? (previewImg.implicitWidth / previewImg.implicitHeight) : screenAspect
            readonly property real finalImgW: (imgAspect > (maxImgW / maxImgH)) ? maxImgW : (maxImgH * imgAspect)
            readonly property real finalImgH: finalImgW / imgAspect

            width: finalImgW + (islandPadding * 2)
            height: finalImgH + (islandPadding * 2)

            radius: 16 * Appearance.effectiveScale
            color: Appearance.m3colors.m3surfaceContainerHigh
            clip: true

            Image {
                id: previewImg
                width: parent.finalImgW
                height: parent.finalImgH
                anchors.centerIn: parent
                source: root.displayPath
                fillMode: Image.PreserveAspectFit
                asynchronous: false
                
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: previewImg.width
                        height: previewImg.height
                        radius: 12 * Appearance.effectiveScale
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const path = root.take();
                        // one that is not saved is not in the gallery
                        if (Screenshot.isTemporary(path)) Qt.openUrlExternally(Share.url(path));
                        else GlobalStates.showScreenshot(path);
                    }
                }
            }
        }

        StyledRectangularShadow {
            target: thumbnailIsland
            z: -1
        }
        } // End of swipeWrapper
    }

    // ── Action Card Component ──
    component ActionCard: RippleButton {
        id: actionBtn
        property string btnIcon: ""
        property string tooltip: ""
        property string label: ""
        property bool isError: false
        readonly property color ink: isError ? Appearance.m3colors.m3onErrorContainer : Appearance.colors.colOnPrimary

        implicitWidth: label !== "" ? cardRow.implicitWidth + 32 * Appearance.effectiveScale : implicitHeight
        implicitHeight: 48 * Appearance.effectiveScale
        buttonRadius: height / 2
        
        colBackground: isError ? Appearance.m3colors.m3errorContainer : Appearance.colors.colPrimary
        colBackgroundHover: isError ? Functions.ColorUtils.applyAlpha(Appearance.m3colors.m3errorContainer, 0.7) : Appearance.colors.colPrimaryHover
        
        Row {
            id: cardRow
            anchors.centerIn: parent
            spacing: 8 * Appearance.effectiveScale
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: actionBtn.btnIcon
                iconSize: 22 * Appearance.effectiveScale
                fill: 1
                color: actionBtn.ink
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: actionBtn.label
                font.weight: Font.Medium
                color: actionBtn.ink
            }
        }

        StyledToolTip {
            extraVisibleCondition: actionBtn.tooltip !== ""
            text: actionBtn.tooltip
        }
    }
}
