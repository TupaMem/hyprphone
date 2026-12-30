.pragma library

// Brightness from the light around, as plain functions. No QML in here, so
// tests/auto_brightness.js runs it with node.

// lux -> part of the backlight, for a bias of 0. Chosen by hand, not measured on the phone;
// the slider moves it (bias).
var CURVE = [[0, 0.03], [2, 0.04], [10, 0.07], [50, 0.13], [200, 0.22], [600, 0.33], [1500, 0.5], [5000, 0.75], [10000, 1]];
var LEAST = 0.02; // Brightness.minBrightness on a phone
var STRENGTH = 3; // at a bias of 1 the exponent is a third, at -1 three times as large

// It takes a moment of other light, not a shadow or a flash; darker takes longer, as on Android.
var BRIGHTER_AFTER = 1500, DARKER_AFTER = 4000; // ms

function between(least, v, most) { return Math.max(least, Math.min(most, v)); }

function plain(lux) {
    var x = Math.log(1 + Math.max(0, lux));
    for (var i = 1; i < CURVE.length; i++) {
        var a = Math.log(1 + CURVE[i - 1][0]), b = Math.log(1 + CURVE[i][0]);
        if (x <= b) return CURVE[i - 1][1] * Math.pow(CURVE[i][1] / CURVE[i - 1][1], (x - a) / (b - a));
    }
    return 1;
}

function level(lux, bias) { return between(LEAST, Math.pow(plain(lux), Math.pow(STRENGTH, -bias)), 1); }

// The bias that would have given `chosen` in this light, as far as it goes.
function biasFor(lux, chosen) {
    var base = Math.log(between(0.01, plain(lux), 0.95)), want = Math.log(between(0.01, chosen, 0.95));
    return between(-1, -Math.log(want / base) / Math.log(STRENGTH), 1);
}

// What the light around is taken to be: { ambient, lux, side, from, at, sum }. `ambient` stays
// until readings are clearly to one side of it for a while. The sensor speaks only when the
// light changes, so the mean counts how long each reading held.
function start() { return { ambient: -1, lux: -1, side: 0, from: 0, at: 0, sum: 0 }; }

function side(s, lux) { return lux > s.ambient * 1.3 + 3 ? 1 : lux < s.ambient * 0.65 - 1 ? -1 : 0; }

function count(s, now) { s.sum += s.lux * (now - s.at); s.at = now; }

function open(s, now) { s.from = s.at = now; s.sum = 0; }

// A reading. True when `ambient` has changed; then, and otherwise too, ask wait().
function reading(s, lux, now) {
    if (s.ambient < 0) { s.ambient = s.lux = lux; s.side = 0; return true; }
    if (s.side) count(s, now);
    s.lux = lux;
    var to = side(s, lux);
    if (to !== s.side) { s.side = to; open(s, now); }
    return false;
}

// ms until the light has been different for long enough; -1: it is not
function wait(s, now) {
    return s.side ? Math.max(0, s.from + (s.side > 0 ? BRIGHTER_AFTER : DARKER_AFTER) - now) : -1;
}

// That time is over. True when `ambient` has changed.
function settle(s, now) {
    if (!s.side || wait(s, now) > 0) return false;
    count(s, now);
    var mean = s.sum / Math.max(1, now - s.from);
    // outdoors at once: far beyond, the last reading is nearer to the truth than the mean
    s.ambient = side(s, mean) === s.side ? mean : s.lux;
    s.side = side(s, s.lux);
    open(s, now);
    return true;
}

// The user chose a level in this light: it holds until the light is another one.
function hold(s, now) { if (s.lux >= 0) s.ambient = s.lux; s.side = 0; open(s, now); }
