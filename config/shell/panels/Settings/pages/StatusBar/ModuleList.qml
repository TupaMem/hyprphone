import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/**
 * What stands on the status bar: left of the camera, in the middle, right of it. The arrows
 * move a thing along the bar, over the middle too; the last row of a side adds one.
 */
SettingSection {
    id: root
    symbol: "view_agenda"
    title: I18nService.tr("Modules Positioning")
    also: ["Modules"]

    readonly property var bar: Config.options.statusBar
    readonly property bool island: bar.centerModule === "pcIsland"
    readonly property int most: 5 // on one side
    readonly property var left: Array.from(bar.leftModules)
    readonly property var right: Array.from(bar.rightModules)
    readonly property var modules: [
        { id: "clock", name: I18nService.tr("Clock"), icon: "schedule" },
        { id: "statusIconsGroup", name: I18nService.tr("Status Icons (WiFi/Volume)"), icon: "info" },
        { id: "battery", name: I18nService.tr("Battery"), icon: "battery_full" },
        { id: "networkSpeed", name: I18nService.tr("Network Speed"), icon: "speed" },
        { id: "systemMonitor", name: I18nService.tr("System Monitor"), icon: "memory" },
        { id: "sysTray", name: I18nService.tr("System Tray"), icon: "inbox" },
        { id: "distroIcon", name: I18nService.tr("Distro Icon"), icon: "computer" },
        { id: "activeWindow", name: I18nService.tr("Active Window"), icon: "subtitles" },
        { id: "workspaceIndicator", name: I18nService.tr("Workspace Indicator"), icon: "more_horiz" }
    ]
    readonly property var unused: modules.filter(m => !left.includes(m.id) && !right.includes(m.id)
        && (m.id !== "workspaceIndicator" || island))

    function write(l: var, r: var): void {
        root.bar.leftModules = l;
        root.bar.rightModules = r;
        // the clock is in one place only
        if (root.bar.centerModule === "clock" && (l.includes("clock") || r.includes("clock"))) root.bar.centerModule = "none";
    }
    function add(id: string, onLeft: bool): void {
        root.write(onLeft ? root.left.concat([id]) : root.left, onLeft ? root.right : root.right.concat([id]));
    }
    function remove(id: string): void { root.write(root.left.filter(m => m !== id), root.right.filter(m => m !== id)); }
    // one place along the bar; "|" is the middle
    function moved(id: string, by: int): var {
        const all = [...root.left, "|", ...root.right], at = all.indexOf(id), to = at + by;
        if (to < 0 || to >= all.length) return null;
        [all[at], all[to]] = [all[to], all[at]];
        const middle = all.indexOf("|"), l = all.slice(0, middle), r = all.slice(middle + 1);
        return l.length > root.most || r.length > root.most ? null : [l, r];
    }
    function setCenter(now: string): void {
        const was = root.bar.centerModule;
        if (now === was) return;
        let l = root.left, r = root.right;
        const without = (list, id) => list.filter(m => m !== id);
        // what the middle takes over leaves the sides, what it lets go goes to one
        const put = id => {
            if (l.includes(id) || r.includes(id)) return;
            if (id === "clock" && r.length >= root.most) l = l.concat([id]);
            else if (id !== "clock" && l.length < root.most) l = l.concat([id]);
            else if (r.length < root.most) r = r.concat([id]);
        };
        if (now === "none") { if (was === "clock") put("clock"); }
        else { l = without(l, "clock"); r = without(r, "clock"); }
        if (now === "pcIsland") put("workspaceIndicator");
        else { l = without(l, "workspaceIndicator"); r = without(r, "workspaceIndicator"); }
        root.bar.leftModules = l;
        root.bar.rightModules = r;
        root.bar.centerModule = now;
    }

    Side { onLeft: true }
    ChoiceRow {
        symbol: "align_horizontal_center"
        title: I18nService.tr("Center Module")
        Layout.topMargin: 10 * s
        Layout.bottomMargin: 10 * s
        choices: [{ value: "clock", text: I18nService.tr("Clock") }, { value: "pcIsland", text: I18nService.tr("pC's Island") }, { value: "none", text: I18nService.tr("None") }]
        value: root.bar.centerModule
        onChosen: value => root.setCenter(value)
    }
    Side { onLeft: false }

    component Side: ColumnLayout {
        id: side
        property bool onLeft
        readonly property var ids: onLeft ? root.left : root.right
        Layout.fillWidth: true
        spacing: 2 * Appearance.effectiveScale

        StyledText {
            Layout.leftMargin: 4 * Appearance.effectiveScale
            Layout.bottomMargin: 4 * Appearance.effectiveScale
            text: side.onLeft ? I18nService.tr("On the left") : I18nService.tr("On the right")
            color: Appearance.colors.colSubtext
        }
        Repeater {
            model: side.ids
            SettingRow {
                id: row
                required property string modelData
                readonly property var module: root.modules.find(m => m.id === modelData)
                symbol: module?.icon ?? "extension"
                title: module?.name ?? modelData
                tappable: false
                RowLayout {
                    spacing: 0
                    Move { symbol: "arrow_upward"; by: -1 }
                    Move { symbol: "arrow_downward"; by: 1 }
                    PhoneRoundButton { symbol: "close"; filled: false; implicitWidth: 44 * row.s; onClicked: root.remove(row.modelData) }
                }
                component Move: PhoneRoundButton {
                    property int by
                    readonly property var to: root.moved(row.modelData, by)
                    implicitWidth: 44 * row.s
                    filled: false
                    enabled: to !== null
                    onClicked: root.write(to[0], to[1])
                }
            }
        }
        SettingRow {
            symbol: "add"
            title: I18nService.tr("Add")
            visible: root.unused.length > 0 && side.ids.length < root.most
            onTapped: SettingsPages.picking = {
                title: side.onLeft ? I18nService.tr("On the left") : I18nService.tr("On the right"),
                options: root.unused.map(m => ({ value: m.id, text: m.name })), value: "", done: id => root.add(id, side.onLeft)
            }
        }
    }
}
