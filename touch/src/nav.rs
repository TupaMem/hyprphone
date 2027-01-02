//! One-finger navigation from the screen's edges: home and Recents as one gesture from the
//! bottom edge, Back from the sides. Pure: positions and times in, events out.
//!
//! Lengths are fractions of the screen's shorter side and speeds are sides per second, so
//! any digitizer works. On the OnePlus 13 one side is 480 logical px.
use std::collections::VecDeque;

use crate::gestures::SLOP;

// The pause detector and the choice of where the home swipe leads are ported from AOSP
// Launcher3 (MotionPauseDetector, AbsSwipeUpHandler), Copyright (C) The Android Open
// Source Project, Apache License 2.0. Its dp are our sides times 480.
/// No pause, and no home, below this height (36dp).
const PAUSE_UP: f64 = 36.0 / 480.0;
/// A slow release goes home only past this: AOSP's MIN_PROGRESS_FOR_OVERVIEW (0.7, its
/// button mode) of the way to the card, which the shell draws at 0.3 of the screen's height.
// shortcut: assumes a 2.2 tall screen; take the height from the engine if another one differs.
const RETURN_UP: f64 = 0.7 * 0.3 * 2.2;
/// Two speeds in a row below this are a pause (28.5dp/s).
const PAUSE_VERY_SLOW: f64 = 28.5 / 480.0;
/// The first pause: also a sharp slowing (to this part of the speed before) under 285dp/s.
const RAPID_DECELERATION: f64 = 0.6;
const PAUSE_SOMEWHAT_FAST: f64 = 285.0 / 480.0;
/// Paused until two speeds in a row above this (1400dp/s).
const PAUSE_FAST: f64 = 1400.0 / 480.0;
/// A finger that sends nothing for this long is at rest, seconds.
const PAUSE_TIMEOUT: f64 = 0.3;
/// The home swipe is a fling above this speed (500dp/s).
const FLING: f64 = 500.0 / 480.0;
/// Faster than this at the lift is a flick (430 px/s).
const FLICK: f64 = 0.9;
/// ... and this far sideways, along the edge, is the neighbouring desktop (170 px).
const SIDE_DX: f64 = 0.35;

// Back, all its numbers but the width of the strips (data/back.json, `stripWidth`).
/// It fires past this distance from where the finger landed and is called off again below
/// the second. Android's own first threshold is 16dp, 19 of our px.
pub const BACK_ARM: f64 = 32.0 / 480.0;
const BACK_DISARM: f64 = 22.0 / 480.0;
/// A finger still moving inwards at this speed when it lifts fires from this distance on.
const BACK_FLICK: f64 = 240.0 / 480.0;
const BACK_FLICK_MIN: f64 = 14.0 / 480.0;
/// Which way a finger on a side strip goes, by its way inwards against its way along the
/// edge. The first 10 px (SLOP) are mostly the thumb rolling, so only a clear direction
/// counts there; what lies between is decided further on.
const BACK_STEEP: f64 = 3.0;
const BACK_DECIDE: f64 = 24.0 / 480.0;
/// ... Back up to 60 degrees from the horizontal: a thumb swipes in an arc.
pub const BACK_CONE: f64 = 0.58;
/// In the corners, where the diagonal is Recents: up to 30 degrees.
const BACK_CORNER: f64 = 1.7;
/// A finger that rests on a strip is the app's after this long, seconds. One that has
/// already moved a little (BACK_CREEP_MIN) is given the longer time.
pub const BACK_REST: f64 = 0.45;
pub const BACK_CREEP: f64 = 1.0;
pub const BACK_CREEP_MIN: f64 = 4.0 / 480.0;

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
    /// Upward speed and time of the last motion.
    last: Option<(f64, f64)>,
    last_t: f64,
    paused_before: bool,
    pub paused: bool,
}

impl Home {
    pub fn new(x0: f64, y0: f64, t0: f64) -> Self {
        let mut speed = Speed::default();
        speed.add(t0, x0, y0);
        Home { x0, y0, x: x0, y: y0, speed, last: None, last_t: t0, paused_before: false, paused: false }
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
        self.last_t = t;
        self.speed.add(t, x, y);
        let v = self.speed.at(t).1;
        let prev = self.last.replace((v, t)).map(|p| p.0);
        let Some(prev) = prev else { return self.tick(t) };
        let paused = if self.paused {
            v.abs() < PAUSE_FAST || prev.abs() < PAUSE_FAST
        } else if (v < 0.0) != (prev < 0.0) {
            false // changing direction, not stopping
        } else {
            v.abs() < PAUSE_VERY_SLOW && prev.abs() < PAUSE_VERY_SLOW
                || !self.paused_before && v.abs() < prev.abs() * RAPID_DECELERATION && v.abs() < PAUSE_SOMEWHAT_FAST
        };
        self.set_paused(paused)
    }

    /// A finger at rest sends no motion, so the owner calls this in between (see `deadline`).
    pub fn tick(&mut self, t: f64) -> Option<HomeEvent> {
        self.set_paused(self.paused || t - self.last_t >= PAUSE_TIMEOUT)
    }

    fn set_paused(&mut self, paused: bool) -> Option<HomeEvent> {
        let paused = paused && self.travel().1 >= PAUSE_UP;
        if paused == self.paused {
            return None;
        }
        self.paused = paused;
        self.paused_before |= paused;
        Some(HomeEvent::Pause(paused))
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
        // to the neighbour: flung sideways, or dragged far along the edge
        let aside = vx.abs() > FLING && vx.abs() > vy.abs() || dx.abs() > SIDE_DX && dx.abs() > up;
        let end = if vy.abs() > FLING && vy.abs() >= vx.abs() {
            if vy > 0.0 { End::Home } else { End::Cancel }
        } else if aside {
            side(if vx.abs() > FLING { vx } else { dx })
        } else if self.paused {
            End::Recents
        } else if vy > 0.0 && up >= RETURN_UP {
            End::Home // far up and still rising, however slowly
        } else {
            End::Cancel
        };
        (end, vx, vy)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Way {
    Back,
    App,
    Unclear,
}

/// Where a finger that landed on a side strip is going: its way inwards, and along the edge.
pub fn back_way(inward: f64, along: f64, corner: bool) -> Way {
    let (along, moved) = (along.abs(), inward.hypot(along));
    let (at_once, cone) = if corner { (BACK_CORNER, BACK_CORNER) } else { (1.0, BACK_CONE) };
    if moved < SLOP {
        Way::Unclear
    } else if inward > at_once * along {
        Way::Back
    } else if inward <= 0.0 || along > BACK_STEEP * inward {
        Way::App
    } else if moved < BACK_DECIDE {
        Way::Unclear
    } else if inward >= cone * along {
        Way::Back
    } else {
        Way::App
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
        self.armed || (inward > BACK_FLICK && self.pulled() >= BACK_FLICK_MIN)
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
        let (h, t, ev) = stroke(&[(0.0, 0.6, 0.2), (0.0, 0.0, 0.35)]);
        assert_eq!(ev, [HomeEvent::Pause(true)]);
        assert_eq!(h.end(t).0, End::Recents);
    }

    #[test]
    fn recents_can_still_be_flicked_home_or_pulled_back_down() {
        let (h, t, _) = stroke(&[(0.0, 0.6, 0.2), (0.0, 0.0, 0.35), (0.0, 0.5, 0.12)]);
        assert_eq!(h.end(t).0, End::Home);
        let (h, t, ev) = stroke(&[(0.0, 0.6, 0.2), (0.0, 0.0, 0.35), (0.0, -0.58, 0.8)]);
        assert_eq!(ev, [HomeEvent::Pause(true), HomeEvent::Pause(false)]);
        assert_eq!(h.end(t).0, End::Cancel);
    }

    #[test]
    fn slowing_sharply_pauses_without_waiting() {
        let (_, _, ev) = stroke(&[(0.0, 0.6, 0.3), (0.0, 0.03, 0.15)]);
        assert_eq!(ev, [HomeEvent::Pause(true)]);
    }

    #[test]
    fn back_down_quickly_cancels() {
        let (h, t, _) = stroke(&[(0.0, 0.7, 0.2), (0.0, -0.4, 0.12)]);
        assert_eq!(h.end(t).0, End::Cancel);
    }

    #[test]
    fn a_short_nudge_cancels_and_a_rest_near_the_edge_is_no_pause() {
        let (h, t, ev) = stroke(&[(0.0, 0.06, 0.2), (0.0, 0.0, 0.5)]);
        assert!(ev.is_empty());
        assert_eq!(h.end(t).0, End::Cancel);
    }

    #[test]
    fn a_slow_release_low_returns_the_app() {
        let (h, t, _) = stroke(&[(0.0, 0.35, 1.0)]);
        assert_eq!(h.end(t).0, End::Cancel);
        let (h, t, _) = stroke(&[(0.0, 0.55, 1.5)]);
        assert_eq!(h.end(t).0, End::Home);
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
        // short and unhurried is enough: 35 px in half a second
        let (b, t, _) = back(&[(0.073, 0.5)]);
        assert!(b.end(t));
    }

    #[test]
    fn a_flick_fires_back_early_and_a_slow_nudge_does_not() {
        let (b, t, ev) = back(&[(0.04, 0.05)]);
        assert!(ev.is_empty());
        assert!(b.end(t));
        let (b, t, _) = back(&[(0.04, 0.5)]);
        assert!(!b.end(t));
    }

    #[test]
    fn which_way_a_finger_on_the_strip_goes() {
        let at = |deg: f64, px: f64, corner| {
            let (a, d) = (deg.to_radians(), px / 480.0);
            back_way(d * a.cos(), d * a.sin(), corner)
        };
        assert_eq!(at(0.0, 9.0, false), Way::Unclear);
        assert_eq!(at(40.0, 11.0, false), Way::Back);
        assert_eq!(at(-50.0, 11.0, false), Way::Unclear); // a thumb's arc is given time
        assert_eq!(at(-50.0, 25.0, false), Way::Back);
        assert_eq!(at(65.0, 25.0, false), Way::App);
        assert_eq!(at(80.0, 11.0, false), Way::App); // a scroll goes on at once
        assert_eq!(at(180.0, 11.0, false), Way::App);
        assert_eq!(at(20.0, 11.0, true), Way::Back);
        assert_eq!(at(45.0, 25.0, true), Way::App); // the corner's diagonal
    }

    #[test]
    fn the_right_edge_counts_leftwards() {
        let mut b = Back::new(false, 0.99, 1.0, 0.0);
        assert_eq!(b.motion(0.8, 1.0, 0.3), Some(true));
        assert!((b.pulled() - 0.19).abs() < 1e-9);
    }
}
