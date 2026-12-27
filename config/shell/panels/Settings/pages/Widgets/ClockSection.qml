import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/** The clock on the desktop. What can be set about it depends on its style. */
SettingSection {
    id: root
    symbol: "watch"
    title: I18nService.tr("Clock")
    also: ["Desktop Clock"]

    readonly property var clock: Config.options.appearance.clock
    readonly property var fonts: Config.options.appearance.clockFonts
    readonly property string style: clock.style
    readonly property var look: clock[style]

    SwitchRow {
        symbol: "schedule"
        title: I18nService.tr("Show on desktop")
        on: root.clock.showOnDesktop
        onFlip: root.clock.showOnDesktop = !on
    }
    PickRow {
        symbol: "style"
        title: I18nService.tr("Clock style")
        visible: root.clock.showOnDesktop
        options: [
            { value: "digital", text: I18nService.tr("Digital") }, { value: "analog", text: I18nService.tr("Analog") }, { value: "stacked", text: I18nService.tr("Stacked") },
            { value: "text", text: I18nService.tr("Text") }, { value: "pill", text: I18nService.tr("Pill") }, { value: "code", text: I18nService.tr("Code") }, { value: "pixel", text: I18nService.tr("Pixel") }
        ]
        value: root.clock.style
        onPicked: value => root.clock.style = value
    }
    SwitchRow {
        symbol: "calendar_today"
        title: I18nService.tr("Show date on desktop")
        visible: root.clock.showOnDesktop
        on: root.clock.showDesktopDate
        onFlip: root.clock.showDesktopDate = !on
    }
    FontRow {
        title: I18nService.tr("Time Font")
        visible: root.clock.showOnDesktop && root.style !== "pixel" // that one is drawn for its own font
        value: root.fonts.desktopTimeFont
        onPicked: value => root.fonts.desktopTimeFont = value
    }
    FontRow {
        title: I18nService.tr("Date Font")
        symbol: "calendar_month"
        visible: root.clock.showOnDesktop
        value: root.fonts.desktopDateFont
        onPicked: value => root.fonts.desktopDateFont = value
    }
    SettingRow {
        symbol: "restart_alt"
        title: I18nService.tr("Reset Position")
        visible: root.clock.showOnDesktop
        onTapped: {
            for (const k of ["desktopX", "desktopY", "desktopCenterX", "desktopCenterY", "desktopRightX"]) root.clock[k] = -1;
            root.clock.offsetX = 0;
            root.clock.offsetY = -50;
            SnackbarService.show(I18nService.tr("Back in its usual place"));
        }
    }

    // ── The look of each style ──
    component Colour: ColorRow {
        property string key
        value: root.look[key] ?? ""
        onChosen: value => root.look[key] = value
    }
    component Number: StepperRow {
        property string key
        property real usual: 0
        symbol: "format_size"
        value: root.look[key] ?? usual
        onChanged: value => root.look[key] = Math.round(value)
    }
    component Toggle: SwitchRow {
        property string key
        on: root.look[key] ?? true
        onFlip: root.look[key] = !on
    }
    component Choice: ChoiceRow {
        property string key
        value: root.look[key]
        onChosen: value => root.look[key] = value
    }
    component Way: Choice {
        symbol: "screen_rotation_alt"
        key: "isVertical"
        value: root.look.isVertical ?? true
        choices: [{ value: false, text: I18nService.tr("Horizontal") }, { value: true, text: I18nService.tr("Vertical") }]
    }
    component Align: Choice {
        symbol: "format_align_center"
        key: "alignment"
        choices: ["left", "center", "right"].map(a => ({ value: a, symbol: "format_align_" + a }))
    }
    component Style: Loader {
        property string of
        // the choice of style stays above, so what hangs on it is made only when chosen
        active: root.clock.showOnDesktop && root.style === of
        visible: active
        Layout.fillWidth: true
        Layout.topMargin: 10 * Appearance.effectiveScale
    }
    component Lines: ColumnLayout { spacing: 2 * Appearance.effectiveScale }

    Style {
        of: "digital"
        sourceComponent: Lines {
            Colour { title: I18nService.tr("Color"); key: "colorStyle" }
            Way { title: I18nService.tr("Orientation") }
            Align { title: I18nService.tr("Alignment") }
            Number { title: I18nService.tr("Font Size"); key: "fontSize"; from: 48; to: 200; usual: 84 }
            Number { title: I18nService.tr("Date Size"); key: "dateFontSize"; from: 12; to: 80; usual: 24 }
            Number { title: I18nService.tr("Date Gap"); key: "dateGap"; symbol: "expand"; from: -40; to: 60; usual: 4; suffix: "px" }
        }
    }
    Style {
        of: "analog"
        sourceComponent: Lines {
            Number { title: I18nService.tr("Clock Size"); key: "size"; symbol: "open_in_full"; from: 120; to: 480; stepSize: 5; usual: 240 }
            Choice {
                title: I18nService.tr("Background Style"); key: "backgroundStyle"; symbol: "layers"
                choices: /*tr*/ ["none", "shape", "cookie", "sine"].map(v => ({ value: v, text: I18nService.capital(I18nService.tr(v)) }))
            }
            ShapeRow {
                symbol: "interests"
                title: I18nService.tr("Face Shape")
                visible: root.look.backgroundStyle === "shape"
                shapes: ["Circle", "Square", "Slanted", "Oval", "Pill", "Triangle", "Diamond", "PuffyDiamond", "Pentagon", "Gem", "ClamShell", "Flower", "Ghostish", "Bun", "Heart", "Clover4Leaf", "Clover8Leaf", "Sunny", "VerySunny", "Burst", "SoftBurst", "Boom", "SoftBoom", "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided", "PixelCircle", "PixelTriangle"]
                value: root.look.shape
                onChosen: value => root.look.shape = value
            }
            Number { title: I18nService.tr("Sides"); key: "sides"; symbol: "hexagon"; from: 3; to: 36; usual: 12; visible: ["cookie", "sine"].includes(root.look.backgroundStyle) }
            Toggle { title: I18nService.tr("Constantly Rotate"); key: "constantlyRotate"; symbol: "autorenew" }
            Toggle { title: I18nService.tr("Time Indicators"); key: "timeIndicators"; symbol: "123" }
            Toggle { title: I18nService.tr("Hour Marks"); key: "hourMarks"; symbol: "schedule" }
            Toggle { title: I18nService.tr("Show Marks"); key: "showMarks"; symbol: "more_horiz" }
            Choice {
                title: I18nService.tr("Dial Style"); key: "dialStyle"; symbol: "trip_origin"
                visible: root.look.showMarks
                choices: /*tr*/ ["none", "dots", "full", "numbers"].map(v => ({ value: v, text: I18nService.capital(I18nService.tr(v)) }))
            }
            Choice {
                title: I18nService.tr("Hour Hand"); key: "hourHandStyle"; symbol: "schedule"
                choices: /*tr*/ ["none", "classic", "hollow", "fill"].map(v => ({ value: v, text: I18nService.capital(I18nService.tr(v)) }))
            }
            Choice {
                title: I18nService.tr("Minute Hand"); key: "minuteHandStyle"; symbol: "schedule"
                choices: /*tr*/ ["none", "classic", "thin", "medium", "bold"].map(v => ({ value: v, text: I18nService.capital(I18nService.tr(v)) }))
            }
            Choice {
                title: I18nService.tr("Second Hand"); key: "secondHandStyle"; symbol: "timer"
                choices: /*tr*/ ["none", "classic", "line", "dot"].map(v => ({ value: v, text: I18nService.capital(I18nService.tr(v)) }))
            }
            Choice {
                title: I18nService.tr("Date Style"); key: "dateStyle"; symbol: "calendar_today"
                choices: /*tr*/ ["none", "bubble", "border", "rect"].map(v => ({ value: v, text: I18nService.capital(I18nService.tr(v)) }))
            }
        }
    }
    Style {
        of: "code"
        sourceComponent: Lines {
            PickRow {
                symbol: "code"
                title: I18nService.tr("Block Style")
                options: [{ value: "js", text: I18nService.tr("JS / while") }, { value: "python", text: "Python" }, { value: "rust", text: "Rust" }, { value: "c", text: "C/C++" }, { value: "kotlin", text: "Kotlin" }]
                value: root.look.blockType
                onPicked: value => root.look.blockType = value
            }
            Colour { title: I18nService.tr("Value Color"); key: "valueColorStyle" }
            Colour { title: I18nService.tr("Keyword Color"); key: "keywordColorStyle" }
            Colour { title: I18nService.tr("Block Color"); key: "blockColorStyle" }
            Number { title: I18nService.tr("Font Size"); key: "fontSize"; from: 12; to: 48; usual: 18 }
        }
    }
    Style {
        of: "stacked"
        sourceComponent: Lines {
            Colour { title: I18nService.tr("Main Color"); key: "colorStyle" }
            Colour { title: I18nService.tr("Text Color"); key: "textColorStyle" }
            Align { title: I18nService.tr("Alignment") }
            Number { title: I18nService.tr("Clock Size"); key: "fontSize"; from: 32; to: 160; usual: 84 }
            Number { title: I18nService.tr("Label Size"); key: "labelFontSize"; from: 16; to: 84; usual: 42 }
        }
    }
    Style {
        of: "text"
        sourceComponent: Lines {
            Colour { title: I18nService.tr("Time Color"); key: "timeColorStyle" }
            Colour { title: I18nService.tr("Date Color"); key: "dateColorStyle" }
            Align { title: I18nService.tr("Alignment") }
            Number { title: I18nService.tr("Font Size"); key: "fontSize"; from: 14; to: 120; usual: 42 }
            Number { title: I18nService.tr("Date Size"); key: "dateFontSize"; from: 8; to: 60; usual: 18 }
        }
    }
    Style {
        of: "pill"
        sourceComponent: Lines {
            Colour { title: I18nService.tr("Time Color"); key: "timeColorStyle" }
            Colour { title: I18nService.tr("Pill Color"); key: "pillColorStyle"; colors: ["primaryContainer", "secondaryContainer", "tertiaryContainer", "surfaceContainerHigh", "surfaceContainerLowest"] }
            Way { title: I18nService.tr("Orientation") }
            Toggle { title: I18nService.tr("Show Background"); key: "showBackground"; symbol: "layers" }
            Number { title: I18nService.tr("Clock Size"); key: "size"; symbol: "open_in_full"; from: 60; to: 300; stepSize: 5; usual: 120 }
        }
    }
    Style {
        of: "pixel"
        sourceComponent: Lines {
            Way { title: I18nService.tr("Orientation") }
            Number { title: I18nService.tr("Clock Size"); key: "size"; symbol: "open_in_full"; from: 50; to: 200; stepSize: 5; usual: 100; suffix: "%" }
        }
    }
}
