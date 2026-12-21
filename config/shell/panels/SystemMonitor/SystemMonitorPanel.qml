import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"

import "pages"

/**
 * High-fidelity System Monitor Panel for NAnDoroid.
 * Features:
 * - Real-time performance graphs (CPU, RAM, Network, Disk)
 * - Process management with right-click menu
 * - GPU statistics
 * - Navigation sidebar
 */
Scope {
    id: rootScope

    FloatingWindow {
        id: panelWindow
        
        visible: GlobalStates.systemMonitorOpen
        color: "transparent"

        title: "System Monitor"

        // Default native window size (hyprphone: whole screen below the status bar)
        readonly property bool phoneLayout: PhoneConfig.enabled
        implicitWidth: phoneLayout ? Appearance.sizes.screen.width : Math.min(1100 * Appearance.effectiveScale, Appearance.sizes.screen.width * 0.75)
        implicitHeight: phoneLayout
            ? Appearance.sizes.screen.height - Appearance.sizes.statusBarHeightCurrent
            : Math.min(820 * Appearance.effectiveScale, Appearance.sizes.screen.height * 0.85)

        // Main Panel Background
        StyledRectangularShadow {
            target: root
            radius: root.radius
            color: Functions.ColorUtils.applyAlpha(Appearance.colors.colShadow, 0.2)
        }

            Rectangle {
                id: root
                anchors.fill: parent
                color: Appearance.colors.colLayer0
                radius: Appearance.rounding.panel
                clip: true

                property bool sidebarExpanded: true

                focus: visible
                Keys.onEscapePressed: GlobalStates.systemMonitorOpen = false

            // Stop click propagation to backdrop
            MouseArea {
                anchors.fill: parent
                onClicked: (mouse) => mouse.accepted = true
            }


            // Auto-fallback if battery is removed/unavailable
            Connections {
                target: Battery
                function onAvailableChanged() {
                    if (!Battery.available && GlobalStates.systemMonitorIndex === 1) {
                        GlobalStates.systemMonitorIndex = 0;
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12 * Appearance.effectiveScale
                spacing: 12 * Appearance.effectiveScale

                // ── Global Header ──
                Item {
                    id: headerWrapper
                    Layout.fillWidth: true
                    Layout.preferredHeight: 64 * Appearance.effectiveScale

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16 * Appearance.effectiveScale
                        // No extra right margin: headerWrapper is already inset
                        // 12 by the ColumnLayout, same as the content card, so
                        // the close button's right edge lines up with the card's.
                        anchors.rightMargin: 0
                        spacing: 8 * Appearance.effectiveScale

                        RippleButton {
                            // Hyprphone: no side rail on phones, pages are tabs
                            visible: !panelWindow.phoneLayout
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 48 * Appearance.effectiveScale
                            implicitHeight: 48 * Appearance.effectiveScale
                            buttonRadius: 24 * Appearance.effectiveScale
                            colBackground: "transparent"
                            onClicked: root.sidebarExpanded = !root.sidebarExpanded
                            
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: root.sidebarExpanded ? "menu_open" : "menu"
                                iconSize: 24 * Appearance.effectiveScale
                                color: Appearance.colors.colOnLayer0
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: I18nService.tr("System Monitor")
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.family: Appearance.font.family.title
                            font.weight: Font.Medium
                            horizontalAlignment: Text.AlignHCenter
                            color: Appearance.colors.colOnLayer0
                        }

                        RippleButton {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 48 * Appearance.effectiveScale
                            implicitHeight: 48 * Appearance.effectiveScale
                            buttonRadius: 24 * Appearance.effectiveScale
                            colBackground: "transparent"
                            onClicked: GlobalStates.systemMonitorOpen = false
                            
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "close"
                                iconSize: 24 * Appearance.effectiveScale
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }

                // Hyprphone: top-level pages as tabs instead of the side rail
                StyledTabBar {
                    id: phoneTabs
                    visible: panelWindow.phoneLayout
                    Layout.fillWidth: true
                    showIcon: true
                    iconOnTop: false
                    readonly property var pages: [
                        { name: I18nService.tr("Performance"), icon: "monitoring", stackIndex: 0 },
                        { name: I18nService.tr("Battery"), icon: "battery_charging_full", stackIndex: 1 },
                        { name: I18nService.tr("Processes"), icon: "list", stackIndex: 2 }
                    ].filter(p => p.stackIndex !== 1 || Battery.available)
                    tabModel: pages
                    currentTab: Math.max(0, pages.findIndex(p => p.stackIndex === GlobalStates.systemMonitorIndex))
                    onTabClicked: (index) => GlobalStates.systemMonitorIndex = pages[index].stackIndex
                }

                // ── Main Content Area (Sidebar + Pages) ──
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12 * Appearance.effectiveScale
                    
                    // Side Navigation (Matching SettingsSidebar style)
                    SystemMonitorSidebar {
                        visible: !panelWindow.phoneLayout
                        expanded: root.sidebarExpanded
                    }
                
                // Main Content Area
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Appearance.colors.colLayer1
                    radius: 20 * Appearance.effectiveScale
                    clip: true
                    
                    Item {
                        anchors.fill: parent

                        Loader {
                            anchors.fill: parent
                            active: GlobalStates.systemMonitorIndex === 0
                            visible: active
                            asynchronous: true
                            sourceComponent: Component { PerformancePage {} }
                        }
                        Loader {
                            anchors.fill: parent
                            active: GlobalStates.systemMonitorIndex === 1 && Battery.available
                            visible: active
                            asynchronous: true
                            sourceComponent: Component { BatteryPage {} }
                        }
                        Loader {
                            anchors.fill: parent
                            active: GlobalStates.systemMonitorIndex === 2
                            visible: active
                            asynchronous: true
                            sourceComponent: Component { ProcessesPage {} }
                        }
                    }
                } // End Main Content RowLayout
            } // End Global ColumnLayout
        } // End Main Panel Background Rectangle
    } // End FloatingWindow
} // End Scope
}
