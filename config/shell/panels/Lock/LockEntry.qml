pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../../widgets"

/**
 * Typing the PIN or the password: what is asked or what went wrong, the dots, the keys.
 */
Item {
    id: root

    // the kind of keys that opened it last time
    property bool letters: Config.ready && Config.options.lock.letters
    readonly property real s: Appearance.effectiveScale

    Connections {
        target: LockContext
        function onUnlocked() { if (LockContext.currentText !== "") Config.options.lock.letters = root.letters; }
        function onRefused() { shake.restart(); }
        function onCurrentTextChanged() {
            // the character just typed shows for a moment
            dots.peek = root.letters && LockContext.currentText.length > dots.typed;
            dots.typed = LockContext.currentText.length;
            if (dots.peek) unpeek.restart();
        }
    }

    Column {
        id: head
        anchors { left: parent.left; right: parent.right; bottom: keys.top; bottomMargin: (root.letters ? 28 : 36) * root.s }
        spacing: 22 * root.s
        transform: Translate { id: nudge }

        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: LockContext.checking ? I18nService.tr("Checking…")
                : LockContext.error !== "" ? LockContext.error
                : root.letters ? I18nService.tr("Enter password") : I18nService.tr("Enter PIN")
            font.pixelSize: Appearance.font.pixelSize.large
            color: LockContext.error !== "" && !LockContext.checking ? "#ffb4ab" : "white"
        }

        Row {
            id: dots
            property int typed: 0
            property bool peek: false
            anchors.horizontalCenter: parent.horizontalCenter
            height: 24 * root.s
            spacing: 10 * root.s
            Repeater {
                model: Math.min(LockContext.currentText.length, 18)
                Item {
                    id: dot
                    required property int index
                    readonly property bool shown: dots.peek && index === LockContext.currentText.length - 1
                    width: 14 * root.s
                    height: 24 * root.s
                    Rectangle {
                        anchors.centerIn: parent
                        visible: !dot.shown
                        width: 14 * root.s
                        height: width
                        radius: width / 2
                        color: "white"
                        NumberAnimation on scale { from: 0; to: 1; duration: 120 }
                    }
                    StyledText {
                        anchors.centerIn: parent
                        visible: dot.shown
                        text: dot.shown ? LockContext.currentText.slice(-1) : ""
                        font.pixelSize: Appearance.font.pixelSize.title
                        color: "white"
                    }
                }
            }
            Timer { id: unpeek; interval: 900; onTriggered: dots.peek = false }
        }
    }
    SequentialAnimation {
        id: shake
        loops: 2
        NumberAnimation { target: nudge; property: "x"; to: 12 * root.s; duration: 45 }
        NumberAnimation { target: nudge; property: "x"; to: -12 * root.s; duration: 90 }
        NumberAnimation { target: nudge; property: "x"; to: 0; duration: 45 }
    }

    LockKeyboard {
        id: keys
        anchors { left: parent.left; right: parent.right; bottom: change.top; margins: 8 * root.s; bottomMargin: 20 * root.s }
        height: implicitHeight
        letters: root.letters
        busy: LockContext.checking
        onTyped: text => LockContext.type(text)
        onErase: LockContext.backspace()
        onEraseAll: LockContext.clear()
        onSubmit: LockContext.submit()
    }

    RippleButton {
        id: change
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 34 * root.s }
        implicitWidth: changeText.implicitWidth + 40 * root.s
        implicitHeight: 44 * root.s
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus
        colBackground: "transparent"
        onClicked: root.letters = !root.letters
        contentItem: Item {
            StyledText {
                id: changeText
                anchors.centerIn: parent
                text: root.letters ? I18nService.tr("Digits") : I18nService.tr("Letters")
                font.weight: Font.Medium
                color: "white"
            }
        }
    }
}
