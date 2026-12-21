//! Drawing and on-screen key layout shared by hyprphone-kbd and hyprphone-rescue.
//!
//! Both programs draw with tiny-skia into wl_shm buffers and need no toolkit,
//! so they keep working when the Quickshell shell is gone.
use std::env;
use std::fs;
use std::process::Command;

use tiny_skia::{Color, FillRule, Paint, PathBuilder, Pixmap, Rect, Transform};

// ───────────────────────────── colours ─────────────────────────────

#[derive(Clone, Copy)]
pub struct Theme {
    pub bg: Color,
    pub key: Color,
    pub key_special: Color,
    pub key_pressed: Color,
    pub text: Color,
    pub subtext: Color,
    pub accent: Color,
    pub on_accent: Color,
}

fn hex(s: &str) -> Option<Color> {
    let s = s.trim().trim_start_matches('#');
    if s.len() != 6 {
        return None;
    }
    let v = u32::from_str_radix(s, 16).ok()?;
    Some(Color::from_rgba8((v >> 16) as u8, (v >> 8) as u8, v as u8, 255))
}

impl Theme {
    /// Material colours from the matugen file the shell also reads; a dark
    /// default when it is missing (first boot, or theming not installed).
    pub fn load() -> Self {
        let mut t = Theme {
            bg: Color::from_rgba8(0x1b, 0x1b, 0x1f, 255),
            key: Color::from_rgba8(0x34, 0x34, 0x3a, 255),
            key_special: Color::from_rgba8(0x26, 0x26, 0x2b, 255),
            key_pressed: Color::from_rgba8(0x4a, 0x4a, 0x52, 255),
            text: Color::from_rgba8(0xe4, 0xe1, 0xe6, 255),
            subtext: Color::from_rgba8(0xa0, 0x9d, 0xa6, 255),
            accent: Color::from_rgba8(0xa8, 0xc7, 0xfa, 255),
            on_accent: Color::from_rgba8(0x06, 0x2e, 0x6f, 255),
        };
        let Ok(home) = env::var("HOME") else { return t };
        let path = format!("{home}/.local/state/quickshell/user/generated/colors.json");
        let Ok(text) = fs::read_to_string(path) else { return t };
        let Ok(v) = serde_json::from_str::<serde_json::Value>(&text) else { return t };
        let get = |k: &str| v.get(k).and_then(|x| x.as_str()).and_then(hex);
        if let Some(c) = get("surface_container_low") { t.bg = c; }
        if let Some(c) = get("surface_container_highest") { t.key = c; }
        if let Some(c) = get("surface_container") { t.key_special = c; }
        if let Some(c) = get("secondary_container") { t.key_pressed = c; }
        if let Some(c) = get("on_surface") { t.text = c; }
        if let Some(c) = get("on_surface_variant") { t.subtext = c; }
        if let Some(c) = get("primary") { t.accent = c; }
        if let Some(c) = get("on_primary") { t.on_accent = c; }
        t
    }
}

// ───────────────────────────── text ─────────────────────────────

pub struct Font {
    font: fontdue::Font,
    /// Used for characters the main font lacks (Cyrillic in some Google Sans builds).
    fallback: Option<Box<Font>>,
}

fn fc_match(pattern: &str) -> Option<String> {
    let out = Command::new("fc-match").args(["-f", "%{file}", pattern]).output().ok()?;
    let p = String::from_utf8(out.stdout).ok()?;
    if p.is_empty() { None } else { Some(p) }
}

impl Font {
    fn from_file(path: &str) -> Option<Self> {
        let data = fs::read(path).ok()?;
        let font = fontdue::Font::from_bytes(data, fontdue::FontSettings::default()).ok()?;
        Some(Font { font, fallback: None })
    }

    /// The font that draws `c`: this one, else the fallback chain.
    fn pick(&self, c: char) -> &fontdue::Font {
        if self.font.lookup_glyph_index(c) != 0 {
            return &self.font;
        }
        match &self.fallback {
            Some(f) => f.pick(c),
            None => &self.font,
        }
    }

    /// The UI font: the shell's own if fontconfig knows it, else any sans.
    pub fn ui() -> Option<Self> {
        let mut paths: Vec<String> = ["Google Sans Flex", "sans-serif:lang=ru", "Noto Sans", "sans-serif"].iter().filter_map(|p| fc_match(p)).collect();
        paths.extend(["/usr/share/fonts/noto/NotoSans-Regular.ttf", "/usr/share/fonts/TTF/DejaVuSans.ttf"].map(String::from));
        paths.dedup();
        let mut fonts: Vec<Font> = Vec::new();
        for p in paths {
            if fonts.len() >= 3 {
                break;
            }
            if let Some(f) = Font::from_file(&p) {
                fonts.push(f);
            }
        }
        let mut chain: Option<Font> = None;
        while let Some(mut f) = fonts.pop() {
            f.fallback = chain.map(Box::new);
            chain = Some(f);
        }
        chain
    }

    /// Material Symbols, for key icons. None when the font is not installed.
    pub fn icons() -> Option<Self> {
        let path = fc_match("Material Symbols Rounded")?;
        if !path.to_lowercase().contains("material") {
            return None; // fontconfig fell back to some other font
        }
        Font::from_file(&path)
    }

    pub fn has(&self, c: char) -> bool {
        self.pick(c).lookup_glyph_index(c) != 0
    }

    pub fn width(&self, text: &str, size: f32) -> f32 {
        text.chars().map(|c| self.pick(c).metrics(c, size).advance_width).sum()
    }

    /// Draws `text` with its middle at (cx, cy); clipped to `max_w` with an ellipsis.
    pub fn draw_centered(&self, pm: &mut Pixmap, text: &str, cx: f32, cy: f32, size: f32, color: Color, max_w: f32) {
        let text = self.fit(text, size, max_w);
        let w = self.width(&text, size);
        self.draw(pm, &text, cx - w / 2.0, cy, size, color);
    }

    /// Like draw_centered, but a label too wide for one line is split at the space
    /// nearest its middle and drawn on two.
    pub fn draw_centered_wrap(&self, pm: &mut Pixmap, text: &str, cx: f32, cy: f32, size: f32, color: Color, max_w: f32) {
        if self.width(text, size) <= max_w || !text.contains(' ') {
            return self.draw_centered(pm, text, cx, cy, size, color, max_w);
        }
        let mid = text.chars().count() / 2;
        let split = text
            .char_indices()
            .filter(|(_, c)| *c == ' ')
            .min_by_key(|(i, _)| (text[..*i].chars().count() as i64 - mid as i64).abs())
            .map(|(i, _)| i)
            .unwrap_or(0);
        let (a, b) = (&text[..split], text[split..].trim_start());
        let lh = size * 1.15;
        self.draw_centered(pm, a, cx, cy - lh / 2.0, size, color, max_w);
        self.draw_centered(pm, b, cx, cy + lh / 2.0, size, color, max_w);
    }

    /// Draws `text` starting at x with its vertical middle at cy.
    pub fn draw(&self, pm: &mut Pixmap, text: &str, x: f32, cy: f32, size: f32, color: Color) {
        let lm = self.font.horizontal_line_metrics(size);
        let (ascent, descent) = lm.map(|m| (m.ascent, m.descent)).unwrap_or((size * 0.8, -size * 0.2));
        let baseline = cy + (ascent + descent) / 2.0;
        let mut pen = x;
        let (pw, ph) = (pm.width() as i32, pm.height() as i32);
        let cr = color.red();
        let cg = color.green();
        let cb = color.blue();
        let ca = color.alpha();
        let data = pm.data_mut();
        for ch in text.chars() {
            let (m, bitmap) = self.pick(ch).rasterize(ch, size);
            let gx = (pen + m.xmin as f32).round() as i32;
            let gy = (baseline - m.height as f32 - m.ymin as f32).round() as i32;
            for row in 0..m.height as i32 {
                let py = gy + row;
                if py < 0 || py >= ph {
                    continue;
                }
                for col in 0..m.width as i32 {
                    let px = gx + col;
                    if px < 0 || px >= pw {
                        continue;
                    }
                    let cov = bitmap[(row * m.width as i32 + col) as usize] as f32 / 255.0 * ca;
                    if cov <= 0.0 {
                        continue;
                    }
                    let i = ((py * pw + px) * 4) as usize;
                    // premultiplied source-over
                    let blend = |dst: u8, src: f32| ((src * cov * 255.0) + dst as f32 * (1.0 - cov)).round().clamp(0.0, 255.0) as u8;
                    data[i] = blend(data[i], cr);
                    data[i + 1] = blend(data[i + 1], cg);
                    data[i + 2] = blend(data[i + 2], cb);
                    data[i + 3] = ((cov * 255.0) + data[i + 3] as f32 * (1.0 - cov)).round().clamp(0.0, 255.0) as u8;
                }
            }
            pen += m.advance_width;
        }
    }

    fn fit(&self, text: &str, size: f32, max_w: f32) -> String {
        if self.width(text, size) <= max_w {
            return text.to_string();
        }
        let mut s: String = text.to_string();
        while !s.is_empty() && self.width(&format!("{s}…"), size) > max_w {
            s.pop();
        }
        format!("{s}…")
    }
}

pub fn rounded(pm: &mut Pixmap, x: f32, y: f32, w: f32, h: f32, r: f32, color: Color) {
    let r = r.min(w / 2.0).min(h / 2.0);
    let mut pb = PathBuilder::new();
    pb.move_to(x + r, y);
    pb.line_to(x + w - r, y);
    pb.quad_to(x + w, y, x + w, y + r);
    pb.line_to(x + w, y + h - r);
    pb.quad_to(x + w, y + h, x + w - r, y + h);
    pb.line_to(x + r, y + h);
    pb.quad_to(x, y + h, x, y + h - r);
    pb.line_to(x, y + r);
    pb.quad_to(x, y, x + r, y);
    pb.close();
    if let Some(path) = pb.finish() {
        let mut paint = Paint::default();
        paint.set_color(color);
        paint.anti_alias = true;
        pm.fill_path(&path, &paint, FillRule::Winding, Transform::identity(), None);
    }
}

pub fn fill(pm: &mut Pixmap, color: Color) {
    pm.fill(color);
}

pub fn rect(pm: &mut Pixmap, x: f32, y: f32, w: f32, h: f32, color: Color) {
    if let Some(r) = Rect::from_xywh(x, y, w, h) {
        let mut paint = Paint::default();
        paint.set_color(color);
        pm.fill_rect(r, &paint, Transform::identity(), None);
    }
}

/// Copies a premultiplied RGBA pixmap into an ARGB8888 (little endian: B G R A) buffer.
pub fn to_argb(pm: &Pixmap, out: &mut [u8]) {
    for (dst, src) in out.chunks_exact_mut(4).zip(pm.data().chunks_exact(4)) {
        dst[0] = src[2];
        dst[1] = src[1];
        dst[2] = src[0];
        dst[3] = src[3];
    }
}

// ───────────────────────────── keys ─────────────────────────────

/// Material Symbols codepoints for key icons.
pub mod icon {
    pub const BACKSPACE: char = '\u{e14a}';
    pub const ENTER: char = '\u{e31b}';
    pub const SHIFT: char = '\u{e5d8}'; // arrow_upward
    pub const CAPS: char = '\u{e318}';
    pub const HIDE: char = '\u{e31a}';
    pub const LANG: char = '\u{e894}';
    pub const SEARCH: char = '\u{e8b6}';
    pub const CLOSE: char = '\u{e5cd}';
}

#[derive(Clone, Debug, PartialEq)]
pub enum Act {
    Text(String),
    Back,
    Enter,
    Shift,
    Sym,
    Lang,
    Space,
    Hide,
}

#[derive(Clone, Debug)]
pub struct Key {
    pub label: String,
    pub icon: Option<char>,
    pub act: Act,
    pub w: f32,
}

impl Key {
    fn ch(c: &str) -> Key {
        Key { label: c.to_string(), icon: None, act: Act::Text(c.to_string()), w: 1.0 }
    }
    fn special(label: &str, icon: Option<char>, act: Act, w: f32) -> Key {
        Key { label: label.to_string(), icon, act, w }
    }
    pub fn is_special(&self) -> bool {
        !matches!(self.act, Act::Text(_) | Act::Space)
    }
}

pub const LANGS: [&str; 2] = ["EN", "RU"];

/// Keyboard state: language, shift / caps lock, symbol page.
#[derive(Clone, Debug, Default)]
pub struct Layout {
    pub lang: usize,
    pub shift: bool,
    pub caps: bool,
    pub sym: bool,
}

impl Layout {
    pub fn rows(&self) -> Vec<Vec<Key>> {
        let letters: [&str; 3] = if self.lang == 1 {
            ["йцукенгшщзх", "фывапролджэ", "ячсмитьбю"]
        } else {
            ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        };
        let upper = self.shift || self.caps;
        let row = |s: &str| -> Vec<Key> {
            s.chars()
                .map(|c| {
                    let c = if upper { c.to_uppercase().collect::<String>() } else { c.to_string() };
                    Key::ch(&c)
                })
                .collect()
        };
        let shift_icon = if self.caps { icon::CAPS } else { icon::SHIFT };
        let back = Key::special("⌫", Some(icon::BACKSPACE), Act::Back, 1.5);
        let bottom = |sym_label: &str| {
            vec![
                Key::special(sym_label, None, Act::Sym, 1.5),
                Key::special(LANGS[self.lang], Some(icon::LANG), Act::Lang, 1.0),
                Key::ch(","),
                Key::special("", None, Act::Space, 4.0),
                Key::ch("."),
                Key::special("⏎", Some(icon::ENTER), Act::Enter, 1.5),
            ]
        };
        if self.sym {
            let mut r3 = row("%=*\"':;!?");
            r3.push(back);
            return vec![row("1234567890"), row("@#$_&-+()/"), r3, bottom("ABC")];
        }
        let mut r3 = vec![Key::special("⇧", Some(shift_icon), Act::Shift, 1.5)];
        r3.extend(row(letters[2]));
        r3.push(back);
        vec![row(letters[0]), row(letters[1]), r3, bottom("?123")]
    }

    /// Applies a special key; returns true when the layout changed.
    pub fn press(&mut self, act: &Act, now: f64, last_shift: &mut f64) -> bool {
        match act {
            Act::Shift => {
                if self.shift && now - *last_shift < 0.35 {
                    self.caps = true;
                    self.shift = false;
                } else if self.caps {
                    self.caps = false;
                    self.shift = false;
                } else {
                    self.shift = !self.shift;
                }
                *last_shift = now;
                true
            }
            Act::Sym => {
                self.sym = !self.sym;
                true
            }
            Act::Lang => {
                self.lang = (self.lang + 1) % LANGS.len();
                true
            }
            Act::Text(_) if self.shift => {
                self.shift = false; // one-shot shift
                true
            }
            _ => false,
        }
    }
}

#[derive(Clone, Debug)]
pub struct Placed {
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
    pub key: Key,
}

/// Lays the rows out in (x, y, w, h); all keys share one unit width, short rows are centred.
pub fn place(rows: &[Vec<Key>], x: f32, y: f32, w: f32, h: f32, gap: f32) -> Vec<Placed> {
    let units = |r: &Vec<Key>| r.iter().map(|k| k.w).sum::<f32>();
    // one key width for every letter, set by the longest row of plain keys
    let unit = w / rows.iter().filter(|r| !r.iter().any(Key::is_special)).map(units).fold(1.0, f32::max);
    let rh = h / rows.len() as f32;
    let mut out = Vec::new();
    for (ri, r) in rows.iter().enumerate() {
        let special_units: f32 = r.iter().filter(|k| k.is_special()).map(|k| k.w).sum();
        let plain_units = units(r) - special_units;
        // rows with Shift, Backspace or the space bar fill the width: their plain keys keep
        // the letter width and the special keys share what is left, like on a phone keyboard
        let (plain_w, special_w) = if special_units > 0.0 {
            let left = w - plain_units * unit;
            if left >= special_units * unit * 0.8 { (unit, left / special_units) } else { (w / units(r), w / units(r)) }
        } else {
            (unit, unit)
        };
        let row_w: f32 = r.iter().map(|k| k.w * if k.is_special() { special_w } else { plain_w }).sum();
        let mut kx = x + (w - row_w) / 2.0;
        for k in r {
            let kw = k.w * if k.is_special() { special_w } else { plain_w };
            out.push(Placed { x: kx + gap / 2.0, y: y + ri as f32 * rh + gap / 2.0, w: kw - gap, h: rh - gap, key: k.clone() });
            kx += kw;
        }
    }
    out
}

pub fn hit(placed: &[Placed], px: f32, py: f32, gap: f32) -> Option<usize> {
    // the gaps belong to the nearest key, so a touch never falls between keys
    placed
        .iter()
        .position(|p| px >= p.x - gap / 2.0 && px < p.x + p.w + gap / 2.0 && py >= p.y - gap / 2.0 && py < p.y + p.h + gap / 2.0)
}

/// Draws keys. `s` is the buffer scale (logical px to buffer px).
pub fn draw_keys(pm: &mut Pixmap, placed: &[Placed], pressed: Option<usize>, layout: &Layout, theme: &Theme, font: &Font, icons: Option<&Font>, s: f32) {
    for (i, p) in placed.iter().enumerate() {
        let accent = matches!(p.key.act, Act::Enter) || (matches!(p.key.act, Act::Shift) && (layout.shift || layout.caps));
        let bg = if pressed == Some(i) {
            theme.key_pressed
        } else if accent {
            theme.accent
        } else if p.key.is_special() {
            theme.key_special
        } else {
            theme.key
        };
        let fg = if accent && pressed != Some(i) { theme.on_accent } else { theme.text };
        rounded(pm, p.x * s, p.y * s, p.w * s, p.h * s, 10.0 * s, bg);
        let (cx, cy) = ((p.x + p.w / 2.0) * s, (p.y + p.h / 2.0) * s);
        if let (Some(ic), Some(f)) = (p.key.icon, icons.filter(|f| p.key.icon.is_some_and(|c| f.has(c)))) {
            if matches!(p.key.act, Act::Lang) {
                // globe + language code
                f.draw_centered(pm, &ic.to_string(), cx - 9.0 * s, cy, 18.0 * s, theme.subtext, p.w * s);
                font.draw_centered(pm, &p.key.label, cx + 9.0 * s, cy, 12.0 * s, fg, p.w * s);
            } else {
                f.draw_centered(pm, &ic.to_string(), cx, cy, 24.0 * s, fg, p.w * s);
            }
        } else if !p.key.label.is_empty() {
            let size = if p.key.label.chars().count() > 1 { 15.0 } else { 22.0 };
            font.draw_centered(pm, &p.key.label, cx, cy, size * s, fg, (p.w - 4.0) * s);
        }
    }
}
