import ".."
import "../../../services"

OsdToggleIndicator {
    id: osdValues

    property bool isActive: ConservationMode.active

    name: I18nService.tr("Conservation")
    statusText: isActive ? I18nService.tr("Battery protected") : I18nService.tr("Charge to 100%")
    icon: "battery_saver"
}
