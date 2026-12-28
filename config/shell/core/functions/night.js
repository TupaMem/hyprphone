.pragma library

// When it is night, for what follows the night by itself (services/NightTime.qml): from
// sunset to sunrise, or between two times of the clock. Times are ms since the epoch.
// No QML in here, so tests/night.js runs it with node.

var DAY = 86400000;

// Sunrise and sunset of the day this moment is in, null where the sun stays up or down.
// The usual sunrise equation, right to a minute or two.
function sun(when, lat, lon) {
    const rad = Math.PI / 180, d = new Date(when);
    const noon = new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12).getTime();
    // days since 2000-01-01 12:00 UTC, at the noon of the sun nearest to that of the clock
    const j = Math.round(noon / DAY - 10957.5 + lon / 360) - lon / 360;
    const m = (357.5291 + 0.98560028 * j) * rad;
    const l = m + (1.9148 * Math.sin(m) + 0.02 * Math.sin(2 * m) + 0.0003 * Math.sin(3 * m) + 282.9372) * rad;
    const transit = (j + 10957.5 + 0.0053 * Math.sin(m) - 0.0069 * Math.sin(2 * l)) * DAY;
    const sinD = Math.sin(l) * Math.sin(23.4397 * rad), cosD = Math.cos(Math.asin(sinD));
    const cosH = (Math.sin(-0.833 * rad) - Math.sin(lat * rad) * sinD) / (Math.cos(lat * rad) * cosD);
    if (!(cosH >= -1 && cosH <= 1)) return null;
    const half = Math.acos(cosH) / rad / 360 * DAY;
    return { rise: transit - half, set: transit + half };
}

function minutes(text, otherwise) {
    const m = /^(\d{1,2}):(\d{2})$/.exec(String(text || ""));
    return m && m[1] < 24 && m[2] < 60 ? m[1] * 60 + Number(m[2]) : otherwise;
}

// The night that begins on the day `offset` days from now. place: { lat, lon } or null.
function nightOf(now, offset, hours, place) {
    const d = new Date(now), at = (plus, min) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + offset + plus, 0, min).getTime();
    if (hours.kind === "sun" && place) {
        const evening = sun(at(0, 720), place.lat, place.lon), morning = sun(at(1, 720), place.lat, place.lon);
        if (evening && morning && morning.rise > evening.set) return { from: evening.set, to: morning.rise };
    }
    // no place known, or a white night: the hours of the clock
    const from = minutes(hours.from, 1320), to = minutes(hours.to, 420);
    return { from: at(0, from), to: at(to <= from ? 1 : 0, to) };
}

// What is what now: inside a night or not, the last change and the next ones.
// { inside, from, to, last, onAt, offAt }: from and to are of this night or the next one
function look(now, hours, place) {
    const nights = [-2, -1, 0, 1, 2].map(o => nightOf(now, o, hours, place));
    const i = nights.findIndex(n => n.to > now), night = nights[i], inside = night.from <= now;
    return {
        inside: inside, from: night.from, to: night.to,
        last: inside ? night.from : nights[i - 1].to,
        onAt: inside ? nights[i + 1].from : night.from,
        offAt: night.to
    };
}

// Follows the night unless a hand has said otherwise since its last change
function follows(night, handAt) { return !(handAt >= night.last); }

// How warm, 0 to 1: it comes over half an hour from the start of the night and is gone at its
// end. Switched on by hand it is there at once.
var FADE = 30 * 60000;
function strength(now, night, handAt) {
    if (!night.inside) return 1; // on by day: by hand
    const fade = Math.min(FADE, (night.to - night.from) / 4);
    const up = handAt >= night.from ? 1 : (now - night.from) / fade;
    const down = handAt >= night.to - fade ? 1 : (night.to - now) / fade;
    return Math.max(0, Math.min(1, up, down));
}
