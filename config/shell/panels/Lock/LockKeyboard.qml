pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../widgets"

/**
 * The keys of the lock: a PIN pad, and letters with symbols for a password. The phone's
 * own keyboard cannot show above a session lock.
 */
Item {
    id: root

    property bool letters: false
    property bool busy: false
    signal typed(string text)
    signal erase()
    signal eraseAll()
    signal submit()

    readonly property real s: Appearance.effectiveScale
    property bool shift: false
    property bool symbols: false
    onLettersChanged: { shift = false; symbols = false; }

    // a key is a character, or one of: ⌫ ⏎ ⇧ ?123 space
    readonly property var pin: [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "⏎"]]
    readonly property var alphabet: [Array.from("1234567890"), Array.from("qwertyuiop"), Array.from("asdfghjkl"), ["⇧", ...Array.from("zxcvbnm"), "⌫"], ["?123", "space", "⏎"]]
    readonly property var signs: [Array.from("1234567890"), Array.from("!@#$%^&*()"), Array.from("-_=+[]{}\\|"), [...Array.from(";:'\"`~/"), "⌫"], ["?123", ...Array.from(",.<>?"), "⏎"]]
    readonly property var rows: !letters ? pin : symbols ? signs : alphabet

    readonly property real gap: (letters ? 5 : 18) * s
    readonly property real keyWidth: letters ? (width - 9 * gap) / 10 : 84 * s
    readonly property real keyHeight: (letters ? 54 : 84) * s
    implicitHeight: column.height

    function press(key: string): void {
        if (key === "⌫") root.erase();
        else if (key === "⏎") root.submit();
        else if (key === "⇧") root.shift = !root.shift;
        else if (key === "?123") root.symbols = !root.symbols;
        else {
            root.typed(key === "space" ? " " : root.shift ? key.toUpperCase() : key);
            root.shift = false;
        }
    }

    Column {
        id: column
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: (root.letters ? 8 : 14) * root.s
        Repeater {
            model: root.rows
            Row {
                id: row
                required property var modelData
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.gap
                Repeater {
                    model: row.modelData
                    Key {}
                }
            }
        }
    }

    component Key: Rectangle {
        id: key
        required property string modelData
        readonly property var icons: ({ "⌫": "backspace", "⏎": "check", "⇧": "shift" })
        readonly property string icon: icons[modelData] ?? ""
        readonly property bool main: modelData === "⏎"
        // the units of the key's width, for the last row and shift
        readonly property real units: !root.letters ? 1
            : modelData === "space" ? 6 : modelData === "?123" || main ? (root.symbols ? 2 : 1.8)
            : modelData === "⇧" || modelData === "⌫" ? 1.4 : 1

        width: root.keyWidth * units + root.gap * Math.max(0, Math.floor(units) - 1)
        height: root.keyHeight
        radius: root.letters ? 14 * root.s : height / 2
        color: area.pressed ? Qt.rgba(1, 1, 1, 0.42)
            : main ? Appearance.lockM3colors.m3primary
            : icon !== "" && !root.letters ? "transparent"
            : modelData === "⇧" && root.shift ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.16)
        opacity: root.busy ? 0.4 : 1

        StyledText {
            anchors.centerIn: parent
            visible: key.icon === ""
            text: key.modelData === "space" ? "" : key.modelData === "?123" && root.symbols ? "ABC" : root.shift ? key.modelData.toUpperCase() : key.modelData
            font.pixelSize: (!root.letters ? 34 : key.modelData === "?123" ? 16 : 22) * root.s
            color: "white"
        }
        MaterialSymbol {
            anchors.centerIn: parent
            visible: key.icon !== ""
            text: key.icon
            iconSize: (root.letters ? 24 : 32) * root.s
            fill: key.modelData === "⇧" && root.shift ? 1 : 0
            color: key.main && !area.pressed ? Appearance.lockM3colors.m3onPrimary : "white"
        }
        // on press, not on release: a fast thumb is already on the next key
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.margins: -root.gap / 2
            enabled: !root.busy
            preventStealing: true
            onPressed: if (!key.main) root.press(key.modelData)
            onClicked: if (key.main) root.press(key.modelData)
            onPressAndHold: if (key.modelData === "⌫") root.eraseAll()
        }
    }
}
