import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../services"

/**
 * The chosen day above, the month below, by the thumb: a tap on a day shows its hours, the arrows of the
 * day move the mark in the month. While an event is written it has the whole page.
 */
ColumnLayout {
    id: root
    readonly property bool editing: schedule._view !== "timeline"
    function back(): void { schedule._view = "timeline"; }

    readonly property real s: Appearance.effectiveScale
    spacing: 12 * s

    // events and the reminders still to come, for the dots under the days
    readonly property var marks: ScheduleService.events.concat(ReminderService.reminders.filter(r => !r.fired)
        .map(r => ({ title: r.text, time: r.time, date: r.date, recurrence: "once" })))

    Connections {
        target: GlobalStates
        // opened anew it starts at today
        function onDashboardOpenChanged() {
            if (!GlobalStates.dashboardOpen || root.editing) return;
            schedule.dayOffset = 0;
            month.monthShift = 0;
        }
    }

    DashSchedule {
        id: schedule
        Layout.fillWidth: true
        Layout.fillHeight: true
    }
    Rectangle {
        Layout.fillWidth: true
        visible: !root.editing
        implicitHeight: month.implicitHeight + 24 * root.s
        radius: Appearance.rounding.panel
        color: Appearance.m3colors.m3surfaceContainerHigh

        CalendarWidget {
            id: month
            anchors.centerIn: parent
            width: implicitWidth
            height: implicitHeight
            compact: true
            cellSize: 42 * root.s
            cellSpacing: Math.max(0, (root.width - 28 * root.s - 7 * cellSize) / 6)
            rowSpacing: 6 * root.s // 48 with the cell
            sectionSpacing: 8 * root.s
            scheduledEvents: root.marks
            pickedDay: schedule._dayDate
            onDayPicked: day => {
                const [y, m, d] = day.split("-").map(Number);
                const today = DateTime.now;
                schedule.dayOffset = Math.round((Date.UTC(y, m - 1, d) - Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
            }
        }
    }
}
