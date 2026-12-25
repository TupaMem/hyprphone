//! touch-shell daemon: reads a multitouch digitizer (evdev) and drives Hyprland.
//!
//! Env: TS_DEVICE (evdev path, default: first multitouch device), TS_SHADE, TS_QUICK, TS_RECENTS,
//! TS_DRAWER, TS_RESCUE (shell commands), TS_SCALE (window pixels per raw touch unit, default 1).
//!
//! The swipe up from the bottom edge on an empty desktop is streamed to the shell over
//! $XDG_RUNTIME_DIR/hyprphone-touch.sock, one line per frame: `pull Y0 Y`, then
//! `release Y V VX` or `cancel` (Y0: where the finger came down, Y: where it is, as fractions
//! of the screen height; V: upward speed in screens per second, VX: speed to the right in
//! widths per second, for the motion to go on at after the lift). On an empty desktop a
//! pull up from anywhere below the top edge counts too, as in Android's launchers. The
//! shell's app drawer follows the finger and decides itself whether it opens; with no
//! shell listening, the swipe from the bottom edge runs TS_DRAWER as before.
//! The other pulls end the same way: `app Y0 Y DX` from the bottom edge (home, recents, the
//! neighbouring app; DX: sideways, fraction of the width), `top X0 Y0 Y` (the shades) and
//! `back SIDE DX Y` (SIDE 0 left, 1 right; DX: inward).
//! `touch-shell --replay FILE` plays recorded touches instead of the touchscreen.
use std::env;
use std::io::{self, Read, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::Command;
use std::thread;
use std::time::{Duration, Instant};

use evdev::{AbsoluteAxisCode, Device, EventType};
use touch_shell::actions::{Action, Commands, Mapper, to_lua};
use touch_shell::gestures::{BOTTOM_EDGE, Gesture, Kind, Recognizer};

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

/// Clients (the shell) that follow the drawer pull. Writes never block: a client that
/// cannot keep up or went away is dropped.
struct PullStream {
    listener: Option<UnixListener>,
    clients: Vec<UnixStream>,
}

impl PullStream {
    fn open() -> Self {
        let listener = env::var("XDG_RUNTIME_DIR").ok().and_then(|dir| {
            let path = PathBuf::from(dir).join("hyprphone-touch.sock");
            let _ = std::fs::remove_file(&path);
            match UnixListener::bind(&path) {
                Ok(l) => l.set_nonblocking(true).ok().map(|_| l),
                Err(e) => {
                    eprintln!("touch-shell: no drawer stream at {}: {e}", path.display());
                    None
                }
            }
        });
        PullStream { listener, clients: Vec::new() }
    }

    fn accept(&mut self) {
        let Some(l) = &self.listener else { return };
        while let Ok((c, _)) = l.accept() {
            if c.set_nonblocking(true).is_ok() {
                self.clients.push(c);
            }
        }
    }

    /// Whether a shell is connected. Clients never write, so a read that returns 0 bytes
    /// means the shell went away (it restarted or crashed): drop it here, before a pull is
    /// promised to nobody.
    fn listening(&mut self) -> bool {
        self.accept();
        let mut byte = [0u8; 64];
        self.clients.retain_mut(|c| loop {
            match c.read(&mut byte) {
                Ok(0) => break false,
                Ok(_) => continue,
                Err(e) if e.kind() == io::ErrorKind::WouldBlock => break true,
                Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                Err(_) => break false,
            }
        });
        !self.clients.is_empty()
    }

    fn send(&mut self, line: &str) {
        let msg = format!("{line}\n");
        self.clients.retain_mut(|c| c.write_all(msg.as_bytes()).is_ok());
    }
}

/// A finger landing on the on-screen keyboard: write its time to hyprphone-kbd.touch, which
/// the shell reads to tell a key tap from a tap outside its panels (a tap on another
/// program's surface ends Hyprland's focus grab). hyprphone-kbd writes the file itself;
/// for squeekboard and Stevia, hyprphone-osk puts the keyboard's top edge, as a fraction of
/// the screen, on the third line of hyprphone-kbd.visible.
fn note_keyboard_touch(y_frac: f64) {
    let Ok(dir) = env::var("XDG_RUNTIME_DIR") else { return };
    let dir = PathBuf::from(dir);
    let Ok(vis) = std::fs::read_to_string(dir.join("hyprphone-kbd.visible")) else { return };
    let mut lines = vis.lines();
    if lines.next() != Some("1") {
        return;
    }
    let top = lines.nth(1).and_then(|l| l.trim().parse::<f64>().ok());
    if top.is_some_and(|t| y_frac >= t) {
        let ms = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0);
        let _ = std::fs::write(dir.join("hyprphone-kbd.touch"), format!("{ms}\n"));
    }
}

/// Per touch session: where the pull up goes, decided on its first frame.
#[derive(Clone, Copy, PartialEq, Debug)]
enum Pull {
    Undecided,
    Window,   // from the bottom edge with a window focused, no shell: the swipe minimises it
    App,      // the shell follows the finger and decides itself: home, shades, Back
    Streamed, // the shell follows the finger and opens the drawer itself
    Unheard,  // from the bottom edge, no shell listening: the swipe runs TS_DRAWER
    Ignored,  // from the middle of the screen over a window, or with no shell: the app's
}

/// Whether the workspace on screen has windows, or None when Hyprland could not be asked.
/// Not the focus: after one of two windows closes nothing is focused, and a scroll in the
/// other one must not pull the drawer.
fn window_on_screen() -> Option<bool> {
    let reply = hypr_request("j/activeworkspace").ok()?;
    let v: serde_json::Value = serde_json::from_str(&reply).ok()?;
    v["windows"].as_u64().map(|n| n > 0)
}

struct Session {
    mapper: Mapper,
    lua: bool,
    stream: PullStream,
    pull: Pull,
    /// Start heights (fraction of the screen) at or below this are the bottom edge.
    bottom_from: f64,
}

impl Session {
    fn react(&mut self, gestures: Vec<Gesture>) {
        // the lift ends the pull; the swipe that may follow in the same batch still sees it
        let lifted = gestures.iter().any(|g| g.kind == Kind::BottomPullEnd);
        for g in gestures {
            self.react_one(g);
        }
        if lifted {
            self.pull = Pull::Undecided;
        }
    }

    fn decide(&mut self, from_y: f64) {
        let bottom = from_y >= self.bottom_from;
        let t0 = Instant::now();
        let focus = window_on_screen();
        let took = t0.elapsed().as_millis();
        let listening = self.stream.listening();
        // The bottom edge is for home only; the drawer is pulled from above it.
        self.pull = match (focus, bottom) {
            // home is the shell's: it may have a panel to close and no window at all
            (_, true) if listening => Pull::App,
            (Some(true), true) => Pull::Window,
            (Some(true), false) => Pull::Ignored,
            (_, true) => Pull::Unheard,
            _ if listening => Pull::Streamed,
            (_, false) => Pull::Ignored,
        };
        // one line per pull, so `journalctl --user -u hyprphone-touch` shows which way it went
        eprintln!(
            "touch-shell: pull from the {} ({:.2} of the height): {:?} (window on screen: {}, {took} ms; shell listening: {listening})",
            if bottom { "bottom edge" } else { "middle" },
            from_y,
            self.pull,
            match focus { Some(f) => f.to_string(), None => "unknown, Hyprland not answering".into() },
        );
    }

    fn react_one(&mut self, g: Gesture) {
        match g.kind {
            Kind::BottomPull => {
                if self.pull == Pull::Undecided {
                    self.decide(g.dx);
                }
                if self.pull == Pull::Streamed {
                    self.stream.send(&format!("pull {:.4} {:.4}", g.dx, g.dy));
                } else if self.pull == Pull::App {
                    self.stream.send(&format!("app {:.4} {:.4} {:.4}", g.dx, g.dy, g.side));
                }
                return;
            }
            Kind::TopPull | Kind::BackPull => {
                if self.pull == Pull::Undecided {
                    self.pull = if self.stream.listening() { Pull::App } else { Pull::Ignored };
                }
                if self.pull == Pull::App {
                    let line = if g.kind == Kind::TopPull {
                        format!("top {:.4} {:.4} {:.4}", g.side, g.dx, g.dy)
                    } else {
                        format!("back {:.0} {:.4} {:.4}", g.side, g.dx, g.dy)
                    };
                    self.stream.send(&line);
                }
                return;
            }
            Kind::BottomPullEnd => {
                if matches!(self.pull, Pull::Streamed | Pull::App) {
                    self.stream.send(&format!("release {:.4} {:.3} {:.3}", g.dy, g.dx, g.side));
                    eprintln!("touch-shell: released at {:.2} of the height, {:.2} screens/s up", g.dy, g.dx);
                }
                return;
            }
            Kind::BottomPullCancel => {
                if matches!(self.pull, Pull::Streamed | Pull::App) {
                    self.stream.send("cancel");
                }
                self.pull = Pull::Undecided;
                return;
            }
            // the shell already followed the finger and decided
            Kind::EdgeUpBottom | Kind::EdgeHoldBottom | Kind::EdgeDownTop | Kind::AnchorNext | Kind::AnchorPrev if matches!(self.pull, Pull::Streamed | Pull::App) => return,
            _ => {}
        }
        // the focus query is an IPC round trip: only the bottom edge needs it
        let focused = g.kind == Kind::EdgeUpBottom
            && match self.pull {
                Pull::Window => true,
                Pull::Unheard | Pull::Ignored => false,
                _ => has_window(),
            };
        for action in self.mapper.map(&g, focused) {
            execute(&action, self.lua);
        }
    }
}

/// `touch-shell --replay FILE`: feed the recognizer from a script instead of the
/// touchscreen, with everything else as in normal use (Hyprland, the shell's stream).
/// Lines: `size W H` (first), `down ID X Y`, `move ID X Y`, `up ID`, `sleep MS`, `# ...`,
/// and `drag ID X Y MS`: from where the finger is to X Y in MS, at 120 events a second.
fn replay(path: &str, session_for: impl FnOnce(f64, f64) -> Session) -> io::Result<()> {
    let text = std::fs::read_to_string(path)?;
    let mut lines = text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#'));
    let size: Vec<f64> = lines
        .next()
        .and_then(|l| l.strip_prefix("size "))
        .map(|l| l.split_whitespace().filter_map(|v| v.parse().ok()).collect())
        .unwrap_or_default();
    let [w, h] = size[..] else { return Err(io::Error::other("replay: first line must be `size W H`")) };
    let mut rec = Recognizer::new(w, h);
    let mut session = session_for(w, h);
    let start = Instant::now();
    // the shell looks for the socket once a second; give it time to find this one
    while !session.stream.listening() && start.elapsed() < Duration::from_millis(2500) {
        thread::sleep(Duration::from_millis(20));
    }
    let mut at = [(0.0, 0.0); SLOTS];
    for line in lines {
        let p: Vec<&str> = line.split_whitespace().collect();
        let num = |i: usize| p.get(i).and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0);
        let now = || start.elapsed().as_secs_f64();
        let t = now();
        let id = (num(1) as usize).min(SLOTS - 1);
        if matches!(p[0], "down" | "move") {
            at[id] = (num(2), num(3));
        }
        let gestures = match p[0] {
            "drag" => {
                let (from, to, ms) = (at[id], (num(2), num(3)), num(4));
                let n = (ms / 1000.0 * 120.0).ceil().max(1.0);
                for i in 1..=n as u32 {
                    let f = f64::from(i) / n;
                    let left = t + ms / 1000.0 * f - now();
                    thread::sleep(Duration::from_secs_f64(left.max(0.0)));
                    let g = rec.motion(id, from.0 + (to.0 - from.0) * f, from.1 + (to.1 - from.1) * f, now());
                    session.react(g);
                }
                at[id] = to;
                Vec::new()
            }
            "down" => {
                note_keyboard_touch(num(3) / h);
                rec.down(num(1) as usize, num(2), num(3), t)
            }
            "move" => rec.motion(num(1) as usize, num(2), num(3), t),
            "up" => rec.up(num(1) as usize, t),
            "sleep" => {
                thread::sleep(Duration::from_millis(num(1) as u64));
                Vec::new()
            }
            other => return Err(io::Error::other(format!("replay: unknown line `{other}`"))),
        };
        session.react(gestures);
    }
    Ok(())
}

fn commands_from_env() -> Commands {
    let var = |k: &str| env::var(k).ok().filter(|s| !s.is_empty());
    Commands { shade: var("TS_SHADE"), quick: var("TS_QUICK"), recents: var("TS_RECENTS"), drawer: var("TS_DRAWER"), rescue: var("TS_RESCUE") }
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

fn session(w: f64, h: f64, scale: f64, lua: bool) -> Session {
    let s = w.min(h);
    Session {
        mapper: Mapper::new(commands_from_env(), scale),
        lua,
        stream: PullStream::open(),
        pull: Pull::Undecided,
        bottom_from: 1.0 - BOTTOM_EDGE * s / h,
    }
}

fn main() -> io::Result<()> {
    let scale = env::var("TS_SCALE").ok().and_then(|s| s.parse().ok()).unwrap_or(1.0);
    let args: Vec<String> = env::args().collect();
    if args.get(1).map(String::as_str) == Some("--replay") {
        let path = args.get(2).ok_or_else(|| io::Error::other("usage: touch-shell --replay FILE"))?;
        let lua = uses_lua();
        return replay(path, |w, h| session(w, h, scale, lua));
    }
    let mut dev = open_touchscreen()?;
    let w = axis_range(&dev, AbsoluteAxisCode::ABS_MT_POSITION_X)?;
    let h = axis_range(&dev, AbsoluteAxisCode::ABS_MT_POSITION_Y)?;
    eprintln!("touch-shell: {} ({w} x {h})", dev.name().unwrap_or("unnamed"));

    let mut rec = Recognizer::new(w, h);
    let lua = uses_lua();
    eprintln!("touch-shell: Hyprland dispatch syntax: {}", if lua { "lua" } else { "hyprlang" });
    let start = Instant::now();
    let mut slots: Vec<Slot> = (0..SLOTS).map(|_| Slot::new()).collect();
    let mut cur = 0usize;
    let mut session = session(w, h, scale, lua);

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
                                note_keyboard_touch(f64::from(pos.1) / h);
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
                        if gestures.is_empty() {
                            continue;
                        }
                        session.react(gestures);
                    }
                }
                _ => {}
            }
        }
    }
}
