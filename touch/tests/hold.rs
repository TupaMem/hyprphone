//! The socket's other direction: hyprphone-screen holding touch while the screen is off, and
//! the shell saying that Back has something of its own to close.
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::time::Duration;

use touch_shell::actions::Commands;
use touch_shell::desktop::Watch;
use touch_shell::engine::Engine;
use touch_shell::router::Touch;

fn connect(engine: &mut Engine) -> (UnixStream, BufReader<UnixStream>) {
    let sock = UnixStream::connect(touch_shell::stream::path()).unwrap();
    sock.set_read_timeout(Some(Duration::from_secs(1))).unwrap();
    engine.serve();
    (sock.try_clone().unwrap(), BufReader::new(sock))
}

fn line(r: &mut BufReader<UnixStream>) -> String {
    let mut l = String::new();
    r.read_line(&mut l).unwrap();
    l.trim().to_string()
}

// one test: the socket's path comes from the environment
#[test]
fn the_socket() {
    let dir = std::env::temp_dir().join(format!("hyprphone-hold-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    // the only thread that reads or writes the environment here
    unsafe {
        std::env::set_var("XDG_RUNTIME_DIR", &dir);
        std::env::remove_var("HYPRLAND_INSTANCE_SIGNATURE");
    }
    let mut e = Engine::new(1440.0, 3168.0, Commands::default(), 1.0, Watch::default());

    // reading along only: hyprphone-screen has to take the touchscreen itself
    let (mut w, mut r) = connect(&mut e);
    w.write_all(b"hold\n").unwrap();
    e.serve();
    assert_eq!((line(&mut r), line(&mut r)), ("hello watch".into(), "watching".into()));
    drop((w, r));
    e.serve();

    e.stream.set_owner(true);
    e.down(0, 700.0, 1500.0, 0.0);
    assert_eq!(e.take_touches().len(), 1);
    let (mut w, mut r) = connect(&mut e);
    w.write_all(b"hold\n").unwrap();
    e.serve();
    assert_eq!((line(&mut r), line(&mut r)), ("hello owner".into(), "held".into()));
    assert!(!e.stream.listening()); // it is no shell
    // the app's finger is lifted at once, and nothing more comes through
    assert_eq!(e.take_touches(), [Touch::Up { id: 0 }]);
    e.motion(0, 700.0, 1400.0, 0.1);
    e.down(1, 300.0, 1000.0, 0.2);
    e.up(1, 0.3);
    assert!(e.take_touches().is_empty());

    // the screen is lit again, or hyprphone-screen died
    drop((w, r));
    e.serve();
    e.motion(0, 700.0, 1300.0, 0.4); // still down from before the dark
    e.up(0, 0.5);
    assert!(e.take_touches().is_empty());
    e.down(0, 700.0, 1500.0, 1.0);
    e.up(0, 1.1);
    assert_eq!(e.take_touches().len(), 2);

    // on the home screen the side edges are the app's, unless the shell has a panel open
    e.down(0, 5.0, 1500.0, 2.0);
    assert_eq!(e.take_touches().len(), 1);
    e.up(0, 2.1);
    e.take_touches();
    let (mut w, mut r) = connect(&mut e);
    w.write_all(b"back 1\n").unwrap();
    e.serve();
    e.down(0, 5.0, 1500.0, 3.0);
    for i in 1..=10 {
        e.motion(0, 5.0 + 30.0 * f64::from(i), 1500.0, 3.0 + 0.01 * f64::from(i));
    }
    e.up(0, 3.1);
    assert!(e.take_touches().is_empty());
    assert_eq!(line(&mut r), "hello owner");
    assert_eq!(line(&mut r), "back start left 0.4735 shell");
    let mut last = String::new();
    while !last.starts_with("back end") {
        last = line(&mut r);
    }
    assert_eq!(last, "back end 1");

    // a swipe up over that panel closes it, and goes nowhere
    w.write_all(b"panel 1\n").unwrap();
    e.serve();
    let swipe_up = |e: &mut Engine, t: f64| {
        e.down(0, 700.0, 3150.0, t);
        for i in 1..=10 {
            e.motion(0, 700.0, 3150.0 - 100.0 * f64::from(i), t + 0.01 * f64::from(i));
        }
        e.up(0, t + 0.1);
    };
    swipe_up(&mut e, 4.0);
    assert_eq!((line(&mut r), line(&mut r)), ("nav ready 1".into(), "panels close".into()));
    assert!(e.take_touches().is_empty());

    // the lock screen has all touches for itself
    w.write_all(b"locked 1\n").unwrap();
    e.serve();
    swipe_up(&mut e, 5.0);
    assert_eq!(e.take_touches().len(), 12);
    w.write_all(b"locked 0\npanel 0\nback 0\n").unwrap();
    e.serve();
    swipe_up(&mut e, 6.0);
    // on the empty desktop it brings Recents in, apps or none: the shell has a placeholder
    assert_eq!(line(&mut r), "nav ready 1");
    assert_eq!(line(&mut r), "nav start 1 0");
    while !last.starts_with("nav end") {
        last = line(&mut r);
    }
    assert!(last.starts_with("nav end recents"), "{last}");

    // a pull from the status bar: a shade follows it, and its lift says how fast
    e.down(0, 1300.0, 40.0, 7.0);
    for i in 1..=10 {
        e.motion(0, 1300.0, 40.0 + 100.0 * f64::from(i), 7.0 + 0.01 * f64::from(i));
    }
    e.up(0, 7.1);
    assert!(e.take_touches().is_empty());
    assert_eq!(line(&mut r), "top 0.9028 0.0126 0.0442");
    while !last.starts_with("release 0.3") {
        last = line(&mut r);
    }
    assert!(last.contains(" -"), "{last}");

    // hyprphone-screen waiting for a touch hears of it, and nothing else; it is no shell
    drop((w, r));
    let (mut w, mut r) = connect(&mut e);
    w.write_all(b"touches\n").unwrap();
    e.serve();
    assert!(!e.stream.listening());
    e.down(0, 700.0, 1500.0, 8.0);
    e.up(0, 8.1);
    assert_eq!((line(&mut r), line(&mut r)), ("hello owner".into(), "touched".into()));
    // the picture turns: the finger that is down lifts, and the next one lands where Hyprland,
    // which turns the panel's places itself, expects it
    let (mut w, _r) = connect(&mut e);
    e.down(2, 700.0, 1500.0, 1.0);
    e.take_touches();
    w.write_all(b"turn 1\n").unwrap();
    e.serve();
    assert_eq!(e.take_touches(), [Touch::Up { id: 2 }]);
    e.up(2, 1.1);
    e.down(3, 700.0, 1500.0, 1.2);
    assert_eq!(e.take_touches(), [Touch::Down { id: 3, x: 700.0, y: 1500.0 }]);
    e.up(3, 1.3);
    e.take_touches();
    // lying on its right side, the panel's right edge is the bottom of the picture: held back
    e.down(4, 1435.0, 1500.0, 1.4);
    assert!(e.take_touches().is_empty());

    std::fs::remove_dir_all(dir).unwrap();
}
