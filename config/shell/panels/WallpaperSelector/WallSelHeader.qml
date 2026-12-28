import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"
import "../../widgets/phone"

/** Title and actions, or the search field in their place; below, whose wallpaper it is. */
ColumnLayout {
    id: root

    property Item mainSelector
    property alias searchFilterText: field.text
    readonly property Item weSettingsBtnItem: backendSettings
    readonly property bool online: mainSelector.wallhavenMode || mainSelector.naiveMode
    property bool searching: false

    readonly property real s: Appearance.effectiveScale
    spacing: 12 * s

    function search(on) {
        searching = on;
        if (on) field.forceActiveFocus();
        else field.text = "";
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8 * root.s

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 4 * root.s
            visible: !root.searching
            text: I18nService.tr("Wallpaper")
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.huge
            font.family: Appearance.font.family.title
            color: Appearance.colors.colOnLayer0
        }
        PhoneRoundButton {
            visible: !root.searching && !root.online
            symbol: root.mainSelector.sortMode === "name_asc" ? "arrow_downward" : "arrow_upward"
            onClicked: root.mainSelector.sortMode = root.mainSelector.sortMode === "name_asc" ? "name_desc" : "name_asc"
        }
        PhoneRoundButton {
            visible: !root.searching && !root.online && !root.mainSelector.liveMode
            enabled: !root.mainSelector.lockSelectionDisabled
            symbol: "shuffle"
            onClicked: root.mainSelector.triggerRandomWallpaper()
        }
        PhoneRoundButton {
            id: backendSettings
            visible: !root.searching && root.mainSelector.liveMode
            symbol: "tune"
            onClicked: root.mainSelector.inVideoMode ? root.mainSelector.toggleMpvSettingsPopup() : root.mainSelector.toggleWeSettingsPopup()
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 48 * root.s
            visible: root.searching
            radius: height / 2
            color: Appearance.colors.colLayer2

            StyledTextInput {
                id: field
                anchors { fill: parent; leftMargin: 20 * root.s; rightMargin: 12 * root.s }
                inputRadius: 0
                backgroundColor: "transparent"
                showActiveBorder: false
                leftMargin: 0
                rightMargin: 0
                font.pixelSize: Appearance.font.pixelSize.normal
                placeholder: root.mainSelector.wallhavenMode ? I18nService.tr("Search Wallhaven")
                    : root.mainSelector.naiveMode ? I18nService.tr("Search NA-ive Walls") : I18nService.tr("Search wallpapers")
                onTextChanged: root.mainSelector.searchTyped(text)
                onAccepted: root.mainSelector.searchSent(text)
            }
        }
        PhoneRoundButton {
            symbol: root.searching ? "close" : "search"
            onClicked: root.search(!root.searching)
        }
    }

    ChoiceButtons {
        Layout.fillWidth: true
        choices: [
            { value: "desktop", text: I18nService.tr("Home screen") },
            { value: "lock", text: I18nService.tr("Lock screen") }
        ]
        value: GlobalStates.wallpaperSelectorTarget
        onChosen: value => GlobalStates.wallpaperSelectorTarget = value
    }
}
