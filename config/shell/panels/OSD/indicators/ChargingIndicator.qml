import ".."
import "../../../services"

OsdToggleIndicator {
    id: osdValues

    property bool isPluggedIn: Battery.isPluggedIn

    name: I18nService.tr("Power")
    statusText: isPluggedIn ? I18nService.tr("Charging") : I18nService.tr("Discharging")
    icon: Battery.materialSymbol
}
