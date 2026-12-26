import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"

/**
 * Calendar with the day's events, alarms, timer and stopwatch: one tab each. The tab is
 * GlobalStates.dashboardTab, so whoever opens the sheet can choose it.
 */
FocusScope {
    id: root
    signal closed()

    readonly property real s: Appearance.effectiveScale
    readonly property var tabs: [
        { id: "calendar", name: I18nService.tr("Calendar"), icon: "calendar_month" },
        { id: "alarm", name: I18nService.tr("Alarm"), icon: "alarm" },
        { id: "timer", name: I18nService.tr("Timer"), icon: "hourglass_top" },
        { id: "stopwatch", name: I18nService.tr("Stopwatch"), icon: "timer" }
    ]
    readonly property string tab: GlobalStates.dashboardTab

    // Back leaves the event being written first (services/BackNavigation)
    readonly property bool editing: calendar.editing && root.tab === "calendar"
    onEditingChanged: GlobalStates.calendarEditing = editing
    Connections {
        target: GlobalStates
        function onCalendarEditingChanged() { if (!GlobalStates.calendarEditing && root.editing) calendar.back(); }
    }

    focus: true
    Keys.onEscapePressed: calendar.editing ? calendar.back() : root.closed()

    ColumnLayout {
        anchors { fill: parent; leftMargin: 14 * root.s; rightMargin: 14 * root.s }
        spacing: 12 * root.s

        StyledTabBar {
            Layout.fillWidth: true
            visible: !calendar.editing || root.tab !== "calendar"
            tabModel: root.tabs
            currentTab: root.tabs.findIndex(t => t.id === root.tab)
            onTabClicked: index => GlobalStates.dashboardTab = root.tabs[index].id
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // kept: an event being written must not go with a look at the timer
            CalendarPage { id: calendar; anchors.fill: parent; visible: root.tab === "calendar" }
            Loader { anchors.fill: parent; active: root.tab === "alarm"; sourceComponent: AlarmView {} }
            Loader { anchors.fill: parent; active: root.tab === "timer"; sourceComponent: TimerView {} }
            Loader { anchors.fill: parent; active: root.tab === "stopwatch"; sourceComponent: StopwatchView {} }
        }
    }
}
