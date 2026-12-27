import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The places whose free space the system monitor shows. */
SettingSection {
    id: root
    symbol: "storage"
    title: I18nService.tr("Disk Monitoring")
    also: ["Storage", "Disk Space", "Mount Point"]
    readonly property var disks: Array.from(Config.options.system.monitoredDisks)
    readonly property real s: Appearance.effectiveScale

    Repeater {
        model: root.disks
        SettingRow {
            id: row
            required property var modelData
            symbol: "hard_drive"
            title: SystemData.diskAlias(modelData) || modelData.path
            note: title === modelData.path ? "" : modelData.path
            tappable: false
            PhoneRoundButton {
                symbol: "delete"
                filled: false
                onClicked: Config.options.system.monitoredDisks = root.disks.filter(d => d.path !== row.modelData.path)
            }
        }
    }
    SettingRow {
        symbol: "add"
        title: I18nService.tr("Add")
        visible: !form.visible
        onTapped: { form.visible = true; path.input.forceActiveFocus(); }
    }
    SegmentedWrapper {
        id: form
        visible: false
        Layout.fillWidth: true
        implicitHeight: fields.implicitHeight + 32 * root.s
        orientation: Qt.Vertical
        maxRadius: groupRadius
        color: Appearance.m3colors.m3surfaceContainerHigh

        function add() {
            const at = path.text.trim();
            if (at !== "" && !root.disks.some(d => d.path === at))
                Config.options.system.monitoredDisks = root.disks.concat([{ path: at, alias: alias.text.trim() }]);
            path.text = alias.text = "";
            form.visible = false;
        }
        ColumnLayout {
            id: fields
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
            spacing: 8 * root.s
            StyledTextInput { id: path; Layout.fillWidth: true; Layout.preferredHeight: 48 * root.s; inputRadius: 16; placeholder: I18nService.tr("Mount path (e.g. /home)") }
            StyledTextInput { id: alias; Layout.fillWidth: true; Layout.preferredHeight: 48 * root.s; inputRadius: 16; placeholder: I18nService.tr("Alias (e.g. Work)"); onAccepted: form.add() }
            ChoiceButtons {
                Layout.fillWidth: true
                choices: [{ value: "no", text: I18nService.tr("Cancel") }, { value: "add", text: I18nService.tr("Add") }]
                value: "add"
                onChosen: value => { if (value === "add") form.add(); else form.visible = false; }
            }
        }
    }
}
