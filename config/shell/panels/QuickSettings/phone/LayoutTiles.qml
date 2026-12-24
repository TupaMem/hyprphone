import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import ".."

/**
 * "tiles": a sheet from the top. Sliders, then the user's tiles with the connections as
 * wide pills that show the network's name.
 */
QsLayout {
    id: root
    implicitHeight: column.implicitHeight + 24 * s

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 * root.s }
        anchors.topMargin: 8 * root.s
        spacing: 12 * root.s

        QsHeader { Layout.fillWidth: true; Layout.leftMargin: 6 * root.s; Layout.rightMargin: 6 * root.s }

        QsSlider {
            Layout.fillWidth: true
            icon: root.levels.brightnessIcon
            value: root.levels.brightness
            onMoved: value => root.levels.setBrightness(value)
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8 * root.s
            QsSlider {
                Layout.fillWidth: true
                icon: root.levels.volumeIcon
                value: root.levels.volume
                onMoved: value => root.levels.setVolume(value)
            }
            QsRoundButton {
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

        QsMedia { Layout.fillWidth: true; visible: active && !root.editMode }
        PerformanceStats { visible: Config.options.quickSettings.showPerformanceStats && !root.editMode }
        QsPrivacy { Layout.fillWidth: true }

        QsFooter {
            Layout.fillWidth: true
            editMode: root.editMode
            onSettings: root.openSettings()
            onPower: root.openPowerMenu()
        }
    }
}
