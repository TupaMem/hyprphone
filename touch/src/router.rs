//! Who gets a finger: the app under it, or a gesture.
//!
//! touch-shell holds the touchscreen alone and passes touches on through a virtual one
//! (virt.rs). A finger that lands where a gesture could start is held back until its first
//! movement shows which it is, so an app never sees the beginning of a gesture that is then
//! taken from it. That is on purpose: Hyprland has no way to call a touch off for the app
//! (its onTouchCancel does not reach the client, 0.55 to 0.57), so a touch once passed on can only be
//! ended with a lift, which an app may take for a tap.
//!
//! Pure: events and times in, touches for the app and events for the shell out.
use std::collections::BTreeMap;

use crate::gestures::{BOTTOM_EDGE, CORNER, Gesture, Kind, Recognizer, SLOP, TOP_EDGE};
use crate::nav::{self, Back, End, Home, HomeEvent, Way};

/// A held finger that has not moved for this long is the app's: a long press, a key held
/// down. Shorter than a long press, longer than people rest before they swipe.
pub const HOLD_BACK: f64 = 0.3;
/// Sideways along the bottom edge counts only from this close to it (24 px): a slider or a
/// row of tabs just above stays the app's.
const SIDE_EDGE: f64 = 0.05;
/// The bottom zone while the on-screen keyboard is up: the empty strip hyprphone-kbd leaves
/// under its keys (32 px), so its lowest row types without delay.
const KEYBOARD_EDGE: f64 = 32.0 / 480.0;

/// The Back strips are no wider than this over the on-screen keyboard (20 px): a key there is
/// typed only when the finger lifts.
const KEYBOARD_STRIP: f64 = 20.0 / 480.0;
/// A finger resting this close to a side (30 px) is the hand that holds the phone.
const GRIP: f64 = 30.0 / 480.0;

/// A finger that rests on a terminal's text for this long is the shell's: it selects, and
/// then opens the ring (the shell's TerminalMenu).
pub const TEXT_HOLD: f64 = 0.3;

/// What is on the screen when a finger lands.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Scene {
    /// The on-screen keyboard is visible.
    pub keyboard: bool,
    /// Its top edge, as a fraction of the height; 1 with no keyboard.
    pub keyboard_top: f64,
    /// The bottom and the top edge start a swipe (not on the lock screen).
    pub bottom: bool,
    /// Width of the Back strips as a fraction of the shorter side; 0 leaves that edge to the app.
    pub back_left: f64,
    pub back_right: f64,
    /// Text whose long press is the shell's, as x0, y0, x1, y1.
    pub text: Option<[f64; 4]>,
    /// This finger landed on something the shell drew over the app and moves itself.
    pub shells: bool,
}

/// For the app (the virtual touchscreen).
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Touch {
    Down { id: usize, x: f64, y: f64 },
    Move { id: usize, x: f64, y: f64 },
    Up { id: usize },
}

/// For the shell and Hyprland. Lengths as in nav.rs.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Event {
    /// A finger landed on the bottom edge: Recents may be needed in a moment. Off: it was a tap.
    HomeReady(bool),
    /// `side`: it began sideways, along the edge.
    HomeStart { side: bool },
    HomeMove { dx: f64, up: f64 },
    HomePause(bool),
    HomeEnd { end: End, vx: f64, vy: f64 },
    BackStart { left: bool, y: f64 },
    BackMove { pulled: f64, y: f64 },
    BackArmed(bool),
    BackEnd { fire: bool },
    /// A swipe inwards near an edge that stayed the app's, and why: for the log.
    BackMissed { left: bool, why: Miss },
    /// A finger for the shell alone: it rested on a text, or landed on something the shell
    /// has there (not `rested`).
    HoldStart { x: f64, y: f64, rested: bool },
    HoldMove { x: f64, y: f64 },
    /// Off: called off, not lifted.
    HoldEnd(bool),
    Gesture(Gesture),
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Miss {
    /// It landed this far from the edge (in shorter sides), inside of the strip.
    Inside(f64),
    /// It began along the edge.
    Steep,
    /// It rested first.
    Rested,
    /// Another finger was down.
    Fingers,
}

#[derive(Debug, Clone, Copy, PartialEq)]
enum Zone {
    Bottom,
    /// The status bar: the shades. A tap there still reaches it.
    Top,
    Left,
    Right,
    /// The text of a terminal: a tap and a scroll are the app's, a rest is the shell's.
    Text,
}

#[derive(Debug, Clone, Copy, PartialEq)]
enum State {
    Held(Zone),
    App,
    /// Swallowed: the finger of a gesture, or one that landed during it.
    Taken,
}

#[derive(Debug, Clone, Copy)]
struct Finger {
    x0: f64,
    y0: f64,
    t0: f64,
    x: f64,
    y: f64,
    state: State,
    /// The Back strips (left, right) as they were when it landed.
    strips: (f64, f64),
    /// On such a text, perhaps also on a Back strip.
    text: bool,
    /// Over the on-screen keyboard.
    typing: bool,
    miss: Option<Miss>,
}

impl Finger {
    fn moved(&self) -> f64 {
        (self.x - self.x0).hypot(self.y - self.y0)
    }
}

fn on(part: Option<[f64; 4]>, x: f64, y: f64) -> bool {
    part.is_some_and(|[x0, y0, x1, y1]| x >= x0 && x < x1 && y >= y0 && y < y1)
}

#[derive(Debug)]
enum Active {
    Home(usize, Home),
    Back(usize, Back),
    Hold(usize),
}

pub struct Router {
    w: f64,
    h: f64,
    s: f64,
    fingers: BTreeMap<usize, Finger>,
    active: Option<Active>,
    rec: Recognizer,
    pub touches: Vec<Touch>,
    pub events: Vec<Event>,
}

impl Router {
    pub fn new(w: f64, h: f64) -> Self {
        Router {
            w,
            h,
            s: w.min(h),
            fingers: BTreeMap::new(),
            active: None,
            rec: Recognizer::new(w, h),
            touches: Vec::new(),
            events: Vec::new(),
        }
    }

    pub fn down(&mut self, id: usize, x: f64, y: f64, t: f64, scene: &Scene) {
        let gripped = self.gripped(t);
        let alone = self.fingers.is_empty() || gripped;
        let gs = self.rec.down(id, x, y, t);
        let state = if self.active.is_some() {
            State::Taken
        } else if alone {
            // the shades are the recognizer's, which wants one finger only
            let zone = self.zone(x, y, scene).filter(|z| !(gripped && *z == Zone::Top));
            match zone {
                Some(Zone::Bottom | Zone::Top) => zone.map_or(State::App, State::Held),
                _ if scene.shells => State::Taken,
                _ => zone.map_or(State::App, State::Held),
            }
        } else {
            // more fingers: the app's, or a gesture the recognizer watches for
            self.release_held();
            // a swallowed session stays swallowed until every finger is up
            if self.fingers.values().any(|f| f.state == State::Taken) { State::Taken } else { State::App }
        };
        let typing = y >= scene.keyboard_top * self.h;
        let miss = (!alone).then_some(Miss::Fingers);
        self.fingers.insert(id, Finger { x0: x, y0: y, t0: t, x, y, state, strips: self.strips(y, scene), text: on(scene.text, x, y), typing, miss });
        match state {
            State::App => self.touches.push(Touch::Down { id, x, y }),
            State::Held(Zone::Bottom) => self.events.push(Event::HomeReady(true)),
            State::Taken if alone && self.active.is_none() && scene.shells => self.hold(id, false, x, y),
            _ => {}
        }
        self.recognized(gs);
    }

    pub fn motion(&mut self, id: usize, x: f64, y: f64, t: f64) {
        let Some(f) = self.fingers.get_mut(&id) else { return };
        f.x = x;
        f.y = y;
        let f = *f;
        let gs = self.rec.motion(id, x, y, t);
        match f.state {
            State::App => self.touches.push(Touch::Move { id, x, y }),
            State::Held(zone) => self.resolve(id, f, zone),
            State::Taken => {}
        }
        self.follow(id, x, y, t);
        self.recognized(gs);
    }

    pub fn up(&mut self, id: usize, t: f64) {
        let Some(f) = self.fingers.get(&id).copied() else { return };
        match f.state {
            State::Held(_) => {
                self.release_held(); // a tap: it reaches the app now, as a whole
                self.touches.push(Touch::Up { id });
            }
            State::App => {
                self.touches.push(Touch::Up { id });
                self.events.extend(self.missed(&f, t));
            }
            State::Taken => {}
        }
        match &self.active {
            Some(Active::Home(i, home)) if *i == id => {
                let (end, vx, vy) = home.end(t);
                self.events.push(Event::HomeEnd { end, vx, vy });
                self.active = None;
            }
            Some(Active::Back(i, back)) if *i == id => {
                self.events.push(Event::BackEnd { fire: back.end(t) });
                self.active = None;
            }
            Some(Active::Hold(i)) if *i == id => {
                self.events.push(Event::HoldEnd(true));
                self.active = None;
            }
            _ => {}
        }
        self.fingers.remove(&id);
        let gs = self.rec.up(id, t);
        self.recognized(gs);
    }

    /// Time passing without a touch event; call it at `deadline`.
    pub fn tick(&mut self, t: f64) {
        let rested = |f: &Finger| self.patience(f).is_some_and(|p| t - f.t0 >= p);
        let on_text = self.fingers.iter().find(|(_, f)| f.text && !matches!(f.state, State::Held(Zone::Bottom | Zone::Top)) && rested(f));
        if let Some((&id, &f)) = on_text {
            self.take(id);
            self.hold(id, true, f.x, f.y);
        } else if self.fingers.values().any(rested) {
            for f in self.fingers.values_mut().filter(|f| matches!(f.state, State::Held(_))) {
                f.miss = Some(Miss::Rested);
            }
            self.release_held();
        }
        if let Some(Active::Home(_, home)) = &mut self.active
            && let Some(HomeEvent::Pause(p)) = home.tick(t)
        {
            self.events.push(Event::HomePause(p));
        }
    }

    /// Seconds until `tick` may have something to do.
    pub fn deadline(&self, t: f64) -> Option<f64> {
        if let Some(Active::Home(_, home)) = &self.active
            && home.waits()
        {
            return Some(0.015);
        }
        self.fingers
            .values()
            .filter_map(|f| self.patience(f).map(|p| (f.t0 + p - t).max(0.0)))
            .reduce(f64::min)
    }

    /// How long after landing a held finger goes to the app.
    fn patience(&self, f: &Finger) -> Option<f64> {
        match f.state {
            State::Held(Zone::Left | Zone::Right) if !f.typing => {
                Some(if f.moved() >= nav::BACK_CREEP_MIN * self.s { nav::BACK_CREEP } else { nav::BACK_REST })
            }
            State::Held(Zone::Text) => Some(TEXT_HOLD),
            State::Held(_) => Some(HOLD_BACK),
            _ => None,
        }
    }

    /// Another finger may begin a swipe from an edge: the ones that are down only hold the
    /// phone, at rest on its sides.
    pub fn gripped(&self, t: f64) -> bool {
        let rests = |f: &Finger| {
            f.x0.min(self.w - f.x0) <= GRIP * self.s && f.state == State::App && f.moved() < SLOP * self.s && t - f.t0 >= nav::BACK_REST
        };
        !self.fingers.is_empty() && self.fingers.values().all(rests)
    }

    /// The Back strips at this height.
    fn strips(&self, y: f64, scene: &Scene) -> (f64, f64) {
        let most = if y >= scene.keyboard_top * self.h { KEYBOARD_STRIP } else { f64::INFINITY };
        (scene.back_left.min(most), scene.back_right.min(most))
    }

    /// The strip a finger landed on: true for the left one.
    fn side(&self, x: f64, strips: (f64, f64)) -> Option<bool> {
        if x < strips.0 * self.s {
            Some(true)
        } else if x > self.w - strips.1 * self.s {
            Some(false)
        } else {
            None
        }
    }

    /// A lifted finger that went to the app though it was a swipe inwards near an edge.
    fn missed(&self, f: &Finger, t: f64) -> Option<Event> {
        let left = f.x0 < self.w / 2.0;
        let (strip, from, inward) =
            if left { (f.strips.0, f.x0, f.x - f.x0) } else { (f.strips.1, self.w - f.x0, f.x0 - f.x) };
        let from = from / self.s;
        let back = inward >= nav::BACK_ARM * self.s && inward >= nav::BACK_CONE * (f.y - f.y0).abs();
        if strip <= 0.0 || !back || t - f.t0 > nav::BACK_CREEP || from > 2.5 * strip {
            return None;
        }
        let why = f.miss.unwrap_or(if from >= strip { Miss::Inside(from) } else { Miss::Steep });
        Some(Event::BackMissed { left, why })
    }

    /// Ends everything: the app's fingers lift, a gesture is called off. For the screen
    /// going dark. Fingers still down stay swallowed until they lift.
    pub fn abandon(&mut self) {
        self.lift_all();
        self.rec.mute();
        match self.active.take() {
            Some(Active::Home(..)) => self.events.push(Event::HomeEnd { end: End::Cancel, vx: 0.0, vy: 0.0 }),
            Some(Active::Back(..)) => self.events.push(Event::BackEnd { fire: false }),
            Some(Active::Hold(_)) => self.events.push(Event::HoldEnd(false)),
            None => {}
        }
    }

    fn zone(&self, x: f64, y: f64, scene: &Scene) -> Option<Zone> {
        let s = self.s;
        let bottom = if scene.keyboard { KEYBOARD_EDGE } else { BOTTOM_EDGE };
        if scene.bottom && y >= self.h - bottom * s {
            Some(Zone::Bottom)
        } else if y <= TOP_EDGE * s {
            scene.bottom.then_some(Zone::Top)
        } else {
            let side = self.side(x, self.strips(y, scene)).map(|left| if left { Zone::Left } else { Zone::Right });
            side.or(on(scene.text, x, y).then_some(Zone::Text))
        }
    }

    /// From here on the finger is the shell's alone.
    fn hold(&mut self, id: usize, rested: bool, x: f64, y: f64) {
        self.rec.mute();
        self.active = Some(Active::Hold(id));
        self.events.push(Event::HoldStart { x, y, rested });
    }

    fn start_back(&mut self, id: usize, f: Finger, left: bool) {
        let s = self.s;
        self.take(id);
        self.rec.mute();
        self.active = Some(Active::Back(id, Back::new(left, f.x0 / s, f.y0 / s, f.t0)));
        self.events.push(Event::BackStart { left, y: f.y0 / self.h });
    }

    /// The held finger moved: a gesture, the app's, or not clear yet.
    fn resolve(&mut self, id: usize, f: Finger, zone: Zone) {
        let s = self.s;
        let (dx, up) = ((f.x - f.x0) / s, (f.y0 - f.y) / s);
        if dx.hypot(up) < SLOP {
            return;
        }
        match zone {
            Zone::Bottom => {
                let corner = f.x0 <= CORNER * s && dx >= 0.5 * up || f.x0 >= self.w - CORNER * s && -dx >= 0.5 * up;
                let side = dx.abs() > up;
                if up > 0.0 && corner && !side {
                    // a corner's diagonal: the recognizer names it at the lift
                    self.take(id);
                    self.events.push(Event::HomeReady(false));
                } else if up > 0.0 && !side || side && f.y0 >= self.h - SIDE_EDGE * s && up > -0.5 * dx.abs() {
                    self.take(id);
                    self.rec.mute();
                    self.active = Some(Active::Home(id, Home::new(f.x0 / s, f.y0 / s, f.t0)));
                    self.events.push(Event::HomeStart { side });
                } else if let Some(left) = self.side(f.x0, f.strips).filter(|left| side && (dx > 0.0) == *left) {
                    // above the lowest 24 px sideways from the edge is Back, as higher up
                    self.events.push(Event::HomeReady(false));
                    self.start_back(id, f, left);
                } else {
                    self.release_held();
                }
            }
            Zone::Top => {
                if -up > dx.abs() {
                    self.take(id); // the recognizer streams it
                } else {
                    self.release_held();
                }
            }
            Zone::Text => self.release_held(), // a scroll
            Zone::Left | Zone::Right => {
                let left = zone == Zone::Left;
                match nav::back_way(if left { dx } else { -dx }, up, f.y0 >= self.h - CORNER * s) {
                    Way::Back => self.start_back(id, f, left),
                    Way::App => self.release_held(),
                    Way::Unclear => {}
                }
            }
        }
    }

    fn follow(&mut self, id: usize, x: f64, y: f64, t: f64) {
        let s = self.s;
        match &mut self.active {
            Some(Active::Home(i, home)) if *i == id => {
                let pause = home.motion(x / s, y / s, t);
                let (dx, up) = home.travel();
                self.events.push(Event::HomeMove { dx, up });
                if let Some(HomeEvent::Pause(p)) = pause {
                    self.events.push(Event::HomePause(p));
                }
            }
            Some(Active::Back(i, back)) if *i == id => {
                let armed = back.motion(x / s, y / s, t);
                let pulled = back.pulled();
                self.events.push(Event::BackMove { pulled, y: y / self.h });
                if let Some(a) = armed {
                    self.events.push(Event::BackArmed(a));
                }
            }
            Some(Active::Hold(i)) if *i == id => self.events.push(Event::HoldMove { x, y }),
            _ => {}
        }
    }

    fn take(&mut self, id: usize) {
        if let Some(f) = self.fingers.get_mut(&id) {
            f.state = State::Taken;
        }
    }

    /// Held fingers go to the app after all, from where they landed.
    fn release_held(&mut self) {
        let mut bottom = false;
        for (&id, f) in self.fingers.iter_mut() {
            if let State::Held(zone) = f.state {
                bottom |= zone == Zone::Bottom;
                f.state = State::App;
                self.touches.push(Touch::Down { id, x: f.x0, y: f.y0 });
                if (f.x, f.y) != (f.x0, f.y0) {
                    self.touches.push(Touch::Move { id, x: f.x, y: f.y });
                }
            }
        }
        if bottom {
            self.events.push(Event::HomeReady(false));
        }
    }

    fn lift_all(&mut self) {
        let mut bottom = false;
        for (&id, f) in self.fingers.iter_mut() {
            if f.state == State::App {
                self.touches.push(Touch::Up { id });
            }
            bottom |= f.state == State::Held(Zone::Bottom);
            f.state = State::Taken;
        }
        if bottom {
            self.events.push(Event::HomeReady(false));
        }
    }

    fn recognized(&mut self, gs: Vec<Gesture>) {
        for g in gs {
            // several fingers became a gesture while the app was following them
            if matches!(g.kind, Kind::MagnetStart | Kind::ThreeLeft | Kind::ThreeRight | Kind::ThreeUp | Kind::ThreeDown) {
                self.lift_all();
            }
            self.events.push(Event::Gesture(g));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const W: f64 = 1440.0;
    const H: f64 = 3168.0;
    const APP: Scene = Scene { keyboard: false, keyboard_top: 1.0, bottom: true, back_left: 20.0 / 480.0, back_right: 20.0 / 480.0, text: None, shells: false };

    struct Hand {
        r: Router,
        t: f64,
        scene: Scene,
    }

    impl Hand {
        fn new(scene: Scene) -> Self {
            Hand { r: Router::new(W, H), t: 0.0, scene }
        }

        fn down(&mut self, id: usize, x: f64, y: f64) {
            self.r.down(id, x, y, self.t, &self.scene);
        }

        fn rest(&mut self, dur: f64) {
            let end = self.t + dur;
            while self.t < end {
                self.t += 0.01;
                self.r.tick(self.t);
            }
        }

        /// From -> to in `dur` seconds, 120 frames per second.
        fn drag(&mut self, id: usize, a: (f64, f64), b: (f64, f64), dur: f64) {
            let n = (dur * 120.0).ceil();
            for i in 1..=n as usize {
                let f = i as f64 / n;
                self.t += dur / n;
                self.r.motion(id, a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, self.t);
            }
        }

        fn up(&mut self, id: usize) {
            self.r.up(id, self.t);
        }

        fn end(&self) -> Option<End> {
            self.r.events.iter().find_map(|e| if let Event::HomeEnd { end, .. } = e { Some(*end) } else { None })
        }
    }

    #[test]
    fn the_app_sees_nothing_of_a_home_swipe() {
        let mut h = Hand::new(APP);
        h.down(0, 700.0, 3150.0);
        h.drag(0, (700.0, 3150.0), (700.0, 2000.0), 0.15);
        h.up(0);
        assert!(h.r.touches.is_empty());
        assert_eq!(h.r.events[0], Event::HomeReady(true));
        assert_eq!(h.r.events[1], Event::HomeStart { side: false });
        assert_eq!(h.end(), Some(End::Home));
    }

    #[test]
    fn home_becomes_recents_in_the_same_swipe() {
        let mut h = Hand::new(APP);
        h.down(0, 700.0, 3150.0);
        h.drag(0, (700.0, 3150.0), (700.0, 2200.0), 0.2);
        h.rest(0.3);
        assert!(h.r.events.contains(&Event::HomePause(true)));
        assert_eq!(h.end(), None); // the finger is still down
        h.up(0);
        assert_eq!(h.end(), Some(End::Recents));
        assert!(h.r.touches.is_empty());
    }

    #[test]
    fn a_pull_from_the_status_bar_is_a_shade_and_a_tap_there_is_the_bars() {
        let mut h = Hand::new(APP);
        h.down(0, 1200.0, 60.0);
        h.drag(0, (1200.0, 60.0), (1210.0, 900.0), 0.2);
        h.up(0);
        assert!(h.r.touches.is_empty());
        let kinds: Vec<Kind> = h.r.events.iter().filter_map(|e| if let Event::Gesture(g) = e { Some(g.kind) } else { None }).collect();
        assert_eq!(kinds[0], Kind::TopPull);
        assert!(kinds.contains(&Kind::BottomPullEnd));
        let mut h = Hand::new(APP);
        h.down(0, 1200.0, 60.0);
        h.up(0);
        assert_eq!(h.r.touches.len(), 2);
        // along the bar, and on the lock screen, at once or as soon as that is clear
        let mut h = Hand::new(APP);
        h.down(0, 200.0, 60.0);
        h.drag(0, (200.0, 60.0), (900.0, 70.0), 0.2);
        assert!(h.r.touches.len() > 2);
        let mut h = Hand::new(Scene { bottom: false, ..APP });
        h.down(0, 200.0, 60.0);
        assert_eq!(h.r.touches.len(), 1);
    }

    #[test]
    fn a_tap_on_the_edge_reaches_the_app_whole() {
        let mut h = Hand::new(APP);
        h.down(0, 700.0, 3150.0);
        assert!(h.r.touches.is_empty());
        h.rest(0.05);
        h.up(0);
        assert_eq!(h.r.touches, [Touch::Down { id: 0, x: 700.0, y: 3150.0 }, Touch::Up { id: 0 }]);
        assert_eq!(h.r.events, [Event::HomeReady(true), Event::HomeReady(false)]);
    }

    #[test]
    fn a_long_press_on_the_edge_reaches_the_app_while_held() {
        let mut h = Hand::new(APP);
        h.down(0, 700.0, 3150.0);
        assert!(h.r.deadline(h.t).unwrap() <= HOLD_BACK);
        h.rest(0.35);
        assert_eq!(h.r.touches, [Touch::Down { id: 0, x: 700.0, y: 3150.0 }]);
        // and stays the app's, wherever it goes
        h.drag(0, (700.0, 3150.0), (700.0, 2000.0), 0.2);
        h.up(0);
        assert_eq!(h.end(), None);
        assert_eq!(h.r.touches.last(), Some(&Touch::Up { id: 0 }));
    }

    #[test]
    fn a_scroll_along_the_side_edge_is_the_apps_and_back_is_not() {
        let mut h = Hand::new(APP);
        h.down(0, 20.0, 1500.0);
        h.drag(0, (20.0, 1500.0), (30.0, 900.0), 0.2);
        h.up(0);
        assert_eq!(h.r.touches[0], Touch::Down { id: 0, x: 20.0, y: 1500.0 });
        assert!(!h.r.events.iter().any(|e| matches!(e, Event::BackStart { .. })));

        let mut h = Hand::new(APP);
        h.down(0, 1430.0, 1500.0);
        h.drag(0, (1430.0, 1500.0), (1100.0, 1520.0), 0.2);
        h.up(0);
        assert!(h.r.touches.is_empty());
        assert!(h.r.events.contains(&Event::BackArmed(true)));
        assert_eq!(h.r.events.last(), Some(&Event::BackEnd { fire: true }));
    }

    #[test]
    fn why_it_was_not_back_is_told() {
        let miss = |x: f64, rest: f64, to: (f64, f64)| {
            let mut h = Hand::new(APP);
            h.down(0, x, 1500.0);
            h.rest(rest);
            h.drag(0, (x, 1500.0), to, 0.2);
            h.up(0);
            h.r.events.iter().find_map(|e| if let Event::BackMissed { left, why } = e { Some((*left, *why)) } else { None })
        };
        assert_eq!(miss(90.0, 0.0, (500.0, 1520.0)), Some((true, Miss::Inside(90.0 / W))));
        assert_eq!(miss(W - 30.0, 0.6, (1000.0, 1520.0)), Some((false, Miss::Rested)));
        assert_eq!(miss(20.0, 0.0, (30.0, 900.0)), None); // a scroll
        assert_eq!(miss(700.0, 0.0, (1100.0, 1500.0)), None); // nowhere near
    }

    #[test]
    fn the_hand_that_holds_the_phone_does_not_stop_the_swipes() {
        let mut h = Hand::new(APP);
        h.down(3, W - 10.0, 2200.0);
        h.rest(0.6);
        h.down(0, 20.0, 1500.0);
        h.drag(0, (20.0, 1500.0), (500.0, 1520.0), 0.2);
        h.up(0);
        assert_eq!(h.r.events.last(), Some(&Event::BackEnd { fire: true }));
        h.down(0, 700.0, 3150.0);
        h.drag(0, (700.0, 3150.0), (700.0, 2000.0), 0.15);
        h.up(0);
        assert_eq!(h.end(), Some(End::Home));
        // a finger that only just landed there is one of two
        let mut h = Hand::new(APP);
        h.down(3, W - 10.0, 2200.0);
        h.down(0, 20.0, 1500.0);
        h.drag(0, (20.0, 1500.0), (500.0, 1520.0), 0.2);
        h.up(0);
        assert!(!h.r.events.iter().any(|e| matches!(e, Event::BackStart { .. })));
    }

    #[test]
    fn keys_at_the_edge_type_sooner_than_an_app_gets_a_rest() {
        let keys = Scene { keyboard: true, keyboard_top: 0.7, back_left: 28.0 / 480.0, ..APP };
        let first_touch = |x: f64, y: f64| {
            let mut h = Hand::new(keys);
            h.down(0, x, y);
            while h.r.touches.is_empty() {
                h.rest(0.01);
            }
            h.t
        };
        assert!(first_touch(10.0, 2600.0) < 0.35);
        assert_eq!(first_touch(75.0, 2600.0), 0.0); // 25 px in: the strip is narrower there
        assert!(first_touch(75.0, 1500.0) > 0.4);
    }

    #[test]
    fn an_edge_the_app_keeps_is_passed_on_at_once() {
        let mut h = Hand::new(Scene { back_left: 0.0, ..APP });
        h.down(0, 5.0, 1500.0);
        assert_eq!(h.r.touches.len(), 1);
    }

    #[test]
    fn sideways_along_the_edge_but_not_a_slider_above_it() {
        let mut h = Hand::new(APP);
        h.down(0, 500.0, 3150.0);
        h.drag(0, (500.0, 3150.0), (1100.0, 3140.0), 0.12);
        h.up(0);
        assert_eq!(h.r.events[1], Event::HomeStart { side: true });
        assert_eq!(h.end(), Some(End::Prev));
        let mut h = Hand::new(APP);
        h.down(0, 500.0, 3060.0);
        h.drag(0, (500.0, 3060.0), (1100.0, 3055.0), 0.12);
        h.up(0);
        assert_eq!(h.end(), None);
        assert!(h.r.touches.len() > 2);
    }

    #[test]
    fn the_keyboards_lowest_row_types_without_delay() {
        let mut h = Hand::new(Scene { keyboard: true, ..APP });
        h.down(0, 700.0, 3060.0);
        assert_eq!(h.r.touches.len(), 1);
    }

    #[test]
    fn typing_with_two_thumbs_keeps_the_order() {
        let mut h = Hand::new(Scene { keyboard: true, ..APP });
        h.down(0, 700.0, 3160.0); // held
        h.down(1, 300.0, 2800.0);
        let downs: Vec<usize> = h.r.touches.iter().map(|t| if let Touch::Down { id, .. } = t { *id } else { 9 }).collect();
        assert_eq!(downs, [0, 1]);
    }

    const TERMINAL: Scene = Scene { text: Some([0.0, 150.0, W, 3100.0]), ..APP };

    fn holds(r: &Router) -> Vec<Event> {
        r.events.iter().filter(|e| matches!(e, Event::HoldStart { .. } | Event::HoldMove { .. } | Event::HoldEnd(_))).copied().collect()
    }

    #[test]
    fn a_rest_on_a_text_is_the_shells_and_the_app_sees_nothing_of_it() {
        let mut h = Hand::new(TERMINAL);
        h.down(0, 700.0, 1500.0);
        h.rest(0.25);
        assert!(h.r.touches.is_empty() && holds(&h.r).is_empty());
        h.rest(0.1);
        assert_eq!(holds(&h.r), [Event::HoldStart { x: 700.0, y: 1500.0, rested: true }]);
        h.r.motion(0, 700.0, 1200.0, h.t);
        h.down(1, 300.0, 900.0); // ignored
        h.up(1);
        h.up(0);
        assert_eq!(holds(&h.r)[1..], [Event::HoldMove { x: 700.0, y: 1200.0 }, Event::HoldEnd(true)]);
        assert!(h.r.touches.is_empty());
    }

    #[test]
    fn a_tap_and_a_scroll_on_a_text_are_the_apps() {
        let mut h = Hand::new(TERMINAL);
        h.down(0, 700.0, 1500.0);
        h.rest(0.1);
        h.up(0);
        assert_eq!(h.r.touches, [Touch::Down { id: 0, x: 700.0, y: 1500.0 }, Touch::Up { id: 0 }]);
        h.r.touches.clear();
        h.down(0, 700.0, 1500.0);
        h.drag(0, (700.0, 1500.0), (700.0, 1000.0), 0.2);
        h.rest(1.0); // it rests, but it is a scroll
        h.up(0);
        assert_eq!(h.r.touches[0], Touch::Down { id: 0, x: 700.0, y: 1500.0 });
        assert!(h.r.touches.len() > 10 && holds(&h.r).is_empty());
    }

    #[test]
    fn at_the_side_of_a_text_back_and_the_rest_both_work() {
        let mut h = Hand::new(TERMINAL);
        h.down(0, 20.0, 1500.0);
        h.drag(0, (20.0, 1500.0), (500.0, 1520.0), 0.2);
        h.up(0);
        assert_eq!(h.r.events.last(), Some(&Event::BackEnd { fire: true }));
        let mut h = Hand::new(TERMINAL);
        h.down(0, 20.0, 1500.0);
        h.rest(0.6);
        assert!(matches!(holds(&h.r)[..], [Event::HoldStart { rested: true, .. }]));
        // and outside of the text the long press is the app's, as ever
        let mut h = Hand::new(Scene { text: Some([0.0, 150.0, W, 1000.0]), ..APP });
        h.down(0, 700.0, 1500.0);
        assert_eq!(h.r.touches.len(), 1);
    }

    #[test]
    fn what_the_shell_has_over_the_app_gets_the_finger_at_once() {
        let mut h = Hand::new(Scene { shells: true, ..TERMINAL });
        h.down(0, 20.0, 1500.0); // on the Back strip too
        h.drag(0, (20.0, 1500.0), (500.0, 1520.0), 0.1);
        h.up(0);
        let seen = holds(&h.r);
        assert_eq!(seen[0], Event::HoldStart { x: 20.0, y: 1500.0, rested: false });
        assert_eq!(seen.last(), Some(&Event::HoldEnd(true)));
        assert!(h.r.touches.is_empty());
        // but never the way home
        h.down(0, 700.0, 3150.0);
        h.drag(0, (700.0, 3150.0), (700.0, 2000.0), 0.15);
        h.up(0);
        assert_eq!(h.end(), Some(End::Home));
        // and the screen going dark calls it off
        h.down(0, 700.0, 1500.0);
        h.r.abandon();
        assert_eq!(h.r.events.last(), Some(&Event::HoldEnd(false)));
    }

    #[test]
    fn a_second_finger_during_a_swipe_is_ignored() {
        let mut h = Hand::new(APP);
        h.down(0, 700.0, 3150.0);
        h.drag(0, (700.0, 3150.0), (700.0, 2400.0), 0.1);
        h.down(1, 300.0, 1000.0);
        h.up(1);
        h.drag(0, (700.0, 2400.0), (700.0, 1800.0), 0.1);
        h.up(0);
        assert!(h.r.touches.is_empty());
        assert_eq!(h.end(), Some(End::Home));
    }

    #[test]
    fn the_rescue_hold_and_the_corner_diagonal_still_work() {
        let mut h = Hand::new(APP);
        h.down(0, 60.0, 3120.0);
        h.down(1, 1400.0, 3120.0);
        h.rest(1.0);
        h.up(0);
        h.up(1);
        assert!(h.r.events.iter().any(|e| matches!(e, Event::Gesture(g) if g.kind == Kind::Rescue)));

        let mut h = Hand::new(APP);
        h.down(0, 40.0, 3150.0);
        h.drag(0, (40.0, 3150.0), (400.0, 2750.0), 0.15);
        h.up(0);
        assert!(h.r.events.iter().any(|e| matches!(e, Event::Gesture(g) if g.kind == Kind::CornerLeft)));
        assert!(h.r.touches.is_empty());
        assert_eq!(h.end(), None);
    }

    #[test]
    fn three_fingers_leave_the_app_lifted_not_stuck() {
        let mut h = Hand::new(APP);
        for (id, x) in [(0, 400.0), (1, 700.0), (2, 1000.0)] {
            h.down(id, x, 1500.0);
        }
        for i in 1..=20 {
            h.t += 0.008;
            for (id, x) in [(0, 400.0), (1, 700.0), (2, 1000.0)] {
                h.r.motion(id, x, 1500.0 + 20.0 * i as f64, h.t);
            }
        }
        for id in 0..3 {
            h.up(id);
        }
        let ups = h.r.touches.iter().filter(|t| matches!(t, Touch::Up { .. })).count();
        assert_eq!(ups, 3); // once each
        assert_eq!(h.r.events.iter().filter(|e| matches!(e, Event::Gesture(_))).count(), 1);
    }

    #[test]
    fn going_dark_lifts_the_apps_fingers_and_calls_a_swipe_off() {
        let mut h = Hand::new(APP);
        h.down(0, 700.0, 1500.0);
        h.r.abandon();
        h.drag(0, (700.0, 1500.0), (700.0, 1000.0), 0.1);
        h.up(0);
        assert_eq!(h.r.touches.len(), 2); // down, up
        assert_eq!(h.r.touches[1], Touch::Up { id: 0 });
        h.r.events.clear();
        h.down(0, 700.0, 3150.0);
        h.drag(0, (700.0, 3150.0), (700.0, 2400.0), 0.1);
        h.r.abandon();
        assert_eq!(h.end(), Some(End::Cancel));
    }
}
