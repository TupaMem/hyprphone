pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * AppSearch.qml
 * Service for matching Hyprland window classes to system icons.
 * Case-insensitive optimized for performance and reliability.
 */
Singleton {
    id: root

    // Normalized substitutions (all keys must be lowercase)
    readonly property var substitutions: ({
        "code-url-handler": "visual-studio-code",
        "code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "footclient": "foot",
        "brave-browser": "brave-desktop",
        "brave": "brave-desktop",
        "com.brave.browser": "brave-desktop",
        "google-chrome": "google-chrome",
        "microsoft-edge": "microsoft-edge",
        "spotify": "spotify",
        "spotify-client": "spotify",
        "com.spotify.client": "spotify",
        "kitty": "kitty",
        "org.wezfurlong.wezterm": "org.wezfurlong.wezterm",
        "upscayl": "org.upscayl.Upscayl"
    })

    function iconExists(iconName) {
        if (!iconName) return false;
        try {
            const path = Quickshell.iconPath(iconName, "image-missing");
            return !!path && path !== "" && !path.includes("image-missing");
        } catch (e) {
            return false;
        }
    }

    readonly property int _entryCount: DesktopEntries.applications.values.length

    // Qt reads the icon theme once: an app installed while the shell runs has
    // no icon by name until a restart. Its file is found here instead.
    property var lateIcons: ({})
    on_EntryCountChanged: rescan.restart()

    function resolve(name) {
        const late = root.lateIcons;
        if (!name || name.startsWith("/") || !late[name] || Quickshell.iconPath(name, true) !== "") return name;
        return late[name];
    }

    Timer {
        id: rescan
        interval: 2000   // a package writes its entry and its icons one after another
        onTriggered: finder.running = true
    }
    Process {
        id: finder
        command: ["sh", "-c", "find \"$HOME/.local/share/icons/hicolor\" /usr/share/icons/hicolor /usr/share/pixmaps -path '*symbolic*' -prune -o \\( -name '*.svg' -o -name '*.png' \\) -print 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {}, size = {};
                for (const path of text.split("\n")) {
                    if (!path) continue;
                    const name = path.slice(path.lastIndexOf("/") + 1, -4);
                    const s = path.endsWith(".svg") ? 100000 : Number((path.match(/\/(\d+)x\d+\//) || [0, 1])[1]);
                    if (s > (size[name] || 0)) { size[name] = s; found[name] = path; }
                }
                root.lateIcons = found;
            }
        }
    }

    function guessIcon(clientClass, initialClass, title) {
        let dummy = root._entryCount; 
        
        if (!clientClass && !initialClass && !title) return "application-x-executable";
        
        // 1. Normalize all inputs to lowercase once (Better performance)
        const lowClass = (clientClass || "").toLowerCase();
        const lowInitial = (initialClass || "").toLowerCase();
        const lowTitle = (title || "").toLowerCase();

        // 1b. NAnDoroid's own windows (Settings, System Monitor) all share the global
        // quickshell appId; show the shell's own logo for them instead.
        // An absolute path is returned because Quickshell.iconPath()/Image.source
        // both resolve it to the file directly (QIcon::fromTheme handles absolute paths).
        if (lowClass === "org.quickshell" || lowInitial === "org.quickshell" ||
            lowClass === "quickshell" || lowInitial === "quickshell") {
            return Quickshell.shellPath("assets/icons/NAnDoroid.svg");
        }

        // 2. Precise Desktop Entry Lookup (Using normalized ID)
        // Some systems store desktop IDs in mixed case, so we try raw first then lower
        const entry = DesktopEntries.byId(clientClass) || 
                      DesktopEntries.byId(initialClass) ||
                      DesktopEntries.byId(lowClass) ||
                      DesktopEntries.byId(lowInitial);
        
        if (entry && entry.icon) return root.resolve(entry.icon);

        // 3. Manual Substitutions (Now lightning fast with single lookup)
        if (substitutions[lowClass]) return substitutions[lowClass];
        if (substitutions[lowInitial]) return substitutions[lowInitial];

        // 4. Reverse domain parts (e.g., "org.upscayl.Upscayl" -> "upscayl")
        const parts = lowClass.split('.');
        if (parts.length > 1) {
            const lastPart = parts[parts.length - 1];
            if (iconExists(lastPart)) return lastPart;
        }

        // 5. Common Keywords (Already normalized)
        if (lowClass.includes("brave") || lowTitle.includes("brave")) {
            if (iconExists("brave-desktop")) return "brave-desktop";
            if (iconExists("brave")) return "brave";
            if (iconExists("brave-browser")) return "brave-browser";
            return "brave-desktop"; // Fallback to a common name
        }
        if (lowClass.includes("chrome") || lowTitle.includes("chrome")) return "google-chrome";
        if (lowClass.includes("edge") || lowTitle.includes("edge")) return "microsoft-edge";
        if (lowClass.includes("kitty")) return "kitty";
        if (lowClass.includes("code") || lowClass.includes("vsc")) return "visual-studio-code";
        if (lowClass.includes("discord")) return "discord";
        if (lowClass.includes("terminal")) return "utilities-terminal";
        if (lowClass.includes("thunar") || lowClass.includes("dolphin")) return "system-file-manager";

        // 6. Direct Icon System Check
        if (iconExists(lowClass)) return lowClass;
        if (iconExists(lowInitial)) return lowInitial;

        // 7. Last resort: Heuristic lookup (Expensive but thorough)
        const entryAlt = DesktopEntries.heuristicLookup(clientClass || initialClass || title || "");
        if (entryAlt && entryAlt.icon) return root.resolve(entryAlt.icon);

        return "application-x-executable";
    }
}
