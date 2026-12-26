import ".."
import "../../../services"

OsdToggleIndicator {
    id: osdValues

    property string profile: PowerProfileService.currentProfile

    name: I18nService.tr("Power Mode")
    statusText: profile === "performance" ? I18nService.tr("Performance") : (profile === "balanced" ? I18nService.tr("Balanced") : I18nService.tr("Power Saver"))
    icon: profile === "performance" ? "speed" : (profile === "balanced" ? "balance" : "eco")
}
