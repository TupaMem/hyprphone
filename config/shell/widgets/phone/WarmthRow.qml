import QtQuick
import "../../core"
import "../../services"

/** How warm the night light is: to the right is warmer, and the screen shows it at once. */
SliderRow {
    readonly property int cool: 6500
    readonly property int warm: 1200
    symbol: "thermostat"
    title: I18nService.tr("Color Temperature")
    value: (cool - Hyprsunset.colorTemperature) / (cool - warm)
    valueText: `${Hyprsunset.colorTemperature} K`
    onMoved: value => Hyprsunset.choose(Math.round((cool - value * (cool - warm)) / 100) * 100)
}
