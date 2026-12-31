pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"

/**
 * What a look at the lock screen is for: the time, the date, and the weather and the next
 * alarm where they are switched on. The weather is what the shell knows already
 * (Weather.nowcast); nothing is asked for here.
 */
ColumnLayout {
    id: root

    required property real room // its width, which a big clock must not change
    readonly property var options: Config.options.lock
    readonly property real s: Appearance.effectiveScale
    readonly property int side: options.clock.side === "left" ? Qt.AlignLeft : Qt.AlignHCenter
    readonly property real inset: options.clock.side === "left" ? 10 * s : 0

    readonly property var weather: options.weather === "none" ? null : Weather.nowcast
    readonly property var ahead: options.weather === "hours" ? Weather.ahead : []
    readonly property bool alarmSoon: options.showAlarm && AlarmService.wakeAt - DateTime.now.getTime() < 24 * 3600000

    spacing: 0

    component WeatherIcon: CustomIcon {
        property real size
        iconFolder: "assets/icons/google-weather"
        width: size * root.s
        height: size * root.s
    }

    Item { Layout.fillWidth: true } // without it the layout is only as wide as the clock
    LockClock {
        Layout.alignment: root.side
        Layout.leftMargin: root.inset
        room: root.room - 2 * root.inset
    }
    RowLayout {
        Layout.alignment: root.side
        Layout.leftMargin: root.inset
        Layout.topMargin: root.options.clock.face === "line" ? 0 : 10 * root.s
        spacing: 8 * root.s
        StyledText {
            text: I18nService.dateLine(DateTime.clock.date, "dddd, d MMMM")
            font.pixelSize: Appearance.font.pixelSize.large
            font.family: Appearance.font.family.lockscreenDateFont
            color: "white"
        }
        Loader {
            active: root.options.weather === "date" && root.weather !== null
            visible: active
            sourceComponent: RowLayout {
                spacing: 4 * root.s
                WeatherIcon { size: 24; source: root.weather.icon }
                StyledText {
                    text: root.weather.temp + "°"
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.family: Appearance.font.family.lockscreenDateFont
                    color: "white"
                }
            }
        }
    }
    RowLayout {
        Layout.alignment: root.side
        Layout.leftMargin: root.inset
        Layout.topMargin: 4 * root.s
        visible: root.alarmSoon
        spacing: 6 * root.s
        MaterialSymbol { text: "alarm"; iconSize: 18 * root.s; color: Qt.rgba(1, 1, 1, 0.85) }
        StyledText {
            readonly property var at: root.alarmSoon ? new Date(AlarmService.wakeAt) : null
            text: at ? DateTime.clockText(at.getHours(), at.getMinutes()) : ""
            color: Qt.rgba(1, 1, 1, 0.85)
        }
    }
    Loader {
        Layout.fillWidth: true
        Layout.topMargin: 20 * root.s
        active: root.options.weather === "hours" && root.weather !== null
        visible: active
        sourceComponent: Rectangle {
            implicitHeight: 92 * root.s
            radius: Appearance.rounding.large
            color: Qt.rgba(0, 0, 0, 0.42)
            RowLayout {
                anchors { fill: parent; leftMargin: 16 * root.s; rightMargin: 12 * root.s }
                spacing: 12 * root.s
                WeatherIcon { size: 40; source: root.weather.icon }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        text: root.weather.temp + "°"
                        font.pixelSize: 28 * root.s
                        font.weight: Font.Medium
                        color: "white"
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: I18nService.tr(root.weather.condition)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Qt.rgba(1, 1, 1, 0.75)
                        maximumLineCount: 2
                        wrapMode: Text.WordWrap
                        elide: Text.ElideRight
                    }
                }
                Repeater {
                    model: root.ahead
                    ColumnLayout {
                        id: later
                        required property var modelData
                        Layout.preferredWidth: 50 * root.s
                        spacing: 3 * root.s
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: Weather.formatHour(new Date(later.modelData.at).getHours())
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: Qt.rgba(1, 1, 1, 0.75)
                        }
                        WeatherIcon { Layout.alignment: Qt.AlignHCenter; size: 24; source: later.modelData.icon }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: later.modelData.temp + "°"
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Medium
                            color: "white"
                        }
                    }
                }
            }
        }
    }
}
