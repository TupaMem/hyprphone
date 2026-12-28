.pragma library

// Where a widget may stand on the home screen: panels/Background/WidgetEditor.qml. A place is
// { x, y, w, h }; `s` is the interface's scale. No QML in here, so tests/widget_grid.js runs
// it with node.

var CELL_W = 132, CELL_H = 108, GAP = 12;

// "3x1", as many cells wide and high, in px
function box(size, s) {
    const n = String(size).split("x").map(Number);
    return { w: (n[0] * (CELL_W + GAP) - GAP) * s, h: (n[1] * (CELL_H + GAP) - GAP) * s };
}

// the size nearest to a frame of w by h
function closest(sizes, w, h, s) {
    const off = size => { const b = box(size, s); return Math.abs(b.w - w) + Math.abs(b.h - h); };
    return sizes.reduce((best, size) => off(size) < off(best) ? size : best);
}

function clash(a, b, gap) {
    return a.x < b.x + b.w + gap && b.x < a.x + a.w + gap && a.y < b.y + b.h + gap && b.y < a.y + a.h + gap;
}

// Neither over the edge of the free area nor on another widget. Half a px is nothing.
function free(place, area, others) {
    const e = 0.5;
    return place.x >= area.x - e && place.y >= area.y - e
        && place.x + place.w <= area.x + area.w + e && place.y + place.h <= area.y + area.h + e
        && !others.some(o => clash(place, o, -e));
}

// The free place nearest to `want`, null when there is none. Across: the columns of cells,
// from either side of the widget, and the middle. Down: rows of 12 px, and right above or
// below another widget. The others stay where they are.
function nearest(want, area, others, s) {
    const gap = GAP * s, cell = (CELL_W + GAP) * s;
    const w = want.w, h = want.h;
    if (w > area.w + 0.5 || h > area.h + 0.5) return null;

    const columns = Math.max(1, Math.floor((area.w + gap) / cell));
    const left = area.x + (area.w - (columns * cell - gap)) / 2;
    const xs = [area.x + (area.w - w) / 2];
    for (let i = 0; i < columns; i++) xs.push(left + i * cell, left + (i + 1) * cell - gap - w);
    const ys = [area.y + area.h - h];
    for (let y = area.y; y + h <= area.y + area.h; y += gap) ys.push(y);
    for (const o of others) {
        xs.push(o.x - gap - w, o.x + o.w + gap);
        ys.push(o.y - gap - h, o.y + o.h + gap);
    }

    let best = null, least = Infinity;
    for (const x of xs) for (const y of ys) {
        const far = (x - want.x) * (x - want.x) + (y - want.y) * (y - want.y);
        if (far >= least) continue;
        const place = { x: x, y: y, w: w, h: h };
        if (!free(place, area, others.map(o => ({ x: o.x - gap, y: o.y - gap, w: o.w + 2 * gap, h: o.h + 2 * gap })))) continue;
        best = place;
        least = far;
    }
    return best;
}
