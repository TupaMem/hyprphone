//! Touch gesture recognizer: pointer events in, gestures out.
//!
//! Zones and distances are fractions of the shorter input side, so any
//! coordinate unit works (raw digitizer units or pixels).
//! Input that belongs to the app (taps, 1-finger drags, 2-finger scroll and
//! pinch in the centre) produces no gesture.
use std::collections::BTreeMap;

pub const EDGE: f64 = 0.05; // edge zone (top, sides)
/// Where the swipe down starts: the status bar (real fingers land well below the rim).
pub const TOP_EDGE: f64 = 0.12;
/// Bottom edge zone for the swipe up (home, Recents, the drawer; router.rs): twice the
/// other edges, about 48 px of a 480 px wide phone screen.
pub const BOTTOM_EDGE: f64 = 0.10;
pub const CORNER: f64 = 0.15; // bottom corner square
pub const TRIPLE: f64 = 0.10; // how far all three fingers of a swipe move before it counts
pub const SWIPE: f64 = 0.12; // minimal swipe length
pub const SLOP: f64 = 0.02; // movement below this counts as "finger at rest"
pub const HOLD: f64 = 0.3; // seconds a finger rests before it becomes an anchor or magnet
pub const RESCUE_HOLD: f64 = 0.8; // seconds both bottom corners are held for the rescue picker
pub const PULL_REST: f64 = 0.08; // seconds without motion before a lift counts as no fling
/// The lift speed is taken over the last positions within this time: long enough for one
/// uneven report not to matter, short enough to be the speed of the lift.
const SPEED_WINDOW: f64 = 0.06;
const TRAIL: usize = 16; // 60 ms at 240 reports a second

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    EdgeDownTop,
    CornerLeft,
    CornerRight,
    AnchorNext,
    AnchorPrev,
    MagnetStart,
    MagnetDrag,
    MagnetRelease,
    /// Three fingers moving the same way (sent once, while they are still down).
    ThreeLeft,
    ThreeRight,
    ThreeUp,
    ThreeDown,
    /// One finger held still in each bottom corner: opens the rescue app picker,
    /// which works without the shell.
    Rescue,
    /// One finger moving up, every frame, so the app drawer can follow it: from anywhere
    /// between the top edge and the bottom edge (engine.rs streams it only on an empty
    /// desktop; the bottom edge itself is nav.rs). `dx` is where the finger came down and
    /// `dy` where it is now, as fractions of the screen height (0 top, 1 bottom).
    BottomPull,
    /// The same down from the top edge, for the shades; `side` is where it started across
    /// the screen (0 left, 1 right).
    TopPull,
    /// That finger lifted: `dy` as above, `dx` its upward speed in screens per second
    /// (0 when it rested before lifting).
    BottomPullEnd,
    /// Another finger came down during the pull.
    BottomPullCancel,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Edge {
    Left,
    Right,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Gesture {
    pub kind: Kind,
    pub t: f64,
    pub dx: f64,
    pub dy: f64,
    pub side: f64,
    /// Set while a magnet (held window) touches a side.
    pub edge: Option<Edge>,
}

impl Gesture {
    fn at(kind: Kind, t: f64) -> Self {
        Gesture { kind, t, dx: 0.0, dy: 0.0, side: 0.0, edge: None }
    }
}

#[derive(Debug, Clone, Copy)]
struct Contact {
    x0: f64,
    y0: f64,
    t0: f64, // touch down
    x: f64,
    y: f64,
    t: f64, // last event, or lift time once up
    ax: f64, // rest anchor: where the finger last moved beyond SLOP
    ay: f64,
    at: f64, // ... and when
    up: bool,
    last_move: f64, // the last motion before the lift
    trail: [(f64, f64); TRAIL], // the last positions (t, y), for the lift speed
    seen: usize,
}

impl Contact {
    fn new(x: f64, y: f64, t: f64) -> Self {
        Contact { x0: x, y0: y, t0: t, x, y, t, ax: x, ay: y, at: t, up: false, last_move: t, trail: [(t, y); TRAIL], seen: 1 }
    }

    /// Speed up at the last motion, units per second: the slope of the line that fits the
    /// recent positions best.
    fn speed(&self) -> f64 {
        let recent: Vec<_> = self.trail[..self.seen.min(TRAIL)].iter().filter(|p| self.last_move - p.0 <= SPEED_WINDOW).collect();
        let n = recent.len() as f64;
        let (mt, my) = (recent.iter().map(|p| p.0).sum::<f64>() / n, recent.iter().map(|p| p.1).sum::<f64>() / n);
        let var: f64 = recent.iter().map(|p| (p.0 - mt).powi(2)).sum();
        if var < 1e-9 { 0.0 } else { -recent.iter().map(|p| (p.0 - mt) * (p.1 - my)).sum::<f64>() / var }
    }
}

fn centroid(points: &[(f64, f64)]) -> (f64, f64) {
    let n = points.len() as f64;
    let (sx, sy) = points.iter().fold((0.0, 0.0), |(ax, ay), (x, y)| (ax + x, ay + y));
    (sx / n, sy / n)
}

pub struct Recognizer {
    w: f64,
    h: f64,
    s: f64,
    contacts: BTreeMap<usize, Contact>, // all contacts of the current session
    magnet: bool,
    pulling: Option<Kind>, // the pull that streams for the only finger of the session
    muted: bool,   // these fingers belong to another gesture until all of them are up
}

impl Recognizer {
    pub fn new(width: f64, height: f64) -> Self {
        Recognizer { w: width, h: height, s: width.min(height), contacts: BTreeMap::new(), magnet: false, pulling: None, muted: false }
    }

    /// The fingers on the screen are taken by another gesture: nothing comes of them here.
    pub fn mute(&mut self) {
        self.muted = true;
        self.pulling = None;
        self.magnet = false;
    }

    pub fn down(&mut self, id: usize, x: f64, y: f64, t: f64) -> Vec<Gesture> {
        if self.contacts.values().all(|c| c.up) {
            // first finger of a new session
            self.contacts.clear();
            self.magnet = false;
            self.pulling = None;
            self.muted = false;
        }
        self.contacts.insert(id, Contact::new(x, y, t));
        if self.pulling.take().is_some() {
            return vec![Gesture::at(Kind::BottomPullCancel, t)];
        }
        Vec::new()
    }

    pub fn motion(&mut self, id: usize, x: f64, y: f64, t: f64) -> Vec<Gesture> {
        match self.contacts.get(&id) {
            Some(c) if !c.up => {}
            _ => return Vec::new(),
        }
        if self.muted {
            return Vec::new();
        }
        let active: Vec<Contact> = self.contacts.values().filter(|c| !c.up).copied().collect();
        let entering = !self.magnet && active.len() == 3 && active.iter().all(|k| t - k.at >= HOLD);
        if entering {
            self.magnet = true;
        }
        let before = centroid(&self.points(false));
        let s = self.s;
        if let Some(c) = self.contacts.get_mut(&id) {
            c.trail[c.seen % TRAIL] = (t, y);
            c.seen += 1;
            c.last_move = t;
            c.x = x;
            c.y = y;
            c.t = t;
            if (x - c.ax).hypot(y - c.ay) > SLOP * s {
                c.ax = x;
                c.ay = y;
                c.at = t;
            }
        }
        if !self.magnet {
            if let Some(kind) = self.triple() {
                self.mute();
                return vec![Gesture::at(kind, t)];
            }
            return self.pull(id, t);
        }
        let mut out = Vec::new();
        if entering {
            out.push(Gesture::at(Kind::MagnetStart, t));
        }
        let after = centroid(&self.points(false));
        let xs = self.points(false).iter().map(|p| p.0).collect::<Vec<f64>>();
        let min_x = xs.iter().cloned().fold(f64::INFINITY, f64::min);
        let max_x = xs.iter().cloned().fold(f64::NEG_INFINITY, f64::max);
        let edge = if min_x <= EDGE * self.s {
            Some(Edge::Left)
        } else if max_x >= self.w - EDGE * self.s {
            Some(Edge::Right)
        } else {
            None
        };
        out.push(Gesture { kind: Kind::MagnetDrag, t, dx: after.0 - before.0, dy: after.1 - before.1, side: 0.0, edge });
        out
    }

    pub fn up(&mut self, id: usize, t: f64) -> Vec<Gesture> {
        match self.contacts.get_mut(&id) {
            Some(c) => {
                c.up = true;
                c.t = t;
            }
            None => return Vec::new(),
        }
        if self.contacts.values().any(|c| !c.up) {
            return Vec::new();
        }
        if self.muted {
            return Vec::new();
        }
        if self.magnet {
            return vec![Gesture::at(Kind::MagnetRelease, t)];
        }
        let cs: Vec<Contact> = self.contacts.values().copied().collect();
        let mut out = Vec::new();
        if self.pulling.take().is_some() {
            let c = &cs[0];
            // c.t is the lift time now; a finger that rested before lifting flings nothing
            let speed = if t - c.last_move > PULL_REST { 0.0 } else { c.speed() / self.h };
            out.push(Gesture { kind: Kind::BottomPullEnd, t, dx: speed, dy: c.y / self.h, side: 0.0, edge: None });
        }
        out.extend(self.classify(&cs));
        out
    }

    /// Three fingers, all moved TRIPLE the same way.
    fn triple(&self) -> Option<Kind> {
        let cs: Vec<&Contact> = self.contacts.values().collect();
        if cs.len() != 3 || cs.iter().any(|c| c.up) {
            return None;
        }
        let far = |f: &dyn Fn(&Contact) -> (f64, f64)| {
            cs.iter().all(|c| {
                let (along, across) = f(c);
                along >= TRIPLE * self.s && along >= 1.5 * across.abs()
            })
        };
        if far(&|c| (c.x0 - c.x, c.y - c.y0)) {
            Some(Kind::ThreeLeft)
        } else if far(&|c| (c.x - c.x0, c.y - c.y0)) {
            Some(Kind::ThreeRight)
        } else if far(&|c| (c.y0 - c.y, c.x - c.x0)) {
            Some(Kind::ThreeUp)
        } else if far(&|c| (c.y - c.y0, c.x - c.x0)) {
            Some(Kind::ThreeDown)
        } else {
            None
        }
    }

    /// The only finger of the session moves up from the middle of the screen, or down from
    /// the top edge: stream its height so the drawer or a shade can follow it.
    fn pull(&mut self, id: usize, t: f64) -> Vec<Gesture> {
        if self.contacts.len() != 1 {
            return Vec::new();
        }
        let Some(c) = self.contacts.get(&id) else { return Vec::new() };
        let (s, h) = (self.s, self.h);
        if self.pulling.is_none() {
            let (dx, up) = (c.x - c.x0, c.y0 - c.y);
            let top = c.y0 <= TOP_EDGE * s;
            let middle = !top && c.y0 < h - BOTTOM_EDGE * s;
            // only a clearly vertical drag, so a sideways or diagonal one stays the app's
            // (or the shell's)
            self.pulling = if middle && up > 1.5 * SLOP * s && dx.abs() < 0.6 * up {
                Some(Kind::BottomPull)
            } else if top && -up > SLOP * s && dx.abs() < -up {
                Some(Kind::TopPull)
            } else {
                None
            };
        }
        let Some(kind) = self.pulling else { return Vec::new() };
        vec![Gesture { kind, t, dx: c.y0 / h, dy: c.y / h, side: c.x0 / self.w, edge: None }]
    }

    /// Positions of the active contacts (or of all contacts when `all` is set).
    fn points(&self, all: bool) -> Vec<(f64, f64)> {
        self.contacts.values().filter(|c| all || !c.up).map(|c| (c.x, c.y)).collect()
    }

    fn classify(&self, cs: &[Contact]) -> Vec<Gesture> {
        match cs.len() {
            1 => self.one(&cs[0]),
            2 => self.two(cs),
            _ => Vec::new(),
        }
    }

    fn one(&self, c: &Contact) -> Vec<Gesture> {
        let (s, w, h) = (self.s, self.w, self.h);
        let (dx, dy) = (c.x - c.x0, c.y - c.y0);
        let up = -dy;
        let mut out = Vec::new();
        if dx.hypot(dy) < SWIPE * s {
            return out; // tap: app input
        }
        let corner = CORNER * s;
        if c.y0 >= h - corner && up >= SWIPE * s {
            if c.x0 <= corner && dx >= 0.5 * up {
                out.push(Gesture::at(Kind::CornerLeft, c.t));
            }
            if c.x0 >= w - corner && -dx >= 0.5 * up {
                out.push(Gesture::at(Kind::CornerRight, c.t));
            }
        }
        if c.y0 <= TOP_EDGE * s && dy >= SWIPE * s && dy.abs() >= dx.abs() {
            out.push(Gesture { side: c.x0 / w, ..Gesture::at(Kind::EdgeDownTop, c.t) });
        }
        out
    }

    fn two(&self, cs: &[Contact]) -> Vec<Gesture> {
        if self.rescue(cs) {
            return vec![Gesture::at(Kind::Rescue, cs[0].t.max(cs[1].t))];
        }
        for (holder, mover) in [(&cs[0], &cs[1]), (&cs[1], &cs[0])] {
            let still = (holder.x - holder.x0).hypot(holder.y - holder.y0) < SLOP * self.s;
            if !(still && holder.t - holder.t0 >= HOLD) {
                continue;
            }
            let (dx, dy) = (mover.x - mover.x0, mover.y - mover.y0);
            if dx.abs() >= SWIPE * self.s && dx.abs() >= 2.0 * dy.abs() {
                let kind = if dx < 0.0 { Kind::AnchorNext } else { Kind::AnchorPrev };
                return vec![Gesture::at(kind, mover.t)];
            }
        }
        Vec::new() // both fingers move: scroll or pinch inside the app
    }

    /// Both fingers rest in opposite bottom corners at the same time for RESCUE_HOLD.
    fn rescue(&self, cs: &[Contact]) -> bool {
        let corner = CORNER * self.s;
        let in_corner = |c: &Contact, left: bool| {
            c.y0 >= self.h - corner && if left { c.x0 <= corner } else { c.x0 >= self.w - corner }
        };
        let still = |c: &Contact| (c.x - c.x0).hypot(c.y - c.y0) < 2.0 * SLOP * self.s;
        let (a, b) = (&cs[0], &cs[1]);
        let corners = (in_corner(a, true) && in_corner(b, false)) || (in_corner(a, false) && in_corner(b, true));
        let together = a.t.min(b.t) - a.t0.max(b.t0);
        corners && still(a) && still(b) && together >= RESCUE_HOLD
    }

}

#[cfg(test)]
mod tests {
    use super::*;

    const W: f64 = 1080.0;
    const H: f64 = 2400.0;

    /// (time, is_down, is_up, x, y) for one finger; `id` is assigned by `run`.
    type Step = (f64, u8, f64, f64);

    /// One finger: touches at `from`, rests `hold` s, moves to `to` in `dur` s, lifts.
    fn finger(from: (f64, f64), to: (f64, f64), start: f64, hold: f64, dur: f64, steps: usize) -> Vec<Step> {
        let mut out = vec![(start, 0, from.0, from.1)];
        for i in 1..=steps {
            let f = i as f64 / steps as f64;
            out.push((start + hold + dur * f, 1, from.0 + (to.0 - from.0) * f, from.1 + (to.1 - from.1) * f));
        }
        out.push((start + hold + dur, 2, to.0, to.1));
        out
    }

    fn quick(from: (f64, f64), to: (f64, f64)) -> Vec<Step> {
        finger(from, to, 0.0, 0.0, 0.3, 6)
    }

    /// Feeds all fingers through one recognizer, ordered by time.
    fn run(fingers: Vec<Vec<Step>>) -> Vec<Gesture> {
        let mut events: Vec<(f64, usize, u8, f64, f64)> = Vec::new();
        for (id, f) in fingers.into_iter().enumerate() {
            events.extend(f.into_iter().map(|(t, k, x, y)| (t, id, k, x, y)));
        }
        events.sort_by(|a, b| a.0.total_cmp(&b.0));
        let mut rec = Recognizer::new(W, H);
        let mut out = Vec::new();
        for (t, id, kind, x, y) in events {
            out.extend(match kind {
                0 => rec.down(id, x, y, t),
                1 => rec.motion(id, x, y, t),
                _ => rec.up(id, t),
            });
        }
        out
    }

    /// The gestures without the drawer's pull stream.
    fn kinds(gs: &[Gesture]) -> Vec<Kind> {
        let stream = [Kind::BottomPull, Kind::TopPull, Kind::BottomPullEnd, Kind::BottomPullCancel];
        gs.iter().map(|g| g.kind).filter(|k| !stream.contains(k)).collect()
    }

    #[test]
    fn the_bottom_edge_is_not_the_recognizers() {
        assert!(run(vec![quick((540.0, 2390.0), (540.0, 1200.0))]).is_empty());
        assert!(run(vec![quick((540.0, 2310.0), (540.0, 1950.0))]).is_empty());
    }

    #[test]
    fn a_pull_from_the_middle_streams_then_ends() {
        let gs = run(vec![quick((540.0, 1500.0), (540.0, 900.0))]);
        let pulls: Vec<&Gesture> = gs.iter().filter(|g| g.kind == Kind::BottomPull).collect();
        assert!(pulls.len() >= 4);
        assert!(pulls.windows(2).all(|p| p[1].dy < p[0].dy)); // follows the finger up
        assert!((pulls[0].dx - 1500.0 / H).abs() < 1e-9); // and carries where it started
        let end = gs.last().unwrap();
        assert_eq!(end.kind, Kind::BottomPullEnd);
        assert!((end.dy - 900.0 / H).abs() < 1e-9);
        assert!(end.dx > 0.0); // moving up
    }

    #[test]
    fn three_fingers_the_same_way() {
        let swipe = |dx: f64, dy: f64| -> Vec<Gesture> {
            run([300.0, 500.0, 700.0].iter().map(|&x| quick((x, 1200.0), (x + dx, 1200.0 + dy))).collect())
        };
        assert_eq!(kinds(&swipe(-250.0, 10.0)), [Kind::ThreeLeft]);
        assert_eq!(kinds(&swipe(250.0, 10.0)), [Kind::ThreeRight]);
        assert_eq!(kinds(&swipe(0.0, -300.0)), [Kind::ThreeUp]);
        assert_eq!(kinds(&swipe(0.0, 300.0)), [Kind::ThreeDown]);
        assert!(kinds(&swipe(20.0, 30.0)).is_empty());
    }

    #[test]
    fn no_pull_from_corners_top_or_sideways() {
        let gs = run(vec![quick((20.0, 2390.0), (300.0, 2100.0))]);
        assert!(!gs.iter().any(|g| g.kind == Kind::BottomPull));
        let gs = run(vec![quick((540.0, 30.0), (540.0, 10.0))]);
        assert!(!gs.iter().any(|g| g.kind == Kind::BottomPull));
        let gs = run(vec![quick((300.0, 1500.0), (800.0, 1300.0))]);
        assert!(!gs.iter().any(|g| g.kind == Kind::BottomPull));
    }

    #[test]
    fn a_rest_before_lifting_ends_with_no_speed() {
        let mut f = finger((540.0, 2000.0), (540.0, 1500.0), 0.0, 0.0, 0.3, 6);
        let lift = f.pop().unwrap();
        f.push((lift.0 + 0.3, 2, lift.2, lift.3));
        let gs = run(vec![f]);
        let end = gs.iter().find(|g| g.kind == Kind::BottomPullEnd).unwrap();
        assert_eq!(end.dx, 0.0);
    }

    #[test]
    fn bottom_corner_diagonal() {
        assert_eq!(kinds(&run(vec![quick((20.0, 2390.0), (300.0, 2100.0))])), [Kind::CornerLeft]);
        assert_eq!(kinds(&run(vec![quick((1060.0, 2390.0), (780.0, 2100.0))])), [Kind::CornerRight]);
    }

    #[test]
    fn a_pull_from_the_top_says_where_it_started() {
        let gs = run(vec![quick((900.0, 100.0), (900.0, 500.0))]);
        assert_eq!(gs[0].kind, Kind::TopPull);
        assert!(gs[0].side > 0.8 && gs[0].dy > gs[0].dx);
        assert_eq!(gs[gs.len() - 2].kind, Kind::BottomPullEnd);
        assert!(gs[gs.len() - 2].dx < 0.0); // moving down
        assert_eq!((gs.last().unwrap().kind, gs.last().unwrap().side > 0.8), (Kind::EdgeDownTop, true));
        // along the status bar it is nobody's
        assert!(run(vec![quick((300.0, 60.0), (800.0, 90.0))]).is_empty());
    }

    #[test]
    fn the_lift_speed_is_the_fingers_over_an_uneven_report() {
        // 0.5 s down from the top edge at 800 units/s
        let mut f = finger((400.0, 50.0), (400.0, 450.0), 0.0, 0.0, 0.5, 60);
        let n = f.len();
        f[n - 3].3 += 6.0; // one report off by a few units
        let gs = run(vec![f]);
        let end = gs.iter().find(|g| g.kind == Kind::BottomPullEnd).unwrap();
        assert!((end.dx * H + 800.0).abs() < 60.0, "up {}", end.dx * H);
    }

    #[test]
    fn top_edge_swipe_down() {
        assert_eq!(kinds(&run(vec![quick((540.0, 10.0), (540.0, 400.0))])), [Kind::EdgeDownTop]);
    }

    #[test]
    fn tap_and_two_finger_scroll_stay_in_app() {
        assert!(run(vec![quick((540.0, 1200.0), (541.0, 1201.0))]).is_empty());
        assert!(run(vec![quick((400.0, 1200.0), (400.0, 900.0)), quick((700.0, 1200.0), (700.0, 900.0))]).is_empty());
    }

    #[test]
    fn resting_finger_plus_swipe_is_anchor() {
        let holder = finger((300.0, 1200.0), (300.0, 1200.0), 0.0, 0.0, 3.0, 1);
        let mover = quick((900.0, 1400.0), (300.0, 1400.0));
        assert_eq!(kinds(&run(vec![holder.clone(), mover])), [Kind::AnchorNext]);
        let mover = quick((300.0, 1400.0), (900.0, 1400.0));
        assert_eq!(kinds(&run(vec![holder, mover])), [Kind::AnchorPrev]);
    }

    #[test]
    fn both_bottom_corners_held_open_rescue() {
        let left = finger((40.0, 2360.0), (42.0, 2358.0), 0.0, 1.0, 0.1, 1);
        let right = finger((1040.0, 2360.0), (1040.0, 2362.0), 0.1, 1.0, 0.1, 1);
        assert_eq!(kinds(&run(vec![left.clone(), right])), [Kind::Rescue]);
        // too short
        let right = finger((1040.0, 2360.0), (1040.0, 2360.0), 0.1, 0.3, 0.1, 1);
        assert!(run(vec![left.clone(), right]).is_empty());
        // second finger not in the other corner
        let middle = finger((540.0, 2360.0), (540.0, 2360.0), 0.1, 1.0, 0.1, 1);
        assert!(run(vec![left, middle]).is_empty());
    }

    #[test]
    fn held_three_fingers_drag_to_edge() {
        let drag: Vec<_> = [200.0, 300.0, 400.0]
            .iter()
            .map(|&x| finger((x, 1200.0), (x + 650.0, 1200.0), 0.0, 0.4, 0.5, 10))
            .collect();
        let gs = run(drag);
        assert_eq!(gs.first().unwrap().kind, Kind::MagnetStart);
        assert_eq!(gs.last().unwrap().kind, Kind::MagnetRelease);
        assert!(gs.iter().any(|g| g.kind == Kind::MagnetDrag && g.edge == Some(Edge::Right)));
    }
}
