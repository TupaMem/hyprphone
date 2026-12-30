//! touch-shell: the only program that turns touches into gestures. It holds the touchscreen
//! alone, keeps the touches of a gesture and passes the rest on to Hyprland through a
//! virtual touchscreen. See router.rs for who gets a finger, engine.rs for what follows and
//! for the socket the shell listens on.
//!
//! Touch must never be lost with it. If touch-shell dies, the kernel gives the real
//! touchscreen back to Hyprland in the same moment; if one round of its loop hangs for
//! longer than WATCHDOG, a timer kills it, to the same effect. Without /dev/uinput it does
//! not take the touchscreen and only reads along: gestures work, and the app under the
//! finger sees them too.
//!
//! Env: TS_DEVICE (evdev path, default: first multitouch device), TS_SHADE, TS_RECENTS,
//! TS_DRAWER, TS_RESCUE, TS_QUICK_SETTINGS (shell commands), TS_SCALE (window pixels per raw
//! touch unit, default 1), TS_WATCH=1 (never take the touchscreen).
//! `touch-shell --replay FILE` plays recorded touches instead of the touchscreen.
use std::os::unix::net::UnixDatagram;
use std::env;
use std::io;
use std::os::fd::{AsRawFd, RawFd};
use std::thread;
use std::time::{Duration, Instant};

use evdev::{AbsoluteAxisCode, Device, EventType, InputEvent, KeyCode};
use touch_shell::actions::Commands;
use touch_shell::desktop::Watch;
use touch_shell::engine::Engine;
use touch_shell::hypr;
use touch_shell::input::open_touchscreen;
use touch_shell::virt::{Extras, Virtual};

const SLOTS: usize = 10;
/// Longest time one round of the loop may take. Nothing in it waits for another program.
const WATCHDOG: Duration = Duration::from_millis(500);
/// Between attempts to take the touchscreen; also gives Hyprland time to open the virtual one.
const GRAB_RETRY: Duration = Duration::from_secs(1);

/// Kills this program (SIGALRM's default) unless called again with zero in time.
fn watchdog(after: Duration) {
    let value = libc::timeval { tv_sec: after.as_secs() as _, tv_usec: after.subsec_micros() as _ };
    let once = libc::itimerval { it_interval: libc::timeval { tv_sec: 0, tv_usec: 0 }, it_value: value };
    unsafe { libc::setitimer(libc::ITIMER_REAL, &once, std::ptr::null_mut()) };
}

/// One multitouch slot (protocol B). `sent` is the position the engine knows.
#[derive(Clone, Default)]
struct Slot {
    down: bool,
    x: i32,
    y: i32,
    sent: Option<(i32, i32)>,
    extras: Extras,
}

/// The real touchscreen and its copy for the apps.
struct Screen {
    dev: Device,
    copy: Option<Virtual>,
    grabbed: bool,
    next_try: Instant,
    slots: Vec<Slot>,
    cur: usize,
    keys: Vec<InputEvent>,
    touching: bool,
    hint: UnixDatagram,
}

impl Screen {
    fn open() -> io::Result<Self> {
        let dev = open_touchscreen()?;
        dev.set_nonblocking(true)?;
        let copy = if env::var("TS_WATCH").is_ok_and(|v| v == "1") {
            None
        } else {
            Virtual::like(&dev)
                .inspect_err(|e| eprintln!("touch-shell: no virtual touchscreen (/dev/uinput: {e}); reading along only, apps see the gestures too"))
                .ok()
        };
        let slots = vec![Slot::default(); SLOTS];
        let hint = UnixDatagram::unbound()?;
        hint.set_nonblocking(true)?;
        Ok(Screen { dev, copy, grabbed: false, next_try: Instant::now() + GRAB_RETRY, slots, cur: 0, keys: Vec::new(), touching: false, hint })
    }

    /// Size of one absolute axis in raw device units (all of the engine works in these).
    fn range(&self, axis: AbsoluteAxisCode) -> io::Result<f64> {
        self.dev
            .get_absinfo()?
            .find(|(a, _)| *a == axis)
            .map(|(_, info)| f64::from(info.maximum() - info.minimum()))
            .ok_or_else(|| io::Error::other(format!("device has no axis {axis:?}")))
    }

    fn wants_grab(&self) -> bool {
        self.copy.is_some() && !self.grabbed
    }

    /// Takes the touchscreen, once no finger is down: Hyprland would never hear of its lift.
    /// Fails while hyprphone-screen holds it in the dark; tried again until it works.
    fn try_grab(&mut self) {
        if !self.wants_grab() || Instant::now() < self.next_try {
            return;
        }
        self.next_try = Instant::now() + GRAB_RETRY;
        if self.slots.iter().any(|s| s.down) || self.dev.get_key_state().is_ok_and(|k| k.contains(KeyCode::BTN_TOUCH)) {
            return;
        }
        if self.dev.grab().is_ok() {
            self.grabbed = true;
            eprintln!("touch-shell: holds the touchscreen");
        }
    }

    /// One batch of events; the engine hears of each completed frame.
    fn read(&mut self, engine: &mut Engine, t: f64) -> io::Result<()> {
        let events: Vec<InputEvent> = match self.dev.fetch_events() {
            Ok(evs) => evs.collect(),
            Err(e) if e.kind() == io::ErrorKind::WouldBlock => return Ok(()),
            Err(e) => return Err(e),
        };
        for ev in events {
            match ev.event_type() {
                EventType::ABSOLUTE => self.absolute(AbsoluteAxisCode(ev.code()), ev.value()),
                EventType::KEY if ![KeyCode::BTN_TOUCH.0, KeyCode::BTN_TOOL_FINGER.0].contains(&ev.code()) => self.keys.push(ev),
                EventType::SYNCHRONIZATION => {
                    self.frame(engine, t);
                    self.pass_on(engine);
                }
                _ => {}
            }
        }
        Ok(())
    }

    fn absolute(&mut self, axis: AbsoluteAxisCode, v: i32) {
        let slot = &mut self.slots[self.cur];
        match axis {
            AbsoluteAxisCode::ABS_MT_SLOT => self.cur = (v.max(0) as usize).min(SLOTS - 1),
            AbsoluteAxisCode::ABS_MT_TRACKING_ID => slot.down = v >= 0,
            AbsoluteAxisCode::ABS_MT_POSITION_X => slot.x = v,
            AbsoluteAxisCode::ABS_MT_POSITION_Y => slot.y = v,
            a if a.0 > AbsoluteAxisCode::ABS_MT_SLOT.0 => {
                slot.extras.insert(a.0, v);
            }
            _ => {}
        }
    }

    fn frame(&mut self, engine: &mut Engine, t: f64) {
        for (id, s) in self.slots.iter_mut().enumerate() {
            let pos = (s.x, s.y);
            let (x, y) = (f64::from(pos.0), f64::from(pos.1));
            match (s.sent, s.down) {
                (None, true) => {
                    s.sent = Some(pos);
                    engine.down(id, x, y, t);
                }
                (Some(prev), true) if prev != pos => {
                    s.sent = Some(pos);
                    engine.motion(id, x, y, t);
                }
                (Some(_), false) => {
                    s.sent = None;
                    engine.up(id, t);
                }
                _ => {}
            }
        }
    }

    /// Tells eidolon-boost, which cannot read a grabbed touchscreen, to hold the GPU clock:
    /// while a finger is down and a second more. Without that service nothing happens.
    fn boost(&mut self) {
        let down = self.slots.iter().any(|s| s.down);
        if down != self.touching {
            self.touching = down;
            let ms: &[u8] = if down { b"30000" } else { b"1000" };
            let _ = self.hint.send_to(ms, "/run/eidolon-boost.sock");
        }
    }

    /// The apps' share, through the copy; without the grab they have it from the real one.
    fn pass_on(&mut self, engine: &mut Engine) {
        let touches = engine.take_touches();
        let keys = std::mem::take(&mut self.keys);
        let (true, Some(copy)) = (self.grabbed, &mut self.copy) else { return };
        let slots = &self.slots;
        let sent = keys.into_iter().try_for_each(|k| copy.key(k)).and_then(|_| copy.send(&touches, |id| slots[id].extras.clone()));
        if let Err(e) = sent {
            // the apps would be left without touch: give the real one back
            eprintln!("touch-shell: virtual touchscreen: {e}; giving the touchscreen back");
            let _ = self.dev.ungrab();
            self.grabbed = false;
            self.copy = None;
        }
    }
}

fn poll(fds: &[RawFd], timeout: Option<Duration>) {
    let mut p: Vec<libc::pollfd> = fds.iter().map(|&fd| libc::pollfd { fd, events: libc::POLLIN, revents: 0 }).collect();
    let ms = timeout.map_or(-1, |t| t.as_millis() as i32 + 1);
    unsafe { libc::poll(p.as_mut_ptr(), p.len() as libc::nfds_t, ms) };
}

/// `touch-shell --replay FILE`: feed the engine from a script instead of the touchscreen,
/// with everything else as in normal use (Hyprland, the shell's stream). Lines: `size W H`
/// (first), `down ID X Y`, `move ID X Y`, `up ID`, `sleep MS`, `# ...`.
/// `drag ID X Y MS`: from where the finger is to X Y in MS, at 120 events per second.
/// TS_REPLAY_SLOW=N plays N times slower, the engine's clock too: the same gesture, for
/// filming it where the screen is drawn slowly.
fn replay(path: &str, engine_for: impl FnOnce(f64, f64) -> Engine) -> io::Result<()> {
    let text = std::fs::read_to_string(path)?;
    let mut lines = text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#'));
    let size: Vec<f64> = lines
        .next()
        .and_then(|l| l.strip_prefix("size "))
        .map(|l| l.split_whitespace().filter_map(|v| v.parse().ok()).collect())
        .unwrap_or_default();
    let [w, h] = size[..] else { return Err(io::Error::other("replay: first line must be `size W H`")) };
    let mut engine = engine_for(w, h);
    engine.stream.set_owner(true);
    let slow = env::var("TS_REPLAY_SLOW").ok().and_then(|s| s.parse::<f64>().ok()).filter(|s| *s >= 1.0).unwrap_or(1.0);
    let start = Instant::now();
    let now = || start.elapsed().as_secs_f64() / slow;
    let mut at = vec![(0.0, 0.0); SLOTS];
    // waits in small steps, so time-based parts (a rest, the shell connecting) work as live
    let wait = |engine: &mut Engine, until: f64| {
        while now() < until {
            thread::sleep(Duration::from_secs_f64(((until - now()).max(0.0) * slow).min(0.008)));
            engine.serve();
            engine.tick(now());
        }
    };
    // the shell looks for the socket once a second; give it time to find this one
    while !engine.stream.listening() && start.elapsed() < Duration::from_millis(2500) {
        wait(&mut engine, now() + 0.02);
    }
    for line in lines {
        let p: Vec<&str> = line.split_whitespace().collect();
        let num = |i: usize| p.get(i).and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0);
        let id = (num(1) as usize).min(SLOTS - 1);
        engine.serve();
        match p[0] {
            "down" => {
                at[id] = (num(2), num(3));
                engine.down(id, num(2), num(3), now());
            }
            "move" => {
                at[id] = (num(2), num(3));
                engine.motion(id, num(2), num(3), now());
            }
            "drag" => {
                let (from, to, t0) = (at[id], (num(2), num(3)), now());
                let n = (num(4) / 1000.0 * 120.0).ceil().max(1.0);
                for i in 1..=n as u32 {
                    let f = f64::from(i) / n;
                    wait(&mut engine, t0 + num(4) / 1000.0 * f);
                    engine.motion(id, from.0 + (to.0 - from.0) * f, from.1 + (to.1 - from.1) * f, now());
                }
                at[id] = to;
            }
            "up" => engine.up(id, now()),
            "sleep" => wait(&mut engine, now() + num(1) / 1000.0),
            other => return Err(io::Error::other(format!("replay: unknown line `{other}`"))),
        }
        for touch in engine.take_touches() {
            println!("app: {touch:?}");
        }
    }
    thread::sleep(Duration::from_millis(100)); // the last dispatch, on its own thread
    Ok(())
}

fn commands_from_env() -> Commands {
    let var = |k: &str| env::var(k).ok().filter(|s| !s.is_empty());
    Commands {
        shade: var("TS_SHADE"),
        recents: var("TS_RECENTS"),
        drawer: var("TS_DRAWER"),
        rescue: var("TS_RESCUE"),
        quick_settings: var("TS_QUICK_SETTINGS"),
    }
}

fn main() -> io::Result<()> {
    let scale = env::var("TS_SCALE").ok().and_then(|s| s.parse().ok()).unwrap_or(1.0);
    let args: Vec<String> = env::args().collect();
    let engine = |w, h| Engine::new(w, h, commands_from_env(), scale, Watch::start());
    if args.get(1).map(String::as_str) == Some("--replay") {
        let path = args.get(2).ok_or_else(|| io::Error::other("usage: touch-shell --replay FILE"))?;
        return replay(path, engine);
    }

    let mut screen = Screen::open()?;
    let w = screen.range(AbsoluteAxisCode::ABS_MT_POSITION_X)?;
    let h = screen.range(AbsoluteAxisCode::ABS_MT_POSITION_Y)?;
    eprintln!("touch-shell: {} ({w} x {h})", screen.dev.name().unwrap_or("unnamed"));
    let mut engine = engine(w, h);
    // turned before this program (re)started; later the shell says it
    engine.stream.turn = hypr::transform();
    let start = Instant::now();
    let now = || start.elapsed().as_secs_f64();
    loop {
        let mut fds = vec![screen.dev.as_raw_fd()];
        fds.extend(engine.stream.fds());
        let tick = engine.deadline(now()).map(Duration::from_secs_f64);
        let grab = screen.wants_grab().then_some(GRAB_RETRY);
        watchdog(Duration::ZERO);
        poll(&fds, [tick, grab].into_iter().flatten().min());
        watchdog(WATCHDOG);
        engine.serve();
        screen.read(&mut engine, now())?;
        engine.tick(now());
        screen.boost();
        screen.pass_on(&mut engine);
        screen.try_grab();
        engine.stream.set_owner(screen.grabbed);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_hang_ends_the_program() {
        let pid = unsafe { libc::fork() };
        if pid == 0 {
            watchdog(Duration::from_millis(50));
            loop {
                std::hint::spin_loop();
            }
        }
        let mut status = 0;
        unsafe { libc::waitpid(pid, &mut status, 0) };
        assert!(libc::WIFSIGNALED(status));
        assert_eq!(libc::WTERMSIG(status), libc::SIGALRM);
    }
}
