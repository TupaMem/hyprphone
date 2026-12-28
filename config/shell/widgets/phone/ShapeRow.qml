pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import ".."

/** One of the shapes of widgets/shapes, the first eight until more are asked for. */
SegmentedWrapper {
    id: root
    property string symbol
    property string title
    property var also: []
    property var shapes: []
    property string value
    signal chosen(string value)

    property bool all: false
    readonly property var shown: {
        if (all) return shapes;
        const first = shapes.slice(0, 10);
        return !shapes.includes(value) || first.includes(value) ? first : shapes.slice(0, 9).concat([value]);
    }
    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 28 * s
    orientation: Qt.Vertical
    maxRadius: groupRadius
    color: Appearance.m3colors.m3surfaceContainerHigh

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
        spacing: 12 * root.s
        RowLayout {
            spacing: 16 * root.s
            MaterialSymbol { text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
            StyledText { Layout.fillWidth: true; text: root.title; color: Appearance.colors.colOnLayer1 }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: 5
            uniformCellWidths: true
            columnSpacing: 6 * root.s
            rowSpacing: 6 * root.s
            Repeater {
                model: root.shown
                RippleButton {
                    id: shape
                    required property string modelData
                    readonly property bool current: root.value === modelData
                    Layout.fillWidth: true
                    implicitHeight: 64 * root.s
                    buttonRadius: Appearance.rounding.normal
                    focusPolicy: Qt.NoFocus
                    colBackground: current ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerLow
                    onClicked: root.chosen(modelData)
                    MaterialShape {
                        visible: shape.modelData !== "None"
                        anchors.centerIn: parent
                        implicitSize: 36 * root.s
                        shapeString: visible ? shape.modelData : "Circle"
                        color: shape.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    }
                    MaterialSymbol {
                        visible: shape.modelData === "None"
                        anchors.centerIn: parent
                        text: "block"
                        iconSize: 28 * root.s
                        color: shape.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    }
                }
            }
        }
        RippleButton {
            Layout.fillWidth: true
            implicitHeight: 48 * root.s
            buttonRadius: height / 2
            focusPolicy: Qt.NoFocus
            colBackground: "transparent"
            onClicked: root.all = !root.all
            contentItem: StyledText {
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.all ? I18nService.tr("Show less") : I18nService.tr("Show more shapes")
                color: Appearance.colors.colPrimary
            }
        }
    }
}
