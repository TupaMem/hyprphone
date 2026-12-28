// node tests/mobile_network.js: which lines of "gdbus monitor" make MobileNetwork.qml ask
// ModemManager again, and how soon
const assert = require("assert"), fs = require("fs"), path = require("path");
const qml = fs.readFileSync(path.join(__dirname, "../config/shell/services/MobileNetwork.qml"), "utf8");
const body = qml.match(/function heard\(line: string\): void \{\n([\s\S]*?)\n    \}\n/)[1];
const heard = line => { let ms = null; new Function("root", "line", body)({ soon: t => ms = t }, line); return ms; };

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
console.log("ok:   mobile network events");
