import QtQuick
import Quickshell
import "../../core"
import "."

/**
 * Hyprphone: what the shell draws for touch gestures at the screen's sides. The gestures
 * themselves are touch-shell's (touch/); the strips only stand in for it.
 */
Scope {
    id: root

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: BackArrow {}
    }

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: TerminalRing {}
    }

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: EdgeStrip { edge: "left" }
    }

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: EdgeStrip { edge: "right" }
    }
}
