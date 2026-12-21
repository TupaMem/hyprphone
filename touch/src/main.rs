//! touch-shell daemon: reads a multitouch digitizer (evdev) and drives Hyprland.
//!
//! Env: TS_DEVICE (evdev path, default: first multitouch device), TS_SHADE, TS_RECENTS,
//! TS_DRAWER, TS_RESCUE (shell commands), TS_SCALE (window pixels per raw touch unit, default 1).
use std::env;
use std::io::{self, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::PathBuf;
use std::process::Command;
use std::thread;
use std::time::Instant;

use evdev::{AbsoluteAxisCode, Device, EventType};
use touch_shell::actions::{Action, Commands, Mapper, to_lua};
use touch_shell::gestures::{Gesture, Kind, Recognizer};

const SLOTS: usize = 10;

/// One multitouch slot (protocol B). `sent` is the position last given to the recognizer.
struct Slot {
    tracking: i32, // tracking id, -1 when lifted
    x: i32,
    y: i32,
    sent: Option<(i32, i32)>,
}

impl Slot {
    fn new() -> Self {
        Slot { tracking: -1, x: 0, y: 0, sent: None }
    }
}

fn socket_path() -> io::Result<PathBuf> {
    let runtime = env::var("XDG_RUNTIME_DIR").map_err(|_| io::Error::other("XDG_RUNTIME_DIR is not set"))?;
    let sig = env::var("HYPRLAND_INSTANCE_SIGNATURE")
        .map_err(|_| io::Error::other("HYPRLAND_INSTANCE_SIGNATURE is not set: run inside a Hyprland session"))?;
    Ok(PathBuf::from(runtime).join("hypr").join(sig).join(".socket.sock"))
}

/// One request to the Hyprland IPC socket; the reply is read until the server closes it.
fn hypr_request(req: &str) -> io::Result<String> {
    let mut sock = UnixStream::connect(socket_path()?)?;
    sock.write_all(req.as_bytes())?;
    let mut reply = String::new();
    sock.read_to_string(&mut reply)?;
    Ok(reply)
}

/// Whether a window has focus: `j/activewindow` reports address 0x0 (or nothing) when none does.
fn has_window() -> bool {
    hypr_request("j/activewindow")
        .ok()
        .and_then(|s| serde_json::from_str::<serde_json::Value>(&s).ok())
        .and_then(|v| v["address"].as_str().map(|a| a != "0x0" && !a.is_empty()))
        .unwrap_or(false)
}

/// Hyprland 0.55+ with a Lua config takes dispatchers in Lua syntax only.
fn uses_lua() -> bool {
    hypr_request("j/status")
        .ok()
        .and_then(|s| serde_json::from_str::<serde_json::Value>(&s).ok())
        .is_some_and(|v| v["configProvider"] == "lua")
}

fn execute(action: &Action, lua: bool) {
    match action {
        Action::Dispatch(cmd) => match hypr_request(&format!("dispatch {}", if lua { to_lua(cmd) } else { cmd.clone() })) {
            Ok(reply) if reply.trim() == "ok" => {}
            Ok(reply) => eprintln!("dispatch {cmd}: {}", reply.trim()),
            Err(e) => eprintln!("dispatch {cmd}: {e}"),
        },
        Action::Spawn(cmd) => match Command::new("sh").args(["-c", cmd]).spawn() {
            // wait on a thread so finished children are reaped, not left as zombies
            Ok(mut child) => {
                thread::spawn(move || child.wait());
            }
            Err(e) => eprintln!("spawn {cmd}: {e}"),
        },
    }
}

fn react(mapper: &mut Mapper, gestures: Vec<Gesture>, lua: bool) {
    for g in gestures {
        // the focus query is an IPC round trip: only the bottom edge needs it
        let focused = g.kind == Kind::EdgeUpBottom && has_window();
        for action in mapper.map(&g, focused) {
            execute(&action, lua);
        }
    }
}

fn commands_from_env() -> Commands {
    let var = |k: &str| env::var(k).ok().filter(|s| !s.is_empty());
    Commands { shade: var("TS_SHADE"), recents: var("TS_RECENTS"), drawer: var("TS_DRAWER"), rescue: var("TS_RESCUE") }
}

fn open_touchscreen() -> io::Result<Device> {
    if let Ok(path) = env::var("TS_DEVICE") {
        return Device::open(path);
    }
    evdev::enumerate()
        .map(|(_, dev)| dev)
        .find(|dev| {
            dev.supported_absolute_axes()
                .is_some_and(|axes| axes.contains(AbsoluteAxisCode::ABS_MT_POSITION_X))
        })
        .ok_or_else(|| {
            // evdev::enumerate skips devices it may not open, so a missing permission looks
            // like no device at all
            let readable = std::fs::read_dir("/dev/input").map(|d| d.flatten().any(|e| std::fs::File::open(e.path()).is_ok())).unwrap_or(false);
            io::Error::other(if readable {
                "no multitouch device found; set TS_DEVICE"
            } else {
                "cannot open /dev/input/event*: add your user to the input group (sudo usermod -aG input $USER) and reboot"
            })
        })
}

/// Size of one absolute axis in raw device units (the recognizer works in these).
fn axis_range(dev: &Device, axis: AbsoluteAxisCode) -> io::Result<f64> {
    dev.get_absinfo()?
        .find(|(a, _)| *a == axis)
        .map(|(_, info)| f64::from(info.maximum() - info.minimum()))
        .ok_or_else(|| io::Error::other(format!("device has no axis {axis:?}")))
}

fn main() -> io::Result<()> {
    let mut dev = open_touchscreen()?;
    let w = axis_range(&dev, AbsoluteAxisCode::ABS_MT_POSITION_X)?;
    let h = axis_range(&dev, AbsoluteAxisCode::ABS_MT_POSITION_Y)?;
    eprintln!("touch-shell: {} ({w} x {h})", dev.name().unwrap_or("unnamed"));

    let mut rec = Recognizer::new(w, h);
    let scale = env::var("TS_SCALE").ok().and_then(|s| s.parse().ok()).unwrap_or(1.0);
    let mut mapper = Mapper::new(commands_from_env(), scale);
    let lua = uses_lua();
    eprintln!("touch-shell: Hyprland dispatch syntax: {}", if lua { "lua" } else { "hyprlang" });
    let start = Instant::now();
    let mut slots: Vec<Slot> = (0..SLOTS).map(|_| Slot::new()).collect();
    let mut cur = 0usize;

    loop {
        for ev in dev.fetch_events()? {
            match ev.event_type() {
                EventType::ABSOLUTE => {
                    let slot = &mut slots[cur];
                    match AbsoluteAxisCode(ev.code()) {
                        AbsoluteAxisCode::ABS_MT_SLOT => cur = (ev.value().max(0) as usize).min(SLOTS - 1),
                        AbsoluteAxisCode::ABS_MT_TRACKING_ID => slot.tracking = ev.value(),
                        AbsoluteAxisCode::ABS_MT_POSITION_X => slot.x = ev.value(),
                        AbsoluteAxisCode::ABS_MT_POSITION_Y => slot.y = ev.value(),
                        _ => {}
                    }
                }
                EventType::SYNCHRONIZATION => {
                    // one frame is complete: turn slot changes into recognizer events
                    let t = start.elapsed().as_secs_f64();
                    for (id, s) in slots.iter_mut().enumerate() {
                        let pos = (s.x, s.y);
                        let gestures = match (s.sent, s.tracking >= 0) {
                            (None, true) => {
                                s.sent = Some(pos);
                                rec.down(id, f64::from(pos.0), f64::from(pos.1), t)
                            }
                            (Some(prev), true) if prev != pos => {
                                s.sent = Some(pos);
                                rec.motion(id, f64::from(pos.0), f64::from(pos.1), t)
                            }
                            (Some(_), false) => {
                                s.sent = None;
                                rec.up(id, t)
                            }
                            _ => Vec::new(),
                        };
                        react(&mut mapper, gestures, lua);
                    }
                }
                _ => {}
            }
        }
    }
}
