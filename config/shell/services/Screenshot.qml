pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../core/functions" as Functions

/**
 * Whole-screen screenshot: saved and copied as Settings say, then the preview or a
 * snackbar. Used by the quick settings tile and the quick actions bar.
 */
Singleton {
    id: root

    property string pendingPath: ""

    // The panel that asked is still sliding away: `delay` keeps it out of the picture.
    function fullScreen(delay = 300) {
        Functions.General.delayedAction(delay, () => root.take());
    }

    function take() {
        if (proc.running) return;
        const cfg = (Config.ready && Config.options.screenshot) ? Config.options.screenshot : null;
        const saveDir = Functions.FileUtils.trimFileProtocol(cfg ? cfg.savePath : "~/Pictures/Screenshots");
        const tempDir = Functions.FileUtils.trimFileProtocol(Directories.screenshotTemp);
        const tempPath = `${tempDir}/full-${Date.now()}.png`;
        const copy = (!cfg || cfg.autoCopy) ? ` | tee >(wl-copy)` : "";
        root.pendingPath = tempPath;
        proc.command = ["bash", "-c", (!cfg || cfg.autoSave)
            ? `mkdir -p "${tempDir}" && mkdir -p "${saveDir}" && grim - | tee "${tempPath}" ${copy} > "${saveDir}/Screenshot_$(date +%Y-%m-%d-%H-%M-%S).png"`
            : `mkdir -p "${tempDir}" && grim - | tee "${tempPath}" ${copy} > /dev/null`];
        proc.running = true;
    }

    Process {
        id: proc
        onExited: (exitCode, exitStatus) => {
            const path = root.pendingPath;
            root.pendingPath = "";
            if (exitCode !== 0 || path === "") return;
            GlobalStates.screenshotTaken(path);
            // The preview overlay is its own success proof; only give a
            // snackbar when it is disabled, matching what actually happened
            const cfg = (Config.ready && Config.options.screenshot) ? Config.options.screenshot : null;
            if (cfg && cfg.showPreview) return;
            if (cfg && !cfg.autoSave && cfg.autoCopy)
                SnackbarService.show(I18nService.tr("Screenshot copied to clipboard"));
            else if (!cfg || cfg.autoSave)
                SnackbarService.show(I18nService.tr("Screenshot saved"));
        }
    }
}
