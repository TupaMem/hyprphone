//! hyprphone-screen: turns the phone's screen off and on with the power key, and takes a
//! screenshot with power + volume down.
//!
//! Off is backlight 0 with the touchscreen taken away from everyone else, and Hyprland keeps
//! running. touch-shell holds the touchscreen itself, so it is asked over its socket to
//! pass nothing on; when it is not there, this takes the touchscreen directly. It is not DPMS off on purpose: on the OnePlus 13 the panel did not come back
//! after DPMS and the phone reset itself (2026-12-18, EidolonProject eidolon-ui.c).
//!
//! A program of its own, reading the power key itself, so the screen comes back whatever
//! happens to Quickshell or Hyprland. If it dies, the touchscreen is free again at once
//! (the kernel drops the grab) and the restarted program lights a dark screen.
//!
//! Plugging in a cable lights a dark screen for a moment, as on Android; a touch keeps it.
//!
//! The shell's automatic brightness goes through here too (`level`), so that it never lights a
//! dark screen, and so does the ear at the phone in a call (`near`, `far`): dark, with no touch,
//! but not turned off, so the phone does not lock.
//!
//! Env: HYPRPHONE_POWER_HOLD (seconds until the power menu, default 2.5), TS_DEVICE (the
//! touchscreen), HYPRPHONE_BACKLIGHT_DIR and HYPRPHONE_POWER_SUPPLY_DIR (default
//! /sys/class/backlight and /sys/class/power_supply, for tests).
use std::env;
use std::fs;
use std::io::{self, BufRead, BufReader, Read, Write};
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd, RawFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::Command;
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::{Duration, Instant};

use evdev::{Device, EventType, KeyCode};
use touch_shell::haptics::Haptics;
use touch_shell::hypr;
use touch_shell::input::{open_side_keys, open_touchscreen};
use touch_shell::screen::{Act, Backlight, Levels, PowerKey, Ramp, VolumeDown, powered};

/// How often to look again: for a power key that is not there (yet), and for the last finger
/// to leave a screen that has just gone dark.
const KEY_RESCAN: Duration = Duration::from_secs(3);
const LIFT_POLL: Duration = Duration::from_millis(50);
/// touch-shell answers within a frame; without an answer the touchscreen is taken directly.
const ASK_TIMEOUT: Duration = Duration::from_millis(200);

/// How long a screen lit by a cable stays on when nobody touches it.
const GLANCE: Duration = Duration::from_secs(10);

static QUIT: AtomicBool = AtomicBool::new(false);

extern "C" fn on_signal(_: libc::c_int) {
    QUIT.store(true, Ordering::SeqCst);
}

fn runtime_file(name: &str) -> PathBuf {
    let dir = env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| format!("/run/user/{}", unsafe { libc::getuid() }));
    PathBuf::from(dir).join(name)
}

/// The touchscreen while the screen is off.
enum Touch {
    Free,
    /// A finger was down when the screen went dark. Taking the device now would hide the
    /// release from Hyprland, which would keep that touch forever; so wait for it.
    Wait(Device),
    /// Held only so the grab lasts.
    Taken(#[allow(dead_code)] Device),
    /// touch-shell passes nothing on while this connection is open.
    Asked(UnixStream),
}

/// Asks touch-shell to keep all touches to itself. None: it is not running, or it does not
/// hold the touchscreen (then it can be taken directly).
fn ask_touch_shell() -> Option<UnixStream> {
    let sock = UnixStream::connect(touch_shell::stream::path()).ok()?;
    sock.set_read_timeout(Some(ASK_TIMEOUT)).ok()?;
    (&sock).write_all(b"hold\n").ok()?;
    // it greets first, and may be sending gestures too
    for line in BufReader::new(&sock).lines().take(20) {
        match line.ok()?.as_str() {
            "held" => {
                sock.set_nonblocking(true).ok()?;
                return Some(sock);
            }
            "watching" => return None,
            _ => {}
        }
    }
    None
}

/// How a touch is noticed while a cable's light is on: from touch-shell, which holds the
/// touchscreen alone, else from the touchscreen itself.
enum Glance {
    Told(UnixStream),
    Device(Device),
}

impl Glance {
    fn start() -> io::Result<Self> {
        if let Some(sock) = watch_touch_shell() {
            return Ok(Glance::Told(sock));
        }
        let dev = open_touchscreen()?;
        dev.set_nonblocking(true)?;
        Ok(Glance::Device(dev))
    }

    fn fd(&self) -> RawFd {
        match self {
            Glance::Told(s) => s.as_raw_fd(),
            Glance::Device(d) => d.as_raw_fd(),
        }
    }
}

fn watch_touch_shell() -> Option<UnixStream> {
    let sock = UnixStream::connect(touch_shell::stream::path()).ok()?;
    sock.set_read_timeout(Some(ASK_TIMEOUT)).ok()?;
    let mut hello = [0u8; 12];
    (&sock).read_exact(&mut hello).ok()?;
    if &hello != b"hello owner\n" {
        return None;
    }
    (&sock).write_all(b"touches\n").ok()?;
    Some(sock)
}

/// Whether the other end closed (touch-shell died: the touchscreen is free again).
fn hung_up(mut sock: &UnixStream) -> bool {
    let mut buf = [0u8; 256];
    loop {
        match sock.read(&mut buf) {
            Ok(0) => return true,
            Ok(_) => {}
            Err(e) => return e.kind() != io::ErrorKind::WouldBlock,
        }
    }
}

fn finger_down(dev: &Device) -> bool {
    dev.get_key_state().is_ok_and(|k| k.contains(KeyCode::BTN_TOUCH))
}

struct Screen {
    on: bool,
    backlight: Backlight,
    /// The levels from before `dim`, while dimmed.
    dimmed: Option<Levels>,
    ramp: Option<Ramp>,
    /// Dark because of an ear at the phone: the levels from before.
    ear: Option<Levels>,
    touch: Touch,
    key: PowerKey,
    volume: VolumeDown,
    /// Presses of volume down that wait to hear whether they are half of a screenshot.
    asking: Vec<UnixStream>,
    keys: Vec<Device>,
    supply: PathBuf,
    powered: bool,
    /// Lit by a cable: dark again at this time, unless the touchscreen speaks first.
    glance: Option<(Instant, Glance)>,
}

impl Screen {
    fn act(&mut self, act: Act) {
        // whoever asks for something now has the screen
        self.glance = None;
        match act {
            Act::Off if self.on => match {
                veil("cover");
                let levels = self.settled();
                self.backlight.off(levels)
            } {
                Ok(()) => {
                    self.on = false;
                    self.block_touch();
                    eprintln!("hyprphone-screen: off");
                    redraw();
                }
                Err(e) => {
                    veil("uncover");
                    eprintln!("hyprphone-screen: cannot turn the screen off: {e}");
                }
            },
            Act::On if !self.on => {
                if let Err(e) = match self.ear.take() {
                    Some(was) => self.backlight.restore(&was),
                    None => self.backlight.on(),
                } {
                    eprintln!("hyprphone-screen: backlight: {e}");
                }
                veil("uncover");
                self.touch = Touch::Free; // closing the device gives it back
                self.on = true;
                eprintln!("hyprphone-screen: on");
                redraw();
            }
            Act::Menu => power_script("menu"),
            Act::Screenshot => {
                self.volume.spend();
                eprintln!("hyprphone-screen: screenshot");
                power_script("screenshot");
                // opened each time: it is held only as long as it is needed
                thread::spawn(|| {
                    let mut haptics = Haptics::open();
                    haptics.tick();
                    thread::sleep(Duration::from_millis(100)); // closing the device stops it
                });
            }
            Act::Off | Act::On => {}
        }
    }

    /// The levels the screen has once it is neither dimmed nor on its way to another one.
    fn settled(&mut self) -> Option<Levels> {
        let ramp = self.ramp.take().map(|r| r.target()).filter(|l| !l.is_empty());
        self.dimmed.take().or(ramp)
    }

    /// An ear at the phone in a call, and away from it again. A screen that the user has
    /// turned off, or on, meanwhile stays as it is.
    fn near(&mut self) {
        if !self.on {
            return;
        }
        self.glance = None;
        veil("cover");
        let levels = self.settled();
        match self.backlight.cover(levels) {
            Ok(was) => {
                self.ear = Some(was);
                self.on = false;
                self.block_touch();
                eprintln!("hyprphone-screen: covered");
                redraw();
            }
            Err(e) => {
                veil("uncover");
                eprintln!("hyprphone-screen: cannot cover the screen: {e}");
            }
        }
    }

    /// The brightness for the light around, as a part of the whole. Not on a dark screen.
    fn level(&mut self, part: f64) {
        let to = self.backlight.part(part);
        if self.dimmed.is_some() {
            self.dimmed = Some(to);
        } else if self.on {
            self.ramp = Some(Ramp::new(&self.backlight, to, Instant::now()));
        }
    }

    fn undim(&mut self) {
        if let Some(was) = self.dimmed.take()
            && let Err(e) = self.backlight.restore(&was)
        {
            eprintln!("hyprphone-screen: backlight: {e}");
        }
    }

    /// Through touch-shell, else directly.
    fn block_touch(&mut self) {
        self.touch = match ask_touch_shell() {
            Some(sock) => Touch::Asked(sock),
            None => match open_touchscreen() {
                Ok(dev) => Touch::Wait(dev),
                Err(e) => {
                    eprintln!("hyprphone-screen: touch stays on: {e}");
                    Touch::Free
                }
            },
        };
        self.take_touch();
    }

    fn take_touch(&mut self) {
        if matches!(&self.touch, Touch::Asked(sock) if hung_up(sock)) {
            self.touch = Touch::Free;
            self.block_touch();
            return;
        }
        self.touch = match std::mem::replace(&mut self.touch, Touch::Free) {
            Touch::Wait(dev) if finger_down(&dev) => Touch::Wait(dev),
            Touch::Wait(mut dev) => match dev.grab() {
                Ok(()) => Touch::Taken(dev),
                Err(e) => {
                    eprintln!("hyprphone-screen: touch stays on: {e}");
                    Touch::Free
                }
            },
            other => other,
        };
    }

    /// Something changed in the kernel: was a cable just plugged into a dark phone?
    fn supply_changed(&mut self) {
        let was = std::mem::replace(&mut self.powered, powered(&self.supply));
        if was || !self.powered || self.on {
            return;
        }
        self.act(Act::On);
        match Glance::start() {
            Ok(g) => self.glance = Some((Instant::now() + GLANCE, g)),
            Err(e) => eprintln!("hyprphone-screen: stays on: {e}"),
        }
    }

    fn control(&mut self, cmd: &str) -> String {
        match cmd.trim() {
            "on" => self.act(Act::On),
            "off" => self.act(Act::Off),
            "dim" => {
                if self.on && self.dimmed.is_none() {
                    let going = self.settled();
                    let was = self.backlight.dim();
                    self.dimmed = Some(going.unwrap_or(was));
                }
            }
            "undim" => self.undim(),
            "toggle" => self.act(if self.on { Act::Off } else { Act::On }),
            "near" => self.near(),
            "far" if self.ear.is_some() => self.act(Act::On),
            "far" | "status" => {}
            other if other.starts_with("level ") => match other[6..].trim().parse::<f64>() {
                Ok(part) if (0.0..=1.0).contains(&part) => self.level(part),
                _ => return format!("unknown level: {other}\n"),
            },
            other => return format!("unknown command: {other}\n"),
        }
        let touch = match self.touch {
            Touch::Free => "touch free",
            Touch::Wait(_) => "touch waits for a finger to lift",
            Touch::Taken(_) | Touch::Asked(_) => "touch off",
        };
        let key = if self.has_power_key() { "power key ok" } else { "no power key" };
        format!("{}, {touch}, {key}\n", if self.on { "on" } else { "off" })
    }

    fn has_power_key(&self) -> bool {
        self.keys.iter().any(|k| k.supported_keys().is_some_and(|k| k.contains(KeyCode::KEY_POWER)))
    }

    /// The keys' events; a device that fails is dropped (it is looked for again).
    fn read_key(&mut self, i: usize) {
        let events: io::Result<Vec<(KeyCode, bool)>> = self.keys[i].fetch_events().map(|evs| {
            evs.filter(|e| e.event_type() == EventType::KEY && e.value() != 2).map(|e| (KeyCode(e.code()), e.value() == 1)).collect()
        });
        let events = match events {
            Ok(evs) => evs,
            Err(e) => {
                eprintln!("hyprphone-screen: keys: {e}");
                self.keys.remove(i);
                return;
            }
        };
        for (key, down) in events {
            let now = Instant::now();
            let act = match (key, down) {
                (KeyCode::KEY_POWER, true) => {
                    self.glance = None;
                    let act = self.key.down(self.on, now);
                    if self.volume.joins(now) { self.key.chord().or(act) } else { act }
                }
                (KeyCode::KEY_POWER, false) => self.key.up(self.on, now),
                (KeyCode::KEY_VOLUMEDOWN, true) => {
                    self.volume.down(now);
                    self.key.chord()
                }
                (KeyCode::KEY_VOLUMEDOWN, false) => {
                    self.volume.up(now);
                    None
                }
                _ => None,
            };
            if let Some(act) = act {
                self.act(act);
            }
        }
    }

    /// Tells the waiting presses of volume down whether to go on.
    fn answer(&mut self) {
        if self.asking.is_empty() {
            return;
        }
        if let Some(go) = self.volume.answer(Instant::now()) {
            for mut sock in self.asking.drain(..) {
                let _ = sock.write_all(if go { b"go\n" } else { b"skip\n" });
            }
        }
    }

    fn find_keys(&mut self) {
        self.keys = open_side_keys();
        for dev in &self.keys {
            eprintln!("hyprphone-screen: keys on {}", dev.name().unwrap_or("unnamed"));
        }
    }

    fn timeout(&self) -> Option<Duration> {
        let hold = self.key.deadline().map(|d| d.saturating_duration_since(Instant::now()));
        let lift = matches!(self.touch, Touch::Wait(_)).then_some(LIFT_POLL);
        let scan = (!self.has_power_key()).then_some(KEY_RESCAN);
        let chord = if self.asking.is_empty() { None } else { self.volume.deadline().map(|d| d.saturating_duration_since(Instant::now())) };
        let glance = self.glance.as_ref().map(|(t, _)| t.saturating_duration_since(Instant::now()));
        let ramp = self.ramp.as_ref().map(|r| r.deadline().saturating_duration_since(Instant::now()));
        [hold, lift, scan, glance, chord, ramp].into_iter().flatten().min()
    }
}

/// One new frame after the change: a command-mode panel may take a new brightness only with
/// the next frame, and the display driver restores its colour settings (SPR) with one too.
/// On a thread: the power key does not wait for Hyprland.
fn redraw() {
    thread::spawn(|| {
        if let Err(e) = hypr::redraw() {
            eprintln!("hyprphone-screen: redraw: {e}");
        }
    });
}

/// The shell's black cover for the last part of the fade. Without the shell the
/// backlight fades alone. On a thread: the power key does not wait for it.
fn veil(what: &'static str) {
    thread::spawn(move || Command::new("quickshell").args(["-c", "nandoroid", "ipc", "call", "veil", what]).output());
}

/// The menu and the screenshot are scripts/hyprphone-power.sh's, which knows what to do
/// without the shell.
fn power_script(what: &str) {
    let cmd = format!("{}/.local/bin/hyprphone-power", env::var("HOME").unwrap_or_default());
    match Command::new(&cmd).arg(what).spawn() {
        Ok(mut child) => {
            thread::spawn(move || child.wait());
        }
        Err(e) => eprintln!("hyprphone-screen: {cmd}: {e}"),
    }
}

fn poll(fds: &[RawFd], timeout: Option<Duration>) -> Vec<bool> {
    let mut p: Vec<libc::pollfd> = fds.iter().map(|&fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 }).collect();
    // rounded up, so a deadline has passed when poll returns
    let ms = timeout.map_or(-1, |t| t.as_millis() as i32 + 1);
    let n = unsafe { libc::poll(p.as_mut_ptr(), p.len() as libc::nfds_t, ms) };
    p.iter().map(|f| n > 0 && f.revents != 0).collect()
}

/// The kernel's uevents, so that nothing has to look for a cable again and again.
fn uevents() -> io::Result<OwnedFd> {
    let fd = unsafe { libc::socket(libc::AF_NETLINK, libc::SOCK_DGRAM | libc::SOCK_NONBLOCK | libc::SOCK_CLOEXEC, libc::NETLINK_KOBJECT_UEVENT) };
    if fd < 0 {
        return Err(io::Error::last_os_error());
    }
    let fd = unsafe { OwnedFd::from_raw_fd(fd) };
    let mut addr: libc::sockaddr_nl = unsafe { std::mem::zeroed() };
    addr.nl_family = libc::AF_NETLINK as libc::sa_family_t;
    addr.nl_groups = 1;
    let len = std::mem::size_of::<libc::sockaddr_nl>() as libc::socklen_t;
    if unsafe { libc::bind(fd.as_raw_fd(), (&raw const addr).cast(), len) } != 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(fd)
}

fn ctl(cmd: &str) -> i32 {
    let Ok(mut s) = UnixStream::connect(runtime_file("hyprphone-screen.sock")) else {
        eprintln!("hyprphone-screen is not running");
        return 1;
    };
    let _ = s.set_read_timeout(Some(Duration::from_secs(2)));
    let _ = s.write_all(format!("{cmd}\n").as_bytes());
    let mut out = String::new();
    let _ = s.read_to_string(&mut out);
    print!("{out}");
    if out.is_empty() || out.starts_with("unknown") { 2 } else { 0 }
}

fn serve(listener: &UnixListener, screen: &mut Screen) {
    while let Ok((stream, _)) = listener.accept() {
        let _ = stream.set_nonblocking(false);
        let _ = stream.set_read_timeout(Some(Duration::from_millis(300)));
        let mut line = String::new();
        if BufReader::new(&stream).read_line(&mut line).is_ok() {
            // it is answered later, see Screen::answer
            if line.trim() == "volume-down" {
                screen.asking.push(stream);
                continue;
            }
            let reply = screen.control(&line);
            let _ = (&stream).write_all(reply.as_bytes());
        }
    }
}

fn main() -> io::Result<()> {
    let backlight = Backlight::new(
        env::var("HYPRPHONE_BACKLIGHT_DIR").unwrap_or_else(|_| "/sys/class/backlight".into()).into(),
        runtime_file("hyprphone-screen.level"),
    );
    match env::args().nth(1).as_deref() {
        None => {}
        // for the service's ExecStopPost: whatever happened, do not leave the screen dark
        Some("light") => return if backlight.is_dark() { backlight.on() } else { Ok(()) },
        Some(cmd @ ("on" | "off" | "toggle" | "status" | "dim" | "undim" | "volume-down" | "near" | "far")) => std::process::exit(ctl(cmd)),
        Some("level") => std::process::exit(ctl(&format!("level {}", env::args().nth(2).unwrap_or_default()))),
        Some(_) => {
            println!("usage: hyprphone-screen                           run (power key)\n       hyprphone-screen on|off|toggle|status|dim|undim   tell the running one\n       hyprphone-screen light                     light a dark screen without it\n       hyprphone-screen level PART                a brightness from 0 to 1, slowly; never lights a dark screen\n       hyprphone-screen near|far                  an ear at the phone: dark, but not locked; and away again\n       hyprphone-screen volume-down               go, or skip when that press took a screenshot");
            return Ok(());
        }
    }

    // a lock, not only the socket: two of these would each answer one press
    let lock = fs::File::create(runtime_file("hyprphone-screen.lock"))?;
    if unsafe { libc::flock(lock.as_raw_fd(), libc::LOCK_EX | libc::LOCK_NB) } != 0 {
        eprintln!("hyprphone-screen: already running");
        return Ok(());
    }
    let path = runtime_file("hyprphone-screen.sock");
    let _ = fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    listener.set_nonblocking(true)?;
    let handler = on_signal as extern "C" fn(libc::c_int) as libc::sighandler_t;
    unsafe {
        // no SA_RESTART: poll has to return
        let mut sa: libc::sigaction = std::mem::zeroed();
        sa.sa_sigaction = handler;
        libc::sigaction(libc::SIGTERM, &sa, std::ptr::null_mut());
        libc::sigaction(libc::SIGINT, &sa, std::ptr::null_mut());
    }

    let hold = env::var("HYPRPHONE_POWER_HOLD").ok().and_then(|s| s.parse().ok()).filter(|s| (0.1..=60.0).contains(s)).unwrap_or(2.5);
    let supply = PathBuf::from(env::var("HYPRPHONE_POWER_SUPPLY_DIR").unwrap_or_else(|_| "/sys/class/power_supply".into()));
    let events = uevents().inspect_err(|e| eprintln!("hyprphone-screen: a cable will not light the screen: {e}")).ok();
    let mut screen = Screen {
        on: true,
        backlight,
        dimmed: None,
        ramp: None,
        ear: None,
        touch: Touch::Free,
        key: PowerKey::new(Duration::from_secs_f64(hold)),
        volume: VolumeDown::default(),
        asking: Vec::new(),
        keys: Vec::new(),
        powered: powered(&supply),
        supply,
        glance: None,
    };
    // left dark by a run that was killed
    if screen.backlight.is_dark() {
        eprintln!("hyprphone-screen: the screen was dark, turning it on");
        if let Err(e) = screen.backlight.on() {
            eprintln!("hyprphone-screen: backlight: {e}");
        }
        redraw();
    }
    veil("uncover");
    screen.find_keys();
    if !screen.has_power_key() {
        eprintln!("hyprphone-screen: no power key found (is this user in the input group?); looking again every {KEY_RESCAN:?}");
    }

    let mut rescan = Instant::now() + KEY_RESCAN;
    while !QUIT.load(Ordering::SeqCst) {
        let mut fds = vec![listener.as_raw_fd()];
        fds.extend(screen.keys.iter().map(|k| k.as_raw_fd()));
        let keys = fds.len();
        // -1 is skipped by poll: the places stay the same without them
        fds.push(events.as_ref().map_or(-1, |e| e.as_raw_fd()));
        fds.push(screen.glance.as_ref().map_or(-1, |(_, g)| g.fd()));
        // wakes the loop when touch-shell goes away; take_touch looks after it
        fds.push(if let Touch::Asked(sock) = &screen.touch { sock.as_raw_fd() } else { -1 });
        let ready = poll(&fds, screen.timeout());
        // from the last: a failing device is removed from the list
        if ready[keys + 1] {
            screen.glance = None; // touched: it stays on
        }
        for i in (1..keys).rev().filter(|&i| ready[i]) {
            screen.read_key(i - 1);
        }
        if ready[0] {
            serve(&listener, &mut screen);
        }
        if let (true, Some(e)) = (ready[keys], &events) {
            let mut buf = [0u8; 2048];
            while unsafe { libc::recv(e.as_raw_fd(), buf.as_mut_ptr().cast(), buf.len(), 0) } > 0 {}
            screen.supply_changed();
        }
        if screen.glance.as_ref().is_some_and(|(t, _)| Instant::now() >= *t) {
            screen.act(Act::Off);
        }
        if let Some(act) = screen.key.tick(Instant::now()) {
            screen.act(act);
        }
        let now = Instant::now();
        if screen.ramp.as_mut().is_some_and(|r| !r.tick(&screen.backlight, now)) {
            screen.ramp = None;
            redraw();
        }
        screen.answer();
        screen.take_touch();
        if !screen.has_power_key() && Instant::now() >= rescan {
            screen.find_keys();
            rescan = Instant::now() + KEY_RESCAN;
        }
    }
    screen.undim();
    screen.act(Act::On);
    let _ = fs::remove_file(&path);
    Ok(())
}
