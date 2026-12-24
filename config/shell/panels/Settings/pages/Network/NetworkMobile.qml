import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

/** The SIM card, mobile data and its access point, sharing it, and airplane mode. */
SettingSection {
    id: root
    symbol: "signal_cellular_alt"
    title: I18nService.tr("Mobile network")

    readonly property var data: QuickToggles.get("mobileData")
    readonly property var hotspot: QuickToggles.get("hotspot")
    readonly property var airplane: QuickToggles.get("airplane")
    property string hotspotNote: ""

    Component.onCompleted: { PhoneControls.refresh(); apn.read(); hotspotInfo.running = true; }

    SearchHandler { visible: false; searchString: "Mobile network"; aliases: ["SIM", "Mobile data", "APN", "Access point name", "Operator", "Cellular", "LTE", "5G", "Hotspot", "Tethering", "Airplane mode"] }

    SettingRow {
        symbol: "sim_card"
        tappable: false
        title: !MobileNetwork.available ? I18nService.tr("No modem")
            : !MobileNetwork.hasSim ? I18nService.tr("No SIM card")
            : MobileNetwork.operator !== "" ? MobileNetwork.operator : I18nService.tr("SIM card")
        note: !MobileNetwork.available ? I18nService.tr("ModemManager does not see one")
            : !MobileNetwork.hasSim ? ""
            : !MobileNetwork.registered ? I18nService.tr("No service")
            : [MobileNetwork.tech, `${MobileNetwork.signal}%`, MobileNetwork.roaming ? I18nService.tr("Roaming") : ""].filter(t => t !== "").join(" · ")
    }
    SwitchRow {
        symbol: "swap_vert"
        title: I18nService.tr("Mobile data")
        note: root.data.reason
        enabled: root.data.available
        on: root.data.on
        onFlip: PhoneControls.toggle("data")
    }
    SettingRow {
        symbol: "cell_tower"
        title: I18nService.tr("Access point (APN)")
        note: I18nService.tr("Empty: chosen by the operator")
        enabled: root.data.available
        onTapped: field.forceActiveFocus()
        StyledTextInput {
            id: field
            Layout.preferredWidth: 170 * root.s
            inputRadius: 20
            placeholder: I18nService.tr("Automatic")
            onEditingFinished: apn.write(text.trim())
        }
    }
    SwitchRow {
        symbol: "wifi_tethering"
        title: I18nService.tr("Hotspot")
        note: !root.hotspot.available ? root.hotspot.reason : root.hotspotNote
        enabled: root.hotspot.available
        on: root.hotspot.on
        onOnChanged: hotspotInfo.running = true
        onFlip: PhoneControls.toggle("hotspot")
    }
    SwitchRow {
        symbol: "flight"
        title: I18nService.tr("Airplane mode")
        note: root.airplane.reason
        enabled: root.airplane.available
        on: root.airplane.on
        onFlip: PhoneControls.toggle("airplane")
    }

    readonly property real s: Appearance.effectiveScale

    // the script reads and writes the name; what it holds comes back into the field
    Process {
        id: apn
        property string known: ""
        function read() { command = ["sh", PhoneControls.script, "data", "apn"]; running = true; }
        function write(name) {
            if (name === known || running) return;
            command = ["sh", PhoneControls.script, "data", "apn", name === "" ? "auto" : name];
            running = true;
        }
        stdout: StdioCollector { id: said }
        stderr: StdioCollector { id: refused }
        onExited: exitCode => {
            if (command.length > 4) {
                if (exitCode !== 0) SnackbarService.show(`${I18nService.tr("Access point (APN)")}: ${refused.text.trim().split("\n").pop()}`);
                Qt.callLater(read);
                return;
            }
            known = said.text.trim();
            if (!field.activeFocus) field.text = known;
        }
    }
    Process {
        id: hotspotInfo
        command: ["sh", PhoneControls.script, "hotspot", "info"]
        stdout: StdioCollector {
            onStreamFinished: root.hotspotNote = text.trim().split("\n").filter(t => t !== "").join(" · ")
        }
    }
}
