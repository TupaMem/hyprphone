import QtQuick
import "../../core"
import "../../services"

/**
 * The card with a level that is changing (or a short note: charging, power mode), and the
 * way it comes and goes. Fills its parent; a tap beside the unfolded card puts it away.
 */
Item {
    id: root

    readonly property Item touchable: place
    readonly property real s: Appearance.effectiveScale
    readonly property var indicators: ({
        volume: "indicators/VolumeIndicator.qml",
        brightness: "indicators/BrightnessIndicator.qml",
        playerVolume: "indicators/PlayerVolumeIndicator.qml",
        charging: "indicators/ChargingIndicator.qml",
        powerMode: "indicators/PowerModeIndicator.qml",
        conservation: "indicators/ConservationIndicator.qml",
        layout: "indicators/LayoutIndicator.qml",
        microphone: "indicators/MicrophoneIndicator.qml"
    })

    // On a phone below the status bar: the bottom belongs to the on-screen keyboard. The
    // ringing alarm has that place itself.
    readonly property bool atTop: PhoneConfig.enabled && !AlarmService.ringing

    MouseArea {
        anchors.fill: parent
        enabled: Osd.shown && Osd.unfolded
        visible: enabled
        onPressed: Osd.hide()
    }

    Item {
        id: place
        width: Math.min(root.width - 24 * root.s, (PhoneConfig.enabled ? 448 : 400) * root.s)
        height: indicator.implicitHeight
        x: (root.width - width) / 2
        y: root.atTop ? Appearance.sizes.statusBarHeightCurrent + 12 * root.s : root.height - height - 80 * root.s

        // 0 away .. 1 there
        property real there: 0
        Component.onCompleted: there = Qt.binding(() => Osd.shown ? 1 : 0)
        Behavior on there { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        opacity: there
        visible: there > 0
        transform: Translate { y: (1 - place.there) * (root.atTop ? -24 : 24) * root.s }

        // a tap between the buttons is no tap beside the card
        MouseArea { anchors.fill: parent }
        Loader {
            id: indicator
            anchors.fill: parent
            source: root.indicators[Osd.indicator] ?? ""
        }

        // Sees every finger first and leaves it to what is below
        Item {
            anchors.fill: parent
            z: 1
            PointHandler { id: finger }
            HoverHandler { id: mouse; enabled: !PhoneConfig.enabled }
        }
    }
    Binding { target: Osd; property: "held"; value: finger.active || mouse.hovered; when: root.visible && Osd.shown }
}
