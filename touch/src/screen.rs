//! Turning the screen off and on: the power key's timing and the backlight. No input
//! devices here, so it runs and tests anywhere (the backlight tests use a temp dir).
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{Duration, Instant};

/// A press released within this time is a short press.
const SHORT: Duration = Duration::from_millis(1000);

/// Backlight names and their levels.
pub type Levels = Vec<(String, u32)>;

const DIM_TIME: Duration = Duration::from_millis(500);
const UNDIM_TIME: Duration = Duration::from_millis(150);
const OFF_TIME: Duration = Duration::from_millis(350);
/// A brightness that follows the light of the room changes slowly, in these steps.
const RAMP_TIME: Duration = Duration::from_millis(1000);
const RAMP_STEP: Duration = Duration::from_millis(50);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Act {
    Off,
    On,
    Menu,
    /// Power and volume down together.
    Screenshot,
}

/// How long volume down waits for the power key before it changes the volume, as on Android:
/// two fingers never land at the same moment.
pub const CHORD: Duration = Duration::from_millis(150);
/// The program that a press of volume down starts may ask this long after the release.
const LATE: Duration = Duration::from_millis(400);

/// Volume down beside the power key. Hyprland changes the volume (scripts/volume-key.sh) and
/// asks here first, so that a screenshot leaves it alone.
#[derive(Default)]
pub struct VolumeDown {
    pressed: Option<Instant>,
    released: Option<Instant>,
    /// This press was half of a screenshot.
    spent: bool,
}

impl VolumeDown {
    pub fn down(&mut self, now: Instant) {
        *self = VolumeDown { pressed: Some(now), released: None, spent: false };
    }

    pub fn up(&mut self, now: Instant) {
        self.pressed = None;
        self.released = Some(now);
    }

    /// The power key came down: is this a screenshot?
    pub fn joins(&self, now: Instant) -> bool {
        !self.spent && self.pressed.is_some_and(|t| now.duration_since(t) <= CHORD)
    }

    pub fn spend(&mut self) {
        self.spent = true;
    }

    /// May the volume change? None: not known yet, see `deadline`.
    pub fn answer(&self, now: Instant) -> Option<bool> {
        match (self.pressed, self.released) {
            (Some(_), _) if self.spent => Some(false),
            (Some(t), _) if now.duration_since(t) < CHORD => None,
            (None, Some(t)) if self.spent && now.duration_since(t) < LATE => Some(false),
            _ => Some(true),
        }
    }

    pub fn deadline(&self) -> Option<Instant> {
        self.pressed.map(|t| t + CHORD)
    }
}

/// The power key, as on Android: a press wakes a dark screen at once; a short press turns a
/// lit one off when released; a hold opens the power menu. Volume down beside it takes a
/// screenshot instead.
pub struct PowerKey {
    hold: Duration,
    pressed: Option<Press>,
}

struct Press {
    at: Instant,
    woke: bool,
    menu: bool,
}

impl PowerKey {
    pub fn new(hold: Duration) -> Self {
        PowerKey { hold, pressed: None }
    }

    pub fn down(&mut self, screen_on: bool, now: Instant) -> Option<Act> {
        self.pressed = Some(Press { at: now, woke: !screen_on, menu: false });
        (!screen_on).then_some(Act::On)
    }

    /// Volume down came down too. A screenshot unless the menu is already there or this press
    /// woke the screen: then there was nothing to see. It ends what the press would have done.
    pub fn chord(&mut self) -> Option<Act> {
        let p = self.pressed.as_mut().filter(|p| !p.menu && !p.woke)?;
        p.menu = true;
        Some(Act::Screenshot)
    }

    /// A release without its press on a dark screen wakes it too: the press that ends a
    /// sleep may be lost on the way.
    pub fn up(&mut self, screen_on: bool, now: Instant) -> Option<Act> {
        let Some(p) = self.pressed.take() else { return (!screen_on).then_some(Act::On) };
        (!p.woke && !p.menu && now.duration_since(p.at) < SHORT).then_some(Act::Off)
    }

    /// When `tick` has something to do.
    pub fn deadline(&self) -> Option<Instant> {
        self.pressed.as_ref().filter(|p| !p.menu).map(|p| p.at + self.hold)
    }

    pub fn tick(&mut self, now: Instant) -> Option<Act> {
        let p = self.pressed.as_mut().filter(|p| !p.menu && now.duration_since(p.at) >= self.hold)?;
        p.menu = true;
        Some(Act::Menu)
    }
}

/// Is power coming from outside (a charger or a PC), by /sys/class/power_supply.
pub fn powered(dir: &Path) -> bool {
    fs::read_dir(dir).is_ok_and(|d| {
        d.flatten().any(|e| {
            fs::read_to_string(e.path().join("type")).is_ok_and(|t| t.trim() != "Battery") && read(&e.path().join("online")) == Some(1)
        })
    })
}

/// All backlights in /sys/class/backlight. The level to come back to is kept in a file too,
/// so a restarted program can light a screen that its last run left dark.
pub struct Backlight {
    dir: PathBuf,
    saved: PathBuf,
}

fn read(path: &Path) -> Option<u32> {
    fs::read_to_string(path).ok()?.trim().parse().ok()
}

impl Backlight {
    pub fn new(dir: PathBuf, saved: PathBuf) -> Self {
        Backlight { dir, saved }
    }

    fn names(&self) -> Vec<String> {
        let mut names: Vec<String> =
            fs::read_dir(&self.dir).map(|d| d.flatten().filter_map(|e| e.file_name().into_string().ok()).collect()).unwrap_or_default();
        names.sort();
        names
    }

    fn level(&self, name: &str) -> u32 {
        read(&self.dir.join(name).join("brightness")).unwrap_or(0)
    }

    fn set(&self, name: &str, level: u32) -> io::Result<()> {
        let direct = fs::write(self.dir.join(name).join("brightness"), level.to_string());
        let Err(e) = direct else { return Ok(()) };
        // not writable for this user: brightnessctl can ask logind
        match Command::new("brightnessctl").args(["-q", "-c", "backlight", "-d", name, "set", &level.to_string()]).status() {
            Ok(s) if s.success() => Ok(()),
            _ => Err(io::Error::new(e.kind(), format!("{name}: {e}"))),
        }
    }

    pub fn is_dark(&self) -> bool {
        let names = self.names();
        !names.is_empty() && names.iter().all(|n| self.level(n) == 0)
    }

    fn lit(&self) -> Levels {
        self.names().into_iter().map(|n| (n.clone(), self.level(&n))).filter(|(_, v)| *v > 0).collect()
    }

    /// From the present levels to `to`, eased out over `time`.
    fn fade(&self, to: &[(String, u32)], time: Duration) -> io::Result<()> {
        const STEPS: u32 = 20;
        let from: Vec<i64> = to.iter().map(|(n, _)| i64::from(self.level(n))).collect();
        for step in 1..=STEPS {
            let left = (1.0 - f64::from(step) / f64::from(STEPS)).powi(2);
            for ((name, level), from) in to.iter().zip(&from) {
                let level = f64::from(*level) + (*from as f64 - f64::from(*level)) * left;
                self.set(name, level.round() as u32)?;
            }
            if step < STEPS {
                std::thread::sleep(time / STEPS);
            }
        }
        Ok(())
    }

    /// The warning before the screen goes off: down to a quarter. Returns the levels to
    /// give to `restore` or `off`.
    pub fn dim(&self) -> Levels {
        let was = self.lit();
        let low: Levels = was.iter().map(|(n, v)| (n.clone(), (v / 4).max(1))).collect();
        if let Err(e) = self.fade(&low, DIM_TIME) {
            eprintln!("hyprphone-screen: dim: {e}");
        }
        was
    }

    pub fn restore(&self, was: &[(String, u32)]) -> io::Result<()> {
        self.fade(was, UNDIM_TIME)
    }

    /// `part` (0 to 1) of what each backlight can do. Never 0: that is a dark screen.
    pub fn part(&self, part: f64) -> Levels {
        self.names()
            .into_iter()
            .filter_map(|n| {
                let max = read(&self.dir.join(&n).join("max_brightness"))?;
                Some((n, ((f64::from(max) * part.clamp(0.0, 1.0)).round() as u32).max(1)))
            })
            .collect()
    }

    /// Dark for a moment (the phone is at an ear): nothing is saved, so nobody hears of a
    /// screen that was turned off. Returns the levels to give to `restore`.
    pub fn cover(&self, dimmed: Option<Levels>) -> io::Result<Levels> {
        let levels = dimmed.unwrap_or_else(|| self.lit());
        let dark: Levels = self.names().into_iter().map(|n| (n, 0)).collect();
        self.fade(&dark, UNDIM_TIME).inspect_err(|_| {
            let _ = self.restore(&levels);
        })?;
        Ok(levels)
    }

    /// Saves the levels (`dimmed`: those from before the dimming) and fades to dark. An
    /// error means the screen is still lit.
    pub fn off(&self, dimmed: Option<Levels>) -> io::Result<()> {
        let names = self.names();
        if names.is_empty() {
            return Err(io::Error::other(format!("no backlight in {}", self.dir.display())));
        }
        let levels = dimmed.unwrap_or_else(|| self.lit());
        if !levels.is_empty() {
            let text: String = levels.iter().map(|(n, v)| format!("{n} {v}\n")).collect();
            if let Err(e) = fs::write(&self.saved, text) {
                eprintln!("hyprphone-screen: {}: {e}", self.saved.display());
            }
        }
        let dark: Levels = names.into_iter().map(|n| (n, 0)).collect();
        self.fade(&dark, OFF_TIME).inspect_err(|_| {
            let _ = self.restore(&levels);
        })
    }

    /// Back to the saved level, or half when there is none. A backlight that something else
    /// has lit in the meantime keeps its level.
    pub fn on(&self) -> io::Result<()> {
        let saved = fs::read_to_string(&self.saved).unwrap_or_default();
        let mut result = Ok(());
        for name in self.names().iter().filter(|n| self.level(n) == 0) {
            let level = saved
                .lines()
                .filter_map(|l| l.rsplit_once(' '))
                .find(|(n, _)| n == name)
                .and_then(|(_, v)| v.parse().ok())
                .filter(|v| *v > 0)
                .unwrap_or_else(|| (read(&self.dir.join(name).join("max_brightness")).unwrap_or(2) / 2).max(1));
            if let Err(e) = self.set(name, level) {
                result = Err(e);
            }
        }
        result
    }
}

/// The way to a new level that nobody waits for. The program goes on meanwhile, and whoever
/// else sets the backlight (a finger on the slider) ends it.
pub struct Ramp {
    /// Name, where it started, where it ends, what was written last.
    lights: Vec<(String, u32, u32, u32)>,
    start: Instant,
    next: Instant,
}

impl Ramp {
    pub fn new(backlight: &Backlight, to: Levels, now: Instant) -> Self {
        let lights = to.into_iter().map(|(n, to)| (backlight.level(&n), n, to)).filter(|(from, _, to)| *from > 0 && from != to);
        Ramp { lights: lights.map(|(from, n, to)| (n, from, to, from)).collect(), start: now, next: now }
    }

    /// Where it is going, for what cannot wait until it is there.
    pub fn target(&self) -> Levels {
        self.lights.iter().map(|(n, _, to, _)| (n.clone(), *to)).collect()
    }

    pub fn deadline(&self) -> Instant {
        self.next
    }

    /// The next step. False when it is over.
    pub fn tick(&mut self, backlight: &Backlight, now: Instant) -> bool {
        if now < self.next {
            return true;
        }
        self.next = now + RAMP_STEP;
        let part = (now.duration_since(self.start).as_secs_f64() / RAMP_TIME.as_secs_f64()).min(1.0);
        self.lights.retain_mut(|(name, from, to, last)| {
            if backlight.level(name) != *last {
                return false; // somebody else's level now
            }
            // even steps for the eye are equal shares, not equal amounts
            let level = (f64::from(*from) * (f64::from(*to) / f64::from(*from)).powf(part)).round() as u32;
            if level != *last && backlight.set(name, level).is_err() {
                return false;
            }
            *last = level;
            level != *to
        });
        part < 1.0 && !self.lights.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ms(v: u64) -> Duration {
        Duration::from_millis(v)
    }

    #[test]
    fn short_press_turns_off_and_the_next_press_wakes() {
        let (mut k, t) = (PowerKey::new(ms(2500)), Instant::now());
        assert_eq!(k.down(true, t), None);
        assert_eq!(k.up(true, t + ms(120)), Some(Act::Off));
        assert_eq!(k.down(false, t + ms(900)), Some(Act::On));
        // the release of the press that woke it must not turn it off again
        assert_eq!(k.up(true, t + ms(1000)), None);
        assert_eq!(k.deadline(), None);
    }

    #[test]
    fn hold_opens_the_menu_once() {
        let (mut k, t) = (PowerKey::new(ms(2500)), Instant::now());
        k.down(true, t);
        assert_eq!(k.deadline(), Some(t + ms(2500)));
        assert_eq!(k.tick(t + ms(2499)), None);
        assert_eq!(k.tick(t + ms(2500)), Some(Act::Menu));
        assert_eq!(k.tick(t + ms(2600)), None);
        assert_eq!(k.deadline(), None);
        assert_eq!(k.up(true, t + ms(3000)), None);
    }

    #[test]
    fn hold_from_a_dark_screen_wakes_then_opens_the_menu() {
        let (mut k, t) = (PowerKey::new(ms(2500)), Instant::now());
        assert_eq!(k.down(false, t), Some(Act::On));
        assert_eq!(k.tick(t + ms(2500)), Some(Act::Menu));
        assert_eq!(k.up(true, t + ms(2700)), None);
    }

    #[test]
    fn power_with_volume_down_takes_a_screenshot_and_nothing_else() {
        let (mut k, mut v, t) = (PowerKey::new(ms(2500)), VolumeDown::default(), Instant::now());
        // volume first
        v.down(t);
        assert_eq!(v.answer(t + ms(20)), None);
        assert_eq!(v.deadline(), Some(t + CHORD));
        k.down(true, t + ms(90));
        assert!(v.joins(t + ms(90)));
        assert_eq!(k.chord(), Some(Act::Screenshot));
        v.spend();
        assert_eq!(v.answer(t + ms(100)), Some(false));
        assert_eq!(v.answer(t + ms(900)), Some(false)); // still held: the key repeats
        assert_eq!(k.deadline(), None); // no menu
        assert_eq!(k.up(true, t + ms(300)), None); // and the screen stays on
        v.up(t + ms(1000));
        assert_eq!(v.answer(t + ms(1030)), Some(false)); // a program that was late to ask
        // the next press is a volume key again
        v.down(t + ms(1200));
        assert_eq!(v.answer(t + ms(1200) + CHORD), Some(true));

        // power first, even long before
        let t = t + ms(5000);
        k.down(true, t);
        assert_eq!(k.chord(), Some(Act::Screenshot));
        assert_eq!(k.chord(), None); // once
        assert_eq!(k.up(true, t + ms(100)), None);
    }

    #[test]
    fn volume_down_alone_changes_the_volume() {
        let (mut v, t) = (VolumeDown::default(), Instant::now());
        assert_eq!(v.answer(t), Some(true)); // never seen this key: not in the way
        v.down(t);
        v.up(t + ms(60));
        assert_eq!(v.answer(t + ms(61)), Some(true)); // a short press does not wait
        v.down(t + ms(500));
        assert!(!v.joins(t + ms(1000))); // held down to go quiet, then the power key
        assert_eq!(v.answer(t + ms(1000)), Some(true));
    }

    #[test]
    fn no_screenshot_of_a_dark_screen_or_over_the_menu() {
        let (mut k, t) = (PowerKey::new(ms(2500)), Instant::now());
        k.down(false, t);
        assert_eq!(k.chord(), None);
        assert_eq!(k.up(true, t + ms(100)), None);
        k.down(true, t + ms(1000));
        k.tick(t + ms(3500));
        assert_eq!(k.chord(), None);
    }

    #[test]
    fn a_hold_given_up_halfway_does_nothing() {
        let (mut k, t) = (PowerKey::new(ms(2500)), Instant::now());
        k.down(true, t);
        assert_eq!(k.up(true, t + ms(1800)), None);
        assert_eq!(k.up(true, t + ms(1900)), None); // a release without a press
        assert_eq!(k.up(false, t + ms(2000)), Some(Act::On)); // ... on a dark screen
    }

    /// A fake /sys/class/backlight with one panel at LEVEL of 4094.
    fn panel(test: &str, level: u32) -> (PathBuf, Backlight) {
        let root = std::env::temp_dir().join(format!("hyprphone-screen-{test}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let p = root.join("bl/panel0");
        fs::create_dir_all(&p).unwrap();
        fs::write(p.join("brightness"), format!("{level}\n")).unwrap();
        fs::write(p.join("max_brightness"), "4094\n").unwrap();
        let bl = Backlight::new(root.join("bl"), root.join("saved"));
        (root, bl)
    }

    #[test]
    fn brightness_comes_back_as_it_was() {
        let (root, bl) = panel("same", 733);
        bl.off(None).unwrap();
        assert!(bl.is_dark());
        bl.off(None).unwrap(); // a second off must not save the 0
        bl.on().unwrap();
        assert_eq!(bl.level("panel0"), 733);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn dimmed_then_off_still_comes_back_as_it_was() {
        let (root, bl) = panel("dim", 800);
        let was = bl.dim();
        assert_eq!(bl.level("panel0"), 200);
        bl.restore(&was).unwrap();
        assert_eq!(bl.level("panel0"), 800);
        let was = bl.dim();
        bl.off(Some(was)).unwrap();
        assert!(bl.is_dark());
        bl.on().unwrap();
        assert_eq!(bl.level("panel0"), 800);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn a_new_run_lights_a_dark_screen() {
        let (root, bl) = panel("restart", 900);
        bl.off(None).unwrap();
        let again = Backlight::new(root.join("bl"), root.join("saved"));
        assert!(again.is_dark());
        again.on().unwrap();
        assert_eq!(again.level("panel0"), 900);
        // and with no saved level: half
        again.off(None).unwrap();
        fs::remove_file(root.join("saved")).unwrap();
        again.on().unwrap();
        assert_eq!(again.level("panel0"), 2047);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn a_level_set_while_dark_stays() {
        let (root, bl) = panel("other", 500);
        bl.off(None).unwrap();
        fs::write(root.join("bl/panel0/brightness"), "1200").unwrap();
        bl.on().unwrap();
        assert_eq!(bl.level("panel0"), 1200);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn a_ramp_gets_there_and_gives_way() {
        let (root, bl) = panel("ramp", 400);
        assert_eq!(bl.part(0.5), vec![("panel0".to_string(), 2047)]);
        assert_eq!(bl.part(0.0), vec![("panel0".to_string(), 1)]);
        let t = Instant::now();
        let mut r = Ramp::new(&bl, bl.part(0.5), t);
        assert!(r.tick(&bl, t));
        assert!(r.tick(&bl, t + ms(500)));
        let half = bl.level("panel0");
        assert!(half > 850 && half < 950, "{half}"); // the middle for the eye
        assert!(r.tick(&bl, t + ms(510))); // not time yet
        assert_eq!(bl.level("panel0"), half);
        assert_eq!(r.target(), vec![("panel0".to_string(), 2047)]);
        assert!(!r.tick(&bl, t + ms(1000)));
        assert_eq!(bl.level("panel0"), 2047);
        // a finger on the slider
        let mut r = Ramp::new(&bl, bl.part(0.1), t);
        assert!(r.tick(&bl, t + ms(300)));
        fs::write(root.join("bl/panel0/brightness"), "3000").unwrap();
        assert!(!r.tick(&bl, t + ms(400)));
        assert_eq!(bl.level("panel0"), 3000);
        // a dark screen stays dark
        bl.off(None).unwrap();
        assert!(!Ramp::new(&bl, bl.part(0.5), t).tick(&bl, t));
        assert!(bl.is_dark());
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn covered_at_the_ear_nothing_is_saved() {
        let (root, bl) = panel("cover", 700);
        let was = bl.cover(None).unwrap();
        assert!(bl.is_dark());
        assert!(!root.join("saved").exists());
        bl.restore(&was).unwrap();
        assert_eq!(bl.level("panel0"), 700);
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn power_from_outside() {
        let root = std::env::temp_dir().join(format!("hyprphone-screen-supply-{}", std::process::id()));
        for (name, kind, online) in [("battery", "Battery", "1"), ("usb", "USB", "0")] {
            fs::create_dir_all(root.join(name)).unwrap();
            fs::write(root.join(name).join("type"), kind).unwrap();
            fs::write(root.join(name).join("online"), online).unwrap();
        }
        assert!(!powered(&root));
        fs::write(root.join("usb/online"), "1\n").unwrap();
        assert!(powered(&root));
        fs::remove_dir_all(root).unwrap();
    }

    #[test]
    fn no_backlight_is_an_error() {
        let bl = Backlight::new("/nonexistent".into(), "/nonexistent-saved".into());
        assert!(bl.off(None).is_err());
        assert!(!bl.is_dark());
    }
}
