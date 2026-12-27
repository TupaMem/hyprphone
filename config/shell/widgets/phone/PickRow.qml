import QtQuick
import "../../services"
import "../../core"
import ".."

/**
 * One of many: shows what is chosen; a tap opens the list over the page
 * (panels/Settings/SettingPicker.qml). options: [{ value, text, font? }]
 */
SettingRow {
    id: root
    property var options: []
    property var value
    property string valueText: options.find(o => o.value === value)?.text ?? String(value ?? "")
    signal picked(var value)

    note: valueText
    onTapped: SettingsPages.picking = { title: root.title, options: root.options, value: root.value, done: v => root.picked(v) }
    MaterialSymbol { text: "unfold_more"; iconSize: 24 * root.s; color: Appearance.colors.colSubtext }
}
