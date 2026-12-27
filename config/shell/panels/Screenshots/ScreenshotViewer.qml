pragma ComponentBehavior: Bound
import QtQuick
import "../../core"
import "../../services"
import "../../widgets"

/**
 * One screenshot, as large as the room between the bars. A swipe sideways goes to the next,
 * two fingers or a double tap zoom, a swipe down puts it away.
 *
 * All fingers are followed here, by one area: a Flickable and a pinch handler over it take
 * the first finger from each other.
 */
Item {
    id: root

    property var pictures: [] // [{ path, url, time }], the newest first
    property bool active: true // pictures take 18 MB each: none are kept while nobody looks
    property int index: 0
    readonly property var current: root.pictures[root.index] ?? null
    signal dismissed()

    // the room the bars leave
    property real topInset: 0
    property real bottomInset: 0
    readonly property bool zoomed: zoom.value > 1.02
    // 1 while it is in its place, less while a finger pulls it away
    readonly property real presence: 1 - Math.min(1, Math.max(0, drop.value) / (0.6 * height))

    readonly property real s: Appearance.effectiveScale
    readonly property real step: width + 24 * s // from one picture to the next
    readonly property real maxZoom: 6

    function rest(): void {
        page.jump(0);
        zoom.jump(1);
        panX.jump(0);
        panY.jump(0);
        drop.jump(0);
        area.mode = "";
    }

    Spring { id: page; to: 0; response: 0.38 }
    Spring { id: zoom; to: 1; response: 0.32; rest: 0.002; give: 0.1 }
    Spring { id: panX; to: 0; response: 0.36 }
    Spring { id: panY; to: 0; response: 0.36 }
    Spring { id: drop; to: 0; response: 0.36; damping: 0.85 }

    // Three pictures are loaded: this one and its neighbours. Each keeps its item while it is
    // one of them, so a picture that comes to the middle is not loaded again.
    Repeater {
        model: 3
        Item {
            id: slot
            required property int index
            readonly property int at: root.index - 1 + ((index - (root.index - 1)) % 3 + 3) % 3
            readonly property bool main: at === root.index
            readonly property var picture: root.pictures[at] ?? null

            width: root.width
            height: root.height - root.topInset - root.bottomInset
            x: (at - root.index) * root.step + page.value + (main ? panX.value : 0)
            y: root.topInset + (main ? panY.value + drop.value : 0)
            scale: main ? zoom.value * (0.7 + 0.3 * root.presence) : 1
            visible: picture !== null && x > -width * scale && x < root.width * (1 + scale)

            Image {
                id: image
                readonly property real fit: implicitWidth > 0 ? Math.min(slot.width / implicitWidth, slot.height / implicitHeight) : 1
                anchors.centerIn: parent
                width: implicitWidth * fit
                height: implicitHeight * fit
                source: root.active ? slot.picture?.url ?? "" : ""
                asynchronous: true
                mipmap: true
                onStatusChanged: root.sizesChanged()
                Component.onCompleted: slot.image = image
            }
            property Image image: null

            StyledText {
                visible: image.status === Image.Error
                anchors.centerIn: parent
                text: I18nService.tr("This picture cannot be shown")
                color: Appearance.colors.colOnLayer0
            }
        }
    }
    signal sizesChanged()

    // the size of the picture in the middle, at zoom 1
    function shownSize(): size {
        for (const slot of root.children)
            if (slot.main) return Qt.size(slot.image.width, slot.image.height);
        return Qt.size(width, height);
    }
    // how far it may be moved from the middle at this zoom
    function reach(z: real): point {
        const size = root.shownSize();
        return Qt.point(Math.max(0, (size.width * z - width) / 2), Math.max(0, (size.height * z - (height - topInset - bottomInset)) / 2));
    }
    function within(v: real, most: real): real { return Math.max(-most, Math.min(most, v)); }
    // past the end it follows more and more heavily
    function drag(v: real, most: real): real {
        const over = v - root.within(v, most);
        return v - over + Math.sign(over) * 0.35 * Math.abs(over);
    }

    // the point of the picture under `at` stays there
    function zoomAt(z: real, at: point): void {
        const middle = Qt.point(width / 2, topInset + (height - topInset - bottomInset) / 2);
        const most = root.reach(z);
        const k = z / zoom.value;
        const x = at.x - middle.x - (at.x - middle.x - panX.value) * k;
        const y = at.y - middle.y - (at.y - middle.y - panY.value) * k;
        zoom.glideTo(z);
        panX.glideTo(z > 1 ? root.within(x, most.x) : 0);
        panY.glideTo(z > 1 ? root.within(y, most.y) : 0);
    }

    MultiPointTouchArea {
        id: area
        anchors.fill: parent
        minimumTouchPoints: 1
        maximumTouchPoints: 2
        mouseEnabled: true

        // "" not known yet, page, pan, drop, pinch, or idle until all fingers are up
        property string mode: ""
        property point from // the finger, or the middle of the two, when the mode began
        property real spread: 1
        property real zoom0: 1
        property point pan0
        property real page0: 0
        property real downAt: 0
        property real tapAt: 0
        property point tapPlace
        property bool moved: false

        Speedometer { id: speedX }
        Speedometer { id: speedY }

        function down(): var { return area.touchPoints.filter(p => p.pressed); }
        function middle(p): point { return p.length > 1 ? Qt.point((p[0].x + p[1].x) / 2, (p[0].y + p[1].y) / 2) : Qt.point(p[0].x, p[0].y); }

        function begin(what: string, at: point): void {
            area.mode = what;
            area.from = at;
            area.pan0 = Qt.point(panX.value, panY.value);
            area.zoom0 = zoom.value;
            speedX.reset(at.x);
            speedY.reset(at.y);
        }

        // the second finger; one that already turns or closes the picture goes on alone
        function join(p): void {
            if (area.mode === "page" || area.mode === "drop" || area.mode === "pinch") return;
            area.moved = true;
            area.spread = Math.max(1, Math.hypot(a.x - b.x, a.y - b.y));
            area.begin("pinch", area.middle(p));
        }

        touchPoints: [ TouchPoint { id: a }, TouchPoint { id: b } ]

        onPressed: {
            const p = area.down();
            if (p.length > 1) {
                area.join(p);
                return;
            }
            area.downAt = Date.now();
            area.moved = false;
            // caught on its way it goes on with the finger
            area.page0 = page.value;
            if (page.running) {
                area.begin("page", area.middle(p));
                area.moved = true;
                page.jump(page.value);
            } else area.begin("", area.middle(p));
            panX.jump(panX.value);
            panY.jump(panY.value);
        }

        onUpdated: {
            const p = area.down();
            if (p.length === 0) return;
            // comes before `pressed` when a finger is added
            if (p.length > 1) area.join(p);
            const at = area.middle(p), dx = at.x - area.from.x, dy = at.y - area.from.y;
            speedX.add(at.x);
            speedY.add(at.y);
            if (area.mode === "" && Math.hypot(dx, dy) > 8 * root.s) {
                area.moved = true;
                // from here on, so that nothing jumps by those 8 px
                area.begin(root.zoomed ? "pan" : Math.abs(dx) > Math.abs(dy) ? "page" : dy > 0 ? "drop" : "idle", at);
                return;
            }
            if (area.mode === "page") {
                const end = root.index === 0 && page.value + dx > 0 || root.index === root.pictures.length - 1 && page.value + dx < 0;
                page.jump(area.page0 + (end ? 0.35 : 1) * dx);
            } else if (area.mode === "pan") {
                const most = root.reach(zoom.value);
                panX.jump(root.drag(area.pan0.x + dx, most.x));
                panY.jump(root.drag(area.pan0.y + dy, most.y));
            } else if (area.mode === "drop") {
                drop.jump(Math.max(0, dy));
            } else if (area.mode === "pinch" && p.length > 1) {
                let z = area.zoom0 * Math.hypot(a.x - b.x, a.y - b.y) / area.spread;
                if (z < 1) z = 1 - 0.4 * (1 - z);
                if (z > root.maxZoom) z = root.maxZoom + 0.3 * (z - root.maxZoom);
                const middleX = root.width / 2, middleY = root.topInset + (root.height - root.topInset - root.bottomInset) / 2;
                const k = z / area.zoom0;
                zoom.jump(z);
                panX.jump(at.x - middleX - (area.from.x - middleX - area.pan0.x) * k);
                panY.jump(at.y - middleY - (area.from.y - middleY - area.pan0.y) * k);
            }
        }

        onReleased: {
            const p = area.down();
            if (p.length > 0) {
                // one finger of the two stays: it moves the picture on
                if (area.mode === "pinch") area.begin(root.zoomed ? "pan" : "idle", area.middle(p));
                return;
            }
            area.finish();
        }
        onCanceled: {
            area.moved = true;
            speedX.trail = [];
            speedY.trail = [];
            area.finish();
        }

        function finish(): void {
            const vx = speedX.speed(), vy = speedY.speed(), was = area.mode;
            area.mode = "";
            if (was === "page") {
                // where it would come to rest decides
                const goal = page.value + 0.18 * vx;
                const by = goal < -0.4 * root.step && root.index < root.pictures.length - 1 ? 1
                    : goal > 0.4 * root.step && root.index > 0 ? -1 : 0;
                if (by !== 0) {
                    const at = page.value + by * root.step;
                    root.index += by;
                    page.jump(at);
                }
                page.release(vx);
                page.glideTo(0);
            } else if (was === "drop") {
                if (drop.value + 0.18 * vy > 0.22 * root.height && vy > -200) root.dismissed();
                drop.release(vy);
                drop.glideTo(0);
            } else if (was === "pan" && zoom.value >= 1 && zoom.value <= root.maxZoom) {
                const most = root.reach(zoom.value);
                panX.release(vx);
                panY.release(vy);
                panX.glideTo(root.within(panX.value + 0.2 * vx, most.x));
                panY.glideTo(root.within(panY.value + 0.2 * vy, most.y));
            } else if (!area.moved && was === "" && Date.now() - area.downAt < 300) {
                const now = Date.now(), at = area.from;
                if (now - area.tapAt < 350 && Math.hypot(at.x - area.tapPlace.x, at.y - area.tapPlace.y) < 40 * root.s) {
                    area.tapAt = 0;
                    root.zoomAt(root.zoomed ? 1 : 2.5, at);
                } else {
                    area.tapAt = now;
                    area.tapPlace = at;
                }
            }
            if (was === "pinch" || was === "pan" || was === "idle") {
                if (zoom.value < 1.02 || zoom.value > root.maxZoom) root.zoomAt(zoom.value > 1.02 ? root.maxZoom : 1, area.from);
                else if (was === "pinch") root.zoomAt(zoom.value, area.from);
            }
        }
    }
}
