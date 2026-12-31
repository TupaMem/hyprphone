pragma ComponentBehavior: Bound
import "../../../../core"
import "../../../../services"
import "../../../../widgets"
import "../../../../widgets/phone"
import "../../../Lock"
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

/** How the lock screen looks. What is changed shows at once in the small one at the top. */
SettingPage {
    id: root
    title: I18nService.tr("Look of the lock screen")

    readonly property real s: Appearance.effectiveScale
    readonly property var lock: Config.options.lock
    // Settings asks: it belongs to the page of the lock screen, not to the list
    function back(): bool { SettingsPages.open("lock", ""); return true; }

    // The small one stays in sight while the rest goes by under it, where the window is high
    // enough: not above the keyboard or with the phone on its side.
    readonly property bool pinned: height > 2 * sample.height
    covered: pinned ? sample.height : 0
    Rectangle {
        id: sample
        z: 1
        transform: Translate { y: root.pinned ? Math.max(0, root.contentY) : 0 }
        Layout.fillWidth: true
        implicitHeight: 336 * root.s
        color: Appearance.colors.colLayer0
        ClippingRectangle {
            id: small
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property real part: 320 * root.s / whole.height
            width: whole.width * part
            height: 320 * root.s
            radius: Appearance.rounding.large
            color: "black"
            Item {
                id: whole
                width: 480 * root.s
                height: 1056 * root.s
                scale: small.part
                transformOrigin: Item.TopLeft
                enabled: false
                LockBackdrop { anchors.fill: parent }
                LockGlance { room: 448 * root.s; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 * root.s; topMargin: 96 * root.s } }
                LockFoot { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24 * root.s; bottomMargin: 34 * root.s } }
            }
        }
    }

    SettingSection {
        symbol: "schedule"
        title: I18nService.tr("Clock")
        also: ["Clock face", "Watch face", "Clock style"]
        GridLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 8 * root.s
            columns: 3
            uniformCellWidths: true
            columnSpacing: 8 * root.s
            rowSpacing: 8 * root.s
            Repeater {
                model: LockLook.faces
                RippleButton {
                    id: face
                    required property var modelData
                    readonly property bool current: root.lock.clock.face === modelData.value
                    Layout.fillWidth: true
                    implicitHeight: 132 * root.s
                    buttonRadius: Appearance.rounding.large
                    focusPolicy: Qt.NoFocus
                    colBackground: current ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHigh
                    onClicked: root.lock.clock.face = modelData.value
                    contentItem: ColumnLayout {
                        spacing: 4 * root.s
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Appearance.rounding.normal
                            color: LockLook.night
                            LockClock {
                                anchors.centerIn: parent
                                face: face.modelData.value
                                size: ["line", "words"].includes(face) ? 0.36 : 0.31
                                room: parent.width - 12 * root.s
                                roomY: parent.height - 12 * root.s
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: face.modelData.text
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: face.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
        ColorRow {
            title: I18nService.tr("Clock color")
            colors: LockLook.colors
            paint: LockLook.tint
            value: root.lock.clock.color
            onChosen: value => root.lock.clock.color = value
        }
        StepperRow {
            symbol: "format_size"
            title: I18nService.tr("Clock size")
            from: 60; to: 140; stepSize: 10; suffix: "%"
            value: root.lock.clock.size
            onChanged: value => root.lock.clock.size = Math.round(value)
        }
        ShapeRow {
            symbol: "interests"
            title: I18nService.tr("Shape of the dial")
            visible: root.lock.clock.face === "analog"
            shapes: ["Circle", "Cookie12Sided", "Cookie9Sided", "Cookie6Sided", "Cookie4Sided", "Sunny", "Clover8Leaf", "Square", "Pentagon", "None", "Clover4Leaf", "Flower", "Gem", "SoftBurst", "PuffyDiamond"]
            value: root.lock.clock.shape
            onChosen: value => root.lock.clock.shape = value
        }
        ChoiceRow {
            symbol: "format_bold"
            title: I18nService.tr("Thickness of the digits")
            visible: root.lock.clock.face !== "analog" && root.lock.clock.face !== "pixel"
            choices: [
                { value: "light", text: I18nService.tr("Thin") },
                { value: "medium", text: I18nService.tr("Medium") },
                { value: "bold", text: I18nService.tr("Thick") }
            ]
            value: root.lock.clock.weight
            onChosen: value => root.lock.clock.weight = value
        }
        ChoiceRow {
            symbol: "format_align_center"
            title: I18nService.tr("Place of the clock")
            choices: [{ value: "left", text: I18nService.tr("On the left") }, { value: "center", text: I18nService.tr("In the middle") }]
            value: root.lock.clock.side
            onChosen: value => root.lock.clock.side = value
        }
        FontRow {
            title: I18nService.tr("Font of the lock screen clock")
            visible: root.lock.clock.face !== "analog" && root.lock.clock.face !== "pixel"
            value: Config.options.appearance.clockFonts.lockscreenTimeFont
            onPicked: value => Config.options.appearance.clockFonts.lockscreenTimeFont = value
        }
    }
    SettingSection {
        symbol: "info"
        title: I18nService.tr("Beside the clock")
        ChoiceRow {
            symbol: "partly_cloudy_day"
            title: I18nService.tr("Weather on the lock screen")
            also: ["Weather", "Forecast", "Temperature"]
            note: Config.options.weather.enable ? I18nService.tr("From the last forecast: a look at the lock screen does not ask for a new one.")
                : I18nService.tr("The weather is switched off in Settings > Weather.")
            enabled: Config.options.weather.enable
            choices: [
                { value: "none", text: I18nService.tr("None") },
                { value: "date", text: I18nService.tr("By the date") },
                { value: "hours", text: I18nService.tr("Forecast") }
            ]
            value: root.lock.weather
            onChosen: value => root.lock.weather = value
        }
        SwitchRow {
            symbol: "alarm"
            title: I18nService.tr("Next alarm")
            note: I18nService.tr("When it rings within a day.")
            on: root.lock.showAlarm
            onFlip: root.lock.showAlarm = !root.lock.showAlarm
        }
        InputRow {
            symbol: "contact_phone"
            title: I18nService.tr("Text on the lock screen")
            also: ["Owner", "Lost phone", "Message", "Contact"]
            note: I18nService.tr("Anyone can read it, for example how to reach you when the phone is lost.")
            text: root.lock.message
            onEntered: text => root.lock.message = text.trim()
        }
    }
    SettingSection {
        symbol: "apps"
        title: I18nService.tr("Buttons at the bottom")
        also: ["Shortcuts", "Flashlight"]
        PickRow {
            symbol: "align_horizontal_left"
            title: I18nService.tr("Left button")
            options: LockLook.buttonChoices
            value: root.lock.leftButton
            onPicked: value => root.lock.leftButton = value
        }
        PickRow {
            symbol: "align_horizontal_right"
            title: I18nService.tr("Right button")
            options: LockLook.buttonChoices
            value: root.lock.rightButton
            onPicked: value => root.lock.rightButton = value
        }
    }
    SettingSection {
        symbol: "wallpaper"
        title: I18nService.tr("Background")
        SettingRow {
            symbol: "wallpaper"
            title: I18nService.tr("Lock screen wallpaper")
            leads: true
            onTapped: SettingsPages.open("customize", "Wallpaper")
        }
    }
}
