import "../../core"
import "../../services"
import "../../widgets"
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Variants {
  model: Quickshell.screens

  PanelWindow {
    id: panelWindow
    required property var modelData
    screen: modelData

    readonly property bool isActive: GlobalStates.activeScreen === modelData
    readonly property bool isOpen: GlobalStates.quickSettingsOpen && isActive

    visible: isOpen || closeTimer.running || follow.moving

    // No exclusiveZone here: setting it switches Quickshell back to
    // ExclusionMode.Normal, which pushed the sheet below the status bar and
    // cut the slide animation off at the bar's edge.
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "nandoroid:quick-settings"
    // Hyprphone: below the status bar (which goes to Overlay meanwhile), so the
    // sheet slides behind the transparent bar instead of over it. Top layers sit
    // under fullscreen windows, so keep Overlay there.
    readonly property bool behindBar: PhoneConfig.enabled && !HyprlandData.fullscreenActive
    WlrLayershell.layer: isOpen || closeTimer.running || follow.moving
      ? (behindBar ? WlrLayer.Top : WlrLayer.Overlay)
      : WlrLayer.Background
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "transparent"

    anchors.top: true
    anchors.right: true

    readonly property bool isCentered: GlobalStates.isCenteredStatusbar
    readonly property real centeredWidth: Config.ready && Config.options.statusBar
      ? Config.options.statusBar.centeredWidth * Appearance.effectiveScale : 1200
    readonly property real sidePadding: isCentered
      ? Math.round((modelData.width - Math.min(centeredWidth, modelData.width - 40 * Appearance.effectiveScale)) / 2)
      : 0

    // QS selalu floating: inset 4px atas + sisi. Di centered mode bar
    // tidak menyentuh corner layar, jadi sisi tidak perlu inset.
    // hyprphone: full-bleed sheet on portrait phone screens.
    readonly property real floatGap: PhoneConfig.enabled ? 0 : 4 * Appearance.effectiveScale
    readonly property real topGap: panelWindow.floatGap

    margins.top: panelWindow.topGap
    margins.right: PhoneConfig.enabled ? 0 : panelWindow.sidePadding + (panelWindow.isCentered ? 0 : panelWindow.floatGap)
    implicitWidth: Appearance.sizes.quickSettingsWidth
    implicitHeight: modelData.height - panelWindow.topGap

    Timer { id: closeTimer; interval: 300 }

    onIsOpenChanged: {
      if (isOpen) {
        GlobalFocusGrab.addDismissable(panelWindow);
      } else {
        GlobalFocusGrab.removeDismissable(panelWindow);
        GlobalStates.quickSettingsEditMode = false;
        closeTimer.restart();
      }
    }

    Connections {
      target: GlobalFocusGrab
      function onDismissed() {
        GlobalStates.quickSettingsOpen = false;
        GlobalStates.quickSettingsEditMode = false;
      }
    }

    ShadeFollow {
      id: follow
      anchors.top: qsContent.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      sheet: qsContent
      isOpen: panelWindow.isOpen
      rightHalf: true
      onOpened: { GlobalStates.closeAllPanels(); GlobalStates.quickSettingsOpen = true; }
      onDismissed: GlobalFocusGrab.dismiss()
    }

    QuickSettingsContent {
      id: qsContent
      height: implicitHeight

      // Hyprphone: the window starts at the top of the screen; the sheet rests
      // below the status bar and slides out through it.
      y: PhoneConfig.enabled ? Appearance.sizes.statusBarHeightCurrent : 0

      transform: Translate {
        id: qsSlide
        x: 0
        y: follow.offset
      }

      opacity: panelWindow.isOpen || follow.dragging ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: 280 } }

      onClosed: {
        GlobalStates.quickSettingsOpen = false;
        GlobalStates.quickSettingsEditMode = false;
      }
    }
  }
}
