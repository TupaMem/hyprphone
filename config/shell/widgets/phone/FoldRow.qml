import QtQuick
import "../../core"
import ".."

/** A line that unfolds what is below it: the lines after it show while `open` is true. */
SettingRow {
    id: root
    property string value
    property bool foldable: true
    property bool open: false
    tappable: foldable
    onTapped: open = !open
    StyledText { visible: root.value !== ""; text: root.value; color: Appearance.colors.colSubtext }
    MaterialSymbol {
        visible: root.foldable
        text: "keyboard_arrow_down"
        iconSize: 24 * root.s
        color: Appearance.colors.colSubtext
        rotation: root.open ? 180 : 0
        Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
}
