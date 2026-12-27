pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

/**
 * What there is to update: the shell (its git checkout, scripts/shell-version.sh) and, on
 * Eidolon, the system under it (the command eidolon-update: Arch, Eidolon's packages, the
 * image). The page Settings > About > Update shows it.
 *
 * "Update all" does the system first and the shell after it: the shell's Hyprland plugin is
 * built for the installed Hyprland. The system part runs as a service of its own and goes on
 * when the shell restarts; the shell part ends with that restart.
 */
Singleton {
    id: root

    // ── The shell ──
    property var shell: ({}) // {} until read; dir "" without a checkout
    readonly property string version: shell.version ?? (shell.dir === "" ? "unknown" : "...")
    readonly property bool hasCheckout: (shell.dir ?? "") !== ""
    readonly property string channel: shell.channel ?? "canary"
    readonly property int shellBehind: shell.behind ?? 0

    // ── The system: "" unknown yet, "none" no Eidolon, "old" Eidolon without eidolon-update, "yes" ──
    property string eidolon: ""
    property var system: ({}) // as `eidolon-update status` prints it
    readonly property int packages: (system.packages?.length ?? 0) + (system.arch?.length ?? 0)

    readonly property bool updateAvailable: shellBehind > 0 || packages > 0

    // ── At work ──
    property string phase: ""  // "", "check", "system", "shell"
    property string error: ""
    property string log: ""
    readonly property bool busy: phase !== ""
    property bool shellAfter: false   // Update all: the shell is still to come
    property int runsBefore: 0        // eidolon-update counts its runs: a new one has begun
    property real askedAt: 0

    function refresh(): void { shellProc.read(false); systemProc.running = true; }

    function check(): void {
        if (root.busy) return;
        root.error = "";
        root.phase = "check";
        shellProc.read(true);
        if (root.eidolon === "yes") root.askSystem("check");
        else root.systemDone();
    }

    function updateAll(): void {
        if (root.busy) return;
        root.error = root.log = "";
        if (root.packages === 0) return root.updateShell();
        root.shellAfter = true;
        root.phase = "system";
        root.askSystem("install");
    }

    function updateShell(): void {
        root.error = "";
        root.phase = "shell";
        updateProc.running = true;
    }

    function setChannel(channel: string): void {
        Quickshell.execDetached(["sh", "-c", 'f="$HOME/.config/nandoroid/install_state.json"; jq --arg c "$1" \'.channel = $c\' "$f" > "$f.new" && mv "$f.new" "$f"', "sh", channel]);
        root.shell = Object.assign({}, root.shell, { channel: channel });
        channelTimer.restart();
    }
    Timer { id: channelTimer; interval: 300; onTriggered: shellProc.read(false) }

    // ── The shell's checkout ──
    Process {
        id: shellProc
        property bool again: false
        property bool fetch: false
        function read(fetch: bool): void {
            if (running) { again = true; return; }
            shellProc.fetch = fetch;
            running = true;
        }
        command: ["bash", Quickshell.shellPath("scripts/shell-version.sh")].concat(fetch ? ["fetch"] : [])
        stdout: StdioCollector { id: shellOut }
        onExited: {
            try { root.shell = JSON.parse(shellOut.text); } catch (e) { console.warn("[VersionService] shell-version.sh:", e); }
            if (again) { again = false; read(false); }
            root.systemDone();
        }
    }
    // a quiet look at the repository when the shell starts, as before
    Component.onCompleted: { shellProc.read(true); systemProc.running = true; }

    Process {
        id: updateProc
        // It clones a missing checkout too. The checkout's own copy, for a shell installed before the command was.
        command: ["bash", "-c", `u="$HOME/.local/bin/hyprphone-update"; [ -x "$u" ] || u="$1/update.sh"; exec "$u" all "$2" 2>&1`, "sh", root.shell.dir ?? "", root.channel]
        stdout: SplitParser { onRead: line => root.log = (root.log + line + "\n").slice(-6000) }
        onExited: exitCode => {
            root.phase = "";
            // On success the script restarts the shell a second later.
            if (exitCode !== 0) root.error = root.log.trim().split("\n").pop().replace(/^xx\s+/, "");
            root.refresh();
        }
    }

    // ── The system ──
    function askSystem(what: string): void {
        root.runsBefore = root.system.runs ?? 0;
        root.askedAt = Date.now();
        askProc.command = ["eidolon-update", what];
        askProc.running = true;
    }
    Process {
        id: askProc
        stderr: StdioCollector { id: askErr }
        onExited: exitCode => {
            if (exitCode === 0) return poll.start();
            root.fail(askErr.text.trim().split("\n").pop() || I18nService.tr("The update service did not answer"));
        }
    }
    function fail(text: string): void {
        poll.stop();
        root.shellAfter = false;
        root.phase = "";
        root.error = text;
    }
    // A check ends when both halves have; an install when the service is done with it.
    function systemDone(): void {
        if (poll.running || askProc.running) return;
        if (root.phase === "check" && !shellProc.running) root.phase = "";
    }
    Timer {
        id: poll
        interval: 1500
        repeat: true
        onTriggered: systemProc.running = true
    }
    Process {
        id: systemProc
        command: ["sh", "-c", 'command -v eidolon-update >/dev/null || { [ -e /etc/eidolon-release ] && exit 4; exit 3; }; exec eidolon-update status']
        stdout: StdioCollector { id: systemOut }
        onExited: exitCode => {
            root.eidolon = exitCode === 3 ? "none" : exitCode === 4 ? "old" : "yes";
            if (exitCode !== 0) return;
            try { root.system = JSON.parse(systemOut.text); } catch (e) { return console.warn("[VersionService] eidolon-update:", e); }
            if (!poll.running) {
                // the shell came back while the service was still at work
                if (root.system.busy && !root.busy) { root.phase = root.system.busy === "install" ? "system" : "check"; root.runsBefore = -1; poll.start(); }
                return;
            }
            if (root.phase === "system") logProc.running = true;
            if (root.system.busy) return;
            if ((root.system.runs ?? 0) <= root.runsBefore) {
                if (Date.now() - root.askedAt > 20000) root.fail(I18nService.tr("The update service did not start"));
                return;
            }
            poll.stop();
            if (root.system.failed) return root.fail(root.system.failed);
            if (root.phase === "check") return root.systemDone();
            root.phase = "";
            const restart = root.system.last?.restart ?? [];
            // A new Hyprland, Quickshell or Qt wants the shell set up anew also when it is the newest.
            if (root.shellAfter && (root.shellBehind > 0 || !root.hasCheckout || restart.includes("session"))) root.updateShell();
            root.shellAfter = false;
        }
    }
    Process {
        id: logProc
        command: ["tail", "-n", "40", "/run/eidolon-update/log"]
        stdout: StdioCollector { onStreamFinished: root.log = text }
    }
}
