pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "."

// hyprphone: "App info" from an icon's menu: what the app is and which package it came
// with. Read only.
Singleton {
    id: root

    property var entry: null

    function show(entry: var): void {
        root.entry = entry;
        proc.running = false;
        proc.command = ["sh", Quickshell.shellPath("scripts/app-info.sh"), entry.id];
        proc.running = true;
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.entry) return;
                const info = {};
                for (const line of text.trim().split("\n")) {
                    const at = line.indexOf("=");
                    if (at > 0) info[line.slice(0, at)] = line.slice(at + 1);
                }
                const lines = [root.entry.comment || root.entry.genericName];
                if (info.package) {
                    lines.push(`${I18nService.tr("Version")}: ${info.version}`, `${I18nService.tr("Size")}: ${info.size}`,
                        `${I18nService.tr("Package")}: ${info.package}`);
                } else {
                    lines.push(I18nService.tr("Not from a package"), `${I18nService.tr("Command")}: ${root.entry.execString}`);
                }
                DialogService.requestConfirmation({
                    titleText: root.entry.name,
                    messageText: lines.filter(l => l).join("\n"),
                    iconText: "info",
                    cancelText: ""
                }, null, null);
                root.entry = null;
            }
        }
    }
}
