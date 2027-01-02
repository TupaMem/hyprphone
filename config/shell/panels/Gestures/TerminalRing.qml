import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../core"
import "../../core/functions/ring.js" as Ring
import "../../services"
import "../../widgets"

/**
 * Hyprphone: the terminal's ring and the handles of its selection, as services/TerminalMenu.qml
 * says. The finger on them comes from touch-shell, so nothing here takes input.
 */
PanelWindow {
    id: root

    required property var modelData
    readonly property bool shown: TerminalMenu.level > 0
    // 0 closed, 1 there. What it showed last stays while it closes
    readonly property real grown: Math.max(0, open.value)
    property var middle: ({ x: 0, y: 0 })
    property var buttons: []
    property int chosen: -1
    property int pressed: -1

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "hyprphone:terminal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
    anchors { top: true; bottom: true; left: true; right: true }
    // by what is drawn: between `shown` and the spring there is a moment with neither
    visible: root.shown || root.grown > 0 || open.running || TerminalMenu.handles

    Spring { id: open; response: 0.3; damping: 0.72; rest: 0.004; give: 0.05 }
    // not Binding with `when`: what that has once bound goes on changing after it
    readonly property var now: root.shown ? { middle: TerminalMenu.middle, buttons: TerminalMenu.buttons, chosen: TerminalMenu.chosen } : null
    onNowChanged: {
        if (!root.now) return;
        root.middle = root.now.middle;
        root.buttons = root.now.buttons;
        root.chosen = root.now.chosen;
    }
    onGrownChanged: MotionLog.note("ring", root.grown)
    Connections {
        target: TerminalMenu
        function onDone(button) { root.pressed = button; }
        function onLevelChanged() {
            if (TerminalMenu.level === 2) open.jump(0.55); // out of the first one
            if (TerminalMenu.level > 0) root.pressed = -1;
            open.response = TerminalMenu.level > 0 ? 0.3 : 0.2;
            open.glideTo(TerminalMenu.level > 0 ? 1 : 0);
        }
    }

    component Handle: Rectangle {
        property var tip: null
        property int way: 1 // which side of its end it hangs on
        readonly property bool held: TerminalMenu.finger === "handle" && TerminalMenu.which === (way < 0 ? "start" : "end")
        visible: TerminalMenu.handles && tip !== null
        width: 22
        height: 22
        radius: 11
        topLeftRadius: way > 0 ? 0 : 11
        topRightRadius: way < 0 ? 0 : 11
        x: (tip?.x ?? 0) - (way < 0 ? width : 0)
        y: tip?.y ?? 0
        color: Appearance.colors.colPrimary
        transformOrigin: way > 0 ? Item.TopLeft : Item.TopRight
        scale: held ? 1.25 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }
    Handle { tip: TerminalMenu.start; way: -1 }
    Handle { tip: TerminalMenu.end; way: 1 }

    Item {
        x: root.middle.x
        y: root.middle.y
        opacity: Math.min(1, root.grown * 1.6)
        visible: root.grown > 0

        Rectangle { // the plate
            width: 2 * Ring.PLATE * (0.5 + 0.5 * root.grown)
            height: width
            radius: width / 2
            anchors.centerIn: parent
            color: Appearance.m3colors.m3surfaceContainer
            opacity: 0.94
            border.width: 1
            border.color: Appearance.m3colors.m3outlineVariant
        }
        Rectangle { // the middle, where lifting does nothing
            readonly property bool live: root.chosen < 0
            width: live ? 16 : 10
            height: width
            radius: width / 2
            anchors.centerIn: parent
            color: Appearance.m3colors.m3outline
            opacity: live ? 0.9 : 0.5
            Behavior on width { NumberAnimation { duration: 120 } }
        }

        Repeater {
            model: root.buttons.length
            delegate: Rectangle {
                id: button
                required property int index
                readonly property var what: root.buttons[index] ?? ({})
                readonly property var spot: Ring.button(index, root.buttons.length)
                readonly property bool chosen: root.chosen === index
                readonly property bool can: what.can ?? false
                readonly property bool stops: what.id === "stop"
                readonly property color fill: !can ? Appearance.m3colors.m3surfaceContainerHigh
                    : stops ? (chosen ? Appearance.m3colors.m3error : Appearance.m3colors.m3errorContainer)
                    : chosen ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHighest
                readonly property color ink: !can ? Appearance.m3colors.m3onSurface
                    : stops ? (chosen ? Appearance.m3colors.m3onError : Appearance.m3colors.m3onErrorContainer)
                    : chosen ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface

                // the one under the finger swells past it, so that it is seen around the finger. Its
                // colours change at once: on the way the word would be as dark as what it is on
                Spring { id: swell; response: 0.22; damping: 0.55; rest: 0.004; give: 0.05 }
                onChosenChanged: swell.glideTo(chosen && can ? 1 : 0)

                width: 2 * Ring.BUTTON
                height: width
                radius: width / 2
                x: spot.x * root.grown * (1 + 0.06 * swell.value) - width / 2
                y: spot.y * root.grown * (1 + 0.06 * swell.value) - height / 2
                scale: (0.4 + 0.6 * root.grown) * (1 + 0.16 * swell.value) * (root.pressed === index ? 1.15 : 1)
                color: fill

                Column {
                    anchors.centerIn: parent
                    opacity: button.can ? 1 : 0.38
                    spacing: -1
                    MaterialSymbol {
                        visible: !!button.what.icon
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: button.what.icon ?? ""
                        iconSize: 24
                        color: button.ink
                    }
                    StyledText {
                        visible: !button.what.icon
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: button.what.letter ?? button.what.text ?? ""
                        color: button.ink
                        font { pixelSize: button.what.letter ? 21 : 18; weight: Font.Medium }
                    }
                    StyledText {
                        visible: text !== ""
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: button.what.icon || button.what.letter ? button.what.text ?? "" : ""
                        color: button.ink
                        font.pixelSize: 10
                        width: Math.min(implicitWidth, 2 * Ring.BUTTON - 6)
                        fontSizeMode: Text.HorizontalFit // a longer word is a little smaller, never cut
                        minimumPixelSize: 7
                    }
                }
            }
        }

        // what the finger covers, said above it
        Rectangle {
            visible: TerminalMenu.caption !== "" && root.shown
            width: words.implicitWidth + 28
            height: 34
            radius: 17
            x: Math.max(8 - root.middle.x, Math.min(root.width - 8 - width - root.middle.x, -width / 2))
            y: -Ring.PLATE - height - 10
            color: Appearance.m3colors.m3inverseSurface
            StyledText {
                id: words
                anchors.centerIn: parent
                text: TerminalMenu.caption
                color: Appearance.m3colors.m3inverseOnSurface
                font.pixelSize: 15
            }
        }
    }
}
