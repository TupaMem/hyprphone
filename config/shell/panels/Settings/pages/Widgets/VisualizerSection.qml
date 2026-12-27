import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The sound that plays, as waves over the wallpaper. */
SettingSection {
    id: root
    symbol: "equalizer"
    title: I18nService.tr("Audio Visualizer")
    also: ["Cava"]
    readonly property var background: Config.options.appearance.background
    // these take their colours, their height and how they answer to the sound from here
    readonly property bool rich: background.showCava && ["mirror", "aurora", "dots"].includes(background.cavaStyle)

    SwitchRow {
        symbol: "visibility"
        title: I18nService.tr("Show on desktop")
        on: root.background.showCava
        onFlip: root.background.showCava = !on
    }
    ChoiceRow {
        symbol: "auto_awesome_mosaic"
        title: I18nService.tr("Desktop style")
        visible: root.background.showCava
        choices: [
            { value: "wave", text: I18nService.tr("Wave") }, { value: "bars", text: I18nService.tr("Bars") }, { value: "mirror", text: I18nService.tr("Mirror") },
            { value: "aurora", text: I18nService.tr("Aurora") }, { value: "dots", text: I18nService.tr("Dots") }
        ]
        value: root.background.cavaStyle
        onChosen: value => root.background.cavaStyle = value
    }
    StepperRow {
        symbol: "opacity"
        title: I18nService.tr("Desktop opacity")
        visible: root.background.showCava
        from: 0.05; to: 0.5; stepSize: 0.01
        displayFactor: 100
        suffix: "%"
        value: root.background.cavaOpacity
        onChanged: value => root.background.cavaOpacity = value
    }
    ChoiceRow {
        symbol: "palette"
        title: I18nService.tr("Desktop colors")
        visible: root.rich
        choices: [{ value: "theme", text: I18nService.tr("Theme") }, { value: "cover", text: I18nService.tr("Cover") }]
        value: root.background.cavaColorSource
        onChosen: value => root.background.cavaColorSource = value
    }
    StepperRow {
        symbol: "tune"
        title: I18nService.tr("Desktop sensitivity")
        visible: root.rich
        from: 0.5; to: 3; stepSize: 0.05
        displayFactor: 100
        suffix: "%"
        value: root.background.cavaSensitivity
        onChanged: value => root.background.cavaSensitivity = value
    }
    StepperRow {
        symbol: "height"
        title: I18nService.tr("Desktop height")
        visible: root.rich
        from: 120; to: 600; stepSize: 10
        suffix: "px"
        value: root.background.cavaHeight
        onChanged: value => root.background.cavaHeight = value
    }
}
