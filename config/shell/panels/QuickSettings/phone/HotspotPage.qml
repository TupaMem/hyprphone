import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../../core"
import "../../../services"
import "../../../widgets"

/** Hotspot: on or off, and the name and password to type on the other device. */
QsPage {
    id: root
    title: I18nService.tr("Hotspot")
    action: root.on ? I18nService.tr("Turn off") : I18nService.tr("Turn on")
    onActed: PhoneControls.toggle("hotspot")
    readonly property bool on: PhoneControls.isOn("hotspot")
    property string network: ""
    property string password: ""

    function read() { info.running = true; }
    Component.onCompleted: read()
    onOnChanged: read()

    Process {
        id: info
        command: ["sh", PhoneControls.script, "hotspot", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.network = lines[0] ?? "";
                root.password = lines[1] ?? "";
            }
        }
    }

    component Field: ColumnLayout {
        property string label
        property string value
        spacing: 0
        StyledText { text: parent.label; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
        StyledText { text: parent.value; font.pixelSize: Appearance.font.pixelSize.large; color: Appearance.colors.colOnLayer1 }
    }

    Field { visible: root.network !== ""; label: I18nService.tr("Network name"); value: root.network }
    Field { visible: root.password !== ""; label: I18nService.tr("Password"); value: root.password }
    StyledText {
        visible: root.network === ""
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: I18nService.tr("The name and password appear after the first start.")
        color: Appearance.colors.colSubtext
    }
}
