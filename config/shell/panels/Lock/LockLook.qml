pragma Singleton
import QtQuick
import Quickshell
import "../../core"
import "../../services"

/** What the look of the lock screen can be chosen from (Settings > Lock screen > Look). */
Singleton {
    id: root

    // A new face is a line here and a component in LockClock.qml. None of them may move by
    // itself or show seconds: the lock draws once a minute (README, "What runs under the lock").
    readonly property var faces: [
        { value: "line", text: I18nService.tr("One line") },
        { value: "tall", text: I18nService.tr("Two lines") },
        { value: "cards", text: I18nService.tr("Cards") },
        { value: "pixel", text: I18nService.tr("Overlapping") },
        { value: "analog", text: I18nService.tr("With hands") },
        { value: "words", text: I18nService.tr("In words") }
    ]

    readonly property var colors: ["white", "primary", "secondary", "tertiary"]
    // The wallpaper is darkened behind the clock, in the light theme too: the theme's hue, but bright
    function tint(name: string): color {
        const c = name === "white" ? null : Appearance.lockM3colors["m3" + name];
        return c ? Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation, Math.max(0.8, c.hslLightness), 1) : "white";
    }
    // a darker one behind it, for the faces of two colours
    function shade(name: string): color {
        const c = root.tint(name);
        return Qt.hsla(Math.max(0, c.hslHue), c.hslSaturation * 0.7, 0.62, 1);
    }

    // as dark as the wallpaper is made there, to show a face on
    readonly property color night: Qt.hsla(Math.max(0, Appearance.lockM3colors.m3primary.hslHue), Math.min(0.25, Appearance.lockM3colors.m3primary.hslSaturation), 0.17, 1)

    // The two buttons at the bottom. Anyone who holds the phone can press them, so nothing is
    // offered that would hide a lost one (Wi-Fi, mobile data, airplane mode).
    readonly property var buttons: ["flashlight", "dnd", "batterySaver", "autoRotate", "nightLight"]
    readonly property var buttonChoices: root.buttons.map(type => ({ value: type, text: QuickToggles.get(type).name }))
        .concat([{ value: "power", text: I18nService.tr("Power menu") }, { value: "none", text: I18nService.tr("None") }])
}
