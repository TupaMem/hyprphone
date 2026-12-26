import "../../../services"
import QtQuick
import ".."

OsdValueIndicator {
    value: MprisController.activePlayer?.volume ?? 0
    icon: "music_note"
    name: I18nService.tr("Music")
    onMoved: value => {
        const player = MprisController.activePlayer;
        if (player?.canControl && player.volumeSupported) player.volume = value;
    }
}
