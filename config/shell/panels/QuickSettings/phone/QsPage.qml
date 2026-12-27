import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../core/functions" as Functions
import "../../../services"
import "../../../widgets"

/** A page over the quick settings, a card in the middle: its title, what is in it, Done. */
Item {
    id: root
    signal dismiss()
    property string title
    default property alias content: column.data
    // the button beside Done, "" for none
    property string action: ""
    signal acted()
    readonly property real s: Appearance.effectiveScale

    Rectangle {
        anchors.fill: parent
        color: Functions.ColorUtils.applyAlpha(Appearance.colors.colLayer0, 0.6)
        radius: Appearance.rounding.panel
        MouseArea { anchors.fill: parent; onClicked: root.dismiss() }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
        implicitHeight: all.implicitHeight + 40 * root.s
        radius: Appearance.rounding.panel
        color: Appearance.colors.colLayer1
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: all
            anchors { fill: parent; margins: 20 * root.s }
            spacing: 16 * root.s
            StyledText { text: root.title; font.pixelSize: Appearance.font.pixelSize.huge; color: Appearance.colors.colOnLayer1 }
            ColumnLayout { id: column; Layout.fillWidth: true; spacing: 16 * root.s }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                TextButton { visible: root.action !== ""; label: root.action; onClicked: root.acted() }
                TextButton { strong: true; label: I18nService.tr("Done"); onClicked: root.dismiss() }
            }
        }
    }

    component TextButton: RippleButton {
        id: button
        property string label
        property bool strong: false
        implicitHeight: 48 * root.s
        implicitWidth: labelText.implicitWidth + 40 * root.s
        buttonRadius: height / 2
        colBackground: strong ? Appearance.colors.colPrimary : Appearance.colors.colLayer3
        contentItem: Item {
            StyledText {
                id: labelText
                anchors.centerIn: parent
                text: button.label
                font.weight: Font.Medium
                color: button.strong ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3
            }
        }
    }
}
