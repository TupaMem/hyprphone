import QtQuick
import "../../core"
import ".."

/** A number, one step at a time. Hold a button to go on, or tap the number to type it. */
SettingRow {
    id: root
    property real value: 0
    property alias from: stepper.from
    property alias to: stepper.to
    property alias stepSize: stepper.stepSize
    property alias displayFactor: stepper.displayFactor
    property alias decimals: stepper.decimals
    property alias suffix: stepper.suffix
    signal changed(real value)

    tappable: false
    StyledStepper {
        id: stepper
        baseHeight: 44 * root.s
        radius: Appearance.rounding.small
        onValueChanged: if (Math.abs(value - root.value) > 0.0001) root.changed(value)
        Binding { target: stepper; property: "value"; value: root.value }
    }
}
