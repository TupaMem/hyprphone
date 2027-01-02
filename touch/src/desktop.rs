//! What Hyprland shows: which desktop is active, which have windows, which app has focus.
//! Read by a thread of its own, on Hyprland's events, so a finger never waits for Hyprland.
use std::env;
use std::io::{BufRead, BufReader};
use std::os::unix::net::UnixStream;
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

use crate::hypr;

/// Desktops the status bar shows and the home desktop is chosen from.
const MAX_DESKTOPS: i64 = 10;

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Desktop {
    pub active: i64,
    /// Numbered desktops with windows, ascending.
    pub occupied: Vec<i64>,
    /// Apps are put away on hidden workspaces: there is something for Recents to show.
    pub parked: bool,
    /// app_id of the focused window. With none focused (one of two just closed), of the one
    /// used last on the active desktop, and then `unfocused` is its address.
    pub app: String,
    pub unfocused: Option<String>,
    /// That window's address, and whether it is fullscreen.
    pub address: String,
    pub pid: i32,
    pub fullscreen: bool,
    /// It floats over another window of the same app.
    pub dialog: bool,
    /// Where it is on the phone's own screen: x0, y0, x1, y1 as fractions.
    pub place: [f64; 4],
}

impl Desktop {
    /// The active desktop has no windows: it is the home screen.
    pub fn is_home(&self) -> bool {
        !self.occupied.contains(&self.active)
    }

    /// Home is an empty desktop, right of all the others, as on Android. With the last one
    /// in use, the first empty one.
    pub fn home(&self) -> i64 {
        if self.is_home() && self.active > 0 {
            return self.active;
        }
        let next = self.occupied.last().map_or(1, |l| l + 1);
        if next <= MAX_DESKTOPS {
            return next;
        }
        (1..).find(|i| !self.occupied.contains(i)).unwrap_or(next)
    }

    /// The nearest desktop with windows to the right (or left).
    pub fn neighbour(&self, right: bool) -> Option<i64> {
        if right {
            self.occupied.iter().copied().find(|i| *i > self.active)
        } else {
            self.occupied.iter().rev().copied().find(|i| *i < self.active)
        }
    }

    fn read() -> Option<Self> {
        let active = hypr::json("j/activeworkspace")?["id"].as_i64()?;
        let workspaces = hypr::json("j/workspaces")?;
        let workspaces = workspaces.as_array()?;
        let parked = workspaces.iter().any(|w| {
            w["name"].as_str().is_some_and(|n| n.starts_with("special:min")) && w["windows"].as_i64().unwrap_or(0) > 0
        });
        let mut occupied: Vec<i64> = workspaces
            .iter()
            .filter(|w| w["windows"].as_i64().unwrap_or(0) > 0)
            .filter_map(|w| w["id"].as_i64())
            .filter(|id| *id > 0)
            .collect();
        occupied.sort_unstable();
        let text = |w: &serde_json::Value, key: &str| w[key].as_str().unwrap_or_default().to_string();
        let mut window = hypr::json("j/activewindow").unwrap_or_default();
        let mut unfocused = None;
        let floats = window["floating"] == true;
        let mut dialog = false;
        if (text(&window, "class").is_empty() || floats) && occupied.contains(&active) {
            let clients = hypr::json("j/clients")?;
            let here = || clients.as_array().into_iter().flatten().filter(|w| w["workspace"]["id"].as_i64() == Some(active));
            if floats {
                dialog = here().any(|w| w["floating"] == false && w["class"] == window["class"]);
            } else if let Some(w) = here().min_by_key(|w| w["focusHistoryID"].as_i64().unwrap_or(i64::MAX)) {
                window = w.clone();
                unfocused = Some(text(w, "address"));
            }
        }
        // 2: fullscreen, 1 is only maximized
        let fullscreen = window["fullscreen"].as_i64().is_some_and(|f| f >= 2);
        Some(Desktop { active, occupied, parked, app: text(&window, "class"), unfocused, address: text(&window, "address"), pid: window["pid"].as_i64().unwrap_or(0) as i32, fullscreen, dialog, place: place(&window).unwrap_or_default() })
    }
}

fn place(window: &serde_json::Value) -> Option<[f64; 4]> {
    let monitors = hypr::json("j/monitors")?;
    let (at, size) = (&window["at"], &window["size"]);
    let (sx, sy, sw, sh) = screen(&monitors[0])?;
    let (x, y, w, h) = (at[0].as_f64()? - sx, at[1].as_f64()? - sy, size[0].as_f64()?, size[1].as_f64()?);
    Some([x / sw, y / sh, (x + w) / sw, (y + h) / sh])
}

/// A monitor's place and size in logical px, as the picture lies on it.
fn screen(m: &serde_json::Value) -> Option<(f64, f64, f64, f64)> {
    let scale = m["scale"].as_f64().filter(|s| *s > 0.0)?;
    let (w, h) = (m["width"].as_f64()? / scale, m["height"].as_f64()? / scale);
    let (w, h) = if m["transform"].as_i64()? % 2 == 1 { (h, w) } else { (w, h) };
    Some((m["x"].as_f64()?, m["y"].as_f64()?, w, h))
}

/// None until Hyprland has answered, and when it stops answering.
#[derive(Clone, Default)]
pub struct Watch(Arc<Mutex<Option<Desktop>>>);

impl Watch {
    pub fn start() -> Self {
        let watch = Watch::default();
        let shared = watch.clone();
        thread::spawn(move || {
            loop {
                shared.follow();
                thread::sleep(Duration::from_secs(1));
            }
        });
        watch
    }

    pub fn now(&self) -> Option<Desktop> {
        self.0.lock().ok().and_then(|d| d.clone())
    }

    /// Reads once more: Hyprland has no event for a window whose size changed, as it does when
    /// the keyboard comes and goes.
    pub fn look(&self) {
        let shared = self.clone();
        thread::spawn(move || shared.set(Desktop::read()));
    }

    fn set(&self, d: Option<Desktop>) {
        if let Ok(mut now) = self.0.lock() {
            *now = d;
        }
    }

    /// Reads once, then again after every event that can change the answer.
    fn follow(&self) {
        let Ok(path) = hypr::socket_path(".socket2.sock") else { return };
        let Ok(sock) = UnixStream::connect(path) else {
            self.set(None);
            return;
        };
        self.set(Desktop::read());
        for line in BufReader::new(sock).lines() {
            let Ok(line) = line else { break };
            let name = line.split(">>").next().unwrap_or("");
            let matters = ["workspace", "activewindow", "openwindow", "closewindow", "movewindow", "focusedmon", "createworkspace", "destroyworkspace", "fullscreen", "changefloatingmode"];
            if matters.contains(&name) {
                self.set(Desktop::read());
            }
        }
        self.set(None);
    }
}

/// Whether there is a Hyprland session to ask at all.
pub fn in_session() -> bool {
    env::var("HYPRLAND_INSTANCE_SIGNATURE").is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn desk(active: i64, occupied: &[i64]) -> Desktop {
        Desktop { active, occupied: occupied.to_vec(), ..Default::default() }
    }

    #[test]
    fn home_is_right_of_the_apps() {
        assert_eq!(desk(1, &[1]).home(), 2);
        assert_eq!(desk(2, &[1, 2, 5]).home(), 6);
        assert_eq!(desk(1, &[]).home(), 1);
        assert_eq!(desk(4, &[1, 2]).home(), 4); // already there
        assert_eq!(desk(10, &[1, 3, 10]).home(), 2); // no room on the right
        assert!(desk(4, &[1, 2]).is_home());
    }

    #[test]
    fn the_screen_as_the_picture_lies_on_it() {
        let m = |turn: i64| serde_json::json!({ "width": 1440, "height": 3168, "scale": 3.0, "transform": turn, "x": 0, "y": 0 });
        assert_eq!(screen(&m(0)), Some((0.0, 0.0, 480.0, 1056.0)));
        assert_eq!(screen(&m(1)), Some((0.0, 0.0, 1056.0, 480.0)));
    }

    #[test]
    fn neighbours_skip_empty_desktops() {
        let d = desk(3, &[1, 3, 6]);
        assert_eq!(d.neighbour(true), Some(6));
        assert_eq!(d.neighbour(false), Some(1));
        assert_eq!(desk(6, &[1, 3, 6]).neighbour(true), None);
        assert_eq!(desk(7, &[1, 3, 6]).neighbour(false), Some(6)); // from home
    }
}
