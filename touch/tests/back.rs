//! Does Back fire for the swipes of a real thumb, and only for them? Each line is a swipe as
//! a hand makes it, played through the router at 120 reports a second.
use touch_shell::router::{Event, Router, Scene, Touch};

const W: f64 = 1440.0;
const H: f64 = 3168.0;
/// Raw units of the digitizer in one logical px.
const PX: f64 = W / 480.0;

fn scene() -> Scene {
    let strip = touch_shell::back::Rules::parse(None).strip / 480.0;
    Scene { keyboard: false, keyboard_top: 1.0, bottom: true, back_left: strip, back_right: strip, text: None, shells: false }
}

/// From the left edge, lengths in logical px, times in ms.
#[derive(Clone, Copy)]
struct Swipe {
    /// Where the finger lands: from the edge, from the top.
    x: f64,
    y: f64,
    /// It rests there first.
    rest: f64,
    length: f64,
    time: f64,
    /// Degrees from the horizontal at the start and at the end: a thumb turns on its joint.
    from: f64,
    to: f64,
}

const PLAIN: Swipe = Swipe { x: 8.0, y: 600.0, rest: 0.0, length: 120.0, time: 150.0, from: 0.0, to: 0.0 };

/// Whether Back fired, and whether the app got the finger.
fn play(s: Swipe, right: bool, scene: &Scene) -> (bool, bool) {
    let mut r = Router::new(W, H);
    let place = |x: f64, y: f64| (if right { W - x * PX } else { x * PX }, y * PX);
    let (mut x, mut y, mut t) = (s.x, s.y, 0.0);
    let (px, py) = place(x, y);
    r.down(0, px, py, t, scene);
    let rest = (s.rest / 1000.0 * 120.0) as usize;
    for _ in 0..rest {
        t += 1.0 / 120.0;
        r.tick(t);
    }
    let n = (s.time / 1000.0 * 120.0).round().max(1.0);
    for i in 0..n as usize {
        t += 1.0 / 120.0;
        let angle = (s.from + (s.to - s.from) * (i as f64 + 0.5) / n).to_radians();
        x += angle.cos() * s.length / n;
        y += angle.sin() * s.length / n;
        let (px, py) = place(x, y);
        r.motion(0, px, py, t);
        r.tick(t);
    }
    r.up(0, t + 0.004);
    let app = r.touches.iter().any(|t| matches!(t, Touch::Down { .. }));
    (r.events.contains(&Event::BackEnd { fire: true }), app)
}

#[test]
fn swipes_that_mean_back() {
    let swipes = [
        ("plain", PLAIN),
        ("a quick flick", Swipe { length: 30.0, time: 50.0, ..PLAIN }),
        ("short and unhurried", Swipe { length: 40.0, time: 350.0, ..PLAIN }),
        ("landing 25 px in", Swipe { x: 25.0, ..PLAIN }),
        ("an arc that begins steeply", Swipe { from: 62.0, to: 5.0, length: 110.0, ..PLAIN }),
        ("an arc that ends steeply", Swipe { from: 5.0, to: 75.0, length: 110.0, ..PLAIN }),
        ("aslant", Swipe { from: 50.0, to: 50.0, ..PLAIN }),
        ("after a short rest", Swipe { rest: 380.0, ..PLAIN }),
        ("slowly from the first px", Swipe { length: 90.0, time: 1200.0, ..PLAIN }),
        ("low, beside the corner", Swipe { y: 1000.0, ..PLAIN }),
        ("lower still, above the home bar", Swipe { y: 1020.0, ..PLAIN }),
    ];
    for (name, s) in swipes {
        for right in [false, true] {
            assert_eq!(play(s, right, &scene()), (true, false), "{name}, from the right: {right}");
            let up = Swipe { from: -s.from, to: -s.to, ..s };
            assert_eq!(play(up, right, &scene()), (true, false), "{name}, upwards, from the right: {right}");
        }
    }
}

#[test]
fn swipes_that_are_the_apps() {
    let swipes = [
        ("a scroll", Swipe { from: 88.0, to: 80.0, length: 300.0, ..PLAIN }),
        ("a scroll that leans", Swipe { from: 68.0, to: 68.0, length: 300.0, ..PLAIN }),
        ("a slider 40 px in", Swipe { x: 40.0, ..PLAIN }),
        ("a long press, then a drag", Swipe { rest: 600.0, ..PLAIN }),
        ("outwards", Swipe { x: 20.0, from: 180.0, to: 180.0, length: 18.0, ..PLAIN }),
    ];
    for (name, s) in swipes {
        for right in [false, true] {
            assert_eq!(play(s, right, &scene()), (false, true), "{name}, from the right: {right}");
        }
    }
    // a slow nudge is nobody's, and a tap is the app's
    assert_eq!(play(Swipe { length: 18.0, time: 300.0, ..PLAIN }, false, &scene()), (false, false));
    assert_eq!(play(Swipe { length: 3.0, time: 60.0, ..PLAIN }, false, &scene()), (false, true));
}

/// Prints how many of many random swipes fire, for comparing numbers:
/// `cargo test --test back -- --ignored --nocapture`. The spread is a guess at a thumb, not a
/// measurement.
#[test]
#[ignore]
fn how_often() {
    let mut seed = 7u64;
    let mut random = |a: f64, b: f64| {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        a + (b - a) * ((seed >> 33) as f64 / (1u64 << 31) as f64)
    };
    let n = 20_000;
    let (mut back, mut scroll) = (0, 0);
    for _ in 0..n {
        let s = Swipe {
            x: random(0.0, 30.0),
            y: random(150.0, 1030.0),
            rest: 0.0,
            length: random(30.0, 200.0),
            time: random(60.0, 450.0),
            from: random(-60.0, 60.0),
            to: random(-60.0, 60.0),
        };
        back += usize::from(play(s, random(0.0, 1.0) > 0.5, &scene()).0);
        let s = Swipe { from: random(70.0, 110.0), to: random(70.0, 110.0), length: random(60.0, 500.0), ..s };
        scroll += usize::from(play(s, random(0.0, 1.0) > 0.5, &scene()).0);
    }
    let share = |k: usize| 100.0 * k as f64 / n as f64;
    println!("back fires for {:.1}% of the swipes inwards and {:.1}% of the scrolls at the edge", share(back), share(scroll));
}
