import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** Players: whose buttons the media card shows, and the words of songs. */
SettingSection {
    id: root
    symbol: "play_circle"
    title: I18nService.tr("Media Management")
    also: ["Media Controls", "Lyrics"]
    folds: true
    readonly property var lyrics: Config.options.appearance.lyrics

    InputRow {
        symbol: "sort"
        title: I18nService.tr("Media Player Priority")
        note: I18nService.tr("The first one wins, e.g. spotify, firefox")
        text: Config.options.media.priority
        onEntered: text => Config.options.media.priority = text
    }
    SwitchRow {
        symbol: "filter_list"
        title: I18nService.tr("Filter Duplicate Players")
        note: I18nService.tr("Hide native browser players while Plasma browser integration is active, and merge duplicate entries.")
        on: Config.options.media.filterDuplicatePlayers
        onFlip: Config.options.media.filterDuplicatePlayers = !on
    }
    FontRow {
        title: I18nService.tr("Lyrics Font Family")
        symbol: "lyrics"
        value: root.lyrics.fontFamily
        onPicked: value => root.lyrics.fontFamily = value
    }
    StepperRow {
        symbol: "format_size"
        title: I18nService.tr("Lyrics size")
        from: 16; to: 84
        value: root.lyrics.fontSize
        onChanged: value => root.lyrics.fontSize = Math.round(value)
    }
    StepperRow {
        symbol: "subject"
        title: I18nService.tr("Lyrics lines around the current one")
        from: 1; to: 7
        value: root.lyrics.contextLines
        onChanged: value => root.lyrics.contextLines = Math.round(value)
    }
}
