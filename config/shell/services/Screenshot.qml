pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/functions" as Functions
import "."

/**
 * Screenshots: taking one of the whole screen (the quick settings tile, power + volume down)
 * and what is done with the file later (copy, edit, delete).
 */
Singleton {
    id: root

    readonly property var options: Config.ready ? Config.options.screenshot : null
    readonly property string folder: Functions.FileUtils.expandHomePath(Functions.FileUtils.trimFileProtocol(options ? options.savePath : "~/Pictures/Screenshots"))
    // the shell's own hints step out of the picture meanwhile
    property bool taking: false
    property string pendingPath: ""

    // Where the next picture goes: the gallery, or the temporary folder until it is saved by hand
    function newPath(): string {
        const dir = !root.options || root.options.autoSave ? root.folder : Directories.screenshotTemp;
        return `${Functions.FileUtils.trimFileProtocol(dir)}/Screenshot_${Qt.formatDateTime(new Date(), "yyyy-MM-dd-HH-mm-ss-zzz")}.png`;
    }
    function isTemporary(path: string): bool {
        return path.startsWith(Functions.FileUtils.trimFileProtocol(Directories.screenshotTemp) + "/");
    }

    // The panel that asked is still sliding away: `delay` keeps it out of the picture.
    function fullScreen(delay = 300) {
        Functions.General.delayedAction(delay, () => root.take());
    }

    function take() {
        if (root.taking) return;
        const hints = GlobalStates.screenshotPreview || SnackbarService.visible || Osd.shown;
        SnackbarService.dismiss();
        Osd.hide();
        root.taking = true;
        // Hyprland fades a closed layer out for 0.2 s
        if (hints) Functions.General.delayedAction(260, () => root._grab());
        else root._grab();
    }
    function _grab() {
        root.pendingPath = root.newPath();
        const copy = !root.options || root.options.autoCopy;
        // the pictures of the temporary folder are in memory: old ones go
        proc.command = ["sh", "-c", `
            command -v grim >/dev/null || exit 9
            # whole at once: the gallery reads a new file the moment it is there
            part="$(dirname "$1")/.part-$(basename "$1")"
            mkdir -p "$(dirname "$1")" && grim "$part" && [ -s "$part" ] && mv "$part" "$1" || { rm -f "$part"; exit 1; }
            [ "$2" = 0 ] || wl-copy --type image/png <"$1" >/dev/null 2>&1
            find "$3" -name '*.png' -mmin +60 -delete 2>/dev/null; exit 0`,
            "sh", root.pendingPath, copy ? "1" : "0", Functions.FileUtils.trimFileProtocol(Directories.screenshotTemp)];
        proc.running = true;
    }

    Process {
        id: proc
        onExited: exitCode => {
            root.taking = false;
            if (exitCode !== 0) {
                SnackbarService.show(exitCode === 9 ? I18nService.tr("Install %1 to take screenshots").arg("grim")
                    : I18nService.tr("The screenshot could not be taken"));
                return;
            }
            GlobalStates.screenshotTaken(root.pendingPath);
            // The preview overlay is its own success proof; only give a
            // snackbar when it is disabled, matching what actually happened
            if (root.options && root.options.showPreview) return;
            if (root.options && !root.options.autoSave && root.options.autoCopy)
                SnackbarService.show(I18nService.tr("Screenshot copied to clipboard"));
            else if (!root.options || root.options.autoSave)
                SnackbarService.show(I18nService.tr("Screenshot saved"));
        }
    }

    // ── What is done with a picture ──
    function copy(path: string): void {
        Quickshell.execDetached(["sh", "-c", 'exec wl-copy --type "$(file -b --mime-type "$1" 2>/dev/null || echo image/png)" <"$1"', "sh", path]);
    }

    /** From the temporary folder into the gallery. */
    function save(path: string): void {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$2" && mv "$1" "$2/"', "sh", path, root.folder]);
        SnackbarService.show(I18nService.tr("Screenshot saved"));
    }

    /** In Swappy or Satty; the edited picture is a new one beside the old. */
    function edit(path: string): void {
        const editor = Share.editor;
        if (editor === "") {
            SnackbarService.show(I18nService.tr("Install %1 to edit screenshots").arg("swappy"));
            return;
        }
        const command = [editor, "-f", path, "-o", root.newPath().replace(/^.*\//, root.folder + "/")];
        LauncherSearch.launchApp({ id: editor }, { command: command, execute: () => Quickshell.execDetached(command) });
    }

    // A deleted picture is only hidden while it can be brought back. If the shell ends
    // meanwhile, the next one deletes it.
    readonly property string _hidden: ".deleted-"
    property string _deleted: ""
    function remove(path: string): void {
        root._forget();
        const name = Functions.FileUtils.fileNameForPath(path);
        const hidden = `${Functions.FileUtils.parentDirectory(path)}/${root._hidden}${name}`;
        root._deleted = hidden;
        Quickshell.execDetached(["mv", "-f", path, hidden]);
        SnackbarService.show(I18nService.tr("Screenshot deleted"), I18nService.tr("Undo"), () => {
            root._deleted = "";
            Quickshell.execDetached(["mv", "-n", hidden, path]);
            if (GlobalStates.screenshotShown) GlobalStates.screenshotAsked = path; // and back to it
        }, 6000);
        gone.restart();
    }
    function _forget(): void {
        if (root._deleted !== "") Quickshell.execDetached(["rm", "-f", root._deleted]);
        root._deleted = "";
    }
    Timer {
        id: gone
        interval: 6500 // after the snackbar
        onTriggered: root._forget()
    }
    onFolderChanged: if (Config.ready) sweep.restart()
    Timer {
        id: sweep
        interval: 5000
        running: Config.ready
        onTriggered: if (root._deleted === "") Quickshell.execDetached(["find", root.folder, "-maxdepth", "1", "(", "-name", root._hidden + "*", "-o", "-name", ".part-Screenshot_*", ")", "-type", "f", "-delete"])
    }
}
