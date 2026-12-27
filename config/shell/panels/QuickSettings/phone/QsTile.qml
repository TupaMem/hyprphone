import QtQuick
import "../../../core"
import "../../../core/functions/quickToggles.js" as Tiles
import "../../../services"
import "../../../widgets"
import "../../../widgets/phone"

/**
 * One quick settings tile, drawn from a QuickToggles.Toggle.
 *   size 2: icon, name and state in one pill, an arrow when it has a page
 *   size 1: a round-cornered icon with its name below
 *   the player: PhoneMedia, with its own buttons
 * Tap switches, long press opens the page. A tile that cannot work now is an outline and
 * says why when tapped.
 * In edit mode a tap on the badge adds or removes, the corner arrow resizes and the tile
 * itself is dragged; the grid around it does the moving.
 */
Item {
    id: root

    required property string type
    property int size: 1
    property bool editMode: false
    // in the list, or offered under "Available"
    property bool listed: true
    property bool dropTarget: false
    property real bodyHeight: 64 * s
    property bool caption: size === 1

    signal openPage(string page)
    signal closeThen(var action)
    signal dragMoved(real dx, real dy)
    signal dropped()

    readonly property real s: Appearance.effectiveScale
    readonly property var toggle: QuickToggles.get(type)
    // the player in the list; under "Available" it is an icon like the rest
    readonly property bool player: type === "media" && listed
    readonly property bool on: !player && toggle !== null && toggle.available && toggle.on
    readonly property bool available: toggle !== null && toggle.available
    readonly property string page: toggle?.page ?? ""
    readonly property color ink: !available ? Appearance.colors.colSubtext
        : on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer3

    function activate() {
        if (!toggle) return;
        if (!available) {
            SnackbarService.showInert(`${toggle.name}: ${toggle.reason}`);
        } else if (toggle.closesPanel) {
            root.closeThen(toggle.run);
        } else {
            toggle.run();
        }
    }
    function showPage() { if (page !== "" && available) root.openPage(page); }

    Rectangle {
        id: body
        width: parent.width
        height: root.bodyHeight
        radius: root.on ? 20 * root.s : Math.min(height / 2, 32 * root.s)
        color: root.on ? Appearance.colors.colPrimary
            : root.available ? Appearance.colors.colLayer3 : "transparent"
        border.width: root.dropTarget ? 2 : (root.available ? 0 : 1)
        border.color: root.dropTarget ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
        scale: press.pressed && !root.editMode ? 0.96 : 1

        Behavior on radius { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on scale {
            NumberAnimation {
                duration: press.pressed ? 90 : 320
                easing.type: Easing.BezierSpline
                easing.bezierCurve: press.pressed ? Appearance.animationCurves.standardDecel : Appearance.animationCurves.expressiveDefaultSpatial
            }
        }

        MaterialSymbol {
            id: glyph
            visible: !root.player
            anchors.verticalCenter: parent.verticalCenter
            x: root.size === 2 ? 20 * root.s : (parent.width - width) / 2
            text: root.toggle ? (root.on ? root.toggle.icon : root.toggle.iconOff) : ""
            iconSize: 26 * root.s
            fill: root.on ? 1 : 0
            color: root.ink

            SequentialAnimation on opacity {
                running: root.toggle?.busy ?? false
                loops: Animation.Infinite
                onRunningChanged: if (!running) glyph.opacity = 1
                NumberAnimation { to: 0.35; duration: 450 }
                NumberAnimation { to: 1; duration: 450 }
            }
        }

        Column {
            visible: root.size === 2 && !root.player
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: glyph.right
            anchors.leftMargin: 12 * root.s
            anchors.right: arrow.visible ? arrow.left : parent.right
            anchors.rightMargin: arrow.visible ? 0 : 16 * root.s

            StyledText {
                width: parent.width
                text: root.toggle?.name ?? ""
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: root.ink
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 10 * root.s
                elide: Text.ElideRight
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                text: root.toggle?.statusText ?? ""
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.ink
                opacity: 0.8
                elide: Text.ElideRight
            }
        }

        MaterialSymbol {
            id: arrow
            visible: root.size === 2 && root.page !== "" && root.available && !root.editMode
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 44 * root.s
            horizontalAlignment: Text.AlignHCenter
            text: "chevron_right"
            iconSize: 22 * root.s
            color: root.ink
        }

        MouseArea {
            id: press
            anchors.fill: parent
            enabled: !root.editMode && !root.player
            onClicked: mouse => {
                if (arrow.visible && mouse.x > arrow.x) root.showPage();
                else root.activate();
            }
            onPressAndHold: root.showPage()
        }

        Loader {
            anchors.fill: parent
            active: root.player
            enabled: !root.editMode
            sourceComponent: PhoneMedia { wide: root.size === 4; onOpenApp: root.closeThen(() => MprisController.raisePlayer()) }
        }

        // ── Edit mode ──
        MouseArea {
            id: dragArea
            anchors.fill: parent
            enabled: root.editMode
            preventStealing: root.listed
            property real fromX: 0
            property real fromY: 0
            onPressed: mouse => {
                const p = mapToItem(root.parent, mouse.x, mouse.y);
                fromX = p.x; fromY = p.y;
            }
            onPositionChanged: mouse => {
                if (!pressed || !root.listed) return;
                const p = mapToItem(root.parent, mouse.x, mouse.y);
                root.dragMoved(p.x - fromX, p.y - fromY);
            }
            onReleased: root.dropped()
            onCanceled: root.dropped()
            onClicked: if (!root.listed) QuickToggles.add(root.type)
        }

        EditBadge {
            visible: root.editMode
            // inside the sides: the outer 20 px of the screen belong to the Back gesture
            x: 4 * root.s; y: -8 * root.s
            icon: root.listed ? "remove" : "add"
            onTapped: root.listed ? QuickToggles.remove(root.type) : QuickToggles.add(root.type)
        }
        EditBadge {
            visible: root.editMode && root.listed
            x: body.width - width - 4 * root.s; y: body.height - height + 8 * root.s
            icon: Tiles.nextSize(root.type, root.size) > root.size ? "chevron_right" : "chevron_left"
            onTapped: QuickToggles.resize(root.type)
        }
    }

    StyledText {
        visible: root.caption
        anchors.top: body.bottom
        anchors.topMargin: 4 * root.s
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: root.toggle?.name ?? ""
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: root.available ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtext
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 10 * root.s
        elide: Text.ElideRight
    }

    component EditBadge: Rectangle {
        id: badge
        property string icon
        signal tapped()
        width: 24 * root.s
        height: width
        radius: width / 2
        color: Appearance.colors.colSecondaryContainer
        MaterialSymbol {
            anchors.centerIn: parent
            text: badge.icon
            iconSize: 18 * root.s
            color: Appearance.colors.colOnSecondaryContainer
        }
        // a finger needs more than the 24 px that are drawn
        MouseArea {
            anchors.fill: parent
            anchors.margins: -10 * root.s
            onClicked: badge.tapped()
        }
    }
}
