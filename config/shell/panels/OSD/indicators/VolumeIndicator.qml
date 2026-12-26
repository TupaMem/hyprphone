pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import "../../../widgets"
import "../../../widgets/phone"

/**
 * The volume, as on Android: the bell, the level the keys move, and a button that unfolds
 * the other levels (services/SoundLevels.qml), the sound mode and the way to the settings.
 */
Item {
    id: root

    readonly property real s: Appearance.effectiveScale
    readonly property real gap: 8 * s
    // the one the keys move comes first and stays where it was when the rest unfolds
    readonly property var others: SoundLevels.kinds.filter(k => k !== SoundLevels.keys)
    property real unfold: Osd.unfolded ? 1 : 0
    Behavior on unfold { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    implicitHeight: 56 * s + 2 * gap + (rest.implicitHeight + gap) * unfold

    component Level: LevelSlider {
        id: level
        required property string kind
        readonly property var state_: SoundLevels.levels[kind]
        Layout.fillWidth: true
        icon: state_.icon
        name: state_.name
        value: state_.value
        least: state_.least
        enabled: state_.enabled
        onMoved: value => SoundLevels.set(level.kind, value)
        onReleased: SoundLevels.sample(level.kind)
    }

    StyledRectangularShadow { target: card; z: -1 }
    Rectangle {
        id: card
        anchors.fill: parent
        radius: 36 * root.s
        color: Appearance.m3colors.m3surfaceContainer
        clip: true

        RowLayout {
            id: first
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: root.gap }
            height: 56 * root.s
            spacing: 0

            // its place goes to the slider when the notifications have one of their own
            Item {
                Layout.preferredWidth: (bell.width + root.gap) * (1 - root.unfold)
                Layout.fillHeight: true
                opacity: 1 - root.unfold * 2
                visible: opacity > 0
                PhoneRoundButton {
                    id: bell
                    implicitWidth: 56 * root.s
                    symbol: Notifications.mode === 0 ? "notifications" : Notifications.mode === 1 ? "notifications_off" : "do_not_disturb_on"
                    onClicked: SoundLevels.toggleSilent()
                }
            }
            Level { kind: SoundLevels.keys }
            PhoneRoundButton {
                Layout.leftMargin: root.gap
                implicitWidth: 56 * root.s
                filled: false
                symbol: Osd.unfolded ? "keyboard_arrow_up" : "keyboard_arrow_down"
                onClicked: Osd.unfolded = !Osd.unfolded
            }
        }

        ColumnLayout {
            id: rest
            anchors { left: parent.left; right: parent.right; top: first.bottom; margins: root.gap }
            spacing: root.gap
            opacity: Math.max(0, root.unfold * 2 - 1)
            visible: root.unfold > 0

            Repeater {
                model: root.others
                Level {
                    required property string modelData
                    kind: modelData
                    // in line with the first
                    Layout.rightMargin: 56 * root.s + root.gap
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: root.gap
                ChoiceButtons {
                    Layout.fillWidth: true
                    choices: [
                        { value: 0, text: I18nService.tr("Sound") },
                        { value: 1, text: I18nService.tr("Silent") },
                        { value: 2, text: I18nService.tr("Do not disturb") }
                    ]
                    value: Notifications.mode
                    onChosen: value => Notifications.mode = value
                }
                PhoneRoundButton {
                    implicitWidth: 56 * root.s
                    implicitHeight: 44 * root.s
                    filled: false
                    symbol: "settings"
                    enabled: !GlobalStates.screenLocked
                    opacity: enabled ? 1 : 0
                    onClicked: { Osd.hide(); SettingsPages.open("audio", ""); }
                }
            }
        }
    }
}
