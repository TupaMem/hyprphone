import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import "../../../widgets"
import "../../../widgets/phone"

/** Which app has the microphone or the screen right now; no height when none has. */
Column {
    id: root
    visible: Privacy.anyActive
    spacing: 4 * Appearance.effectiveScale

    component Line: Row {
        property string icon
        property string text
        spacing: 8 * Appearance.effectiveScale
        MaterialSymbol { text: parent.icon; iconSize: 18 * Appearance.effectiveScale; fill: 1; color: Appearance.colors.colPrimary }
        StyledText { text: parent.text; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer0 }
    }
    Line { visible: Privacy.microphoneActive; icon: "mic"; text: I18nService.tr("Microphone is being used by %1").arg(Privacy.microphoneApp) }
    Line { visible: Privacy.screensharingActive; icon: "screen_share"; text: I18nService.tr("Screen is being shared by %1").arg(Privacy.screensharingApp) }
}
