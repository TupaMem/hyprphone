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
        return (h > 0 ? I18nService.tr("%1 h").arg(h) + " " : "") + I18nService.tr("%1 min").arg(m);
    }
    readonly property string batteryText: {
        const percent = Battery.percentageText;
        if (Battery.isCharging)
            return Battery.timeToFull > 0 ? I18nService.tr("%1, full in %2").arg(percent).arg(duration(Battery.timeToFull)) : I18nService.tr("%1, charging").arg(percent);
        return Battery.timeToEmpty > 0 ? I18nService.tr("%1, %2 left").arg(percent).arg(duration(Battery.timeToEmpty)) : percent;
    }

    StyledText {
        Layout.fillWidth: true
        text: I18nService.dateLine(DateTime.clock.date, "dddd, d MMMM")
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
