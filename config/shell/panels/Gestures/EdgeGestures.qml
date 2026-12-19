import QtQuick
import Quickshell
import "../../core"
import "."

/**
 * Hyprphone touch gesture strips: swipe from screen edges for Back / keyboard.
 * Three-finger gestures live in Hyprland (hyprgrass), not here, because a
 * full-screen input layer would steal touches from applications.
 */
Scope {
    id: root

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: EdgeStrip { edge: "left" }
    }

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: EdgeStrip { edge: "right" }
    }

    Variants {
        model: PhoneConfig.enabled ? Quickshell.screens : []
        delegate: EdgeStrip { edge: "bottom" }
    }
}
