pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"

/**
 * The list of a PickRow, a sheet from the bottom of the window. A long one has a search.
 * Opens with SettingsPages.picking; a tap beside it or Back closes it.
 */
Item {
    id: root

    readonly property var asked: SettingsPages.picking
    property var shown: null // stays while the sheet goes down
    property string filter: ""
    readonly property var options: {
        const all = root.shown?.options ?? [], f = root.filter.trim().toLowerCase();
        return f === "" ? all : all.filter(o => o.text.toLowerCase().includes(f));
    }
    readonly property bool many: (root.shown?.options.length ?? 0) > 12
    readonly property real s: Appearance.effectiveScale

    onAskedChanged: {
        if (asked) {
            shown = asked;
            filter = "";
            search.text = "";
            Qt.callLater(root.showChosen);
        }
        rise.glideTo(asked ? 1000 : 0);
    }
    visible: asked !== null || rise.value > 1
    function showChosen(): void {
const at = Math.max(0, options.findIndex(o => o.value === shown?.value)) * list.line;
        list.contentY = Math.max(0, Math.min(at - (list.height - list.line) / 2, options.length * list.line - list.height));
    }

    // how far up the sheet is, in thousandths
    Spring { id: rise; response: 0.32; give: 0; onArrived: if (!root.asked) root.shown = null }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.45 * Math.min(1, rise.value / 1000)
        MouseArea { anchors.fill: parent; onClicked: SettingsPages.picking = null }
    }
    Rectangle {
        id: sheet
        width: parent.width
        height: Math.min(root.height * 0.82, content.implicitHeight + 24 * root.s) + 40 * root.s
        y: root.height - (height - 40 * root.s) * rise.value / 1000
        radius: Appearance.rounding.panel
        color: Appearance.m3colors.m3surfaceContainer
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: content
            anchors { fill: parent; bottomMargin: 40 * root.s; topMargin: 24 * root.s }
            spacing: 12 * root.s
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 24 * root.s
                Layout.rightMargin: 24 * root.s
                text: root.shown?.title ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.larger
                font.family: Appearance.font.family.title
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer1
            }
            StyledTextInput {
                id: search
                visible: root.many
                Layout.fillWidth: true
                Layout.preferredHeight: 48 * root.s
                Layout.leftMargin: 16 * root.s
                Layout.rightMargin: 16 * root.s
                inputRadius: 24
                placeholder: I18nService.tr("Search")
                onTextChanged: root.filter = text
            }
            ListView {
                id: list
                readonly property real line: 56 * root.s
                Layout.fillWidth: true
                Layout.fillHeight: true
                // the room for all of them, whatever the filter leaves
                Layout.preferredHeight: (root.shown?.options.length ?? 0) * line
                clip: true
                // the first time it gets its height after it was asked for
                onHeightChanged: if (rise.running) root.showChosen()
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: StyledScrollBar {}
                model: root.options
                delegate: RippleButton {
                    id: option
                    required property var modelData
                    readonly property bool current: root.shown !== null && modelData.value === root.shown.value
                    width: list.width
                    implicitHeight: list.line
                    buttonRadius: 0
                    focusPolicy: Qt.NoFocus
                    colBackground: "transparent"
                    onClicked: {
                        const done = root.shown.done;
                        SettingsPages.picking = null;
                        done(modelData.value);
                    }
                    RowLayout {
                        anchors { fill: parent; leftMargin: 24 * root.s; rightMargin: 24 * root.s }
                        StyledText {
                            Layout.fillWidth: true
                            text: option.modelData.text
                            elide: Text.ElideRight
                            font.family: option.modelData.font ?? Appearance.font.family.main
                            color: option.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                        }
                        MaterialSymbol { visible: option.current; text: "check"; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
                    }
                }
            }
        }
    }
}
