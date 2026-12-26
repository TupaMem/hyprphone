import "../../../services"
import QtQuick
import ".."

OsdValueIndicator {
    value: Audio.microphoneMuted ? 0 : Audio.microphoneVolume
    icon: Audio.microphoneMuted ? "mic_off" : "mic"
    name: I18nService.tr("Microphone")
    onMoved: value => {
        if (Audio.microphoneMuted) Audio.setMicrophoneMuted(false);
        Audio.setMicrophoneVolume(value);
    }
}
