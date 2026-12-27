import QtQuick
import "../../core"
import "../../services"
import ".."

/** A time of the clock, "22:00"; a tap opens the clock face to pick it. */
SettingRow {
    id: root
    property string time
    signal changed(string time)

    onTapped: GlobalStates.openTimePicker(root.time, time => root.changed(time), () => {}, Config.options.time.timeStyle === "24H")
    StyledText {
        readonly property var parts: root.time.split(":")
        text: DateTime.clockText(Number(parts[0]), Number(parts[1]))
        font.family: Appearance.font.family.numbers
        font.pixelSize: Appearance.font.pixelSize.large
        color: Appearance.colors.colPrimary
    }
}
