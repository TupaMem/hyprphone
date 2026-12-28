import "../../core"
import "../../core/functions" as Functions
import "../../services"
import "../../widgets"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

/**
 * Dashboard Tab 1: Schedule - reminder editor (CRUD form).
 * State and actions live on the controller (`ctrl` = DashSchedule).
 */
Item {
    id: rootView
    property var ctrl: null
    anchors.fill: parent
    visible: ctrl._view === "reminder-editor"
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutQuart } }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12 * Appearance.effectiveScale

        // ── Header island ──
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60 * Appearance.effectiveScale
            color: Appearance.colors.colSecondaryContainer
            radius: Appearance.rounding.large

        // ── Header ──
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6 * Appearance.effectiveScale
            anchors.rightMargin: 12 * Appearance.effectiveScale
            spacing: 8 * Appearance.effectiveScale

            RippleButton {
                implicitWidth: Appearance.sizes.touchTarget
                implicitHeight: Appearance.sizes.touchTarget
                buttonRadius: Appearance.rounding.full
                colBackground: "transparent"
                colRipple: Appearance.colors.colLayer2Active
                onClicked: ctrl.backFromReminderEditor()

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "arrow_back"
                    iconSize: 20 * Appearance.effectiveScale
                    color: Appearance.m3colors.m3onSurface
                }
                StyledToolTip { text: I18nService.tr("Back to schedule") }
            }

            StyledText {
                text: ctrl._editingReminderId ? I18nService.tr("Edit Reminder") : I18nService.tr("New Reminder")
                font.pixelSize: Appearance.font.pixelSize.large
                font.family: Appearance.font.family.title
                font.weight: Font.DemiBold
                color: Appearance.m3colors.m3onSurface
                Layout.fillWidth: true
            }

            // Delete button (only when editing)
            RippleButton {
                visible: ctrl._editingReminderId !== ""
                implicitWidth: Appearance.sizes.touchTarget
                implicitHeight: Appearance.sizes.touchTarget
                buttonRadius: Appearance.rounding.full
                colBackground: "transparent"
                onClicked: ctrl.deleteEditingReminder()

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "delete"
                    iconSize: 20 * Appearance.effectiveScale
                    color: Appearance.colors.colError
                }
                StyledToolTip { text: I18nService.tr("Delete reminder") }
            }
        }
        }

        // ── Form island ──
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: reminderFormLayout.implicitHeight + 24 * Appearance.effectiveScale
            Layout.maximumHeight: Layout.preferredHeight // no higher than what is in it
            color: Appearance.m3colors.m3surfaceContainer
            radius: Appearance.rounding.large
            clip: true

        // ── Scrollable form ──
        StyledFlickable {
            anchors.fill: parent
            anchors.margins: 12 * Appearance.effectiveScale
            contentHeight: reminderFormLayout.implicitHeight
            clip: true

            ColumnLayout {
                id: reminderFormLayout
                width: parent.width
                spacing: 12 * Appearance.effectiveScale

                // Reminder text
                StyledTextInput {
                    id: reminderTextField
                    Layout.fillWidth: true
                    implicitHeight: Appearance.sizes.touchTarget
                    inputRadius: Appearance.rounding.small / Appearance.effectiveScale
                    backgroundColor: Appearance.m3colors.m3surfaceContainerHighest
                    placeholder: I18nService.tr("Remind me to...")
                    text: ctrl.reminderText
                    onTextChanged: {
                        ctrl.reminderText = text
                    }
                }

                // Date row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8 * Appearance.effectiveScale

                    StyledText {
                        text: I18nService.tr("Date:")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: Appearance.m3colors.m3onSurface
                        Layout.preferredWidth: 52 * Appearance.effectiveScale
                    }

                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: Appearance.sizes.touchTarget
                        buttonRadius: Appearance.rounding.small
                        colBackground: Appearance.m3colors.m3surfaceContainerHighest
                        colRipple: Appearance.colors.colLayer2Active
                        onClicked: ctrl.openReminderDatePicker()

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12 * Appearance.effectiveScale
                            anchors.rightMargin: 12 * Appearance.effectiveScale
                            spacing: 8 * Appearance.effectiveScale

                            MaterialSymbol {
                                text: "calendar_today"
                                iconSize: 16 * Appearance.effectiveScale
                                color: Appearance.m3colors.m3onSurface
                            }
                            StyledText {
                                text: ctrl._displayDate(ctrl.reminderDate) || ctrl.reminderDate
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: Appearance.m3colors.m3onSurface
                                Layout.fillWidth: true
                            }
                        }
                    }
                }

                // Time row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8 * Appearance.effectiveScale

                    StyledText {
                        text: I18nService.tr("Time:")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: Appearance.m3colors.m3onSurface
                        Layout.preferredWidth: 52 * Appearance.effectiveScale
                    }

                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: Appearance.sizes.touchTarget
                        buttonRadius: Appearance.rounding.small
                        colBackground: Appearance.m3colors.m3surfaceContainerHighest
                        colRipple: Appearance.colors.colLayer2Active
                        onClicked: ctrl.openReminderTimePicker()

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12 * Appearance.effectiveScale
                            anchors.rightMargin: 12 * Appearance.effectiveScale
                            spacing: 8 * Appearance.effectiveScale

                            MaterialSymbol {
                                text: "schedule"
                                iconSize: 16 * Appearance.effectiveScale
                                color: Appearance.m3colors.m3onSurface
                            }
                            StyledText {
                                text: ctrl._displayTime(ctrl.reminderTime) || ctrl.reminderTime
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: Appearance.m3colors.m3onSurface
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
        }

        Item { Layout.fillHeight: true }

        // ── Save button — pinned at bottom (outside scrollable area) ──
        RippleButton {
            Layout.fillWidth: true
            implicitHeight: Appearance.sizes.touchTarget
            buttonRadius: Appearance.rounding.full
            enabled: ctrl.reminderText.trim() !== ""
            colBackground: Appearance.colors.colSecondaryContainer
            colRipple: Functions.ColorUtils.applyAlpha(Appearance.colors.colOnSecondaryContainer, 0.15)
            opacity: enabled ? 1 : 0.5
            onClicked: ctrl.saveReminder()

            RowLayout {
                anchors.centerIn: parent
                spacing: 8 * Appearance.effectiveScale

                MaterialSymbol {
                    text: "alarm_add"
                    iconSize: 20 * Appearance.effectiveScale
                    color: Appearance.colors.colOnSecondaryContainer
                }

                StyledText {
                    text: ctrl._editingReminderId ? I18nService.tr("Update Reminder") : I18nService.tr("Set Reminder")
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
        }
    }
}
