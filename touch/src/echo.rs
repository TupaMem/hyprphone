//! Whether an app did anything about Back. Linux apps do not say if they have somewhere to go
//! back to, and a key they have no use for is simply lost. So the screen is looked at twice,
//! as the swipe begins and a moment after the key. If nothing in it changed, the app is at
//! its end, and the next Back puts it away (engine.rs), as on Android.
//!
//! Done by a thread of its own, small captures of the screen for each Back
//! (wlr-screencopy); the pictures never leave it. When anything is unclear (no capture, an
//! app that is moving anyway, the finger back on the screen before the second look) the
//! answer is that it may have done something, and the key is sent again.
use std::os::fd::AsRawFd;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::{self, RecvTimeoutError};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_buffer, wl_output, wl_registry, wl_shm, wl_shm_pool};
use wayland_client::{Connection, Dispatch, EventQueue, Proxy, QueueHandle, WEnum, delegate_noop};
use wayland_protocols_wlr::screencopy::v1::client::zwlr_screencopy_frame_v1::{self as frame, ZwlrScreencopyFrameV1};
use wayland_protocols_wlr::screencopy::v1::client::zwlr_screencopy_manager_v1::ZwlrScreencopyManagerV1;

use crate::hypr;
use crate::shm::Buf;

/// From the key to the second look, in ms: time for the app to answer and for the arrow to go.
/// An app that stayed the same is looked at again later: it may only be slow.
const LOOKS: [u64; 3] = [600, 1200, 2400];
/// For this long the next Back leads home; later the key is tried again.
const HOLDS: Duration = Duration::from_secs(5);
/// What is left out, as fractions of the screen: the status bar, and the arrow's place at the
/// edge of the swipe.
const BAR: f64 = 0.06;
const ARROW: f64 = 0.17;
/// Every so many pixels each way.
const STEP: usize = 4;
/// Less of it changing than this is a blinking cursor or a focus frame, not an answer.
const CHANGED: f64 = 0.01;
/// A compositor that does not answer is given up on.
const PATIENCE: Duration = Duration::from_millis(500);

enum Look {
    /// From the left edge or the right.
    Before(u64, bool),
    After(u64, String, Instant),
}

pub struct Echo {
    looks: mpsc::Sender<Look>,
    /// The window that did nothing, and when that was seen.
    dead_end: Arc<Mutex<Option<(String, Instant)>>>,
    /// Grows with everything that makes an older answer worthless.
    round: Arc<AtomicU64>,
}

impl Echo {
    pub fn start() -> Self {
        let (looks, heard) = mpsc::channel();
        let echo = Echo { looks, dead_end: Arc::default(), round: Arc::default() };
        let (dead_end, round) = (echo.dead_end.clone(), echo.round.clone());
        thread::spawn(move || {
            watch(heard, look, |at, address, ends| {
                let Ok(mut end) = dead_end.lock() else { return false };
                if round.load(Ordering::SeqCst) != at {
                    return false;
                }
                if ends && end.is_none() {
                    eprintln!("touch-shell: nothing changed after back: the next one goes home");
                    *end = Some((address.to_string(), Instant::now()));
                } else if !ends {
                    *end = None;
                }
                true
            });
        });
        echo
    }

    /// A Back swipe for the app begins.
    pub fn before(&self, left: bool) {
        self.forget();
        let _ = self.looks.send(Look::Before(self.round.load(Ordering::SeqCst), left));
    }

    /// Its key went to this window.
    pub fn after(&self, address: String) {
        let _ = self.looks.send(Look::After(self.round.load(Ordering::SeqCst), address, Instant::now()));
    }

    /// The app was touched: it may have somewhere to go back to again.
    pub fn forget(&self) {
        if let Ok(mut end) = self.dead_end.lock() {
            self.round.fetch_add(1, Ordering::SeqCst);
            *end = None;
        }
    }

    /// The last Back came to nothing in this window, a moment ago.
    pub fn none_from(&self, address: &str) -> bool {
        let end = self.dead_end.lock().ok().and_then(|e| e.clone());
        end.is_some_and(|(a, at)| !a.is_empty() && a == address && at.elapsed() < HOLDS)
    }
}

/// One pixel in STEP x STEP.
type Picture = Vec<[u8; 4]>;

/// The thread: takes the pictures and tells of each Back whether the app is at its end, by
/// its round and window. That is answered with whether anyone still wants to know.
fn watch(heard: mpsc::Receiver<Look>, mut look: impl FnMut(bool) -> Option<Picture>, tell: impl Fn(u64, &str, bool) -> bool) {
    let mut before: Option<(u64, bool, Picture)> = None;
    // the window, when its key went, and how many looks it has had since
    let mut due: Option<(String, Instant, usize)> = None;
    let at = |key: Instant, n: usize| key + Duration::from_millis(LOOKS[n]);
    loop {
        let next = match &due {
            Some((_, key, n)) => heard.recv_timeout(at(*key, *n).saturating_duration_since(Instant::now())),
            None => heard.recv().map_err(|_| RecvTimeoutError::Disconnected),
        };
        match next {
            Ok(Look::Before(round, left)) => {
                due = None;
                before = look(left).map(|p| (round, left, p));
            }
            Ok(Look::After(round, address, key)) => {
                due = before.as_ref().is_some_and(|b| b.0 == round).then_some((address, key, 0));
            }
            Err(RecvTimeoutError::Timeout) => {
                let (Some((address, key, n)), Some((round, left, was))) = (due.take(), &before) else { continue };
                let ends = look(*left).is_some_and(|is| !changed(was, &is));
                if tell(*round, &address, ends) && ends && n + 1 < LOOKS.len() {
                    due = Some((address, key, n + 1));
                }
            }
            Err(RecvTimeoutError::Disconnected) => return,
        }
    }
}

fn changed(was: &Picture, is: &Picture) -> bool {
    let differs = |(a, b): &(&[u8; 4], &[u8; 4])| a.iter().zip(*b).any(|(a, b)| a.abs_diff(*b) > 8);
    was.len() != is.len() || was.iter().zip(is).filter(differs).count() as f64 > CHANGED * was.len() as f64
}

/// The phone's own screen as it is now.
fn look(left: bool) -> Option<Picture> {
    let monitors = hypr::json("j/monitors")?;
    let m = &monitors[0];
    let (w, h, scale) = (m["width"].as_f64()?, m["height"].as_f64()?, m["scale"].as_f64()?);
    let (w, h) = if m["transform"].as_i64()? % 2 == 1 { (h / scale, w / scale) } else { (w / scale, h / scale) };
    let part = [if left { ARROW * w } else { 0.0 }, BAR * h, (1.0 - ARROW) * w, (1.0 - BAR) * h].map(|v| v as i32);
    capture(part)
}

#[derive(Default)]
struct Capture {
    offer: Option<(wl_shm::Format, u32, u32, u32)>,
    done: Option<bool>,
}

/// A connection for each picture: two for a swipe, and nothing to keep up between them.
fn capture([x, y, w, h]: [i32; 4]) -> Option<Picture> {
    let conn = Connection::connect_to_env().ok()?;
    let (globals, mut queue) = registry_queue_init::<Capture>(&conn).ok()?;
    let qh = queue.handle();
    let shm: wl_shm::WlShm = globals.bind(&qh, 1..=1, ()).ok()?;
    let output: wl_output::WlOutput = globals.bind(&qh, 1..=1, ()).ok()?;
    let manager: ZwlrScreencopyManagerV1 = globals.bind(&qh, 1..=1, ()).ok()?;
    let frame = manager.capture_output_region(0, &output, x, y, w, h, &qh, ());
    let mut state = Capture::default();
    wait(&conn, &mut queue, &mut state, |s| s.offer.is_some() || s.done.is_some())?;
    let (format, w, h, stride) = state.offer?;
    if stride < w * 4 {
        return None;
    }
    let mut buf = Buf::new(&shm, &qh, (w, h, stride), format, 0)?;
    frame.copy(&buf.buffer);
    wait(&conn, &mut queue, &mut state, |s| s.done.is_some())?;
    (state.done == Some(true)).then(|| {
        let rows = buf.data().chunks_exact(stride as usize).step_by(STEP);
        rows.flat_map(|row| row[..w as usize * 4].as_chunks::<4>().0.iter().step_by(STEP).copied()).collect()
    })
}

fn wait(conn: &Connection, queue: &mut EventQueue<Capture>, state: &mut Capture, until: impl Fn(&Capture) -> bool) -> Option<()> {
    let end = Instant::now() + PATIENCE;
    loop {
        queue.dispatch_pending(state).ok()?;
        if until(state) {
            return Some(());
        }
        conn.flush().ok()?;
        let Some(read) = queue.prepare_read() else { continue };
        let left = end.saturating_duration_since(Instant::now()).as_millis() as i32;
        let mut fd = libc::pollfd { fd: read.connection_fd().as_raw_fd(), events: libc::POLLIN, revents: 0 };
        // SAFETY: one valid pollfd
        if left == 0 || unsafe { libc::poll(&mut fd, 1, left) } <= 0 {
            return None;
        }
        read.read().ok()?;
    }
}

impl Dispatch<ZwlrScreencopyFrameV1, ()> for Capture {
    fn event(state: &mut Self, _: &ZwlrScreencopyFrameV1, event: frame::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match event {
            frame::Event::Buffer { format: WEnum::Value(format), width, height, stride } => state.offer = Some((format, width, height, stride)),
            frame::Event::Ready { .. } => state.done = Some(true),
            frame::Event::Failed => state.done = Some(false),
            _ => {}
        }
    }
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for Capture {
    fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: <wl_registry::WlRegistry as Proxy>::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}

impl Dispatch<wl_buffer::WlBuffer, u32> for Capture {
    fn event(_: &mut Self, _: &wl_buffer::WlBuffer, _: wl_buffer::Event, _: &u32, _: &Connection, _: &QueueHandle<Self>) {}
}

delegate_noop!(Capture: ignore wl_shm::WlShm);
delegate_noop!(Capture: ignore wl_output::WlOutput);
delegate_noop!(Capture: wl_shm_pool::WlShmPool);
delegate_noop!(Capture: ZwlrScreencopyManagerV1);

#[cfg(test)]
mod tests {
    use super::*;

    /// What is said after one Back, with these pictures before and after it.
    fn told(pictures: Vec<Option<Picture>>, looks: Vec<Look>) -> Vec<bool> {
        let (tx, rx) = mpsc::channel();
        looks.into_iter().for_each(|l| tx.send(l).unwrap());
        let said = Mutex::new(Vec::new());
        let mut pictures = pictures.into_iter();
        thread::scope(|s| {
            let said = &said;
            s.spawn(move || watch(rx, move |_| pictures.next().flatten(), |round, address, ends| {
                assert_eq!((round, address), (1, "0x1"));
                said.lock().unwrap().push(ends);
                true
            }));
            thread::sleep(Duration::from_millis(50));
            drop(tx);
        });
        said.into_inner().unwrap()
    }

    fn page(rows_changed: usize) -> Option<Picture> {
        Some((0..10_000).map(|i| if i < rows_changed * 100 { [200; 4] } else { [10; 4] }).collect())
    }

    fn back(round: u64) -> Vec<Look> {
        vec![Look::Before(round, true), Look::After(round, "0x1".into(), Instant::now() - Duration::from_secs(3))]
    }

    #[test]
    fn an_app_that_stays_the_same_is_at_its_end() {
        assert_eq!(told(vec![page(0), page(0), page(1), page(0)], back(1)), [true; 3]); // a cursor blinked
        assert_eq!(told(vec![page(0), page(2)], back(1)), [false]);
        // it was only slow
        assert_eq!(told(vec![page(0), page(0), page(50)], back(1)), [true, false]);
    }

    #[test]
    fn unclear_is_no_end() {
        assert!(told(vec![None, page(0)], back(1)).is_empty());
        assert_eq!(told(vec![page(0), None], back(1)), [false]);
        // the next swipe came before the second look
        let mut looks = back(1);
        looks[1] = Look::After(1, "0x1".into(), Instant::now());
        looks.push(Look::Before(2, true));
        assert!(told(vec![page(0), page(0)], looks).is_empty());
    }

    #[test]
    fn a_touch_makes_the_answer_worthless() {
        let echo = Echo::start();
        *echo.dead_end.lock().unwrap() = Some(("0x1".into(), Instant::now()));
        assert!(echo.none_from("0x1"));
        assert!(!echo.none_from("0x2"));
        echo.forget();
        assert!(!echo.none_from("0x1"));
    }
}
