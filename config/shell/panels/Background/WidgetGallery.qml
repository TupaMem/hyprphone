pragma ComponentBehavior: Bound
import "../../core"
import "../../services"
import "../../widgets"
import QtQuick
import QtQuick.Layouts

/**
 * The widgets that are not on the home screen, as they will look there: a sheet from the
 * bottom. A tap adds one. A tap beside it, a swipe down on its head or Back puts it away.
 */
Item {
    id: root
    signal picked(var info)

    readonly property real s: Appearance.effectiveScale
    readonly property bool open: GlobalStates.widgetsAdding
    readonly property var missing: HomeWidgets.all.filter(w => !HomeWidgets.shown(w))
    // stays as it was while it goes away
    property var offered: []
    onOpenChanged: {
        if (open) offered = missing;
        if (open && !slide.running) slide.jump(sheet.height);
        slide.glideTo(open ? 0 : sheet.height);
    }
    visible: open || slide.running
    Spring { id: slide; damping: 0.9 }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: Math.max(0, 1 - Math.max(0, slide.value) / Math.max(1, sheet.height))
        MouseArea {
            anchors.fill: parent
            enabled: root.open
            onClicked: GlobalStates.widgetsAdding = false
        }
    }

    Rectangle {
        id: sheet
        width: Math.min(parent.width, 560 * root.s)
        height: Math.min(root.height * 0.8, head.height + cards.contentHeight + 24 * root.s)
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height + slide.value
        color: Appearance.colors.colLayer0
        topLeftRadius: PhoneConfig.sheetCornerRadius * root.s
        topRightRadius: topLeftRadius

        // when it swings a little past its place there is no gap below it
        Rectangle {
            anchors { top: parent.bottom; left: parent.left; right: parent.right }
            height: 40 * root.s
            color: parent.color
        }

        MouseArea {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 72 * root.s
            property real from: 0
            Speedometer { id: speed }
            onPressed: mouse => {
                from = mapToItem(root, 0, mouse.y).y;
                speed.reset(from);
            }
            onPositionChanged: mouse => {
                const y = mapToItem(root, 0, mouse.y).y;
                speed.add(y);
                slide.jump(Math.max(0, y - from));
            }
            onReleased: done()
            onCanceled: done()
            function done(): void {
                const v = speed.speed();
                slide.release(v);
                if (slide.value + 0.18 * v > 0.35 * sheet.height) GlobalStates.widgetsAdding = false;
                else slide.glideTo(0);
            }

            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 10 * root.s }
                width: 36 * root.s
                height: 4 * root.s
                radius: height / 2
                color: Appearance.colors.colOnLayer0
                opacity: 0.4
            }
            StyledText {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 20 * root.s; rightMargin: 20 * root.s; bottomMargin: 14 * root.s }
                text: root.offered.length > 0 ? I18nService.tr("Add a widget") : I18nService.tr("All widgets are on the home screen")
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnLayer0
            }
        }

        GridView {
            id: cards
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; leftMargin: 12 * root.s; rightMargin: 12 * root.s }
            cellWidth: width / 2
            cellHeight: 184 * root.s
            clip: true
            interactive: contentHeight > height + 1
            boundsBehavior: Flickable.StopAtBounds
            bottomMargin: 24 * root.s
            model: root.offered

            delegate: RippleButton {
                id: card
                required property var modelData
                readonly property bool ready: HomeWidgets.ready(modelData)
                width: cards.cellWidth
                height: cards.cellHeight
                padding: 0
                buttonRadius: Appearance.rounding.large
                focusPolicy: Qt.NoFocus
                colBackground: "transparent"
                onClicked: {
                    if (ready) root.picked(modelData);
                    else SettingsPages.open(modelData.page[0], modelData.page[1]);
                }

                contentItem: Item {
                    Item {
                        id: frame
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 * root.s }
                        height: 120 * root.s
                        // the widget itself, made small; a tap on it is the card's
                        Loader {
                            id: look
                            anchors.centerIn: parent
                            active: root.visible
                            enabled: false
                            opacity: card.ready ? 1 : 0.5
                            source: "../../widgets/" + card.modelData.source
                            scale: Math.min(1, frame.width / Math.max(1, width), frame.height / Math.max(1, height))
                        }
                    }
                    StyledText {
                        id: name
                        anchors { left: parent.left; right: parent.right; top: frame.bottom; margins: 8 * root.s; topMargin: 6 * root.s }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: I18nService.tr(card.modelData.title)
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        anchors { left: name.left; right: name.right; top: name.bottom }
                        visible: !card.ready
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: I18nService.tr("Enable Weather Service first")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }
}
