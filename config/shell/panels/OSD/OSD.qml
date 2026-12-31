import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../core"
import "../../services"

/**
 * OSD (On-Screen Display): notices that a level changed and shows OsdCard for a while.
 * Its state is services/Osd.qml.
 */
Scope {
    id: root
    property var focusedScreen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)

    property string currentIndicator: "volume"
    property bool ready: false

    Timer {
        interval: 2500
        running: true
        repeat: false
        onTriggered: root.ready = true
    }

    readonly property bool isPcIslandActive: Config.ready && Config.options.statusBar && Config.options.statusBar.centerModule === "pcIsland"
    readonly property bool hasFullscreen: HyprlandData.fullscreenActive

    function triggerOsd() {
        if (!root.ready) return;
        // the panel has the sliders and tiles that cause this in plain sight
        if (GlobalStates.quickSettingsOpen || !Osd.wanted()) return;
        // Bridge to PcIsland when active, otherwise float. Bridging also
        // covers lockscreen since the lock pill renders the island OSD.
        if (root.isPcIslandActive && !root.hasFullscreen) {
            Osd.hide();
            GlobalStates.osdIndicatorType = root.currentIndicator
            GlobalStates.osdVolumeOpen = true
            pcIslandOsdTimer.restart()
            return
        }
        pcIslandOsdTimer.stop();
        GlobalStates.osdVolumeOpen = false;
        Osd.show(root.currentIndicator);
    }

    Timer {
        id: pcIslandOsdTimer
        interval: Osd.stay
        onTriggered: GlobalStates.osdVolumeOpen = false
    }

    // ── Signal Connections ──
    Connections {
        target: Brightness
        function onBrightnessUpdated() {
            root.currentIndicator = "brightness";
            root.triggerOsd();
        }
    }

    Connections {
        target: Hyprsunset
        function onGammaChangeAttempt() {
            root.currentIndicator = "brightness";
            root.triggerOsd();
        }
    }

    Connections {
        target: Audio.sink && Audio.sink.audio ? Audio.sink.audio : null
        function onVolumeChanged() {
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
        function onMutedChanged() {
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Connections {
        target: SoundLevels.keys === "alarm" ? SoundLevels.alarmSink.audio : null
        function onVolumeChanged() {
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Connections {
        target: CallSound
        function onMoved() {
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Connections {
        target: Audio.source && Audio.source.audio ? Audio.source.audio : null
        function onVolumeChanged() {
            // Ignore background volume auto-adjustments from apps like Zoom/Discord/Meet
            if (Privacy.microphoneActive) return;
            root.currentIndicator = "microphone";
            root.triggerOsd();
        }
        function onMutedChanged() {
            root.currentIndicator = "microphone";
            root.triggerOsd();
        }
    }

    Connections {
        target: Battery
        function onIsPluggedInChanged() {
            root.currentIndicator = "charging";
            root.triggerOsd();
        }
    }

    Connections {
        target: PowerProfileService
        function onCurrentProfileChanged() {
            root.currentIndicator = "powerMode";
            root.triggerOsd();
        }
    }

    Connections {
        target: ConservationMode
        enabled: ConservationMode.available
        function onActiveChanged() {
            root.currentIndicator = "conservation";
            root.triggerOsd();
        }
    }

    Connections {
        target: HyprlandData
        function onLayoutChanged() {
            root.currentIndicator = "layout";
            root.triggerOsd();
        }
    }

    // ── OSD Visual Layer ──
    // The window covers the screen and only the card in it takes touches, so that the card
    // can slide and unfold without the compositor resizing anything.
    LazyLoader {
        active: Osd.shown && !GlobalStates.screenLocked || leaving.running

        PanelWindow {
            id: osdRoot
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }

            // Sync screen with Hyprland focus
            screen: root.focusedScreen
            Connections {
                target: root
                function onFocusedScreenChanged() { osdRoot.screen = root.focusedScreen; }
            }

            WlrLayershell.namespace: "quickshell:osd"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore

            mask: Region { item: !Osd.shown ? null : Osd.unfolded ? card : card.touchable }
            OsdCard { id: card; anchors.fill: parent }
        }
    }
    // the time the card needs to go
    Timer { id: leaving; interval: 220 }
    Connections {
        target: Osd
        function onShownChanged() { if (!Osd.shown) leaving.restart(); }
    }

    // ── IPC Handlers ──
    IpcHandler {
        target: "osd"
        function showBrightness() { root.currentIndicator = "brightness"; root.triggerOsd(); }
        function showVolume() { root.currentIndicator = "volume"; root.triggerOsd(); }
        function unfold() { showVolume(); Osd.unfolded = true; }
    }
}
