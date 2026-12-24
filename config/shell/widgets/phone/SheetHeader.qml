import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import ".."

/** The date, and how much battery is left. The time is right above, in the status bar. */
RowLayout {
    id: root
    readonly property real s: Appearance.effectiveScale
    property real dateSize: Appearance.font.pixelSize.larger
    // the temperature outside, once there is one
    property bool showWeather: false
    readonly property bool weather: showWeather && Weather.serviceEnabled && String(Weather.current.temp) !== "--"

    function duration(seconds) {
        const h = Math.floor(seconds / 3600), m = Math.round(seconds % 3600 / 60);
        return h > 0 ? `${h} ${I18nService.tr("h")} ${m} ${I18nService.tr("min")}` : `${m} ${I18nService.tr("min")}`;
    }
    readonly property string batteryText: {
        const percent = Battery.percentageText;
        if (Battery.isCharging)
            return Battery.timeToFull > 0 ? `${percent}, ${I18nService.tr("full in")} ${duration(Battery.timeToFull)}` : `${percent}, ${I18nService.tr("charging")}`;
        return Battery.timeToEmpty > 0 ? `${percent}, ${duration(Battery.timeToEmpty)} ${I18nService.tr("left")}` : percent;
    }

    StyledText {
        Layout.fillWidth: true
        text: Qt.locale(I18nService.languageCode).toString(DateTime.clock.date, "dddd, d MMMM")
        font.pixelSize: root.dateSize
        font.weight: Font.Medium
        color: Appearance.colors.colOnLayer0
        elide: Text.ElideRight
    }
    CustomIcon {
        visible: root.weather
        source: Weather.current.icon
        iconFolder: "assets/icons/google-weather"
        width: 20 * root.s
        height: 20 * root.s
    }
    StyledText {
        visible: root.weather
        Layout.rightMargin: 6 * root.s
        text: `${Weather.current.temp}°`
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }
    MaterialSymbol {
        visible: Battery.available
        text: Battery.materialSymbol
        iconSize: 20 * root.s
        fill: 1
        color: Battery.isLow && !Battery.isCharging ? Appearance.colors.colError : Appearance.colors.colSubtext
    }
    StyledText {
        visible: Battery.available
        text: root.batteryText
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }
}
