import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../../core"
import "../../../core/functions" as Functions
import "../../../services"
import "../../../widgets"
import "../../../widgets/phone"

/** Hotspot: on or off, and the name and password to type on the other device. */
Item {
    id: root
    signal dismiss()
    readonly property real s: Appearance.effectiveScale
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

    Rectangle {
        anchors.fill: parent
        color: Functions.ColorUtils.applyAlpha(Appearance.colors.colLayer0, 0.6)
        radius: Appearance.rounding.panel
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
        implicitHeight: content.implicitHeight + 40 * root.s
        radius: Appearance.rounding.panel
        color: Appearance.colors.colLayer1
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: content
            anchors { fill: parent; margins: 20 * root.s }
            spacing: 16 * root.s
            StyledText { text: I18nService.tr("Hotspot"); font.pixelSize: Appearance.font.pixelSize.huge; color: Appearance.colors.colOnLayer1 }
            Field { visible: root.network !== ""; label: I18nService.tr("Network name"); value: root.network }
            Field { visible: root.password !== ""; label: I18nService.tr("Password"); value: root.password }
            StyledText {
                visible: root.network === ""
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18nService.tr("The name and password appear after the first start.")
                color: Appearance.colors.colSubtext
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                TextButton { label: I18nService.tr("Done"); onClicked: root.dismiss() }
                TextButton { strong: true; label: root.on ? I18nService.tr("Turn off") : I18nService.tr("Turn on"); onClicked: PhoneControls.toggle("hotspot") }
            }
        }
    }

    component TextButton: RippleButton {
        id: button
        property string label
        property bool strong: false
        implicitHeight: 48 * root.s
        implicitWidth: labelText.implicitWidth + 40 * root.s
        buttonRadius: height / 2
        colBackground: strong ? Appearance.colors.colPrimary : Appearance.colors.colLayer3
        contentItem: Item {
            StyledText {
                id: labelText
                anchors.centerIn: parent
                text: button.label
                font.weight: Font.Medium
                color: button.strong ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
            }
        }
    }
}
