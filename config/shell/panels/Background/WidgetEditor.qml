pragma ComponentBehavior: Bound
import "../../core"
import "../../core/functions/widgetGrid.js" as Grid
import "../../services"
import "../../widgets"
import "../../widgets/phone"
import QtQuick
import QtQuick.Layouts

/**
 * The home screen while its widgets are changed. A finger drags a widget and an outline shows
 * where it will land: in the columns, clear of the status bar, the dock and the other widgets,
 * which stay where they are. The chosen widget is sized by its corner; the buttons below set
 * it up, take it away and add another. A tap beside the widgets, Back, the swipe home or
 * anything that opens ends it.
 */
Item {
    id: root

    required property Repeater widgets // of HomeWidget
    readonly property bool on: GlobalStates.widgetsEditing
    readonly property real s: Appearance.effectiveScale

    // ── Where a widget may stand ──
    // what the dock took last: it is away while the widgets are changed
    property real dock: GlobalStates.dockInset
    Connections {
        target: GlobalStates
        function onDockInsetChanged() { if (GlobalStates.dockInset > 0) root.dock = GlobalStates.dockInset; }
    }
    readonly property var area: {
        const top = Appearance.sizes.statusBarHeightCurrent + 12 * s, side = 12 * s;
        return { x: side, y: top, w: width - 2 * side, h: height - top - Math.max(dock, bar.taken) - 12 * s };
    }
    function list(): var {
        return Array.from({ length: widgets.count }, (_, i) => widgets.itemAt(i)).filter(w => w?.shown);
    }
    function placesBut(widget: Item): var { return root.list().filter(w => w !== widget).map(w => w.place); }
    // the widget at a point: the chosen one, or the one on top
    function at(x: real, y: real): Item {
        const m = 6 * root.s;
        return root.list().filter(w => x >= w.x - m && x <= w.x + w.width + m && y >= w.y - m && y <= w.y + w.height + m)
            .sort((a, b) => (b === chosen) - (a === chosen) || b.z - a.z)[0] ?? null;
    }

    // ── The one chosen, and the one in the hand ──
    property Item chosen: null
    property Item held: null
    property var spot: null // where it lands when let go
    property point from
    property bool moved: false
    Speedometer { id: speedX }
    Speedometer { id: speedY }
    onOnChanged: if (!on) {
        root.letGo();
        root.chosen = null;
    }

    function choose(widget: Item): void {
        root.chosen = widget;
        // above the others from now on
        const id = widget.info.id, order = Array.from(Config.options.appearance.widgetZ);
        if (order[order.length - 1] !== id) Config.options.appearance.widgetZ = order.filter(o => o !== id).concat([id]);
    }
    function take(widget: Item, x: real, y: real): void {
        root.choose(widget);
        root.held = widget;
        root.moved = false;
        root.from = Qt.point(x, y);
        speedX.reset(x);
        speedY.reset(y);
        widget.grab(x, y);
    }
    function carry(x: real, y: real): void {
        if (!held) return;
        speedX.add(x);
        speedY.add(y);
        held.carry(x, y);
        // a finger that only rests on it does not put it on the grid
        if (!moved && Math.hypot(x - from.x, y - from.y) < 10 * s) return;
        const spot = Grid.nearest(held.now, area, root.placesBut(held), s);
        if (!moved) {
            const p = spot ?? held.place;
            ghostX.jump(p.x);
            ghostY.jump(p.y);
            root.moved = true;
        }
        if (!spot) return;
        root.spot = spot;
        if (ghostX.to !== spot.x) ghostX.glideTo(spot.x);
        if (ghostY.to !== spot.y) ghostY.glideTo(spot.y);
    }
    function letGo(): void {
        if (!held) return;
        const widget = held;
        root.held = null;
        widget.drop(root.spot, speedX.speed(), speedY.speed());
        root.spot = null;
    }

    function noRoom(): void { SnackbarService.show(I18nService.tr("No room for it: move or remove another widget")); }
    function remove(widget: Item): void {
        const info = widget.info;
        root.chosen = null;
        HomeWidgets.show(info, false);
        SnackbarService.show(I18nService.tr("Widget removed"), I18nService.tr("Undo"), () => HomeWidgets.show(info, true), SnackbarService.undoDuration);
    }
    function add(info: var): void {
        GlobalStates.widgetsAdding = false;
        HomeWidgets.show(info, true);
        for (let i = 0; i < widgets.count; i++) if (widgets.itemAt(i).info.id === info.id) root.choose(widgets.itemAt(i));
    }

    // ── Where it will land: under the widgets ──
    Rectangle {
        parent: root.widgets.parent
        visible: root.held !== null && root.spot !== null
        x: ghostX.value
        y: ghostY.value
        width: root.held?.full.w ?? 0
        height: root.held?.full.h ?? 0
        radius: Appearance.rounding.panel
        color: Appearance.colors.colPrimary
        opacity: 0.35
        Spring { id: ghostX; response: 0.24 }
        Spring { id: ghostY; response: 0.24 }
    }

    // ── The finger. The widgets' own buttons wait below. ──
    MouseArea {
        anchors.fill: parent
        enabled: root.on
        property Item under: null
        property point down
        property bool swiped: false
        onPressed: mouse => {
            under = root.at(mouse.x, mouse.y);
            down = Qt.point(mouse.x, mouse.y);
            swiped = false;
        }
        onPositionChanged: mouse => {
            if (!swiped && Math.hypot(mouse.x - down.x, mouse.y - down.y) > 8 * root.s) {
                swiped = true;
                if (under) root.take(under, down.x, down.y);
            }
            root.carry(mouse.x, mouse.y);
        }
        onReleased: {
            if (swiped) root.letGo();
            else if (under) root.choose(under);
            else GlobalStates.widgetsEditing = false;
        }
        onCanceled: root.letGo()
    }

    // ── The corner that sizes it ──
    Item {
        id: corner
        readonly property Item of: root.chosen
        width: 48 * root.s
        height: width
        x: (of ? of.x + of.cornerX * of.frameW : 0) - width / 2
        y: (of ? of.y + of.frameH : 0) - height / 2
        visible: root.on && of !== null && !root.held && of.shown
        Rectangle {
            anchors.centerIn: parent
            width: (pull.pressed ? 32 : 26) * root.s
            height: width
            radius: width / 2
            color: Appearance.colors.colPrimary
            Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            MaterialSymbol {
                anchors.centerIn: parent
                rotation: corner.of?.cornerX === 0 ? 0 : 90
                text: "open_in_full"
                iconSize: 15 * root.s
                color: Appearance.colors.colOnPrimary
            }
        }
        MouseArea {
            id: pull
            anchors.fill: parent
            preventStealing: true
            onPressed: mouse => {
                const p = mapToItem(root, mouse.x, mouse.y);
                corner.of.startSize(p.x, p.y);
            }
            onPositionChanged: mouse => {
                const p = mapToItem(root, mouse.x, mouse.y);
                corner.of?.pullSize(p.x, p.y);
            }
            onReleased: corner.of?.endSize()
            onCanceled: corner.of?.endSize()
        }
    }

    // ── The buttons, where the dock was ──
    component BarButton: RippleButton {
        id: button
        property string symbol
        property string label
        property bool primary: false
        readonly property color ink: primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
        Layout.preferredWidth: Math.max(88 * root.s, words.implicitWidth + 20 * root.s)
        implicitHeight: 56 * root.s
        buttonRadius: Appearance.rounding.button
        focusPolicy: Qt.NoFocus
        colBackground: primary ? Appearance.colors.colPrimary : "transparent"
        contentItem: Item {
            Column {
                anchors.centerIn: parent
                spacing: 1 * root.s
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: button.symbol; iconSize: 24 * root.s; color: button.ink }
                StyledText {
                    id: words
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: button.label
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: button.ink
                }
            }
        }
    }
    Rectangle {
        id: bar
        readonly property real margin: 20 * root.s // the swipe home starts there
        readonly property real taken: height + margin
        readonly property bool here: root.on && !GlobalStates.widgetsAdding
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - taken + away.value
        width: buttons.implicitWidth + 16 * root.s
        height: 72 * root.s
        radius: Appearance.rounding.panel
        color: Appearance.colors.colLayer0
        visible: here || away.running
        onHereChanged: away.glideTo(here ? 0 : taken + 20 * root.s)
        Spring { id: away; to: 120; damping: 0.82 }
        Binding { target: GlobalStates; property: "widgetBarInset"; value: bar.here ? bar.taken : 0 }
        MouseArea { anchors.fill: parent }

        RowLayout {
            id: buttons
            anchors.centerIn: parent
            spacing: 4 * root.s
            BarButton {
                symbol: "add"
                label: I18nService.tr("Add")
                onClicked: GlobalStates.widgetsAdding = true
            }
            BarButton {
                visible: root.chosen !== null
                symbol: "tune"
                label: I18nService.tr("Set up")
                onClicked: SettingsPages.open(root.chosen.info.page[0], root.chosen.info.page[1])
            }
            BarButton {
                visible: root.chosen !== null
                symbol: "delete"
                label: I18nService.tr("Remove")
                onClicked: root.remove(root.chosen)
            }
            BarButton {
                symbol: "check"
                label: I18nService.tr("Done")
                primary: true
                onClicked: GlobalStates.widgetsEditing = false
            }
        }
    }

    WidgetGallery {
        anchors.fill: parent
        onPicked: info => root.add(info)
    }
}
