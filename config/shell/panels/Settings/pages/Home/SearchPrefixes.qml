import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The signs that make the search look for one kind of thing only. */
SettingSection {
    id: root
    symbol: "manage_search"
    title: I18nService.tr("Search prefixes")
    also: ["Search Engine"]
    folds: true

    component Prefix: SettingRow {
        id: prefix
        property string key
        property string usual
        onTapped: field.input.forceActiveFocus()
        StyledTextInput {
            id: field
            implicitWidth: 72 * prefix.s
            implicitHeight: 44 * prefix.s
            inputRadius: 14
            horizontalAlignment: TextInput.AlignHCenter
            text: Config.options.search[prefix.key]
            placeholder: prefix.usual
            onEditingFinished: Config.options.search[prefix.key] = text
        }
    }

    Prefix { symbol: "calculate"; title: I18nService.tr("Math Prefix"); key: "mathPrefix"; usual: "=" }
    Prefix { symbol: "public"; title: I18nService.tr("Web Search Prefix"); key: "webPrefix"; usual: "!" }
    Prefix { symbol: "mood"; title: I18nService.tr("Emoji Prefix"); key: "emojiPrefix"; usual: ":" }
    Prefix { symbol: "content_paste"; title: I18nService.tr("Clipboard Prefix"); key: "clipboardPrefix"; usual: ";" }
    Prefix { symbol: "folder_open"; title: I18nService.tr("File Search Prefix"); key: "filePrefix"; usual: "?" }
    Prefix { symbol: "terminal"; title: I18nService.tr("Command Prefix"); key: "commandPrefix"; usual: ">" }
    Prefix { symbol: "settings"; title: I18nService.tr("Settings Search Prefix"); key: "settingsPrefix"; usual: "<" }
}
