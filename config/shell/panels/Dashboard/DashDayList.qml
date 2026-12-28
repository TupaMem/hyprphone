import "../../core"
import "../../services"
import "../../widgets"
import QtQuick
import QtQuick.Layouts

/**
 * The events and reminders of a day one under the other, for a day with only a few: the grid
 * of hours would be nearly empty. A tap opens the entry, as on the grid.
 */
StyledFlickable {
    id: root

    property var ctrl: null
    property color eventColor
    readonly property real s: Appearance.effectiveScale

    contentHeight: rows.implicitHeight
    bottomMargin: 80 * s // the last row can be scrolled out from under the "+"
    clip: true

    StyledText {
        parent: root // not among what scrolls
        anchors.centerIn: parent
        visible: root.ctrl.dayLayout.length === 0
        text: I18nService.tr("No events")
        font.pixelSize: Appearance.font.pixelSize.normal
        color: Appearance.colors.colSubtext
    }

    Column {
        id: rows
        width: root.width
        spacing: 6 * root.s

        Repeater {
            model: root.ctrl.dayLayout

            delegate: RippleButton {
                id: row
                required property var modelData
                readonly property var item: modelData.item
                readonly property bool reminder: modelData.isReminder
                // an event over several days: which part of it this day has
                readonly property bool several: !reminder && !!root.ctrl._isMultiDay(item)
                readonly property bool begins: !several || root.ctrl._dayDate === item.date
                readonly property bool ends: !several || root.ctrl._dayDate === item.endDate
                readonly property string from: begins ? root.ctrl._displayTime(item.time)
                    : ends ? I18nService.tr("until %1").arg(root.ctrl._displayTime(item.endTime)) : I18nService.tr("All day")
                readonly property string to: !reminder && begins && ends && item.endTime !== item.time ? root.ctrl._displayTime(item.endTime || "") : ""
                readonly property string detail: reminder ? (item.linkedTitle || "")
                    : several && !ends ? I18nService.tr("until %1").arg(root.ctrl._displayDate(root.ctrl._formatDateByConfig(item.endDate)))
                    : (item.description || "").replace(/\s+/g, " ")
                readonly property color ink: reminder ? Appearance.m3colors.m3onSecondaryContainer
                    : item.focus ? Appearance.m3colors.m3onTertiaryContainer : Appearance.m3colors.m3onSurface

                width: rows.width
                implicitHeight: Math.max(56 * root.s, line.implicitHeight + 16 * root.s)
                buttonRadius: Appearance.rounding.small
                colBackground: reminder ? Appearance.m3colors.m3secondaryContainer
                    : item.focus ? Appearance.m3colors.m3tertiaryContainer : root.eventColor
                // over for today
                opacity: root.ctrl.dayOffset === 0 && modelData.ef < root.ctrl.nowFrac ? 0.6 : 1
                onClicked: reminder ? root.ctrl.openReminderEditorEdit(item.id) : root.ctrl.openEditorEdit(item.id)

                RowLayout {
                    id: line
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 14 * root.s; rightMargin: 12 * root.s }
                    spacing: 12 * root.s

                    Column {
                        Layout.preferredWidth: Math.max(48 * root.s, implicitWidth)
                        StyledText {
                            text: row.from
                            font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.DemiBold; features: ({ "tnum": 1 }) }
                            color: row.ink
                        }
                        StyledText {
                            visible: text !== ""
                            text: row.to
                            font { pixelSize: Appearance.font.pixelSize.small; features: ({ "tnum": 1 }) }
                            color: row.ink
                            opacity: 0.7
                        }
                    }
                    Column {
                        Layout.fillWidth: true
                        StyledText {
                            width: parent.width
                            text: row.reminder ? row.item.text : row.item.title
                            font { pixelSize: Appearance.font.pixelSize.normal; weight: Font.Medium }
                            color: row.ink
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        StyledText {
                            width: parent.width
                            visible: text !== ""
                            text: row.detail
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: row.ink
                            opacity: 0.7
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                    }
                    MaterialSymbol {
                        visible: row.reminder
                        text: row.item.type === "notepad" ? "edit_note" : row.item.type === "todo" ? "check_box" : "alarm"
                        iconSize: 20 * root.s
                        color: row.ink
                    }
                }
            }
        }
    }
}
