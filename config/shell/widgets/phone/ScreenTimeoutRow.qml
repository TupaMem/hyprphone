import QtQuick
import "../../core"
import "../../services"

/** When the screen goes dark by itself; on the Display and the Battery page. */
ChoiceRow {
    symbol: "mobile_off"
    title: I18nService.tr("Turn the screen off after")
    note: PhoneControls.reason("sleep")
    choices: [
        { value: 15, text: I18nService.tr("%1 s").arg(15) },
        { value: 30, text: I18nService.tr("%1 s").arg(30) },
        { value: 60, text: I18nService.tr("%1 min").arg(1) },
        { value: 120, text: I18nService.tr("%1 min").arg(2) },
        { value: 300, text: I18nService.tr("%1 min").arg(5) },
        { value: 0, text: I18nService.tr("Never") }
    ]
    value: Config.ready ? Config.options.screen.offAfter : 0
    onChosen: value => Config.options.screen.offAfter = value
}
