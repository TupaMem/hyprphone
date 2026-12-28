import "../core"
import "../services"
import QtQuick

/**
 * The card of a dialog: low on the screen, by the thumb, and above the on-screen keyboard.
 * The window it stands in is as big as the screen.
 */
Rectangle {
    id: root

    anchors {
        horizontalCenter: parent.horizontalCenter
        bottom: parent.bottom
        bottomMargin: DialogService.bottomInset
    }
    width: Math.max(280 * Appearance.effectiveScale, Math.min(parent.width - 48 * Appearance.effectiveScale, 560 * Appearance.effectiveScale))
    radius: Appearance.rounding.panel
    color: Appearance.m3colors.m3surfaceContainerHigh

    StyledRectangularShadow {
        target: root
        z: -1
    }

    // a tap on the card must not reach the area behind it, which closes the dialog
    MouseArea { anchors.fill: parent }
}
