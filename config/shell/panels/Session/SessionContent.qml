import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"

/**
 * Power menu: a sheet at the bottom, four buttons the size of a thumb, and the session
 * actions that are needed rarely as a row of small ones.
 * Actions that end something ask for a second tap on the same button.
 */
Item {
    id: root
    signal closed()

    readonly property real s: Appearance.effectiveScale
    // on the lock screen: only what needs nobody to unlock
    property bool locked: false
    // the action waiting for its second tap
    property string armed: ""

    readonly property var actions: [
        { id: "lock", icon: "lock", text: I18nService.tr("Lock"), run: () => Session.lock() },
        { id: "sleep", icon: "mobile_off", text: I18nService.tr("Screen off"), run: () => Session.suspend(),
          reason: PhoneControls.reason("sleep") },
        { id: "reboot", icon: "restart_alt", text: I18nService.tr("Restart"), confirm: true, run: () => Session.reboot() },
        { id: "poweroff", icon: "power_settings_new", text: I18nService.tr("Power off"), confirm: true, danger: true, run: () => Session.poweroff() }
    ]
    readonly property var sessionActions: [
        { id: "shell", icon: "refresh", text: I18nService.tr("Restart shell"), confirm: true, run: () => Session.restartShell() },
        { id: "logout", icon: "logout", text: I18nService.tr("Log out"), confirm: true, run: () => Session.logout() }
    ]

    implicitHeight: content.implicitHeight + 44 * s
    focus: true
    Keys.onEscapePressed: root.closed()

    function tapped(action) {
        if (action.reason) {
            SnackbarService.showInert(`${action.text}: ${action.reason}`);
        } else if (action.confirm && root.armed !== action.id) {
            root.armed = action.id;
            disarm.restart();
        } else {
            // first: Session.lock() waits for this sheet to go when it is still open
            action.run();
            root.closed();
        }
    }
    Timer { id: disarm; interval: 4000; onTriggered: root.armed = "" }

    Rectangle {
        anchors.fill: parent
        topLeftRadius: PhoneConfig.sheetCornerRadius * root.s
        topRightRadius: topLeftRadius
        color: Appearance.colors.colLayer0
        // Swipe down to put it away
        MouseArea {
            anchors.fill: parent
            property real fromY: 0
            onPressed: mouse => fromY = mouse.y
            onPositionChanged: mouse => { if (pressed && mouse.y - fromY > 48 * root.s) root.closed(); }
        }
    }
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 * root.s }
        width: 40 * root.s
        height: 4 * root.s
        radius: height / 2
        color: Appearance.colors.colOutlineVariant
    }

    ColumnLayout {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 * root.s }
        anchors.topMargin: 26 * root.s
        spacing: 14 * root.s

        GridLayout {
            Layout.fillWidth: true
            columns: root.locked ? 3 : 2
            columnSpacing: 10 * root.s
            rowSpacing: 10 * root.s
            uniformCellWidths: true
            Repeater {
                model: root.locked ? root.actions.slice(1) : root.actions
                ActionButton { Layout.fillWidth: true; implicitHeight: 104 * root.s }
            }
        }
        RowLayout {
            visible: !root.locked
            Layout.fillWidth: true
            spacing: 10 * root.s
            uniformCellSizes: true
            Repeater {
                model: root.sessionActions
                ActionButton { small: true; Layout.fillWidth: true; implicitHeight: 52 * root.s }
            }
        }
    }

    component ActionButton: RippleButton {
        id: button
        required property var modelData
        property bool small: false
        readonly property bool armed: root.armed === modelData.id
        readonly property bool works: !modelData.reason
        readonly property color ink: armed ? (modelData.danger ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary)
            : modelData.danger ? Appearance.colors.colError
            : works ? Appearance.colors.colOnLayer3 : Appearance.colors.colSubtext

        focusPolicy: Qt.NoFocus
        buttonRadius: small ? height / 2 : 28 * root.s
        colBackground: armed ? (modelData.danger ? Appearance.colors.colError : Appearance.colors.colPrimary)
            : small ? "transparent" : works ? Appearance.colors.colLayer3 : Appearance.colors.colLayer1
        onClicked: root.tapped(modelData)

        contentItem: Item {
            GridLayout {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 16 * root.s)
                flow: button.small ? GridLayout.LeftToRight : GridLayout.TopToBottom
                rows: button.small ? 1 : 2
                columnSpacing: 8 * root.s
                rowSpacing: 6 * root.s
                MaterialSymbol {
                    Layout.alignment: Qt.AlignCenter
                    text: button.modelData.icon
                    iconSize: (button.small ? 20 : 34) * root.s
                    fill: button.small ? 0 : 1
                    color: button.ink
                }
                StyledText {
                    Layout.alignment: Qt.AlignCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: button.armed ? I18nService.tr("Tap again") : button.modelData.text
                    font.pixelSize: button.small ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: button.ink
                    elide: Text.ElideRight
                }
            }
        }
    }
}
