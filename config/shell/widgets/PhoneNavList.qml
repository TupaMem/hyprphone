import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../core"
import "../core/functions" as Functions
import "../services"

/**
 * Hyprphone: full-width, Android-style category list.
 * Replaces a NavigationRail on narrow portrait screens: tapping a row opens
 * that page full screen, the window header shows a back button instead.
 *
 * model: [{ name, icon, description?, visible?, stackIndex? }]
 */
Flickable {
    id: root

    property var model: []
    property int currentIndex: -1
    property Component headerComponent: null
    signal itemClicked(int index)

    clip: true
    contentWidth: width
    contentHeight: listColumn.implicitHeight + 24 * Appearance.effectiveScale
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: StyledScrollBar {}

    ColumnLayout {
        id: listColumn
        width: root.width
        spacing: 4 * Appearance.effectiveScale

        Loader {
            Layout.fillWidth: true
            active: root.headerComponent !== null
            visible: active
            sourceComponent: root.headerComponent
        }

        Repeater {
            model: root.model
            delegate: RippleButton {
                id: row
                required property var modelData
                required property int index
                readonly property int targetIndex: modelData.stackIndex !== undefined ? modelData.stackIndex : index
                readonly property bool isCurrent: root.currentIndex === targetIndex

                visible: modelData.visible !== false
                Layout.fillWidth: true
                Layout.leftMargin: 8 * Appearance.effectiveScale
                Layout.rightMargin: 8 * Appearance.effectiveScale
                implicitHeight: Math.max(Appearance.sizes.touchTarget + 16 * Appearance.effectiveScale,
                                         rowLayout.implicitHeight + 20 * Appearance.effectiveScale)
                buttonRadius: 20 * Appearance.effectiveScale
                colBackground: isCurrent ? Appearance.m3colors.m3secondaryContainer : "transparent"
                colBackgroundHover: isCurrent ? Appearance.m3colors.m3secondaryContainer : Appearance.colors.colLayer1Hover
                onClicked: root.itemClicked(targetIndex)

                RowLayout {
                    id: rowLayout
                    anchors.fill: parent
                    anchors.leftMargin: 12 * Appearance.effectiveScale
                    anchors.rightMargin: 12 * Appearance.effectiveScale
                    spacing: 16 * Appearance.effectiveScale

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 40 * Appearance.effectiveScale
                        implicitHeight: 40 * Appearance.effectiveScale
                        radius: width / 2
                        color: Appearance.m3colors.m3primaryContainer

                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: row.modelData.icon
                            iconSize: 22 * Appearance.effectiveScale
                            color: Appearance.m3colors.m3onPrimaryContainer
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2 * Appearance.effectiveScale

                        StyledText {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.large
                            color: row.isCurrent ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: row.modelData.description ?? ""
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        text: "chevron_right"
                        iconSize: 22 * Appearance.effectiveScale
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }
}
