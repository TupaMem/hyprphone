import "../../core"
import "../../widgets"
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: button

    property string day
    property int isToday
    property bool bold: false
    property bool isLabel: false
    property bool hasEvent: false // show schedule dot
    property real cellSize: Appearance.sizes.calendarCellSize

    Layout.fillWidth: false
    Layout.fillHeight: false
    implicitWidth: button.cellSize
    implicitHeight: button.cellSize
    toggled: !isLabel && (isToday == 1)
    // the chosen day has a ring; today is filled anyway
    property bool picked: false
    Rectangle {
        anchors.fill: parent
        visible: button.picked && button.isToday !== 1
        radius: height / 2
        color: "transparent"
        border { width: 2 * Appearance.effectiveScale; color: Appearance.colors.colPrimary }
    }
    buttonRadius: Appearance.rounding.full
    colBackground: "transparent"
    colBackgroundHover: Appearance.colors.colLayer2Hover

    // Day number (moved up slightly when dot is shown)
    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: (hasEvent && !isLabel) ? -3 * Appearance.effectiveScale : 0
        text: day
        font.family: isLabel ? Appearance.font.family.main : Appearance.font.family.numbers
        horizontalAlignment: Text.AlignHCenter
        font.weight: (bold || isLabel) ? Font.DemiBold : Font.Normal
        color: isLabel ? Appearance.m3colors.m3onSurface : (isToday == 1) ? Appearance.m3colors.m3onPrimary : (isToday == 0) ? Appearance.m3colors.m3onSurface : Appearance.colors.colOutlineVariant
    }

    // Schedule dot indicator
    Rectangle {
        visible: hasEvent && !isLabel && isToday !== 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3 * Appearance.effectiveScale
        width: 4 * Appearance.effectiveScale
        height: 4 * Appearance.effectiveScale
        radius: Appearance.rounding.unsharpen
        color: Appearance.colors.colPrimary
        opacity: 0.85
    }

    // Today + event: white dot (primary bg)
    Rectangle {
        visible: hasEvent && !isLabel && isToday === 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3 * Appearance.effectiveScale
        width: 4 * Appearance.effectiveScale
        height: 4 * Appearance.effectiveScale
        radius: Appearance.rounding.unsharpen
        color: Appearance.m3colors.m3onPrimary
        opacity: 0.85
    }

}
