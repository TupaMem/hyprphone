.pragma library

// The rules of services/Tasks.qml. No QML in here, so tests/tasks.js runs it with node.

// The key of each task. `groups`: { place: [addresses] }, the windows of each desktop;
// `before`: what this returned last time. A key is the address of one of the windows, and
// stays with the task when that window closes, others join or the whole task is put away,
// so that its card stays the same card.
function names(groups, before) {
    const where = {}, taken = {}, at = {}, of = {};
    for (const place in groups) for (const a of groups[place]) where[a] = place;
    for (const place in groups) {
        const windows = groups[place], held = windows.map(a => before.of[a]).filter(k => !!k);
        // a key whose window is alive belongs where that window is
        const fits = k => !taken[k] && (where[k] === undefined || where[k] === place);
        const count = k => held.filter(h => h === k).length;
        const here = before.at[place];
        const key = held.includes(here) && fits(here) ? here
            : held.filter(fits).sort((a, b) => count(b) - count(a) || (a < b ? -1 : 1))[0] ?? windows.slice().sort()[0];
        taken[key] = true;
        at[place] = key;
        for (const a of windows) of[a] = key;
    }
    return { at: at, of: of };
}

// The windows a finger throws away together: one app's window and its dialogs, which float
// over it. `windows`: hyprctl clients.
function together(windows, address) {
    const owner = w => (w.floating && windows.find(o => !o.floating && o.class === w.class) || w).address;
    const hit = windows.find(w => w.address === address);
    return hit ? windows.filter(w => owner(w) === owner(hit)).map(w => w.address) : [];
}

// Where dwindle puts the next window (config/hypr/nandoroid/phone.lua, force_split = 2):
// the lower half of the window used last, the right one if it is wider than high.
function nextTo(windows) {
    const w = windows.filter(w => !w.floating).sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
    if (!w) return null;
    const wide = w.size[0] > w.size[1];
    return wide ? { x: w.at[0] + w.size[0] / 2, y: w.at[1], w: w.size[0] / 2, h: w.size[1] }
        : { x: w.at[0], y: w.at[1] + w.size[1] / 2, w: w.size[0], h: w.size[1] / 2 };
}
