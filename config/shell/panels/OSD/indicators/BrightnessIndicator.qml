import "../../../services"
import "../../../core"
import "../../QuickSettings/phone"
import QtQuick
import ".."

OsdValueIndicator {
    id: root
    readonly property bool dimming: Hyprsunset.gamma !== 100 && !PhoneConfig.enabled
    QsLevels { id: levels }

    icon: dimming ? "wb_twilight" : levels.brightnessIcon
    name: dimming ? I18nService.tr("Dim") : I18nService.tr("Brightness")
    value: dimming
        ? (Hyprsunset.gamma - Hyprsunset.gammaLowerLimit) / (100 - Hyprsunset.gammaLowerLimit)
        : levels.brightness
    least: Brightness.minBrightness
    onMoved: value => levels.setBrightness(value)
}
