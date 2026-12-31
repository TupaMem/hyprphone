pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../core"
import "../../services"
import "../../widgets"

/** The pages of Settings, in groups, or what the search found in them. */
Flickable {
    id: root

    property string query: ""
    signal chosen(int pageIndex, string name)

    readonly property bool searching: query.trim() !== ""
    readonly property var results: searching ? SearchRegistry.getResultsRanked(query).slice(0, 30) : []
    readonly property var groups: {
        const out = [];
        SettingsPages.list.forEach((p, i) => {
            if (p.visible === false) return;
            if (out.length === 0 || (p.group && p.group !== out[out.length - 1].group)) out.push({ group: p.group, pages: [] });
            out[out.length - 1].pages.push({ index: i, page: p });
        });
        return out;
    }
    readonly property real s: Appearance.effectiveScale

    onSearchingChanged: contentY = 0
    clip: true
    contentHeight: (searching ? found : pages).implicitHeight + 56 * s
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: StyledScrollBar {}

    ColumnLayout {
        id: pages
        visible: !root.searching
        width: root.width - 10 * root.s // the scroll bar beside it
        spacing: 14 * root.s
        Repeater {
            model: root.groups
            ColumnLayout {
                id: group
                required property var modelData
                Layout.fillWidth: true
                spacing: 2 * root.s
                Repeater {
                    model: group.modelData.pages
                    Line {
                        required property var modelData
                        icon: modelData.page.icon
                        name: modelData.page.name
                        about: SettingsPages.about(modelData.page)
                        onTapped: root.chosen(modelData.index, "")
                    }
                }
            }
        }
    }

    ColumnLayout {
        id: found
        visible: root.searching
        width: root.width - 10 * root.s // the scroll bar beside it
        spacing: 2 * root.s
        Repeater {
            model: root.results
            Line {
                required property var modelData
                icon: modelData.icon
                name: modelData.name
                about: modelData.where
                onTapped: root.chosen(modelData.pageIndex, modelData.matchedString)
            }
        }
        StyledText {
            visible: root.results.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 48 * root.s
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: I18nService.tr("No results found")
            color: Appearance.colors.colSubtext
        }
    }

    component Line: SegmentedWrapper {
        id: line
        property string icon
        property string name
        property string about
        signal tapped()

        Layout.fillWidth: true
        implicitHeight: Math.max(68 * root.s, texts.implicitHeight + 20 * root.s)
        orientation: Qt.Vertical
        maxRadius: 24 * root.s
        color: Appearance.colors.colLayer1

        RippleButton {
            anchors.fill: parent
            focusPolicy: Qt.NoFocus
            colBackground: "transparent"
            buttonRadius: 0
            topLeftRadius: line.rTopLeft
            topRightRadius: line.rTopRight
            bottomLeftRadius: line.rBottomLeft
            bottomRightRadius: line.rBottomRight
            onClicked: line.tapped()
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 16 * root.s; rightMargin: 16 * root.s }
            spacing: 16 * root.s
            Rectangle {
                implicitWidth: 40 * root.s
                implicitHeight: 40 * root.s
                radius: width / 2
                color: Appearance.m3colors.m3primaryContainer
                MaterialSymbol { anchors.centerIn: parent; text: line.icon; iconSize: 22 * root.s; color: Appearance.m3colors.m3onPrimaryContainer }
            }
            ColumnLayout {
                id: texts
                Layout.fillWidth: true
                spacing: 1 * root.s
                StyledText {
                    Layout.fillWidth: true
                    text: line.name
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: line.about
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
