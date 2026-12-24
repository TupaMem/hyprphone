import QtQuick
import ".."

/** A setting that is on or off; `flip` asks for the other. */
SettingRow {
    id: root
    property bool on: false
    signal flip()
    onTapped: flip()
    AndroidToggle { checked: root.on; onToggled: root.flip() }
}
