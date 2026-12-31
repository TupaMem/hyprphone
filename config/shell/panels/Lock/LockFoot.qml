pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"

/** The bottom of the lock screen: the owner's words, and a button in each corner. */
ColumnLayout {
    id: root
    readonly property real s: Appearance.effectiveScale
    spacing: 16 * s

    StyledText {
        Layout.fillWidth: true
        visible: text !== ""
        horizontalAlignment: Text.AlignHCenter
        text: Config.options.lock.message
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
        color: "white"
    }
    RowLayout {
        LockButton { kind: Config.options.lock.leftButton }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: LockContext.fingerprint ? I18nService.tr("Fingerprint, or swipe up") : I18nService.tr("Swipe up to unlock")
            color: Qt.rgba(1, 1, 1, 0.85)
        }
        LockButton { kind: Config.options.lock.rightButton }
    }

    component LockButton: RippleButton {
        id: button
        property string kind // one of LockLook.buttonChoices
        readonly property var toggle: LockLook.buttons.includes(kind) ? QuickToggles.get(kind) : null
        readonly property bool lit: toggle?.on ?? false
        implicitWidth: 56 * root.s
        implicitHeight: 56 * root.s
        buttonRadius: height / 2
        focusPolicy: Qt.NoFocus
        colBackground: lit ? "white" : Qt.rgba(0, 0, 0, 0.42)
        readonly property bool works: kind === "power" || (toggle?.available ?? false)
        enabled: works
        opacity: works ? 1 : 0 // its place stays, the words between are in the middle
        onClicked: kind === "power" ? GlobalStates.sessionOpen = true : toggle.run()
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                text: button.kind === "power" ? "power_settings_new" : button.lit ? button.toggle.icon : button.toggle?.iconOff ?? ""
                iconSize: 26 * root.s
                fill: button.lit ? 1 : 0
                color: button.lit ? "black" : "white"
            }
        }
    }
}
