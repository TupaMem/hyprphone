import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import "../../../widgets/phone"
import ".."

/**
 * What is on the sheet: sliders, the user's tiles with the connections as wide pills that
 * show the network's name.
 */
Item {
    id: root
    property bool editMode: false
    readonly property real s: Appearance.effectiveScale

    signal openPage(string page)
    signal closeThen(var action)

    implicitHeight: column.implicitHeight + 16 * s

    QsLevels { id: levels }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 * root.s }
        anchors.topMargin: 8 * root.s
        spacing: 12 * root.s

        SheetHeader { Layout.fillWidth: true; Layout.leftMargin: 6 * root.s; Layout.rightMargin: 6 * root.s }

        QsSlider {
            Layout.fillWidth: true
            icon: levels.brightnessIcon
            value: levels.brightness
            onMoved: value => levels.setBrightness(value)
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8 * root.s
            QsSlider {
                Layout.fillWidth: true
                icon: levels.volumeIcon
                value: levels.volume
                onMoved: value => levels.setVolume(value)
            }
            PhoneRoundButton {
                implicitWidth: 56 * root.s
                symbol: "tune"
                onClicked: root.openPage("audioOutput")
            }
        }

        QsTileGrid {
            Layout.fillWidth: true
            Layout.topMargin: 4 * root.s
            editMode: root.editMode
            list: QuickToggles.list
            onOpenPage: page => root.openPage(page)
            onCloseThen: action => root.closeThen(action)
        }
        Loader {
            Layout.fillWidth: true
            active: root.editMode
            visible: active
            sourceComponent: QsUnused {}
        }

        PerformanceStats { visible: Config.options.quickSettings.showPerformanceStats && !root.editMode }
        QsPrivacy { Layout.fillWidth: true }
    }
}
