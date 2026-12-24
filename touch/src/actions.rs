//! Maps recognized gestures to Hyprland dispatchers and shell commands.
use crate::gestures::{Edge, Gesture, Kind};

/// Interval between desktop changes made by a magnet drag, seconds.
pub const STEP_INTERVAL: f64 = 0.4;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Action {
    /// Hyprland dispatcher sent over the IPC socket, e.g. `workspace e+1`.
    Dispatch(String),
    /// Shell command run with `sh -c`.
    Spawn(String),
}

/// Commands for the shell-owned panels. `None` means no action.
#[derive(Debug, Clone, Default)]
pub struct Commands {
    pub shade: Option<String>,
    pub quick: Option<String>,
    pub recents: Option<String>,
    pub drawer: Option<String>,
    pub rescue: Option<String>,
}

/// The same dispatcher in Hyprland's Lua syntax (0.55+, `configProvider: lua`), where
/// `dispatch` means `hl.dispatch(...)` and the old hyprlang words are a syntax error.
pub fn to_lua(cmd: &str) -> String {
    let (name, arg) = cmd.split_once(' ').unwrap_or((cmd, ""));
    let arg = arg.trim();
    match name {
        "workspace" => format!("hl.dsp.focus({{ workspace = \"{arg}\" }})"),
        "movetoworkspace" => format!("hl.dsp.window.move({{ workspace = \"{arg}\" }})"),
        "movetoworkspacesilent" => format!("hl.dsp.window.move({{ workspace = \"{arg}\", follow = false }})"),
        "setfloating" => "hl.dsp.window.float({ action = \"enable\" })".to_string(),
        "movewindowpixel" => {
            // "+6 -3,activewindow": a relative move of the focused window
            let xy = arg.split(',').next().unwrap_or("");
            let mut it = xy.split_whitespace().map(|v| v.parse::<i64>().unwrap_or(0));
            let (x, y) = (it.next().unwrap_or(0), it.next().unwrap_or(0));
            format!("hl.dsp.window.move({{ x = {x}, y = {y}, relative = true }})")
        }
        _ => cmd.to_string(),
    }
}

pub struct Mapper {
    pub cmds: Commands,
    /// Raw digitizer units to window pixels.
    scale: f64,
    last_step: Option<f64>,
}

impl Mapper {
    pub fn new(cmds: Commands, scale: f64) -> Self {
        Mapper { cmds, scale, last_step: None }
    }

    /// `has_window`: whether a window is focused, needed only for the bottom edge swipe.
    pub fn map(&mut self, g: &Gesture, has_window: bool) -> Vec<Action> {
        let dispatch = |s: &str| vec![Action::Dispatch(s.to_string())];
        let spawn = |c: &Option<String>| c.iter().map(|s| Action::Spawn(s.clone())).collect::<Vec<_>>();
        match g.kind {
            // home: the window is put away (recents still has it), the workspace stays
            Kind::EdgeUpBottom if has_window => dispatch("movetoworkspacesilent special:minimized"),
            Kind::EdgeHoldBottom => spawn(&self.cmds.recents),
            Kind::EdgeUpBottom => spawn(&self.cmds.drawer),
            // from the right half: quick settings, as on Android
            Kind::EdgeDownTop if g.dx > 0.5 && self.cmds.quick.is_some() => spawn(&self.cmds.quick),
            Kind::EdgeDownTop => spawn(&self.cmds.shade),
            Kind::CornerLeft | Kind::CornerRight => spawn(&self.cmds.recents),
            Kind::AnchorNext => dispatch("workspace e+1"),
            Kind::AnchorPrev => dispatch("workspace e-1"),
            Kind::MagnetStart => {
                self.last_step = None;
                dispatch("setfloating")
            }
            Kind::MagnetDrag => {
                let mut out = Vec::new();
                // relative move: the signs make Hyprland read the numbers as offsets
                let (x, y) = ((g.dx * self.scale).round() as i64, (g.dy * self.scale).round() as i64);
                if x != 0 || y != 0 {
                    out.extend(dispatch(&format!("movewindowpixel {x:+} {y:+},activewindow")));
                }
                if let Some(edge) = g.edge.filter(|_| self.step_due(g.t)) {
                    self.last_step = Some(g.t);
                    let dir = if edge == Edge::Right { "e+1" } else { "e-1" };
                    out.extend(dispatch(&format!("movetoworkspace {dir}")));
                }
                out
            }
            Kind::MagnetRelease => Vec::new(),
            Kind::Rescue => spawn(&self.cmds.rescue),
            // streamed to the shell by main.rs, not turned into commands here
            Kind::BottomPull | Kind::BottomPullEnd | Kind::BottomPullCancel => Vec::new(),
        }
    }

    fn step_due(&self, t: f64) -> bool {
        self.last_step.is_none_or(|last| t - last >= STEP_INTERVAL)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn gest(kind: Kind, t: f64, edge: Option<Edge>) -> Gesture {
        Gesture { kind, t, dx: 0.0, dy: 0.0, edge }
    }

    #[test]
    fn bottom_swipe_goes_home_or_opens_drawer() {
        let mut m = Mapper::new(Commands { drawer: Some("drawer".into()), ..Default::default() }, 1.0);
        let g = gest(Kind::EdgeUpBottom, 0.0, None);
        assert_eq!(m.map(&g, true), vec![Action::Dispatch("movetoworkspacesilent special:minimized".into())]);
        assert_eq!(m.map(&g, false), vec![Action::Spawn("drawer".into())]);
    }

    #[test]
    fn dispatchers_in_lua_syntax() {
        assert_eq!(to_lua("workspace e+1"), "hl.dsp.focus({ workspace = \"e+1\" })");
        assert_eq!(to_lua("movetoworkspacesilent special:minimized"), "hl.dsp.window.move({ workspace = \"special:minimized\", follow = false })");
        assert_eq!(to_lua("movewindowpixel +6 -3,activewindow"), "hl.dsp.window.move({ x = 6, y = -3, relative = true })");
        assert_eq!(to_lua("setfloating"), "hl.dsp.window.float({ action = \"enable\" })");
    }

    #[test]
    fn unset_commands_do_nothing() {
        let mut m = Mapper::new(Commands::default(), 1.0);
        assert!(m.map(&gest(Kind::EdgeDownTop, 0.0, None), false).is_empty());
    }

    #[test]
    fn magnet_steps_are_throttled() {
        let mut m = Mapper::new(Commands::default(), 2.0);
        m.map(&gest(Kind::MagnetStart, 0.0, None), false);
        let right = Some(Edge::Right);
        assert_eq!(m.map(&gest(Kind::MagnetDrag, 1.0, right), false), vec![Action::Dispatch("movetoworkspace e+1".into())]);
        assert!(m.map(&gest(Kind::MagnetDrag, 1.1, right), false).is_empty());
        let mut d = gest(Kind::MagnetDrag, 1.2, None);
        d.dx = 3.0;
        d.dy = -1.5;
        assert_eq!(m.map(&d, false), vec![Action::Dispatch("movewindowpixel +6 -3,activewindow".into())]);
        assert_eq!(m.map(&gest(Kind::MagnetDrag, 1.5, Some(Edge::Left)), false).last(), Some(&Action::Dispatch("movetoworkspace e-1".into())));
    }
}
