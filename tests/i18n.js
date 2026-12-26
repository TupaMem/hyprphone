// The form of a word that goes with a number (core/functions/plural.js), in every language
// that translations/ has forms for.   node tests/i18n.js
const fs = require("fs"), path = require("path"), assert = require("assert");
const shell = path.join(__dirname, "../config/shell");
const code = fs.readFileSync(path.join(shell, "core/functions/plural.js"), "utf8").replace(".pragma library", "");
const { pick } = new Function(code + "; return { pick };")();

const ru = ["минута", "минуты", "минут"], en = ["minute", "minutes"];
for (const [n, i] of [[1, 0], [2, 1], [4, 1], [5, 2], [0, 2], [11, 2], [12, 2], [14, 2], [21, 0], [22, 1], [25, 2], [101, 0], [111, 2], [112, 2], [1.5, 1]])
    assert.strictEqual(pick(ru, "ru_RU", n), ru[i], `ru ${n}`);
for (const [n, i] of [[1, 0], [0, 1], [2, 1], [21, 1], [1.5, 1]]) assert.strictEqual(pick(en, "en_US", n), en[i], `en ${n}`);
assert.strictEqual(pick("menit", "id_ID", 5), "menit"); // one word for every number
console.log("ok:   plural forms");
