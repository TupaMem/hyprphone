#!/usr/bin/python3
"""Stand-in for UPower: one phone battery on the session bus, until killed.
battery.py [PERCENT [charging]]; the shell sees it with DBUS_SYSTEM_BUS_ADDRESS set to the
session bus."""
import sys
import dbus, dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

UP, DEV, PROPS = "org.freedesktop.UPower", "org.freedesktop.UPower.Device", "org.freedesktop.DBus.Properties"
percent = float(sys.argv[1]) if len(sys.argv) > 1 else 64.0
charging = "charging" in sys.argv[2:]
FULL = 23.4


class Thing(dbus.service.Object):
    def __init__(self, bus, path, values):
        super().__init__(bus, path)
        self.values = values
    @dbus.service.method(PROPS, "ss", "v")
    def Get(self, iface, name): return self.values[name]
    @dbus.service.method(PROPS, "s", "a{sv}")
    def GetAll(self, iface): return dbus.Dictionary(self.values, "sv")
    @dbus.service.signal(PROPS, "sa{sv}as")
    def PropertiesChanged(self, iface, changed, gone): pass


class UPower(Thing):
    @dbus.service.method(UP, "", "ao")
    def EnumerateDevices(self): return [dbus.ObjectPath(BATTERY)]
    @dbus.service.method(UP, "", "o")
    def GetDisplayDevice(self): return dbus.ObjectPath(BATTERY)
    @dbus.service.signal(UP, "o")
    def DeviceAdded(self, path): pass
    @dbus.service.signal(UP, "o")
    def DeviceRemoved(self, path): pass


BATTERY = "/org/freedesktop/UPower/devices/battery_phone"
DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName(UP, bus)
rate = 27.0 if charging else 1.4
energy = FULL * percent / 100
top = UPower(bus, "/org/freedesktop/UPower", {"OnBattery": not charging, "DaemonVersion": "fake"})
battery = Thing(bus, BATTERY, {
    "Type": dbus.UInt32(2), "PowerSupply": True, "IsPresent": True, "NativePath": "battery", "Model": "Phone",
    "Percentage": percent, "State": dbus.UInt32(1 if charging else 2), "Energy": energy, "EnergyFull": FULL,
    "EnergyRate": rate, "Capacity": 96.0, "IconName": "",
    "TimeToEmpty": dbus.Int64(0 if charging else energy / rate * 3600),
    "TimeToFull": dbus.Int64((FULL - energy) / rate * 3600 if charging else 0)})
GLib.MainLoop().run()
