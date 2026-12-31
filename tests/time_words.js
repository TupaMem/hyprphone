// node tests/time_words.js: the time in words on the lock screen
const assert = require("assert"), fs = require("fs"), path = require("path"), vm = require("vm");
const lib = {};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, "../config/shell/core/functions/timeWords.js"), "utf8").replace(/^\.pragma library$/m, ""), lib);
const say = (h, m, l) => { const t = lib.say(h, m, l); return `${t.hours.join(" ")} | ${t.minutes.join(" ")}`; };

assert.strictEqual(say(14, 5, "ru_RU"), "четырнадцать | ноль пять");
assert.strictEqual(say(23, 58, "ru_RU"), "двадцать три | пятьдесят восемь");
assert.strictEqual(say(0, 0, "ru_RU"), "ноль | ровно");
assert.strictEqual(say(20, 40, "en_US"), "twenty | forty");
assert.strictEqual(say(9, 30, "id_ID"), "nine | thirty");
for (let h = 0; h < 24; h++) for (let m = 0; m < 60; m++) for (const l of ["ru_RU", "en_US"])
    assert(!/undefined|\s\s|^ | $/.test(say(h, m, l)), `${h}:${m} ${l}: ${say(h, m, l)}`);
console.log("ok:   the time in words");
