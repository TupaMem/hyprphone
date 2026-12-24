#!/usr/bin/python3
"""Stand-in for a music app: one MPRIS player on the session bus, until killed.
player.py [TITLE [ARTIST [COVER_FILE]]]; every call it gets goes to $FAKE/log."""
import os, sys
import dbus, dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

ROOT, PLAYER, PROPS = "org.mpris.MediaPlayer2", "org.mpris.MediaPlayer2.Player", "org.freedesktop.DBus.Properties"
args = sys.argv[1:] + ["", "", ""]
LENGTH = 214_000_000


class Player(dbus.service.Object):
    status, position = "Playing", 78_000_000

    def log(self, what):
        with open(os.path.join(os.environ.get("FAKE", "/tmp/fake-phone"), "log"), "a") as f:
            f.write(f"player {what}\n")

    def all(self, iface):
        if iface == ROOT:
            return {"Identity": "Fake player", "DesktopEntry": "fake-player", "CanQuit": False, "CanRaise": False,
                    "HasTrackList": False, "SupportedUriSchemes": dbus.Array([], "s"), "SupportedMimeTypes": dbus.Array([], "s")}
        meta = {"mpris:trackid": dbus.ObjectPath("/track/1"), "mpris:length": dbus.Int64(LENGTH),
                "xesam:title": args[0] or "Night drive", "xesam:artist": dbus.Array([args[1] or "Example Band"], "s")}
        if args[2]:
            meta["mpris:artUrl"] = "file://" + args[2]
        return {"PlaybackStatus": self.status, "Metadata": dbus.Dictionary(meta, "sv"), "Position": dbus.Int64(self.position),
                "Rate": 1.0, "MinimumRate": 1.0, "MaximumRate": 1.0, "Volume": 1.0, "LoopStatus": "None", "Shuffle": False,
                "CanGoNext": True, "CanGoPrevious": True, "CanPlay": True, "CanPause": True, "CanSeek": True, "CanControl": True}

    @dbus.service.method(PROPS, "ss", "v")
    def Get(self, iface, name): return self.all(iface)[name]
    @dbus.service.method(PROPS, "s", "a{sv}")
    def GetAll(self, iface): return dbus.Dictionary(self.all(iface), "sv")
    @dbus.service.method(PROPS, "ssv")
    def Set(self, iface, name, value): self.log(f"Set {name} {value}")
    @dbus.service.signal(PROPS, "sa{sv}as")
    def PropertiesChanged(self, iface, changed, gone): pass
    @dbus.service.signal(PLAYER, "x")
    def Seeked(self, position): pass

    def play(self, status):
        self.status = status
        self.log(status)
        self.PropertiesChanged(PLAYER, {"PlaybackStatus": status}, [])
    @dbus.service.method(PLAYER)
    def PlayPause(self): self.play("Paused" if self.status == "Playing" else "Playing")
    @dbus.service.method(PLAYER)
    def Play(self): self.play("Playing")
    @dbus.service.method(PLAYER)
    def Pause(self): self.play("Paused")
    @dbus.service.method(PLAYER)
    def Next(self): self.log("Next")
    @dbus.service.method(PLAYER)
    def Previous(self): self.log("Previous")
    @dbus.service.method(PLAYER, "ox")
    def SetPosition(self, track, position):
        self.position = int(position)
        self.log(f"SetPosition {int(position) // 1_000_000}")
        self.Seeked(position)
    @dbus.service.method(PLAYER, "x")
    def Seek(self, offset): self.SetPosition("/track/1", self.position + int(offset))


DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName(ROOT + ".fake", bus)
player = Player(bus, "/org/mpris/MediaPlayer2")
GLib.MainLoop().run()
