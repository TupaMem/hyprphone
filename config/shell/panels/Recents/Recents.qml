import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"
import "../../widgets"

/**
 * hyprphone: Android-like recents, one card a workspace. A window swiped up
 * closes, a tap on it goes there, a tap beside the cards leaves.
 */
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: panel
        required property var modelData
        screen: modelData
        visible: GlobalStates.recentsOpen && GlobalStates.activeScreen === modelData
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#f20b0e14"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay

        readonly property var windows: HyprlandData.windowList.filter(w => w.mapped && w.workspace.id > 0)
        readonly property var workspaces: Array.from(new Set(windows.map(w => w.workspace.id))).sort((a, b) => a - b)
        property int shown: HyprlandData.activeWorkspace?.id ?? 1

        function close() { GlobalStates.recentsOpen = false }
        function closeWindow(address) { Hyprland.dispatch(HyprlandCompat.dspClose(`address:${address}`)) }
        // the card of `shown`, or the one after it when that workspace emptied
        function settle() {
            const i = workspaces.findIndex(id => id >= shown);
            cards.currentIndex = i >= 0 ? i : workspaces.length - 1;
            cards.positionViewAtIndex(cards.currentIndex, ListView.SnapPosition);
        }
        onWorkspacesChanged: Qt.callLater(settle)
        Component.onCompleted: { HyprlandData.updateAll(); Qt.callLater(settle) }

        MouseArea { anchors.fill: parent; onClicked: panel.close() }

        StyledText {
            anchors.centerIn: parent
            visible: panel.workspaces.length === 0
            text: I18nService.tr("No open windows")
            color: "white"
        }

        ListView {
            id: cards
            readonly property real cardWidth: panel.width * 0.68
            readonly property real ratio: cardWidth / panel.width
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: panel.height * ratio
            orientation: ListView.Horizontal
            spacing: 16
            model: panel.workspaces
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: (width - cardWidth) / 2
            preferredHighlightEnd: preferredHighlightBegin + cardWidth
            highlightMoveDuration: 200
            onMovementEnded: panel.shown = panel.workspaces[currentIndex] ?? panel.shown

            delegate: Item {
                id: card
                required property int modelData
                width: cards.cardWidth
                height: cards.height

                Repeater {
                    model: panel.windows.filter(w => w.workspace.id === card.modelData)
                    delegate: Item {
                        id: slot
                        required property var modelData
                        readonly property var toplevel: ToplevelManager.toplevels.values.find(
                            t => `0x${t.HyprlandToplevel.address}` === modelData.address) ?? null
                        x: (modelData.at[0] - panel.screen.x) * cards.ratio
                        y: (modelData.at[1] - panel.screen.y) * cards.ratio
                        width: modelData.size[0] * cards.ratio
                        height: modelData.size[1] * cards.ratio

                        ClippingRectangle {
                            id: face
                            width: parent.width
                            height: parent.height
                            radius: 14
                            color: Appearance.colors.colLayer1
                            opacity: 1 + Math.min(0, y) / (height * 1.5)

                            ScreencopyView {
                                id: preview
                                property bool again: false
                                anchors.fill: parent
                                captureSource: again ? null : slot.toplevel
                                live: card.ListView.isCurrentItem
                            }
                            // a still window that was being resized gave no frame: ask again
                            Timer {
                                interval: 700; running: true; repeat: true
                                onTriggered: {
                                    if (preview.hasContent) stop();
                                    else { preview.again = true; preview.again = false; }
                                }
                            }
                            IconImage {
                                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 6 }
                                implicitSize: 28
                                source: Quickshell.iconPath(AppSearch.guessIcon(slot.modelData.class), true) // "" if none
                                visible: source != ""
                            }
                            Behavior on y { enabled: !touch.drag.active; NumberAnimation { duration: 150 } }

                            MouseArea {
                                id: touch
                                anchors.fill: parent
                                drag.target: face
                                drag.axis: Drag.YAxis
                                drag.maximumY: 0
                                onReleased: {
                                    if (face.y < -face.height * 0.25) {
                                        panel.closeWindow(slot.modelData.address);
                                        face.y = -panel.height;
                                        back.restart(); // still here: the app refused
                                    } else face.y = 0;
                                }
                                onClicked: {
                                    Hyprland.dispatch(HyprlandCompat.dspFocusWindow(`address:${slot.modelData.address}`));
                                    panel.close();
                                }
                            }
                            Timer { id: back; interval: 1500; onTriggered: face.y = 0 }
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 72 }
            visible: panel.workspaces.length > 0
            width: label.implicitWidth + 40
            height: 44
            radius: 22
            color: Appearance.colors.colLayer1
            StyledText { id: label; anchors.centerIn: parent; text: I18nService.tr("Close all") }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    panel.windows.forEach(w => panel.closeWindow(w.address));
                    panel.close();
                }
            }
        }
    }
}
