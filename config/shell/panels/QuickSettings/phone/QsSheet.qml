import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import "../../../widgets/phone"
import ".."

/**
 * What is on the sheet: sliders, the user's tiles with the connections as wide pills that
 * show the network's name. Folded, over the notifications, only the first rows of tiles.
 */
Item {
    id: root
    property bool editMode: false
    // 0 folded, 1 all of it
    property real unfold: 1
    // how much higher it is unfolded
    readonly property real stretch: sliders.full + rest.full + grid.fullHeight - grid.foldedHeight
    readonly property real s: Appearance.effectiveScale

    signal openPage(string page)
    signal closeThen(var action)

    implicitHeight: column.implicitHeight + 16 * s

    QsLevels { id: levels }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 * root.s }
        anchors.topMargin: 8 * root.s
        spacing: 0 // each part brings its own gap, so that it can fold away with it

        SheetHeader {
            Layout.fillWidth: true
            Layout.leftMargin: 6 * root.s
            Layout.rightMargin: 6 * root.s
            showWeather: GlobalStates.shadeTwoSwipes && Config.options.weather.showInNotificationCenter
        }

        Folding {
            id: sliders
            LevelSlider {
                Layout.fillWidth: true
                icon: levels.brightnessIcon
                value: levels.brightness
                onMoved: value => levels.setBrightness(value)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8 * root.s
                LevelSlider {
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
        }

        QsTileGrid {
            id: grid
            Layout.fillWidth: true
            Layout.topMargin: 16 * root.s
            unfold: root.unfold
            editMode: root.editMode
            list: QuickToggles.list
            onOpenPage: page => root.openPage(page)
            onCloseThen: action => root.closeThen(action)
        }
        Loader {
            Layout.fillWidth: true
            Layout.topMargin: 12 * root.s
            active: root.editMode
            visible: active
            sourceComponent: QsUnused {}
        }

        Folding {
            id: rest
            PerformanceStats { visible: Config.options.quickSettings.showPerformanceStats && !root.editMode }
            QsPrivacy { Layout.fillWidth: true }
        }
    }

    // a part that is only there unfolded, with the gap above it
    component Folding: Item {
        id: part
        default property alias content: inner.data
        readonly property real gap: 12 * root.s
        readonly property real full: inner.implicitHeight > 0 ? gap + inner.implicitHeight : 0
        Layout.fillWidth: true
        implicitHeight: full * root.unfold
        opacity: root.unfold
        visible: root.unfold > 0
        clip: root.unfold < 1
        ColumnLayout {
            id: inner
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: part.gap }
            spacing: part.gap
        }
    }
}
