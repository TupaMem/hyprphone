import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

import Quickshell

SettingPage {
    id: root
    title: I18nService.tr("Audio")
    readonly property real s: Appearance.effectiveScale

    // each kind of sound at its own level (services/SoundLevels.qml)
    SettingSection {
        symbol: "volume_up"
        title: I18nService.tr("Volume")
        also: ["Ringtone", "Alarm"]
        Repeater {
            model: SoundLevels.split ? SoundLevels.kinds : []
            LevelSlider {
                required property string modelData
                readonly property var level: SoundLevels.levels[modelData]
                Layout.fillWidth: true
                Layout.bottomMargin: 6 * root.s
                scrolls: true
                icon: level.icon
                name: level.name
                value: level.value
                least: level.least
                enabled: level.enabled
                onMoved: value => SoundLevels.set(modelData, value)
                onReleased: SoundLevels.sample(modelData)
            }
        }
        LevelSlider {
            visible: !SoundLevels.split
            Layout.fillWidth: true
            scrolls: true
            icon: "volume_up"
            name: I18nService.tr("Master Volume")
            value: Audio.volume
            onMoved: value => Audio.setVolume(value)
        }
        StyledText {
            visible: SoundLevels.split
            Layout.fillWidth: true
            Layout.leftMargin: 4 * root.s
            text: I18nService.tr("The alarm sounds from the phone's speaker, also with Bluetooth headphones on. It never goes silent.")
            font.pixelSize: Appearance.font.pixelSize.smaller
            wrapMode: Text.WordWrap
            color: Appearance.colors.colSubtext
        }
    }

    SettingSection {
        symbol: "speaker"
        title: I18nService.tr("Output")
        also: ["Headphones", "Speaker"]
        SwitchRow {
            symbol: Audio.muted ? "volume_off" : "volume_up"
            title: I18nService.tr("Sound")
            on: !Audio.muted
            onFlip: Audio.toggleMute()
        }
        Repeater {
            model: Audio.outputDevices
            Device { chosen: Audio.sink === modelData; onTapped: Audio.setDefaultSink(modelData) }
        }
    }
    SettingSection {
        symbol: "mic"
        title: I18nService.tr("Input")
        SwitchRow {
            symbol: Audio.microphoneMuted ? "mic_off" : "mic"
            title: I18nService.tr("Microphone")
            on: !Audio.microphoneMuted
            onFlip: Audio.toggleMicMute()
        }
        SliderRow {
            visible: Audio.source !== null
            enabled: !Audio.microphoneMuted
            symbol: "graphic_eq"
            title: I18nService.tr("Sensitivity")
            value: Audio.microphoneVolume
            onMoved: value => Audio.setMicrophoneVolume(value)
        }
        Repeater {
            model: Audio.inputDevices
            Device { chosen: Audio.source === modelData; onTapped: Audio.setDefaultSource(modelData) }
        }
    }
    SettingSection {
        visible: Audio.streamNodes.length + Audio.micStreamNodes.length > 0
        symbol: "apps"
        title: I18nService.tr("Applications")
        Repeater { model: Audio.streamNodes; Stream { symbol: "music_note" } }
        Repeater { model: Audio.micStreamNodes; Stream { symbol: "mic" } }
    }

    SysSounds {}
    MediaSection {}

    component Device: SettingRow {
        id: device
        required property var modelData
        property bool chosen
        title: Audio.friendlyDeviceName(modelData)
        symbol: {
            if (Audio.inputDevices.includes(modelData)) return "mic";
            const about = modelData.description.toLowerCase();
            return /head(set|phone)|buds/.test(about) ? "headphones" : /hdmi|tv/.test(about) ? "tv" : "speaker";
        }
        MaterialSymbol { visible: device.chosen; text: "check"; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
    }
    component Stream: SliderRow {
        required property var modelData
        picture: Quickshell.iconPath(Audio.appNodeIconName(modelData), true)
        title: Audio.appNodeDisplayName(modelData)
        value: modelData.audio?.volume ?? 0
        onMoved: value => Audio.setNodeVolume(modelData, value)
    }
}
