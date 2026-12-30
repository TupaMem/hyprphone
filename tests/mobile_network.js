// node tests/mobile_network.js: which lines of "gdbus monitor" make MobileNetwork.qml ask
// ModemManager again, and how soon
const assert = require("assert"), fs = require("fs"), path = require("path");
const qml = fs.readFileSync(path.join(__dirname, "../config/shell/services/MobileNetwork.qml"), "utf8");
const body = qml.match(/function heard\(line: string\): void \{\n([\s\S]*?)\n    \}\n/)[1];
const heard = (line, root = { _calls: {} }) => { let ms = null; root.soon = t => ms = t; new Function("root", "line", body)(root, line); return ms; };

const M = "/org/freedesktop/ModemManager1", P = "org.freedesktop.DBus.Properties.PropertiesChanged";
assert.equal(heard(`${M}/Modem/0: ${P} ('org.freedesktop.ModemManager1.Modem', {'State': <8>, 'SignalQuality': <(uint32 57, true)>}, @as [])`), 300);
assert.equal(heard(`${M}/Modem/12: ${P} ('org.freedesktop.ModemManager1.Modem.Modem3gpp', {'OperatorName': <'Example'>}, @as [])`), 300);
assert.equal(heard(`${M}/Modem/0: org.freedesktop.ModemManager1.Modem.StateChanged (8, 11, uint32 1)`), 300);
assert.equal(heard(`${M}: org.freedesktop.DBus.ObjectManager.InterfacesAdded (objectpath '${M}/Modem/0', {})`), 300);
assert.equal(heard("The name org.freedesktop.ModemManager1 is owned by :1.42"), 300);
// the strength alone comes often and can wait
assert.equal(heard(`${M}/Modem/0: ${P} ('org.freedesktop.ModemManager1.Modem', {'SignalQuality': <(uint32 57, true)>}, @as [])`), 10000);
// nothing the bar shows
assert.equal(heard(`${M}/Bearer/1: ${P} ('org.freedesktop.ModemManager1.Bearer', {'Stats': <{'rx-bytes': <uint64 1>}>}, @as [])`), null);
assert.equal(heard(`${M}/Modem/0: ${P} ('org.freedesktop.ModemManager1.Modem.Signal', {'Lte': <{'rsrp': <-90.0>}>}, @as [])`), null);
assert.equal(heard(`${M}/Modem/0: org.freedesktop.ModemManager1.Modem.Messaging.Added (objectpath '${M}/SMS/3', true)`), null);
assert.equal(heard(`Monitoring signals from all objects owned by org.freedesktop.ModemManager1`), null);
// calls, for the ear sensor: the property says when somebody talks
const phone = { _calls: {} }, says = qml.match(/readonly property bool talking: (.*)/)[1];
const talking = () => new Function("_calls", `return ${says}`)(phone._calls);
const call = (n, was, is) => assert.equal(heard(`${M}/Call/${n}: org.freedesktop.ModemManager1.Call.StateChanged (${was}, ${is}, uint32 0)`, phone), null);
call(3, 0, 3); assert.equal(talking(), false);   // rings here
call(3, 3, 4); assert.equal(talking(), true);    // taken
call(4, 0, 6); call(3, 4, 5); assert.equal(talking(), false); // another one waits, this one is held
call(3, 5, 4); call(4, 6, 7); assert.equal(talking(), true);
call(3, 4, 7); assert.equal(talking(), false);
assert.deepEqual(phone._calls, {});
call(5, 0, 1); assert.equal(talking(), true);    // dialling
console.log("ok:   mobile network events");
