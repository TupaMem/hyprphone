//! What Back does in which app: touch/data/back.json, with the user's own rules from
//! ~/.config/nandoroid/back.json in front of them.
use std::env;
use std::fs;
use std::path::PathBuf;

use serde_json::Value;

const DEFAULTS: &str = include_str!("../data/back.json");

#[derive(Debug, Clone, PartialEq)]
pub enum Answer {
    /// A key for the focused window, e.g. `Alt+Left`.
    Key(String),
    /// Back means nothing here (terminals): the edges are the app's.
    Nothing,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Rule {
    pub answer: Answer,
    /// Which edges start Back over this app.
    pub left: bool,
    pub right: bool,
}

pub struct Rules {
    /// Width of the edge strips in logical px.
    pub strip: f64,
    entries: Vec<(String, Rule)>,
    default: Rule,
}

/// `*` stands for anything; letter case does not matter.
fn matches(pattern: &str, app: &str) -> bool {
    let (p, a) = (pattern.to_lowercase(), app.to_lowercase());
    let mut parts = p.split('*');
    let first = parts.next().unwrap_or("");
    let Some(mut rest) = a.strip_prefix(first) else { return false };
    let mut parts: Vec<&str> = parts.collect();
    let Some(last) = parts.pop() else { return rest.is_empty() };
    for part in parts {
        let Some(i) = rest.find(part) else { return false };
        rest = &rest[i + part.len()..];
    }
    rest.ends_with(last)
}

fn rule(v: &Value) -> Option<Rule> {
    let answer = match &v["back"] {
        Value::String(s) if s == "nothing" => Answer::Nothing,
        Value::String(s) if !s.is_empty() => Answer::Key(s.clone()),
        _ => return None,
    };
    let kept: Vec<&str> = v["appKeepsEdges"].as_array().map(|a| a.iter().filter_map(Value::as_str).collect()).unwrap_or_default();
    let on = |edge: &str| answer != Answer::Nothing && !kept.contains(&edge);
    Some(Rule { left: on("left"), right: on("right"), answer })
}

impl Rules {
    pub fn parse(own: Option<&str>) -> Self {
        let mut rules = Rules {
            strip: 20.0,
            entries: Vec::new(),
            default: Rule { answer: Answer::Key("Escape".into()), left: true, right: true },
        };
        // the user's first: the first matching entry wins
        for (name, text) in [("back.json of the user", own), ("the built-in back.json", Some(DEFAULTS))] {
            let Some(text) = text else { continue };
            let v: Value = match serde_json::from_str(text) {
                Ok(v) => v,
                Err(e) => {
                    eprintln!("touch-shell: {name}: {e}");
                    continue;
                }
            };
            if let Some(px) = v["stripWidth"].as_f64().filter(|_| own.is_none() || name.contains("user")) {
                rules.strip = px.clamp(0.0, 60.0);
            }
            for e in v["apps"].as_array().into_iter().flatten() {
                match (e["app"].as_str(), rule(e)) {
                    (Some(app), Some(r)) => rules.entries.push((app.to_string(), r)),
                    _ => eprintln!("touch-shell: {name}: skipped {e}"),
                }
            }
        }
        rules
    }

    pub fn load() -> Self {
        let path = own_path();
        Self::parse(path.and_then(|p| fs::read_to_string(p).ok()).as_deref())
    }

    pub fn for_app(&self, app: &str) -> &Rule {
        self.entries.iter().find(|(p, _)| matches(p, app)).map_or(&self.default, |(_, r)| r)
    }
}

fn own_path() -> Option<PathBuf> {
    let base = env::var("XDG_CONFIG_HOME").map(PathBuf::from).or_else(|_| env::var("HOME").map(|h| PathBuf::from(h).join(".config"))).ok()?;
    Some(base.join("nandoroid/back.json"))
}

/// Arguments for wtype: `Alt+Left` is `-M alt -k Left -m alt`.
pub fn wtype_args(key: &str) -> Vec<String> {
    let mut parts: Vec<&str> = key.split('+').collect();
    let main = parts.pop().unwrap_or("Escape");
    let mods: Vec<String> = parts.iter().map(|m| m.to_lowercase()).collect();
    let mut args = Vec::new();
    for m in &mods {
        args.extend(["-M".to_string(), m.clone()]);
    }
    args.extend(["-k".to_string(), main.to_string()]);
    for m in mods.iter().rev() {
        args.extend(["-m".to_string(), m.clone()]);
    }
    args
}

#[cfg(test)]
mod tests {
    use super::*;

    fn key(rules: &Rules, app: &str) -> Answer {
        rules.for_app(app).answer.clone()
    }

    #[test]
    fn built_in_rules() {
        let r = Rules::parse(None);
        assert_eq!(r.strip, 20.0);
        assert_eq!(key(&r, "firefox"), Answer::Key("Alt+Left".into()));
        assert_eq!(key(&r, "org.gnome.Nautilus"), Answer::Key("Alt+Left".into()));
        assert_eq!(key(&r, "org.telegram.desktop"), Answer::Key("Escape".into()));
        assert_eq!(key(&r, "waydroid.com.android.settings"), Answer::Key("XF86Back".into()));
        assert_eq!(key(&r, "something.else"), Answer::Key("Escape".into()));
        let foot = r.for_app("foot");
        assert_eq!((&foot.answer, foot.left, foot.right), (&Answer::Nothing, false, false));
    }

    #[test]
    fn the_users_rules_win_and_a_broken_file_changes_nothing() {
        let own = r#"{"stripWidth": 28, "apps": [{"app": "firefox", "back": "Escape", "appKeepsEdges": ["left"]}]}"#;
        let r = Rules::parse(Some(own));
        assert_eq!(r.strip, 28.0);
        let ff = r.for_app("Firefox");
        assert_eq!((&ff.answer, ff.left, ff.right), (&Answer::Key("Escape".into()), false, true));
        assert_eq!(key(&r, "foot"), Answer::Nothing);
        let r = Rules::parse(Some("{ not json"));
        assert_eq!((r.strip, key(&r, "firefox")), (20.0, Answer::Key("Alt+Left".into())));
    }

    #[test]
    fn patterns_and_keys() {
        assert!(matches("waydroid.*", "waydroid.org.telegram"));
        assert!(matches("*term*", "org.wezfurlong.wezterm"));
        assert!(!matches("foot", "footclient"));
        assert_eq!(wtype_args("Alt+Left"), ["-M", "alt", "-k", "Left", "-m", "alt"]);
        assert_eq!(wtype_args("Escape"), ["-k", "Escape"]);
    }
}
