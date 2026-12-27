pragma ComponentBehavior: Bound
import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts
import Quickshell

/** Eidolon's small Android: how its apps look, its language, and starting it anew. */
SettingPage {
    id: root
    title: I18nService.tr("Android apps")

    readonly property real s: Appearance.effectiveScale
    readonly property var android: EidolonAndroid.values
    readonly property bool gone: !EidolonAndroid.present || EidolonAndroid.state === "none"

    onVisibleChanged: if (visible) EidolonAndroid.refresh()
    Component.onCompleted: EidolonAndroid.refresh()
    Binding { target: EidolonAndroid; property: "watching"; value: root.visible }

    readonly property string about: ({
        stopped: I18nService.tr("Android is not running"),
        starting: I18nService.tr("Starting"),
        drivers: I18nService.tr("Ready, starts with the first app"),
        booting: I18nService.tr("Starting, up to 4 minutes"),
        apps: I18nService.tr("Android is running"),
        asleep: I18nService.tr("Asleep until an app is opened")
    })[EidolonAndroid.state] ?? I18nService.tr("Checking…")

    SettingRow {
        visible: root.gone
        tappable: false
        symbol: "android"
        title: I18nService.tr("There is no Android in this system")
        note: I18nService.tr("It comes with Eidolon's image and the package eidolon-android")
    }

    SettingSection {
        visible: !root.gone
        symbol: "android"
        title: I18nService.tr("State")
        also: ["Android", "Container"]

        SettingRow {
            tappable: false
            title: root.about
            note: Number(root.android.windows ?? 0) > 0 ? I18nService.trn("%1 app open", "%1 apps open", Number(root.android.windows)) : ""
        }
        SettingRow {
            visible: EidolonAndroid.restart !== ""
            symbol: "restart_alt"
            title: I18nService.tr("Restart to finish")
            note: EidolonAndroid.restart === "container" ? I18nService.tr("The new resolution counts after it") : I18nService.tr("The new language counts after it")
            onTapped: EidolonAndroid.askRestart(EidolonAndroid.restart)
        }
        SettingRow {
            visible: EidolonAndroid.error !== ""
            tappable: false
            symbol: "error"
            title: EidolonAndroid.error
        }
    }

    SettingSection {
        visible: !root.gone
        enabled: EidolonAndroid.ready
        symbol: "format_size"
        title: I18nService.tr("Look")

        SliderRow {
            id: dpi
            symbol: "fit_screen"
            title: I18nService.tr("Screen density (DPI)")
            also: ["DPI", "Density", "Scale"]
            readonly property int least: 160
            readonly property int most: 640
            readonly property int set: Number(EidolonAndroid.value("dpi", root.android.dpi_default ?? "420"))
            // the finger's value until it rests, then Android's
            property int wanted: 0
            readonly property int shown: wanted || set
            valueText: `${shown} dpi`
            value: (shown - least) / (most - least)
            onMoved: value => { wanted = Math.round((least + value * (most - least)) / 10) * 10; rest.restart(); }
            Timer { id: rest; interval: 600; onTriggered: { EidolonAndroid.set("dpi", String(dpi.wanted)); dpi.wanted = 0; } }
        }
        ChoiceRow {
            symbol: "text_fields"
            title: I18nService.tr("Font size")
            choices: [85, 100, 115, 130].map(v => ({ value: String(v), text: `${v}%` }))
            value: EidolonAndroid.value("font", "100")
            onChosen: value => EidolonAndroid.set("font", value)
        }
        SwitchRow {
            symbol: "dark_mode"
            title: I18nService.tr("Dark theme")
            on: EidolonAndroid.value("theme", "light") === "dark"
            onFlip: EidolonAndroid.set("theme", on ? "light" : "dark")
        }
    }

    SettingSection {
        visible: !root.gone
        enabled: EidolonAndroid.ready
        symbol: "tune"
        title: I18nService.tr("Container")

        ChoiceRow {
            symbol: "translate"
            title: I18nService.tr("Language")
            note: I18nService.tr("After a restart of Android's apps")
            choices: [{ value: "default", text: I18nService.tr("Default") }].concat(I18nService.allAvailableLanguages.filter(c => !c.startsWith("quotes_"))
                .map(c => ({ value: c.replace("_", "-"), text: I18nService.languageName(c).replace(/ \(.*/, "") })))
            value: EidolonAndroid.value("locale", "default")
            onChosen: value => EidolonAndroid.set("locale", value)
        }
        ChoiceRow {
            symbol: "aspect_ratio"
            title: I18nService.tr("Resolution")
            also: ["Pixels"]
            note: I18nService.tr("More is sharper, less is faster and cooler. After a restart of the container")
            readonly property string usual: root.android.screen_default ?? "1080x2400"
            readonly property string panel: {
                const screen = Quickshell.screens[0];
                if (!screen) return usual;
                const w = Math.round(screen.width * screen.devicePixelRatio), h = Math.round(screen.height * screen.devicePixelRatio);
                return `${Math.min(w, h)}x${Math.max(w, h)}`;
            }
            readonly property string less: usual.split("x").map(n => Math.round(n * 2 / 3)).join("x")
            choices: [less, usual, panel].filter((v, i, all) => all.indexOf(v) === i && Number(v.split("x")[0]) >= 480)
                .sort((a, b) => parseInt(a) - parseInt(b)).map(v => ({ value: v === usual ? "default" : v, text: v.replace("x", "×") }))
            value: EidolonAndroid.value("screen", "default")
            onChosen: value => EidolonAndroid.set("screen", value)
        }
        ChoiceRow {
            symbol: "hourglass_bottom"
            title: I18nService.tr("Keep in memory after the last app")
            also: ["Unload"]
            note: I18nService.tr("About 1 GB of memory against a start of up to 4 minutes")
            choices: [
                { value: "default", text: I18nService.tr("%1 min").arg(10) },
                { value: "30", text: I18nService.tr("%1 min").arg(30) },
                { value: "60", text: I18nService.tr("%1 h").arg(1) },
                { value: "always", text: I18nService.tr("Always") }
            ]
            value: EidolonAndroid.value("keep", "default")
            onChosen: value => EidolonAndroid.set("keep", value)
        }
    }

    SettingSection {
        visible: !root.gone
        symbol: "restart_alt"
        title: I18nService.tr("Start anew")
        SettingRow {
            visible: ["apps", "asleep", "booting"].includes(EidolonAndroid.state)
            title: I18nService.tr("Restart Android's apps")
            note: I18nService.tr("When an app hangs")
            onTapped: EidolonAndroid.askRestart("apps")
        }
        SettingRow {
            visible: EidolonAndroid.state === "stopped"
            title: I18nService.tr("Start Android")
            onTapped: EidolonAndroid.restartNow("container")
        }
        SettingRow {
            visible: EidolonAndroid.state !== "stopped"
            title: I18nService.tr("Restart the container")
            note: I18nService.tr("Drivers and sound too")
            onTapped: EidolonAndroid.askRestart("container")
        }
        SettingRow {
            enabled: EidolonAndroid.ready
            title: I18nService.tr("Back to the defaults")
            onTapped: EidolonAndroid.reset()
        }
    }
}
