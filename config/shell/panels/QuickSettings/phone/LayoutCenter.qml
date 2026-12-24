import QtQuick
import QtQuick.Layouts
import "../../../core"
import "../../../services"
import ".."

/**
 * "center": the whole screen, everything gathered at the bottom within the thumb's reach.
 * Connections and media are two square modules, brightness and volume stand upright, the
 * user's other tiles fill the rest.
 */
QsLayout {
    id: root
    implicitHeight: Math.max(available, column.implicitHeight + 120 * s)

    readonly property var connections: ["wifi", "mobileData", "bluetooth", "airplane"]
    readonly property var tiles: QuickToggles.list.filter(t => !connections.includes(t.type)).map(t => ({ type: t.type, size: 1 }))
    readonly property real gap: 10 * s
    readonly property real half: (column.width - gap) / 2
    readonly property real tileHeight: 68 * s

    QsHeader {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 * root.s }
        dateSize: Appearance.font.pixelSize.huge
    }

    Column {
        id: column
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18 * root.s }
        anchors.bottomMargin: 12 * root.s
        spacing: 16 * root.s

        QsPrivacy { width: parent.width }

        Row {
            visible: !root.editMode
            spacing: root.gap
            Rectangle {
                width: root.half
                height: width
                radius: 32 * root.s
                color: Appearance.colors.colLayer1
                QsTileGrid {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 * root.s }
                    columns: 2
                    gap: 12 * root.s
                    tileHeight: 66 * root.s
                    list: root.connections.map(type => ({ type: type, size: 1 }))
                    onOpenPage: page => root.openPage(page)
                    onCloseThen: action => root.closeThen(action)
                }
            }
            QsMedia { width: root.half; height: width; radius: 32 * root.s; tall: true; color: Appearance.colors.colLayer1 }
        }

        Row {
            visible: !root.editMode
            spacing: root.gap
            QsTileGrid {
                width: root.half
                columns: 2
                gap: root.gap
                tileHeight: root.tileHeight
                list: root.tiles.slice(0, 4)
                onOpenPage: page => root.openPage(page)
                onCloseThen: action => root.closeThen(action)
            }
            Repeater {
                model: ["brightness", "volume"]
                QsSlider {
                    required property string modelData
                    readonly property bool light: modelData === "brightness"
                    vertical: true
                    width: (root.half - root.gap) / 2
                    height: 2 * root.tileHeight + root.gap + 22 * root.s + 18 * root.s
                    color: Appearance.colors.colLayer1
                    icon: light ? root.levels.brightnessIcon : root.levels.volumeIcon
                    value: light ? root.levels.brightness : root.levels.volume
                    onMoved: value => light ? root.levels.setBrightness(value) : root.levels.setVolume(value)
                }
            }
        }

        QsTileGrid {
            width: parent.width
            gap: root.gap
            tileHeight: root.tileHeight
            editMode: root.editMode
            resizable: false
            list: root.editMode ? root.tiles : root.tiles.slice(4)
            onOpenPage: page => root.openPage(page)
            onCloseThen: action => root.closeThen(action)
        }
        Loader {
            width: parent.width
            active: root.editMode
            visible: active
            sourceComponent: QsUnused { hiddenTypes: root.connections }
        }
        PerformanceStats { width: parent.width; visible: Config.options.quickSettings.showPerformanceStats && !root.editMode }

        QsFooter {
            width: parent.width
            editMode: root.editMode
            onSettings: root.openSettings()
            onPower: root.openPowerMenu()
        }
    }
}
