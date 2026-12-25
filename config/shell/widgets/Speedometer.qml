import QtQuick

/**
 * hyprphone: how fast a finger moves that the shell follows itself (cards, handles). As in
 * touch-shell: the slope over its last positions, 0 when it rested before the lift.
 */
QtObject {
    id: root
    property var trail: [] // [ms, place]

    function reset(place: real): void { root.trail = [[Date.now(), place]]; }
    function add(place: real): void {
        const now = Date.now();
        root.trail = root.trail.filter(p => now - p[0] <= 60);
        root.trail.push([now, place]);
    }
    // units per second
    function speed(): real {
        const t = root.trail, n = t.length;
        if (n < 2 || Date.now() - t[n - 1][0] > 80) return 0;
        const mt = t.reduce((s, p) => s + p[0], 0) / n, mx = t.reduce((s, p) => s + p[1], 0) / n;
        const spread = t.reduce((s, p) => s + (p[0] - mt) * (p[0] - mt), 0);
        return spread > 0 ? 1000 * t.reduce((s, p) => s + (p[0] - mt) * (p[1] - mx), 0) / spread : 0;
    }
}
