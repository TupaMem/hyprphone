import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/**
 * One line of the settings: icon, title, a second line when there is something to say, and
 * the control at the end (its children). The whole line can be tapped. Lines that stand
 * together in a Column or ColumnLayout look like one card. `leads`: a tap goes to another page.
 */
SegmentedWrapper {
    id: root

    property string symbol
    property string title
    property string note: ""
    property bool tappable: true
    property bool leads: false
    // other words the search finds it by, in English
    property var also: []
    default property alias control: end.data
    signal tapped()

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: Math.max(64 * s, texts.implicitHeight + 22 * s)
    orientation: Qt.Vertical
    color: Appearance.m3colors.m3surfaceContainerHigh
    opacity: enabled ? 1 : 0.5

    RippleButton {
        anchors.fill: parent
        enabled: root.tappable
        opacity: 1
        focusPolicy: Qt.NoFocus
        colBackground: "transparent"
        buttonRadius: 0
        topLeftRadius: root.rTopLeft
        topRightRadius: root.rTopRight
        bottomLeftRadius: root.rBottomLeft
        bottomRightRadius: root.rBottomRight
        onClicked: root.tapped()
    }
    RowLayout {
        anchors { fill: parent; leftMargin: 16 * root.s; rightMargin: 16 * root.s }
        spacing: 16 * root.s
        MaterialSymbol { visible: root.symbol !== ""; text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
        ColumnLayout {
            id: texts
            Layout.fillWidth: true
            spacing: 1 * root.s
            StyledText { Layout.fillWidth: true; text: root.title; wrapMode: Text.WordWrap; color: Appearance.colors.colOnLayer1 }
            StyledText {
                Layout.fillWidth: true
                visible: root.note !== ""
                text: root.note
                wrapMode: Text.WordWrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        RowLayout { id: end; spacing: 8 * root.s }
        MaterialSymbol { visible: root.leads; text: "chevron_right"; iconSize: 24 * root.s; color: Appearance.colors.colSubtext }
    }
}
