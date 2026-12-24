//! One-finger navigation from the screen's edges: home and Recents as one gesture from the
//! bottom edge, Back from the sides. Pure: positions and times in, events out.
//!
//! Lengths are fractions of the screen's shorter side and speeds are sides per second, so
//! any digitizer works. On the OnePlus 13 one side is 480 logical px.
use std::collections::VecDeque;

/// The finger has to rise this far before a rest counts as "show Recents" (58 px).
const PAUSE_UP: f64 = 0.12;
/// ... moving slower than this (120 px/s) for PAUSE_TIME seconds.
const PAUSE_SPEED: f64 = 0.25;
const PAUSE_TIME: f64 = 0.06;
/// Faster than this at the lift is a flick (430 px/s).
const FLICK: f64 = 0.9;
/// Lifted without a flick or a rest: below this height the app stays, above it is home (86 px).
const HOME_UP: f64 = 0.18;
/// ... and this far sideways, along the edge, is the neighbouring desktop (170 px).
const SIDE_DX: f64 = 0.35;
/// Back fires past this distance (56 px) and is called off again below the second (45 px).
pub const BACK_ARM: f64 = 0.117;
const BACK_DISARM: f64 = 0.094;
/// A flick inwards fires earlier, from this distance (24 px).
const BACK_FLICK_MIN: f64 = 0.05;
/// The speed is measured over this last stretch of time, seconds.
const SPEED_WINDOW: f64 = 0.08;

/// The finger's speed over its last SPEED_WINDOW, so that a finger that stopped has none.
#[derive(Debug, Default)]
struct Speed(VecDeque<(f64, f64, f64)>);

impl Speed {
    fn add(&mut self, t: f64, x: f64, y: f64) {
        self.0.push_back((t, x, y));
        while self.0.len() > 2 && t - self.0[1].0 >= SPEED_WINDOW {
            self.0.pop_front();
        }
    }

    /// (right, up) per second at time `t`.
    fn at(&self, t: f64) -> (f64, f64) {
        let Some(&(t1, x1, y1)) = self.0.back() else { return (0.0, 0.0) };
        if t - t1 > SPEED_WINDOW {
            return (0.0, 0.0);
        }
        let first = self.0.iter().find(|p| t - p.0 <= SPEED_WINDOW * 1.5).copied().unwrap_or((t1, x1, y1));
        // `t`, not `t1`: the longer the finger has been still, the slower it is
        let dt = t.max(t1) - first.0;
        if dt < 0.004 { (0.0, 0.0) } else { ((x1 - first.1) / dt, (first.2 - y1) / dt) }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum End {
    Home,
    Recents,
    /// Back to the app the finger started on.
    Cancel,
    /// The desktop to the right / to the left (the finger moved the other way).
    Next,
    Prev,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum HomeEvent {
    /// The finger rests high enough: lifting it now shows Recents. False: it went back down.
    Pause(bool),
}

/// The gesture from the bottom edge.
#[derive(Debug)]
pub struct Home {
    x0: f64,
    y0: f64,
    x: f64,
    y: f64,
    speed: Speed,
    slow_since: Option<f64>,
    pub paused: bool,
}

impl Home {
    pub fn new(x0: f64, y0: f64, t0: f64) -> Self {
        let mut speed = Speed::default();
        speed.add(t0, x0, y0);
        Home { x0, y0, x: x0, y: y0, speed, slow_since: None, paused: false }
    }

    /// How far the finger is from its start: right, up.
    pub fn travel(&self) -> (f64, f64) {
        (self.x - self.x0, self.y0 - self.y)
    }

    pub fn start(&self) -> (f64, f64) {
        (self.x0, self.y0)
    }

    pub fn motion(&mut self, x: f64, y: f64, t: f64) -> Option<HomeEvent> {
        self.x = x;
        self.y = y;
        self.speed.add(t, x, y);
        self.tick(t)
    }

    /// A finger at rest sends no motion, so the owner calls this in between (see `deadline`).
    pub fn tick(&mut self, t: f64) -> Option<HomeEvent> {
        let (_, up) = self.travel();
        if self.paused {
            if up < PAUSE_UP / 2.0 {
                self.paused = false;
                self.slow_since = None;
                return Some(HomeEvent::Pause(false));
            }
            return None;
        }
        let (vx, vy) = self.speed.at(t);
        if up < PAUSE_UP || vx.hypot(vy) >= PAUSE_SPEED {
            self.slow_since = None;
            return None;
        }
        let since = *self.slow_since.get_or_insert(t);
        if t - since < PAUSE_TIME {
            return None;
        }
        self.paused = true;
        Some(HomeEvent::Pause(true))
    }

    /// Whether `tick` can still change anything without a motion.
    pub fn waits(&self) -> bool {
        !self.paused && self.travel().1 >= PAUSE_UP
    }

    /// The finger lifted: where it leads, and its speed (right, up) for the animation.
    pub fn end(&self, t: f64) -> (End, f64, f64) {
        let (vx, vy) = self.speed.at(t);
        let (dx, up) = self.travel();
        let side = |d: f64| if d > 0.0 { End::Prev } else { End::Next };
        let end = if !self.paused && vx.abs() > FLICK && vx.abs() > 1.2 * vy.abs() {
            side(vx)
        } else if !self.paused && dx.abs() > SIDE_DX && dx.abs() > up {
            side(dx)
        } else if vy < -FLICK {
            End::Cancel
        } else if vy > FLICK {
            End::Home
        } else if self.paused {
            End::Recents
        } else if up < HOME_UP {
            End::Cancel
        } else {
            End::Home
        };
        (end, vx, vy)
    }
}

/// The gesture from a side edge.
#[derive(Debug)]
pub struct Back {
    left: bool,
    x0: f64,
    x: f64,
    speed: Speed,
    pub armed: bool,
}

impl Back {
    pub fn new(left: bool, x0: f64, y0: f64, t0: f64) -> Self {
        let mut speed = Speed::default();
        speed.add(t0, x0, y0);
        Back { left, x0, x: x0, speed, armed: false }
    }

    /// Distance from the start, inwards.
    pub fn pulled(&self) -> f64 {
        let d = self.x - self.x0;
        (if self.left { d } else { -d }).max(0.0)
    }

    /// Returns the new state when the arrow passes the threshold either way.
    pub fn motion(&mut self, x: f64, y: f64, t: f64) -> Option<bool> {
        self.x = x;
        self.speed.add(t, x, y);
        let d = self.pulled();
        let armed = if self.armed { d >= BACK_DISARM } else { d >= BACK_ARM };
        (armed != self.armed).then(|| {
            self.armed = armed;
            armed
        })
    }

    /// The finger lifted: whether Back fires.
    pub fn end(&self, t: f64) -> bool {
        let vx = self.speed.at(t).0;
        let inward = if self.left { vx } else { -vx };
        if inward < -FLICK {
            return false;
        }
        self.armed || (inward > FLICK && self.pulled() >= BACK_FLICK_MIN)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Feeds straight strokes: (dx, up, seconds), 120 frames per second; returns the gesture,
    /// the time and the events.
    fn stroke(parts: &[(f64, f64, f64)]) -> (Home, f64, Vec<HomeEvent>) {
        let (mut x, mut y, mut t) = (0.5, 2.19, 0.0);
        let mut h = Home::new(x, y, t);
        let mut events = Vec::new();
        for &(dx, up, dur) in parts {
            let n = (dur * 120.0).round().max(1.0) as usize;
            for _ in 0..n {
                t += dur / n as f64;
                if dx == 0.0 && up == 0.0 {
                    events.extend(h.tick(t)); // a finger at rest sends nothing
                } else {
                    x += dx / n as f64;
                    y -= up / n as f64;
                    events.extend(h.motion(x, y, t));
                }
            }
        }
        (h, t, events)
    }

    #[test]
    fn quick_swipe_goes_home_with_the_fingers_speed() {
        let (h, t, ev) = stroke(&[(0.0, 0.6, 0.15)]);
        assert!(ev.is_empty());
        let (end, _, vy) = h.end(t);
        assert_eq!(end, End::Home);
        assert!((vy - 4.0).abs() < 0.5, "{vy}");
    }

    #[test]
    fn a_rest_on_the_way_is_recents_without_lifting() {
        let (h, t, ev) = stroke(&[(0.0, 0.6, 0.2), (0.0, 0.0, 0.25)]);
        assert_eq!(ev, [HomeEvent::Pause(true)]);
        assert_eq!(h.end(t).0, End::Recents);
    }

    #[test]
    fn recents_can_still_be_flicked_home_or_pulled_back_down() {
        let (h, t, _) = stroke(&[(0.0, 0.6, 0.2), (0.0, 0.0, 0.25), (0.0, 0.5, 0.12)]);
        assert_eq!(h.end(t).0, End::Home);
        let (h, t, ev) = stroke(&[(0.0, 0.6, 0.2), (0.0, 0.0, 0.25), (0.0, -0.58, 0.8)]);
        assert_eq!(ev, [HomeEvent::Pause(true), HomeEvent::Pause(false)]);
        assert_eq!(h.end(t).0, End::Cancel);
    }

    #[test]
    fn back_down_quickly_cancels() {
        let (h, t, _) = stroke(&[(0.0, 0.7, 0.2), (0.0, -0.4, 0.12)]);
        assert_eq!(h.end(t).0, End::Cancel);
    }

    #[test]
    fn a_short_nudge_cancels_and_a_rest_near_the_edge_is_no_pause() {
        let (h, t, ev) = stroke(&[(0.0, 0.08, 0.2), (0.0, 0.0, 0.5)]);
        assert!(ev.is_empty());
        assert_eq!(h.end(t).0, End::Cancel);
    }

    #[test]
    fn sideways_is_the_neighbour() {
        let (h, t, _) = stroke(&[(0.3, 0.02, 0.12)]);
        assert_eq!(h.end(t).0, End::Prev); // to the right: what lies on the left comes in
        let (h, t, _) = stroke(&[(-0.3, 0.02, 0.12)]);
        assert_eq!(h.end(t).0, End::Next);
        // slowly, but far
        let (h, t, _) = stroke(&[(-0.5, 0.05, 1.5)]);
        assert_eq!(h.end(t).0, End::Next);
    }

    #[test]
    fn a_steady_medium_drag_is_no_pause() {
        let (_, _, ev) = stroke(&[(0.0, 0.8, 1.2)]);
        assert!(ev.is_empty());
    }

    fn back(parts: &[(f64, f64)]) -> (Back, f64, Vec<bool>) {
        let (mut x, mut t) = (0.01, 0.0);
        let mut b = Back::new(true, x, 1.0, t);
        let mut ev = Vec::new();
        for &(dx, dur) in parts {
            let n = (dur * 120.0).round() as usize;
            for _ in 0..n {
                t += dur / n as f64;
                x += dx / n as f64;
                ev.extend(b.motion(x, 1.0, t));
            }
        }
        (b, t, ev)
    }

    #[test]
    fn back_fires_past_the_threshold_and_not_after_a_return() {
        let (b, t, ev) = back(&[(0.2, 0.5)]);
        assert_eq!(ev, [true]);
        assert!(b.end(t));
        let (b, t, ev) = back(&[(0.2, 0.5), (-0.18, 0.5)]);
        assert_eq!(ev, [true, false]);
        assert!(!b.end(t));
    }

    #[test]
    fn a_flick_fires_back_early_and_a_slow_nudge_does_not() {
        let (b, t, ev) = back(&[(0.08, 0.05)]);
        assert!(ev.is_empty());
        assert!(b.end(t));
        let (b, t, _) = back(&[(0.08, 0.5)]);
        assert!(!b.end(t));
    }

    #[test]
    fn the_right_edge_counts_leftwards() {
        let mut b = Back::new(false, 0.99, 1.0, 0.0);
        assert_eq!(b.motion(0.8, 1.0, 0.3), Some(true));
        assert!((b.pulled() - 0.19).abs() < 1e-9);
    }
}
