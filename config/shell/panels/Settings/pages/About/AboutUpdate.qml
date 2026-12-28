pragma ComponentBehavior: Bound
import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/**
 * Updates of the shell and of the Eidolon under it, next to each other. What there is and
 * how it goes comes from VersionService; here it is only shown and asked for.
 */
ColumnLayout {
    id: root
    spacing: 12 * s

    readonly property real s: Appearance.effectiveScale
    readonly property var sys: VersionService.system
    readonly property var image: sys.image ?? null
    readonly property var release: sys.release ?? ({})
    readonly property var restart: sys.last?.restart ?? []

    onVisibleChanged: if (visible) VersionService.refresh()

    function day(iso) { return I18nService.date(new Date(iso), "d MMM"); }
    function megabytes(bytes) { return I18nService.amount(bytes / 1e6, 0, /*tr*/ "MB"); }
    function versions(list) { return (list ?? []).map(p => ({ text: p.name, end: `${p.have} → ${p.new}` })); }
    function commits(list) { return (list ?? []).map(c => ({ text: c.subject, end: root.day(c.date) })); }
    function trouble(part) { return (root.sys.errors ?? []).some(e => e.part === part); }
    readonly property string partNames: (image?.parts ?? []).map(p => ({
        kernel: I18nService.tr("kernel"), boot: I18nService.tr("start-up"), tools: I18nService.tr("system scripts"),
        profile: I18nService.tr("phone profile"), android: I18nService.tr("Android's images")
    })[p] ?? p).join(", ")

    readonly property string headline: {
        switch (VersionService.phase) {
        case "check": return I18nService.tr("Checking…");
        case "system": return I18nService.tr("Updating the system");
        case "shell": return I18nService.tr("Updating the shell");
        }
        if (VersionService.error !== "") return I18nService.tr("It did not work out");
        if (VersionService.updateAvailable) return I18nService.tr("There are updates");
        return VersionService.hasCheckout ? I18nService.tr("Everything is up to date") : I18nService.tr("Not checked yet");
    }
    readonly property string subline: {
        if (VersionService.phase === "system") {
            const n = sys.done ?? 0, of = sys.total ?? 0;
            switch (sys.step) {
            case "ours": return I18nService.tr("Downloading %1").arg(sys.name ?? "");
            case "keys": return I18nService.tr("Mirrors and keys");
            case "download": return I18nService.trn("Downloading %1 package", "Downloading %1 packages", of);
            case "install": return I18nService.tr("Installing %1 of %2").arg(n).arg(of);
            case "android-tools": return I18nService.tr("Downloading %1").arg("Android");
            default: return I18nService.tr("Looking for what is new");
            }
        }
        if (VersionService.phase === "shell") return I18nService.tr("The shell starts anew at the end");
        if (VersionService.phase === "check") return "";
        if (VersionService.error !== "") return VersionService.error;
        return sys.checked ? I18nService.tr("Checked %1").arg(I18nService.date(new Date(sys.checked * 1000), "d MMM, HH:mm")) : "";
    }

    function updateAll() {
        const n = VersionService.packages;
        if (n === 0) return VersionService.updateAll();
        const size = (sys.download ?? 0) > 0 ? " " + I18nService.tr("About %1 to download.").arg(root.megabytes(sys.download)) : "";
        DialogService.requestConfirmation({
            titleText: I18nService.tr("Update everything?"),
            messageText: I18nService.trn("%1 system package and the shell.", "%1 system packages and the shell.", n) + size + " "
                + I18nService.tr("The shell may start anew at the end."),
            iconText: "system_update", confirmText: I18nService.tr("Update")
        }, () => VersionService.updateAll(), null);
    }

    // ── How it stands ──
    Rectangle {
        Layout.fillWidth: true
        Layout.bottomMargin: 12 * root.s
        implicitHeight: hero.implicitHeight + 40 * root.s
        radius: Appearance.rounding.panel
        readonly property bool failed: VersionService.error !== ""
        color: failed ? Appearance.m3colors.m3errorContainer : VersionService.updateAvailable || VersionService.busy ? Appearance.m3colors.m3primaryContainer : Appearance.m3colors.m3surfaceContainerHigh
        readonly property color ink: failed ? Appearance.m3colors.m3onErrorContainer : VersionService.updateAvailable || VersionService.busy ? Appearance.m3colors.m3onPrimaryContainer : Appearance.colors.colOnLayer1
        id: heroCard
        ColumnLayout {
            id: hero
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 22 * root.s; rightMargin: 22 * root.s }
            spacing: 16 * root.s
            RowLayout {
                spacing: 16 * root.s
                MaterialLoadingIndicator { visible: VersionService.busy; implicitSize: 36 * root.s }
                MaterialSymbol {
                    visible: !VersionService.busy
                    text: heroCard.failed ? "error" : VersionService.updateAvailable ? "system_update" : "check_circle"
                    iconSize: 36 * root.s
                    color: heroCard.ink
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2 * root.s
                    StyledText { Layout.fillWidth: true; text: root.headline; wrapMode: Text.WordWrap; font.pixelSize: Appearance.font.pixelSize.huge; font.family: Appearance.font.family.title; font.weight: Font.Medium; color: heroCard.ink }
                    StyledText { Layout.fillWidth: true; visible: text !== ""; text: root.subline; wrapMode: Text.Wrap; color: heroCard.ink; opacity: 0.8 }
                }
            }
            StyledProgressBar {
                Layout.fillWidth: true
                visible: VersionService.phase === "system" && root.sys.step === "install" && (root.sys.total ?? 0) > 0
                value: (root.sys.done ?? 0) / Math.max(1, root.sys.total ?? 1)
            }
            RowLayout {
                visible: !VersionService.busy
                spacing: 8 * root.s
                PillButton {
                    visible: VersionService.updateAvailable || (VersionService.shell.dir === "")
                    primary: true
                    buttonText: VersionService.hasCheckout ? I18nService.tr("Update all") : I18nService.tr("Download the shell")
                    onClicked: root.updateAll()
                }
                PillButton { buttonText: I18nService.tr("Check now"); onClicked: VersionService.check() }
            }
        }
    }

    // ── What still runs with its old files ──
    SettingSection {
        visible: root.restart.length > 0 && !VersionService.busy
        symbol: "restart_alt"
        title: I18nService.tr("To finish the update")
        SettingRow {
            visible: root.restart.includes("android")
            title: I18nService.tr("Restart Android")
            note: I18nService.tr("It still runs the old version. Sound and Bluetooth stop for a moment.")
            onTapped: EidolonAndroid.askRestart("container")
        }
        SettingRow {
            visible: root.restart.includes("session")
            title: I18nService.tr("Log out and in")
            note: I18nService.tr("Hyprland still runs the old version")
            onTapped: DialogService.requestConfirmation({
                titleText: I18nService.tr("Log out and in"), messageText: I18nService.tr("Everything that is open closes."),
                iconText: "logout", confirmText: I18nService.tr("Log Out")
            }, () => Session.logout(), null)
        }
    }

    // ── The shell ──
    SettingSection {
        symbol: "phone_android"
        title: "hyprphone"
        FoldRow {
            id: shellFold
            title: I18nService.tr("Shell")
            note: !VersionService.hasCheckout ? I18nService.tr("Its files are here, its repository is not: the first update fetches it")
                : VersionService.shell.reached === false ? I18nService.tr("The repository did not answer")
                : VersionService.shellBehind > 0 ? I18nService.trn("%1 new change", "%1 new changes", VersionService.shellBehind)
                : (VersionService.shell.ahead ?? 0) > 0 ? I18nService.trn("%1 change of your own", "%1 changes of your own", VersionService.shell.ahead)
                : I18nService.tr("Up to date")
            value: VersionService.hasCheckout ? VersionService.version : ""
            foldable: VersionService.hasCheckout
        }
        LinesCard { visible: shellFold.open; lines: root.commits(VersionService.shell.changes) }
        SettingRow {
            visible: VersionService.shellBehind > 0 && VersionService.packages > 0 && !VersionService.busy
            title: I18nService.tr("Update only the shell")
            onTapped: VersionService.updateShell()
        }
        ChoiceRow {
            visible: VersionService.hasCheckout
            title: I18nService.tr("Update channel")
            note: VersionService.channel === "stable" ? I18nService.tr("Marked releases only; while there are none, the newest") : I18nService.tr("Every change as it comes")
            choices: [{ value: "canary", text: I18nService.tr("Latest") }, { value: "stable", text: I18nService.tr("Release") }]
            value: VersionService.channel
            onChosen: value => VersionService.setChannel(value)
        }
    }

    // ── The system under it ──
    SettingSection {
        visible: VersionService.eidolon === "yes" || VersionService.eidolon === "old"
        symbol: "memory"
        title: "Eidolon"

        SettingRow {
            visible: VersionService.eidolon === "old"
            tappable: false
            title: I18nService.tr("Updates come with the next image")
            note: I18nService.tr("This one has no eidolon-update yet")
        }
        FoldRow {
            id: oursFold
            visible: VersionService.eidolon === "yes"
            readonly property int fresh: root.sys.packages?.length ?? 0
            title: I18nService.tr("Eidolon's packages")
            note: root.trouble("packages") ? I18nService.tr("The list could not be read")
                : fresh > 0 ? I18nService.trn("%1 to update", "%1 to update", fresh) : root.sys.checked ? I18nService.tr("Up to date") : I18nService.tr("Not checked yet")
        }
        LinesCard {
            visible: oursFold.visible && oursFold.open
            lines: {
                const fresh = root.sys.packages ?? [];
                return (root.sys.ours ?? []).map(p => ({ text: p.name, end: [p.have, fresh.find(f => f.name === p.name)?.new].filter(v => v).join(" → ") }));
            }
        }
        FoldRow {
            id: archFold
            visible: VersionService.eidolon === "yes"
            readonly property int fresh: root.sys.arch?.length ?? 0
            title: I18nService.tr("Arch packages")
            note: root.trouble("arch") ? I18nService.tr("The mirrors did not answer")
                : fresh > 0 ? I18nService.trn("%1 to update", "%1 to update", fresh) + ((root.sys.download ?? 0) > 0 ? " · " + root.megabytes(root.sys.download) : "")
                : root.sys.checked ? I18nService.tr("Up to date") : I18nService.tr("Not checked yet")
            foldable: fresh > 0
        }
        LinesCard { visible: archFold.visible && archFold.open && archFold.fresh > 0; lines: root.versions(root.sys.arch) }
        FoldRow {
            id: imageFold
            visible: VersionService.eidolon === "yes"
            title: I18nService.tr("System image")
            note: root.trouble("image") ? I18nService.tr("GitHub did not answer")
                : !root.image ? I18nService.tr("Not checked yet")
                : !root.image.known ? I18nService.tr("Made from work that is not on GitHub, nothing to compare with")
                : root.partNames !== "" ? I18nService.tr("A newer one can be made on the PC: %1").arg(root.partNames) : I18nService.tr("Up to date")
            value: root.release.built ? root.day(root.release.built) : ""
        }
        LinesCard {
            visible: imageFold.visible && imageFold.open
            lines: [{ text: I18nService.tr("Kernel"), end: root.release.kernel ?? "" }, { text: I18nService.tr("Made from"), end: root.release.commit || "–" }]
                .concat(root.partNames !== "" ? root.commits(root.image.commits) : [])
        }
        StyledText {
            Layout.fillWidth: true
            Layout.margins: 8 * root.s
            visible: root.release.ram === true
            wrapMode: Text.WordWrap
            text: I18nService.tr("The system lives in memory: after a restart of the phone its packages are the image's again. Nothing is written to the phone's partitions.")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }

    // ── The log ──
    SettingSection {
        visible: VersionService.log !== ""
        symbol: "terminal"
        title: I18nService.tr("Log")
        FoldRow {
            id: logFold
            title: VersionService.log.trim().split("\n").pop()
            open: VersionService.error !== ""
        }
        SegmentedWrapper {
            visible: logFold.open
            Layout.fillWidth: true
            implicitHeight: logText.implicitHeight + 24 * root.s
            maxRadius: groupRadius
            orientation: Qt.Vertical
            color: Appearance.m3colors.m3surfaceContainerHigh
            StyledText {
                id: logText
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16 * root.s; rightMargin: 16 * root.s }
                text: VersionService.log.trim().split("\n").slice(-30).join("\n")
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }
    }
}
