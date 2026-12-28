import QtQuick
import QtQuick.Layouts
import "../../core"
import ".."

/** Words to type: the title, what they are for, and the field below in the full width. */
SegmentedWrapper {
    id: root
    property string symbol
    property string title
    property string note: ""
    property var also: []
    property string text: ""
    property string placeholder: ""
    property bool secret: false
    signal entered(string text)

    readonly property real s: Appearance.effectiveScale
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 28 * s
    orientation: Qt.Vertical
    maxRadius: groupRadius
    color: Appearance.m3colors.m3surfaceContainerHigh
    opacity: enabled ? 1 : 0.5

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 * root.s }
        spacing: 10 * root.s
        RowLayout {
            spacing: 16 * root.s
            MaterialSymbol { visible: root.symbol !== ""; text: root.symbol; iconSize: 24 * root.s; color: Appearance.colors.colPrimary }
            SettingLabel { Layout.topMargin: 0; Layout.bottomMargin: 0; title: root.title; note: root.note }
        }
        StyledTextInput {
            id: field
            Layout.fillWidth: true
            Layout.preferredHeight: 48 * root.s
            inputRadius: 16
            placeholder: root.placeholder
            echoMode: root.secret ? TextInput.Password : TextInput.Normal
            onAccepted: field.input.focus = false
            onEditingFinished: if (field.text !== root.text) root.entered(field.text)
            Component.onCompleted: text = root.text
            Connections {
                target: root
                function onTextChanged() { if (!field.input.activeFocus) field.text = root.text; }
            }
        }
    }
}
