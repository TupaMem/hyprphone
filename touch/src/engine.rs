//! From router events to what happens: lines for the shell, desktops switched in Hyprland,
//! keys and commands. The same for the touchscreen and for recorded touches.
//!
//! Lines to the shell (lengths in shorter screen sides, speeds in sides per second):
//!   hello owner|watch              touch-shell holds the touchscreen, or only reads along
//!   nav ready 0|1                  a finger is on the bottom edge: get the pictures ready
//!   nav start HOME SIDE            it became a swipe; HOME 1: from an empty desktop,
//!                                  SIDE 1: along the edge
//!   nav move DX UP                 where it is, from where it landed
//!   nav pause 0|1                  resting: lifting now shows Recents
//!   nav end home|recents|cancel|switch DESKTOP VX VY
//!                                  lifted; for home and switch, Hyprland is already
//!                                  told to go to DESKTOP
//!   recents toggle                 the corner's diagonal
//!   back start left|right Y keyboard|shell|app|home
//!                                  who it is for; home: the app is put away
//!   back move PULLED Y             Y as a fraction of the height
//!   back armed 0|1                 past the threshold: lifting now goes back
//!   back end 0|1                   lifted; 1 with `shell`: the shell goes back; with `home`
//!                                  it puts the app away
//!   pull Y0 Y                      the app drawer follows the finger (fractions of the
//!                                  height)
//!   top X0 Y0 Y                    down from the status bar: the shades (X0 of the width)
//!   release Y V, cancel            the end of either (V heights/s, up)
//!   panels close                   a swipe up from the bottom edge over an open panel
//!   hold start X Y                 a finger rested on the text of a terminal, or
//!   hold touch X Y                 landed on a part the shell called its own; the app
//!                                  sees nothing of it (fractions of the picture)
//!   hold window APP PID X0 Y0 X1 Y1
//!                                  before `start`: the terminal's window
//!   hold runs NAME,NAME NAME       soon after it: the programs in front on its ptys
//!   hold move X Y, hold end 0|1    1: lifted, 0: called off
//!   hold away                      a finger landed beside the shell's own parts
//! From the shell, `WORD 1` when it begins and `WORD 0` when it ends:
//!   back      it has something open that Back closes
//!   panel     a panel is open over the desktop: a swipe up closes it instead of going home
//!   locked    the lock screen: no gestures at all
//!   flight    a card is on its way home: a swipe from the bottom edge catches it, where on
//!             an empty desktop it would otherwise wait for a rest
//!   terminal  it has a menu for terminals: a rest on one's text is the shell's
//! Also `own X0 Y0 X1 Y1 ...`, the parts where a finger is the shell's, until the next `own`;
//! `key Ctrl+c`, a key for the app in front; `tick`, a short vibration; `look`, windows may
//! have another size;
//! and `turn N` when the picture turns (Hyprland's transform, turn.rs); it stays so when the
//! shell goes away.
//! From hyprphone-screen: `hold`, no touches until it hangs up; `touches`, it hears
//! `touched` when a finger lands.
use std::collections::BTreeSet;
use std::env;
use std::process::Command;
use std::sync::mpsc;
use std::thread;

use crate::actions::{Action, Commands, Mapper};
use crate::back::{self, Answer, Rule, Rules};
use crate::desktop::{Desktop, Watch};
use crate::echo::Echo;
use crate::gestures::{Gesture, Kind};
use crate::haptics::Haptics;
use crate::hypr;
use crate::nav::{BACK_ARM, End};
use crate::router::{Event, Miss, Router, Scene, Touch};
use crate::running;
use crate::stream::Stream;
use crate::turn::Turn;

/// One logical px of the 480 px wide screen the lengths are given for.
const PX: f64 = 1.0 / 480.0;

/// Runs commands and dispatches in order on a thread of its own: Hyprland or a slow program
/// never holds up a finger.
struct Runner(mpsc::Sender<Action>);

impl Runner {
    fn start() -> Self {
        let (tx, rx) = mpsc::channel::<Action>();
        thread::spawn(move || {
            let mut lua = None;
            for action in rx {
                match action {
                    Action::Dispatch(cmd) => {
                        let lua = *lua.get_or_insert_with(hypr::uses_lua);
                        if let Err(e) = hypr::dispatch(&cmd, lua) {
                            eprintln!("touch-shell: {cmd}: {e}");
                        }
                    }
                    Action::Spawn(cmd) => spawn(Command::new("sh").args(["-c", &cmd]), &cmd),
                    Action::Key(key) => spawn(Command::new("wtype").args(back::wtype_args(&key)), &key),
                }
            }
        });
        Runner(tx)
    }

    fn run(&self, action: Action) {
        let _ = self.0.send(action);
    }
}

fn spawn(cmd: &mut Command, name: &str) {
    match cmd.spawn() {
        // waited for on a thread, so finished children are not left as zombies
        Ok(mut child) => {
            thread::spawn(move || child.wait());
        }
        Err(e) => eprintln!("touch-shell: {name}: {e}"),
    }
}

/// The way up (in screen widths) from which a swipe on an empty desktop gives Recents.
const RISE: f64 = 0.2;

#[derive(Debug, Clone, Copy, PartialEq)]
enum Swipe {
    None,
    /// Home, Recents, neighbours.
    Nav { from_home: bool },
    /// Over an open panel of the shell: up closes it.
    Panel,
    /// On an empty desktop with no shell: TS_DRAWER at the lift.
    Unheard,
}

#[derive(Debug, Clone, PartialEq)]
enum BackTo {
    Keyboard,
    Shell,
    /// Its key.
    App(Option<String>),
    /// What runs in the terminal says; asked when the swipe begins (in_terminal).
    Program,
    /// Nothing to go back to in the app.
    Home,
}

/// After Back hid the keyboard, the word that it is gone takes a moment (hyprphone-osk): the
/// next Back is already the app's. Seconds.
const KEYBOARD_GOES: f64 = 0.8;

pub struct Engine {
    router: Router,
    pub stream: Stream,
    mapper: Mapper,
    drawer_cmd: Option<String>,
    recents_cmd: Option<String>,
    runner: Runner,
    watch: Watch,
    rules: Rules,
    haptics: Haptics,
    /// Shorter side / height: from nav's lengths to fractions of the height.
    s_h: f64,
    height: f64,
    /// The panel's size, and how the picture lies on it.
    panel: (f64, f64),
    turn: Turn,
    swipe: Swipe,
    last: (f64, f64),
    /// The swipe from an empty desktop that brings Recents, and whether it is far enough.
    rising: bool,
    risen: bool,
    middle: bool,
    top: bool,
    /// The shades followed the finger, so its lift is not also a command.
    top_done: bool,
    back_to: BackTo,
    /// What ran in the terminal as the swipe began (running.rs).
    ran: Vec<Vec<String>>,
    /// How far the finger pulled, for the log.
    pulled: f64,
    keyboard_hidden: Option<f64>,
    echo: Echo,
    dark: bool,
    /// Fingers that landed in the dark, or were down when it came.
    ignored: BTreeSet<usize>,
    down: BTreeSet<usize>,
}

impl Engine {
    pub fn new(w: f64, h: f64, cmds: Commands, scale: f64, watch: Watch) -> Self {
        Engine {
            router: Router::new(w, h),
            stream: Stream::open(),
            drawer_cmd: cmds.drawer.clone(),
            recents_cmd: cmds.recents.clone(),
            mapper: Mapper::new(cmds, scale),
            runner: Runner::start(),
            watch,
            rules: Rules::load(),
            haptics: Haptics::open(),
            s_h: w.min(h) / h,
            height: h,
            panel: (w, h),
            turn: Turn::new(0, w, h),
            swipe: Swipe::None,
            last: (0.0, 0.0),
            rising: false,
            risen: false,
            middle: false,
            top: false,
            top_done: false,
            back_to: BackTo::App(None),
            ran: Vec::new(),
            pulled: 0.0,
            keyboard_hidden: None,
            echo: Echo::start(),
            dark: false,
            ignored: BTreeSet::new(),
            down: BTreeSet::new(),
        }
    }

    /// What the app under the fingers gets, since the last call.
    pub fn take_touches(&mut self) -> Vec<Touch> {
        let turn = self.turn;
        let mut touches = std::mem::take(&mut self.router.touches);
        for touch in &mut touches {
            if let Touch::Down { x, y, .. } | Touch::Move { x, y, .. } = touch {
                (*x, *y) = turn.to_panel(*x, *y);
            }
        }
        touches
    }

    /// The picture lies another way now. Fingers that are down belong to the old one.
    pub fn turn(&mut self, by: u8) {
        let turn = Turn::new(by, self.panel.0, self.panel.1);
        if turn == self.turn {
            return;
        }
        self.router.abandon();
        self.react(0.0);
        self.ignored = self.down.clone();
        let (w, h) = turn.size();
        self.s_h = w.min(h) / h;
        self.height = h;
        self.forget();
        // what the app still gets was said for the old one: only lifts, which have no place
        self.turn = turn;
        eprintln!("touch-shell: the picture is turned by {by}");
    }

    /// Every finger forgotten by the router; `ignored` waits for them to lift.
    fn forget(&mut self) {
        let touches = std::mem::take(&mut self.router.touches);
        let (w, h) = (self.width(), self.height);
        self.router = Router::new(w, h);
        self.router.touches = touches;
    }

    fn width(&self) -> f64 {
        self.panel.0 + self.panel.1 - self.height
    }

    /// Places are the panel's, here and in `motion`.
    pub fn down(&mut self, id: usize, x: f64, y: f64, t: f64) {
        let (x, y) = self.turn.to_picture(x, y);
        self.down.insert(id);
        if self.dark {
            self.ignored.insert(id);
            return;
        }
        self.stream.touched();
        let first = self.down.len() == 1;
        let mut keyboard = Keyboard::read();
        keyboard.note_touch(y / self.height);
        keyboard.visible &= self.keyboard_hidden.is_none_or(|at| t - at > KEYBOARD_GOES);
        let none = Scene { keyboard: keyboard.visible, keyboard_top: 1.0, bottom: false, ..Default::default() };
        let scene = if self.stream.shell_says("locked") {
            none
        } else {
            let (scene, to) = self.scene(&keyboard);
            // not a second finger during the swipe
            if first || self.router.gripped(t) {
                self.back_to = to;
                self.ran.clear();
            }
            let own = &self.stream.own;
            let (fx, fy) = (x / self.width(), y / self.height);
            let shells = own.iter().any(|[x0, y0, x1, y1]| fx >= *x0 && fx < *x1 && fy >= *y0 && fy < *y1);
            if !own.is_empty() && !shells {
                self.stream.send("hold away");
            }
            if scene.text.is_some() {
                self.watch.look(); // its size, for when the finger rests
            }
            Scene { shells, ..scene }
        };
        self.router.down(id, x, y, t, &scene);
        self.react(t);
    }

    pub fn motion(&mut self, id: usize, x: f64, y: f64, t: f64) {
        if !self.ignored.contains(&id) {
            let (x, y) = self.turn.to_picture(x, y);
            self.router.motion(id, x, y, t);
            self.react(t);
        }
    }

    pub fn up(&mut self, id: usize, t: f64) {
        self.down.remove(&id);
        if !self.ignored.remove(&id) {
            self.router.up(id, t);
            self.react(t);
        }
    }

    pub fn tick(&mut self, t: f64) {
        self.router.tick(t);
        self.react(t);
    }

    pub fn deadline(&self, t: f64) -> Option<f64> {
        self.router.deadline(t)
    }

    /// Clients of the socket: the shell, and hyprphone-screen while the screen is off.
    pub fn serve(&mut self) {
        self.stream.serve();
        self.turn(self.stream.turn);
        for key in std::mem::take(&mut self.stream.keys) {
            self.runner.run(Action::Key(key));
        }
        if std::mem::take(&mut self.stream.look) {
            self.watch.look();
        }
        if std::mem::take(&mut self.stream.tick) {
            self.haptics.tick();
        }
        let dark = self.stream.held();
        if dark && !self.dark {
            self.router.abandon();
            self.react(0.0);
            self.ignored = self.down.clone();
            self.forget();
        }
        self.dark = dark;
    }

    /// The Back strips for what is in front now, and who Back would go to.
    fn scene(&self, keyboard: &Keyboard) -> (Scene, BackTo) {
        let desk = self.watch.now().unwrap_or_default();
        let strip = self.rules.strip * PX;
        let (to, left, right) = if keyboard.visible {
            (BackTo::Keyboard, true, true)
        } else if self.stream.shell_says("back") {
            (BackTo::Shell, true, true)
        } else if desk.app.is_empty() {
            (BackTo::App(None), false, false) // the home screen: nothing to go back from
        } else {
            let rule = self.rules.for_app(&desk.app);
            let to = answer(&desk, rule);
            // the last Back changed nothing in it: there is nothing more to go back to
            let to = if matches!(to, BackTo::App(Some(_))) && self.echo.none_from(&desk.address) { BackTo::Home } else { to };
            (to, rule.left, rule.right)
        };
        let width = |on: bool| if on { strip } else { 0.0 };
        let keyboard_top = keyboard.top_edge(self.s_h);
        // under an open panel it is not the terminal that is touched
        let text = (self.stream.shell_says("terminal") && !self.stream.shell_says("panel") && self.is_terminal(&desk)).then(|| {
            let (w, h) = (self.width(), self.height);
            let [x0, y0, x1, y1] = desk.place;
            [x0 * w, y0 * h, x1 * w, (y1 * h).min(keyboard_top * h)]
        });
        let scene = Scene { keyboard: keyboard.visible, keyboard_top, bottom: true, back_left: width(left), back_right: width(right), text, shells: false };
        (scene, to)
    }

    /// The apps whose Back goes by the program in them are the terminals.
    fn is_terminal(&self, desk: &Desktop) -> bool {
        self.rules.for_app(&desk.app).answer == Answer::Program
    }

    fn hold(&mut self, e: Event) {
        let (w, h) = (self.width(), self.height);
        match e {
            Event::HoldStart { x, y, rested: true } => {
                self.haptics.tick();
                let desk = self.watch.now().unwrap_or_default();
                let [x0, y0, x1, y1] = desk.place;
                self.stream.send(&format!("hold window {} {} {x0:.5} {y0:.5} {x1:.5} {y1:.5}", desk.app, desk.pid));
                self.stream.send(&format!("hold start {:.5} {:.5}", x / w, y / h));
                let runs: Vec<String> = running::programs(desk.pid).iter().map(|names| names.join(",").replace(' ', "_")).collect();
                self.stream.send(format!("hold runs {}", runs.join(" ")).trim_end());
                eprintln!("touch-shell: held on {}", desk.app);
            }
            Event::HoldStart { x, y, rested: false } => self.stream.send(&format!("hold touch {:.5} {:.5}", x / w, y / h)),
            Event::HoldMove { x, y } => self.stream.send(&format!("hold move {:.5} {:.5}", x / w, y / h)),
            Event::HoldEnd(lifted) => self.stream.send(&format!("hold end {}", u8::from(lifted))),
            _ => {}
        }
    }

    fn react(&mut self, t: f64) {
        // whatever the app is told now, it may have somewhere to go back to again
        if self.router.touches.iter().any(|t| matches!(t, Touch::Down { .. })) {
            self.echo.forget();
        }
        let locked = self.stream.shell_says("locked");
        for e in std::mem::take(&mut self.router.events) {
            if !locked {
                self.react_one(e, t);
            }
        }
    }

    fn react_one(&mut self, e: Event, t: f64) {
        match e {
            Event::HomeReady(on) => self.stream.send(&format!("nav ready {}", u8::from(on))),
            Event::HomeStart { side } => {
                let from_home = self.watch.now().is_none_or(|d| d.is_home());
                // a card on its way home is caught at once, though the desktop is empty already
                self.swipe = match (from_home && !side && !self.stream.shell_says("flight"), self.stream.listening()) {
                    _ if self.stream.shell_says("panel") => Swipe::Panel,
                    (false, _) => Swipe::Nav { from_home },
                    (true, true) => Swipe::Nav { from_home },
                    (true, false) => Swipe::Unheard,
                };
                if let Swipe::Nav { .. } = self.swipe {
                    self.stream.send(&format!("nav start {} {}", u8::from(from_home), u8::from(side)));
                }
                // from an empty desktop Recents come in under the finger
                self.rising = matches!(self.swipe, Swipe::Nav { from_home: true }) && !side && !self.stream.shell_says("flight");
                self.last = (0.0, 0.0);
                eprintln!("touch-shell: bottom swipe: {:?}", self.swipe);
            }
            Event::HomeMove { dx, up } => {
                self.last = (dx, up);
                if let Swipe::Nav { .. } = self.swipe {
                    // the tick: lifting from here on gives Recents
                    if self.rising && up >= RISE && !self.risen {
                        self.haptics.tick();
                    }
                    self.risen = self.rising && up >= RISE;
                    self.stream.send(&format!("nav move {dx:.4} {up:.4} {}", now_ms()));
                }
            }
            Event::HomePause(on) => self.pause(on),
            Event::HomeEnd { end, vx, vy } => self.home_end(end, vx, vy),
            Event::BackStart { left, y } => {
                if self.back_to == BackTo::Program {
                    (self.back_to, self.ran) = self.in_terminal();
                }
                let to = match self.back_to {
                    BackTo::Keyboard => "keyboard",
                    BackTo::Shell => "shell",
                    BackTo::App(_) | BackTo::Program => "app",
                    BackTo::Home => "home",
                };
                if let BackTo::App(Some(_)) = self.back_to {
                    self.echo.before(left);
                }
                self.pulled = 0.0;
                self.stream.send(&format!("back start {} {y:.4} {to}", if left { "left" } else { "right" }));
            }
            Event::BackMove { pulled, y } => {
                self.pulled = pulled;
                self.stream.send(&format!("back move {pulled:.4} {y:.4}"));
            }
            Event::BackArmed(on) => {
                if on {
                    self.haptics.tick();
                }
                self.stream.send(&format!("back armed {}", u8::from(on)));
            }
            Event::BackEnd { fire } => {
                self.stream.send(&format!("back end {}", u8::from(fire)));
                let px = self.pulled / PX;
                if fire {
                    eprintln!("touch-shell: back after {px:.0} px: {}", self.back_goes());
                    self.go_back(t);
                } else {
                    eprintln!("touch-shell: no back: let go after {px:.0} px, {:.0} needed", BACK_ARM / PX);
                }
            }
            Event::BackMissed { left, why } => {
                let side = if left { "left" } else { "right" };
                let why = match why {
                    Miss::Inside(at) => format!("it began {:.0} px from the edge, the strip is {:.0} (stripWidth in back.json)", at / PX, self.rules.strip),
                    Miss::Steep => "it began along the edge, as a scroll does".into(),
                    Miss::Rested => "the finger rested first, as in a long press".into(),
                    Miss::Fingers => "another finger was on the screen".into(),
                };
                eprintln!("touch-shell: no back from the {side}: {why}");
            }
            Event::HoldStart { .. } | Event::HoldMove { .. } | Event::HoldEnd(_) => self.hold(e),
            Event::Gesture(g) => self.gesture(g),
        }
    }

    /// A rest during the swipe. From an empty desktop only this brings Recents in; the app
    /// drawer is pulled from above the bottom edge (the shell's desktop).
    fn pause(&mut self, on: bool) {
        if let Swipe::Nav { .. } = self.swipe {
            if on && !self.rising {
                self.haptics.tick();
            }
            self.stream.send(&format!("nav pause {}", u8::from(on)));
        }
    }

    fn home_end(&mut self, end: End, vx: f64, vy: f64) {
        match std::mem::replace(&mut self.swipe, Swipe::None) {
            Swipe::Nav { from_home } => {
                // how far it is, and where its speed is taking it
                let end = match self.rising {
                    true if self.last.1 + vy * 0.15 >= RISE => End::Recents,
                    true => End::Cancel,
                    false => end,
                };
                let desk = self.watch.now().unwrap_or_default();
                let (word, desktop) = lead(end, &desk, from_home, self.stream.listening());
                if let Some(d) = desktop {
                    self.runner.run(Action::Dispatch(format!("workspace {d}")));
                }
                self.stream.send(&format!("nav end {word} {} {vx:.3} {vy:.3}", desktop.unwrap_or(desk.active)));
                eprintln!("touch-shell: bottom swipe ended: {word}");
            }
            Swipe::Panel if matches!(end, End::Home | End::Recents) => self.stream.send("panels close"),
            Swipe::Unheard if matches!(end, End::Home | End::Recents) => {
                if let Some(cmd) = &self.drawer_cmd {
                    self.runner.run(Action::Spawn(cmd.clone()));
                }
            }
            _ => {}
        }
    }

    /// Back in a terminal, and the programs it goes by.
    fn in_terminal(&self) -> (BackTo, Vec<Vec<String>>) {
        let desk = self.watch.now().unwrap_or_default();
        let ran = running::programs(desk.pid);
        match self.rules.for_programs(&ran) {
            Answer::Key(key) if !self.echo.none_from(&desk.address) => (BackTo::App(Some(key)), ran),
            _ => (BackTo::Home, ran),
        }
    }

    fn back_goes(&self) -> String {
        let desk = self.watch.now().unwrap_or_default();
        let runs = self.ran.iter().map(|names| names.join(" ")).collect::<Vec<_>>().join(", ");
        let desk = Desktop { app: if runs.is_empty() { desk.app } else { format!("{} ({runs})", desk.app) }, ..desk };
        match &self.back_to {
            BackTo::Keyboard => "hides the keyboard".into(),
            BackTo::Shell => "closes the shell's panel".into(),
            BackTo::App(Some(key)) => format!("{key} for {}", desk.app),
            BackTo::App(None) | BackTo::Program => "nothing to do".into(),
            BackTo::Home => format!("{} goes home", desk.app),
        }
    }

    fn go_back(&mut self, t: f64) {
        match self.back_to.clone() {
            BackTo::Keyboard => {
                self.keyboard_hidden = Some(t);
                let home = env::var("HOME").unwrap_or_default();
                self.runner.run(Action::Spawn(format!("exec '{home}/.local/bin/hyprphone-keyboard' hide")));
            }
            BackTo::Shell | BackTo::App(None) | BackTo::Program => {} // the shell heard `back end 1`
            BackTo::Home => {
                self.echo.forget();
                // the shell puts the app away when it hears `back end 1`
                if let (false, Some(desk)) = (self.stream.listening(), self.watch.now()) {
                    self.runner.run(Action::Dispatch(format!("workspace {}", desk.home())));
                }
            }
            BackTo::App(Some(key)) => {
                let desk = self.watch.now().unwrap_or_default();
                // a program that ended during the swipe: its key would be typed at the prompt
                if !self.ran.is_empty() && running::programs(desk.pid) != self.ran {
                    eprintln!("touch-shell: another program now, {key} is not sent");
                    return;
                }
                // after another window closed nothing has the focus, and the key would be lost
                if let Some(address) = &desk.unfocused {
                    self.runner.run(Action::Dispatch(format!("focuswindow address:{address}")));
                }
                self.runner.run(Action::Key(key));
                self.echo.after(desk.address);
            }
        }
    }

    fn gesture(&mut self, g: Gesture) {
        match g.kind {
            // the drawer from the middle of an empty desktop
            Kind::BottomPull => {
                if !self.middle {
                    self.middle = self.stream.listening() && self.watch.now().is_none_or(|d| d.is_home());
                }
                if self.middle {
                    self.stream.send(&format!("pull {:.4} {:.4}", g.dx, g.dy));
                }
            }
            Kind::TopPull => {
                self.top_done = false;
                self.top = self.top || self.stream.listening();
                if self.top {
                    self.stream.send(&format!("top {:.4} {:.4} {:.4}", g.side, g.dx, g.dy));
                }
            }
            Kind::EdgeDownTop if std::mem::take(&mut self.top_done) => {}
            Kind::BottomPullEnd if self.middle || self.top => {
                self.top_done = std::mem::take(&mut self.top);
                self.middle = false;
                self.stream.send(&format!("release {:.4} {:.3}", g.dy, g.dx));
            }
            Kind::BottomPullCancel if self.middle || self.top => {
                self.middle = false;
                self.top = false;
                self.stream.send("cancel");
            }
            Kind::CornerLeft | Kind::CornerRight if self.stream.listening() => self.stream.send("recents toggle"),
            Kind::CornerLeft | Kind::CornerRight => {
                if let Some(cmd) = &self.recents_cmd {
                    self.runner.run(Action::Spawn(cmd.clone()));
                }
            }
            _ => {
                for a in self.mapper.map(&g) {
                    self.runner.run(a);
                }
            }
        }
    }
}

/// Who Back goes to in the window in front.
fn answer(desk: &Desktop, rule: &Rule) -> BackTo {
    let of = |a: &Answer| match a {
        Answer::Key(k) => BackTo::App(Some(k.clone())),
        Answer::Home => BackTo::Home,
        Answer::Program => BackTo::Program,
        Answer::Nothing => BackTo::App(None),
    };
    match &rule.fullscreen {
        Some(a) if desk.fullscreen => of(a),
        // a dialog goes by Escape, whatever the app's own windows take
        _ if desk.dialog && rule.answer != Answer::Nothing => BackTo::App(Some("Escape".into())),
        _ => of(&rule.answer),
    }
}

/// When the finger was there, on the clock of the shell's Date.now(): it draws the finger
/// where it was at each frame's time.
fn now_ms() -> u128 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_millis())
}

/// The word for the shell, and the desktop to go to. With a shell listening, the apps and
/// their order are its own (services/Tasks.qml): it goes nowhere from here.
fn lead(end: End, desk: &Desktop, from_home: bool, shell: bool) -> (&'static str, Option<i64>) {
    let neighbour = |right| match desk.neighbour(right) {
        Some(d) => ("switch", Some(d)),
        None => ("cancel", None),
    };
    match end {
        End::Next if shell => ("next", None),
        End::Prev if shell => ("prev", None),
        End::Next => neighbour(true),
        End::Prev => neighbour(false),
        End::Cancel => ("cancel", None),
        End::Recents if shell => ("recents", None),
        // the shell puts the app away and the desktop stays; from home to home
        End::Home => ("home", (!shell && !from_home).then(|| desk.home())),
        End::Recents if from_home => ("home", None),
        // with no shell there are no Recents: home is the nearest thing
        End::Recents => ("home", Some(desk.home())),
    }
}

/// $XDG_RUNTIME_DIR/hyprphone-kbd.visible: `1`, the height, and for squeekboard and Stevia
/// the keyboard's top edge as a fraction of the screen (hyprphone-osk).
struct Keyboard {
    visible: bool,
    height: f64,
    top: Option<f64>,
}

fn runtime_file(name: &str) -> std::path::PathBuf {
    std::path::PathBuf::from(env::var("XDG_RUNTIME_DIR").unwrap_or_else(|_| "/tmp".into())).join(name)
}

impl Keyboard {
    fn read() -> Self {
        let text = std::fs::read_to_string(runtime_file("hyprphone-kbd.visible")).unwrap_or_default();
        let lines: Vec<&str> = text.lines().collect();
        let number = |i: usize| lines.get(i).and_then(|l| l.trim().parse().ok());
        Keyboard { visible: lines.first() == Some(&"1"), height: number(1).unwrap_or(0.0), top: number(2) }
    }

    /// Where it begins, as a fraction of the height; 1 when it is away. `s_h`: the shorter
    /// side by the height.
    fn top_edge(&self, s_h: f64) -> f64 {
        if self.visible { self.top.unwrap_or(1.0 - self.height * PX * s_h) } else { 1.0 }
    }

    /// A finger landing on the keyboard: its time goes to hyprphone-kbd.touch, by which the
    /// shell tells a key tap from a tap outside its panels (a tap on another program's
    /// surface ends Hyprland's focus grab). hyprphone-kbd writes the file itself.
    fn note_touch(&self, y: f64) {
        if self.visible && self.top.is_some_and(|t| y >= t) {
            let ms = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0);
            let _ = std::fs::write(runtime_file("hyprphone-kbd.touch"), format!("{ms}\n"));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn where_a_swipe_leads() {
        let d = Desktop { active: 2, occupied: vec![1, 2], app: "foot".into(), ..Default::default() };
        assert_eq!(lead(End::Home, &d, false, true), ("home", None));
        assert_eq!(lead(End::Recents, &d, false, true), ("recents", None));
        assert_eq!(lead(End::Prev, &d, false, true), ("prev", None));
        assert_eq!(lead(End::Prev, &d, false, false), ("switch", Some(1)));
        assert_eq!(lead(End::Next, &d, false, false), ("cancel", None)); // nothing there
        // without the shell the gesture still leads home
        assert_eq!(lead(End::Recents, &d, false, false), ("home", Some(3)));
        let home = Desktop { active: 3, ..d };
        assert_eq!(lead(End::Home, &home, true, true), ("home", None));
        assert_eq!(lead(End::Prev, &home, true, true), ("prev", None));
    }

    #[test]
    fn who_back_goes_to() {
        let rules = Rules::parse(Some(r#"{"apps": [{"app": "game", "back": "nothing"}]}"#));
        let to = |app: &str, fullscreen, dialog| answer(&Desktop { fullscreen, dialog, ..Default::default() }, rules.for_app(app));
        let key = |k: &str| BackTo::App(Some(k.into()));
        assert_eq!(to("firefox", false, false), key("Alt+Left"));
        assert_eq!(to("firefox", true, false), key("Escape")); // a video
        assert_eq!(to("firefox", false, true), key("Escape")); // a file chooser
        assert_eq!(to("foot", false, false), BackTo::Program);
        assert_eq!(to("foot", true, false), BackTo::Program);
        assert_eq!(to("mpv", true, false), key("Escape"));
        assert_eq!(to("game", false, true), BackTo::App(None));
    }

    #[test]
    fn where_the_keyboard_begins() {
        let s_h = 1440.0 / 3168.0;
        assert_eq!(Keyboard { visible: false, height: 264.0, top: None }.top_edge(s_h), 1.0);
        assert!((Keyboard { visible: true, height: 264.0, top: None }.top_edge(s_h) - 0.75).abs() < 1e-9);
        assert_eq!(Keyboard { visible: true, height: 264.0, top: Some(0.7) }.top_edge(s_h), 0.7); // Stevia
    }
}
