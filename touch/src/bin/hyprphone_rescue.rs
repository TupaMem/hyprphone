//! hyprphone-rescue: an app picker that works without the Quickshell shell.
//!
//! Opens full screen over everything with a search box, its own on-screen keyboard,
//! the installed apps, and buttons to restart the shell, open a terminal, and reboot
//! or power off. It needs nothing but Wayland, so it is the way back when the shell
//! has crashed or hangs. Started by holding both bottom corners (touch-shell), by
//! SUPER+Escape, or by the bottom swipe when the shell is not running. Running it a
//! second time closes the open one.
use std::collections::HashSet;
use std::env;
use std::fs;
use std::io::Write;
use std::os::fd::AsRawFd;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::time::Instant;

use tiny_skia::Pixmap;
use touch_shell::shm::Shm;
use touch_shell::ui::{self, Act, Font, Layout, Placed, Theme};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_buffer, wl_compositor, wl_output, wl_pointer, wl_registry, wl_seat, wl_shm, wl_shm_pool, wl_surface, wl_touch};
use wayland_client::{Connection, Dispatch, Proxy, QueueHandle, WEnum, delegate_noop};
use wayland_protocols_wlr::layer_shell::v1::client::{zwlr_layer_shell_v1, zwlr_layer_surface_v1};

// ───────────────────────────── strings ─────────────────────────────

struct Strings {
    title: &'static str,
    search: &'static str,
    restart: &'static str,
    terminal: &'static str,
    power: &'static str,
    reboot: &'static str,
    poweroff: &'static str,
    cancel: &'static str,
    no_apps: &'static str,
    no_terminal: &'static str,
}

fn strings() -> Strings {
    let lang = ["LC_ALL", "LC_MESSAGES", "LANG"].iter().find_map(|k| env::var(k).ok().filter(|v| !v.is_empty())).unwrap_or_default();
    if lang.starts_with("ru") {
        Strings {
            title: "Аварийное меню",
            search: "Поиск приложений",
            restart: "Перезапустить оболочку",
            terminal: "Терминал",
            power: "Питание",
            reboot: "Перезагрузить",
            poweroff: "Выключить",
            cancel: "Отмена",
            no_apps: "Ничего не найдено",
            no_terminal: "Терминал не установлен",
        }
    } else {
        Strings {
            title: "Rescue",
            search: "Search apps",
            restart: "Restart shell",
            terminal: "Terminal",
            power: "Power",
            reboot: "Reboot",
            poweroff: "Power off",
            cancel: "Cancel",
            no_apps: "Nothing found",
            no_terminal: "No terminal installed",
        }
    }
}

// ───────────────────────────── apps ─────────────────────────────

#[derive(Clone, Debug)]
struct App {
    name: String,
    exec: String,
    terminal: bool,
    id: String,
}

fn data_dirs() -> Vec<PathBuf> {
    let home = env::var("HOME").unwrap_or_default();
    let mut dirs = vec![env::var("XDG_DATA_HOME").map(PathBuf::from).unwrap_or_else(|_| PathBuf::from(&home).join(".local/share"))];
    let sys = env::var("XDG_DATA_DIRS").ok().filter(|s| !s.is_empty()).unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    dirs.extend(sys.split(':').map(PathBuf::from));
    dirs.push(PathBuf::from(&home).join(".local/share/flatpak/exports/share"));
    dirs.push(PathBuf::from("/var/lib/flatpak/exports/share"));
    let mut seen = HashSet::new();
    dirs.retain(|d| seen.insert(d.clone()));
    dirs
}

/// Drops the %f %u %F %U %i %c %k field codes; %% stays a literal %.
fn strip_field_codes(exec: &str) -> String {
    let mut out = String::new();
    let mut chars = exec.chars().peekable();
    while let Some(c) = chars.next() {
        if c == '%' {
            if let Some('%') = chars.next() { out.push('%') }
        } else {
            out.push(c);
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn parse_desktop(text: &str, id: &str, ru: bool) -> Option<App> {
    let (mut name, mut name_ru, mut exec) = (None, None, None);
    let (mut terminal, mut hidden, mut app) = (false, false, false);
    let mut in_entry = false;
    for line in text.lines() {
        let line = line.trim();
        if line.starts_with('[') {
            in_entry = line == "[Desktop Entry]";
            continue;
        }
        if !in_entry {
            continue;
        }
        let Some((k, v)) = line.split_once('=') else { continue };
        let (k, v) = (k.trim(), v.trim());
        match k {
            "Name" => name = Some(v.to_string()),
            "Name[ru]" | "Name[ru_RU]" => name_ru = Some(v.to_string()),
            "Exec" => exec = Some(v.to_string()),
            "Terminal" => terminal = v == "true",
            "NoDisplay" | "Hidden" => hidden |= v == "true",
            "Type" => app = v == "Application",
            _ => {}
        }
    }
    if !app || hidden {
        return None;
    }
    let name = if ru { name_ru.or(name) } else { name }?;
    let exec = strip_field_codes(&exec?);
    if exec.is_empty() {
        return None;
    }
    Some(App { name, exec, terminal, id: id.to_string() })
}

fn load_apps(ru: bool) -> Vec<App> {
    let mut seen = HashSet::new();
    let mut apps = Vec::new();
    for dir in data_dirs() {
        let base = dir.join("applications");
        let mut stack = vec![base.clone()];
        while let Some(d) = stack.pop() {
            let Ok(rd) = fs::read_dir(&d) else { continue };
            for e in rd.flatten() {
                let p = e.path();
                if p.is_dir() {
                    stack.push(p);
                    continue;
                }
                if p.extension().and_then(|x| x.to_str()) != Some("desktop") {
                    continue;
                }
                // desktop file id: path below applications/, with / turned into -
                let id = p.strip_prefix(&base).ok().and_then(|r| r.to_str()).map(|r| r.replace('/', "-")).unwrap_or_default();
                if !seen.insert(id.clone()) {
                    continue; // an earlier directory overrides this one
                }
                if let Some(app) = fs::read_to_string(&p).ok().and_then(|t| parse_desktop(&t, &id, ru)) {
                    apps.push(app);
                }
            }
        }
    }
    apps.sort_by_key(|a| a.name.to_lowercase());
    apps
}

fn which(cmd: &str) -> bool {
    env::var_os("PATH").is_some_and(|p| env::split_paths(&p).any(|d| d.join(cmd).is_file()))
}

/// Runs `cmd` with sh, detached from this process so it outlives it.
fn spawn(cmd: &str) {
    let _ = Command::new("setsid")
        .args(["-f", "sh", "-c", cmd])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map(|mut c| c.wait());
}

fn terminal_cmd() -> Option<String> {
    for (bin, run) in [("kitty", "kitty"), ("foot", "foot"), ("alacritty", "alacritty"), ("wezterm", "wezterm start --"), ("gnome-terminal", "gnome-terminal --"), ("xterm", "xterm")] {
        if which(bin) {
            return Some(run.to_string());
        }
    }
    None
}

// ───────────────────────────── layout ─────────────────────────────

const TOP: f32 = 56.0; // below the camera and where the status bar was
const SIDE: f32 = 16.0;
const TITLE_H: f32 = 40.0;
const BTN_H: f32 = 52.0;
const SEARCH_H: f32 = 48.0;
const ROW_H: f32 = 56.0;
const KB_BAR: f32 = 30.0;
const KB_ROW: f32 = 52.0;
const KB_GAP: f32 = 6.0;

#[derive(Clone, Copy, PartialEq, Debug)]
enum Hit {
    Close,
    Restart,
    Terminal,
    Power,
    Reboot,
    PowerOff,
    Cancel,
    Search,
    Row(usize),
    Key(usize),
    KbHide,
    List,
    None,
}

struct State {
    qh: QueueHandle<State>,
    shm: wl_shm::WlShm,
    surface: wl_surface::WlSurface,
    _layer: zwlr_layer_surface_v1::ZwlrLayerSurfaceV1,
    touch: Option<wl_touch::WlTouch>,
    pointer: Option<wl_pointer::WlPointer>,
    configured: bool,
    w: f32,
    h: f32,
    output_scale: i32,
    preferred_scale: Option<i32>,
    buffers: Shm,
    dirty: bool,
    quit: bool,

    s: Strings,
    theme: Theme,
    font: Font,
    icons: Option<Font>,
    apps: Vec<App>,
    query: String,
    keyboard: bool,
    layout: Layout,
    placed: Vec<Placed>,
    power_menu: bool,
    notice: Option<String>,
    scroll: f32,

    finger: Option<i32>,
    press: Hit,
    press_y: f32,
    press_scroll: f32,
    dragging: bool,
    pointer_pos: (f32, f32),
    last_shift: f64,
    started: Instant,
}

impl State {
    fn scale(&self) -> i32 {
        self.preferred_scale.unwrap_or(self.output_scale).max(1)
    }

    fn results(&self) -> Vec<&App> {
        let q = self.query.trim().to_lowercase();
        self.apps.iter().filter(|a| q.is_empty() || a.name.to_lowercase().contains(&q) || a.id.to_lowercase().contains(&q)).collect()
    }

    fn kb_h(&self) -> f32 {
        if self.keyboard { KB_BAR + KB_ROW * 4.0 + 10.0 } else { 0.0 }
    }

    fn buttons_y(&self) -> f32 {
        TOP + TITLE_H + 12.0
    }

    fn search_y(&self) -> f32 {
        self.buttons_y() + BTN_H + 14.0
    }

    fn list_top(&self) -> f32 {
        self.search_y() + SEARCH_H + 10.0
    }

    fn list_bottom(&self) -> f32 {
        self.h - self.kb_h() - 8.0
    }

    fn max_scroll(&self) -> f32 {
        let content = self.results().len() as f32 * ROW_H;
        (content - (self.list_bottom() - self.list_top())).max(0.0)
    }

    /// The three action buttons (or the power choices) as (x, w, hit, label).
    fn buttons(&self) -> Vec<(f32, f32, Hit, &'static str)> {
        let items: Vec<(Hit, &'static str)> = if self.power_menu {
            vec![(Hit::Reboot, self.s.reboot), (Hit::PowerOff, self.s.poweroff), (Hit::Cancel, self.s.cancel)]
        } else {
            vec![(Hit::Restart, self.s.restart), (Hit::Terminal, self.s.terminal), (Hit::Power, self.s.power)]
        };
        let gap = 8.0;
        let total = self.w - 2.0 * SIDE;
        // the first button gets more room: its label is the longest
        let weights: [f32; 3] = if self.power_menu { [1.0, 1.0, 1.0] } else { [1.6, 1.0, 1.0] };
        let sum: f32 = weights.iter().sum();
        let mut x = SIDE;
        items
            .into_iter()
            .zip(weights)
            .map(|((hit, label), wt)| {
                let bw = (total - 2.0 * gap) * wt / sum;
                let out = (x, bw, hit, label);
                x += bw + gap;
                out
            })
            .collect()
    }

    fn relayout(&mut self) {
        let top = self.h - self.kb_h() + KB_BAR;
        self.placed = ui::place(&self.layout.rows(), 4.0, top, self.w - 8.0, KB_ROW * 4.0, KB_GAP);
        self.dirty = true;
    }

    fn hit(&self, x: f32, y: f32) -> Hit {
        if self.keyboard && y >= self.h - self.kb_h() {
            if y < self.h - self.kb_h() + KB_BAR {
                return if x > self.w - 60.0 { Hit::KbHide } else { Hit::None };
            }
            return ui::hit(&self.placed, x, y, KB_GAP).map(Hit::Key).unwrap_or(Hit::None);
        }
        if (TOP..TOP + TITLE_H).contains(&y) && x > self.w - SIDE - 48.0 {
            return Hit::Close;
        }
        let by = self.buttons_y();
        if y >= by && y < by + BTN_H {
            return self.buttons().into_iter().find(|b| x >= b.0 && x < b.0 + b.1).map(|b| b.2).unwrap_or(Hit::None);
        }
        let sy = self.search_y();
        if y >= sy && y < sy + SEARCH_H {
            return Hit::Search;
        }
        if y >= self.list_top() && y < self.list_bottom() {
            let i = ((y - self.list_top() + self.scroll) / ROW_H) as usize;
            return if i < self.results().len() { Hit::Row(i) } else { Hit::List };
        }
        Hit::None
    }

    fn down(&mut self, x: f32, y: f32) {
        self.press = self.hit(x, y);
        self.press_y = y;
        self.press_scroll = self.scroll;
        self.dragging = false;
        self.dirty = true;
    }

    fn motion(&mut self, _x: f32, y: f32) {
        if matches!(self.press, Hit::Row(_) | Hit::List) {
            let dy = y - self.press_y;
            if dy.abs() > 8.0 {
                self.dragging = true;
            }
            if self.dragging {
                self.scroll = (self.press_scroll - dy).clamp(0.0, self.max_scroll());
                self.dirty = true;
            }
        }
    }

    fn up(&mut self, x: f32, y: f32) {
        let pressed = std::mem::replace(&mut self.press, Hit::None);
        self.dirty = true;
        if self.dragging {
            self.dragging = false;
            return;
        }
        // a tap counts where it started and ended on the same thing
        if self.hit(x, y) != pressed {
            return;
        }
        self.notice = None;
        match pressed {
            Hit::Close => self.quit = true,
            Hit::Restart => {
                spawn("pkill -x quickshell; pkill -x qs; sleep 0.5; exec quickshell -c nandoroid");
                self.quit = true;
            }
            Hit::Terminal => match terminal_cmd() {
                Some(t) => {
                    spawn(&format!("exec {t}"));
                    self.quit = true;
                }
                None => self.notice = Some(self.s.no_terminal.to_string()),
            },
            Hit::Power => self.power_menu = true,
            Hit::Cancel => self.power_menu = false,
            Hit::Reboot => spawn("systemctl reboot"),
            Hit::PowerOff => spawn("systemctl poweroff"),
            Hit::Search => {
                if !self.keyboard {
                    self.keyboard = true;
                    self.relayout();
                    self.scroll = self.scroll.min(self.max_scroll());
                }
            }
            Hit::KbHide => {
                self.keyboard = false;
                self.scroll = self.scroll.min(self.max_scroll());
            }
            Hit::Row(i) => {
                if let Some(app) = self.results().get(i).map(|a| (*a).clone()) {
                    self.launch(&app);
                }
            }
            Hit::Key(i) => {
                let act = self.placed[i].key.act.clone();
                self.key(act);
            }
            Hit::List | Hit::None => {}
        }
    }

    fn key(&mut self, act: Act) {
        match &act {
            Act::Text(t) => self.query.push_str(t),
            Act::Space => self.query.push(' '),
            Act::Back => {
                self.query.pop();
            }
            Act::Enter => {
                if let Some(app) = self.results().first().map(|a| (*a).clone()) {
                    self.launch(&app);
                }
                return;
            }
            Act::Hide => {
                self.keyboard = false;
                return;
            }
            _ => {}
        }
        self.scroll = 0.0;
        let t = self.started.elapsed().as_secs_f64();
        if self.layout.press(&act, t, &mut self.last_shift) {
            self.relayout();
        }
    }

    fn launch(&mut self, app: &App) {
        let cmd = if app.terminal {
            match terminal_cmd() {
                Some(t) => format!("exec {t} -e {}", app.exec),
                None => {
                    self.notice = Some(self.s.no_terminal.to_string());
                    return;
                }
            }
        } else {
            format!("exec {}", app.exec)
        };
        spawn(&cmd);
        self.quit = true;
    }

    fn draw(&mut self) {
        if !self.configured || self.w <= 0.0 {
            return;
        }
        let sc = self.scale();
        let s = sc as f32;
        let (bw, bh) = ((self.w * s) as u32, (self.h * s) as u32);
        let Some(mut pm) = Pixmap::new(bw, bh) else { return };
        let t = self.theme;
        ui::fill(&mut pm, t.bg);
        let (w, font) = (self.w, &self.font);

        // title and close
        font.draw(&mut pm, self.s.title, SIDE * s, (TOP + TITLE_H / 2.0) * s, 24.0 * s, t.text);
        let cx = w - SIDE - 24.0;
        if self.press == Hit::Close {
            ui::rounded(&mut pm, (cx - 22.0) * s, (TOP - 2.0) * s, 44.0 * s, 44.0 * s, 22.0 * s, t.key_pressed);
        }
        match self.icons.as_ref().filter(|f| f.has(ui::icon::CLOSE)) {
            Some(f) => f.draw_centered(&mut pm, &ui::icon::CLOSE.to_string(), cx * s, (TOP + TITLE_H / 2.0) * s, 26.0 * s, t.subtext, 40.0 * s),
            None => font.draw_centered(&mut pm, "×", cx * s, (TOP + TITLE_H / 2.0) * s, 26.0 * s, t.subtext, 40.0 * s),
        }

        // action buttons
        let by = self.buttons_y();
        for (x, bwid, hit, label) in self.buttons() {
            let danger = matches!(hit, Hit::Reboot | Hit::PowerOff);
            let bg = if self.press == hit { t.key_pressed } else if danger { t.accent } else { t.key };
            let fg = if danger && self.press != hit { t.on_accent } else { t.text };
            ui::rounded(&mut pm, x * s, by * s, bwid * s, BTN_H * s, 16.0 * s, bg);
            font.draw_centered_wrap(&mut pm, label, (x + bwid / 2.0) * s, (by + BTN_H / 2.0) * s, 15.0 * s, fg, (bwid - 14.0) * s);
        }

        // search box
        let sy = self.search_y();
        ui::rounded(&mut pm, SIDE * s, sy * s, (w - 2.0 * SIDE) * s, SEARCH_H * s, SEARCH_H / 2.0 * s, t.key_special);
        let tx = SIDE + 20.0;
        if let Some(ic) = self.icons.as_ref().filter(|f| f.has(ui::icon::SEARCH)) {
            ic.draw_centered(&mut pm, &ui::icon::SEARCH.to_string(), (w - SIDE - 26.0) * s, (sy + SEARCH_H / 2.0) * s, 22.0 * s, t.subtext, 30.0 * s);
        }
        if self.query.is_empty() {
            font.draw(&mut pm, self.s.search, tx * s, (sy + SEARCH_H / 2.0) * s, 17.0 * s, t.subtext);
        } else {
            font.draw(&mut pm, &self.query, tx * s, (sy + SEARCH_H / 2.0) * s, 17.0 * s, t.text);
        }
        if self.keyboard {
            // caret after the text
            let cw = if self.query.is_empty() { 0.0 } else { font.width(&self.query, 17.0 * s) / s + 2.0 };
            ui::rect(&mut pm, (tx + cw) * s, (sy + 13.0) * s, 2.0 * s, (SEARCH_H - 26.0) * s, t.accent);
        }

        // app list, clipped to its area
        let (lt, lb) = (self.list_top(), self.list_bottom());
        let results = self.results();
        if let Some(n) = &self.notice {
            font.draw_centered(&mut pm, n, w / 2.0 * s, (lt + 28.0) * s, 16.0 * s, t.subtext, (w - 2.0 * SIDE) * s);
        } else if results.is_empty() {
            font.draw_centered(&mut pm, self.s.no_apps, w / 2.0 * s, (lt + 28.0) * s, 16.0 * s, t.subtext, (w - 2.0 * SIDE) * s);
        }
        let mut list = Pixmap::new(bw, ((lb - lt).max(1.0) * s) as u32).unwrap_or_else(|| Pixmap::new(1, 1).unwrap());
        let first = (self.scroll / ROW_H) as usize;
        for (i, app) in results.iter().enumerate().skip(first) {
            let y = i as f32 * ROW_H - self.scroll;
            if y > lb - lt {
                break;
            }
            if self.press == Hit::Row(i) && !self.dragging {
                ui::rounded(&mut list, (SIDE - 6.0) * s, y * s, (w - 2.0 * SIDE + 12.0) * s, ROW_H * s, 16.0 * s, t.key);
            }
            // letter badge in place of an icon: no image decoding needed
            let cy = y + ROW_H / 2.0;
            ui::rounded(&mut list, SIDE * s, (cy - 18.0) * s, 36.0 * s, 36.0 * s, 18.0 * s, t.accent);
            let letter: String = app.name.chars().next().map(|c| c.to_uppercase().collect()).unwrap_or_default();
            font.draw_centered(&mut list, &letter, (SIDE + 18.0) * s, cy * s, 17.0 * s, t.on_accent, 34.0 * s);
            font.draw(&mut list, &app.name, (SIDE + 52.0) * s, cy * s, 17.0 * s, t.text);
        }
        pm.draw_pixmap(0, (lt * s) as i32, list.as_ref(), &tiny_skia::PixmapPaint::default(), tiny_skia::Transform::identity(), None);
        drop(results);

        // keyboard
        if self.keyboard {
            let ky = self.h - self.kb_h();
            ui::rect(&mut pm, 0.0, ky * s, w * s, self.kb_h() * s, t.key_special);
            ui::rounded(&mut pm, (w / 2.0 - 18.0) * s, (ky + 8.0) * s, 36.0 * s, 4.0 * s, 2.0 * s, t.subtext);
            let hx = w - 29.0;
            match self.icons.as_ref().filter(|f| f.has(ui::icon::HIDE)) {
                Some(f) => f.draw_centered(&mut pm, &ui::icon::HIDE.to_string(), hx * s, (ky + KB_BAR / 2.0) * s, 22.0 * s, t.subtext, 46.0 * s),
                None => font.draw_centered(&mut pm, "▾", hx * s, (ky + KB_BAR / 2.0) * s, 18.0 * s, t.subtext, 46.0 * s),
            }
            let pressed = if let Hit::Key(i) = self.press { Some(i) } else { None };
            let kt = Theme { bg: t.key_special, key_special: t.bg, ..t };
            ui::draw_keys(&mut pm, &self.placed, pressed, &self.layout, &kt, font, self.icons.as_ref(), s);
        }

        let (shm, qh) = (self.shm.clone(), self.qh.clone());
        let Some(buf) = self.buffers.get(&shm, &qh, bw, bh) else { return };
        ui::to_argb(&pm, buf.data());
        buf.busy = true;
        self.surface.set_buffer_scale(sc);
        self.surface.attach(Some(&buf.buffer), 0, 0);
        self.surface.damage_buffer(0, 0, bw as i32, bh as i32);
        self.surface.commit();
        self.dirty = false;
    }
}

// ───────────────────────────── wayland events ─────────────────────────────

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}

delegate_noop!(State: ignore wl_compositor::WlCompositor);
delegate_noop!(State: ignore wl_shm::WlShm);
delegate_noop!(State: ignore wl_shm_pool::WlShmPool);
delegate_noop!(State: ignore zwlr_layer_shell_v1::ZwlrLayerShellV1);

impl Dispatch<wl_buffer::WlBuffer, u32> for State {
    fn event(state: &mut Self, _: &wl_buffer::WlBuffer, event: wl_buffer::Event, id: &u32, _: &Connection, _: &QueueHandle<Self>) {
        if let wl_buffer::Event::Release = event {
            state.buffers.release(*id);
        }
    }
}

impl Dispatch<wl_output::WlOutput, ()> for State {
    fn event(state: &mut Self, _: &wl_output::WlOutput, event: wl_output::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let wl_output::Event::Scale { factor } = event {
            state.output_scale = state.output_scale.max(factor);
            state.dirty = true;
        }
    }
}

impl Dispatch<wl_surface::WlSurface, ()> for State {
    fn event(state: &mut Self, _: &wl_surface::WlSurface, event: wl_surface::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let wl_surface::Event::PreferredBufferScale { factor } = event {
            state.preferred_scale = Some(factor);
            state.dirty = true;
        }
    }
}

impl Dispatch<zwlr_layer_surface_v1::ZwlrLayerSurfaceV1, ()> for State {
    fn event(state: &mut Self, layer: &zwlr_layer_surface_v1::ZwlrLayerSurfaceV1, event: zwlr_layer_surface_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match event {
            zwlr_layer_surface_v1::Event::Configure { serial, width, height } => {
                layer.ack_configure(serial);
                state.configured = true;
                state.w = width as f32;
                state.h = height as f32;
                state.relayout();
            }
            zwlr_layer_surface_v1::Event::Closed => state.quit = true,
            _ => {}
        }
    }
}

impl Dispatch<wl_seat::WlSeat, ()> for State {
    fn event(state: &mut Self, seat: &wl_seat::WlSeat, event: wl_seat::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_seat::Event::Capabilities { capabilities: WEnum::Value(caps) } = event {
            if caps.contains(wl_seat::Capability::Touch) {
                if state.touch.is_none() {
                    state.touch = Some(seat.get_touch(qh, ()));
                }
            } else if let Some(t) = state.touch.take() {
                t.release();
            }
            if caps.contains(wl_seat::Capability::Pointer) {
                if state.pointer.is_none() {
                    state.pointer = Some(seat.get_pointer(qh, ()));
                }
            } else if let Some(p) = state.pointer.take() {
                p.release();
            }
        }
    }
}

impl Dispatch<wl_touch::WlTouch, ()> for State {
    fn event(state: &mut Self, _: &wl_touch::WlTouch, event: wl_touch::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match event {
            wl_touch::Event::Down { surface, id, x, y, .. } => {
                if surface.id() == state.surface.id() && state.finger.is_none() {
                    state.finger = Some(id);
                    state.pointer_pos = (x as f32, y as f32);
                    state.down(x as f32, y as f32);
                }
            }
            wl_touch::Event::Motion { id, x, y, .. } if state.finger == Some(id) => {
                state.pointer_pos = (x as f32, y as f32);
                state.motion(x as f32, y as f32);
            }
            wl_touch::Event::Up { id, .. } if state.finger == Some(id) => {
                state.finger = None;
                let (x, y) = state.pointer_pos;
                state.up(x, y);
            }
            wl_touch::Event::Cancel => {
                state.finger = None;
                state.press = Hit::None;
                state.dragging = false;
                state.dirty = true;
            }
            _ => {}
        }
    }
}

impl Dispatch<wl_pointer::WlPointer, ()> for State {
    fn event(state: &mut Self, _: &wl_pointer::WlPointer, event: wl_pointer::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match event {
            wl_pointer::Event::Enter { surface_x, surface_y, .. } | wl_pointer::Event::Motion { surface_x, surface_y, .. } => {
                state.pointer_pos = (surface_x as f32, surface_y as f32);
                if state.press != Hit::None {
                    state.motion(surface_x as f32, surface_y as f32);
                }
            }
            wl_pointer::Event::Button { state: WEnum::Value(b), .. } => {
                let (x, y) = state.pointer_pos;
                match b {
                    wl_pointer::ButtonState::Pressed => state.down(x, y),
                    wl_pointer::ButtonState::Released => state.up(x, y),
                    _ => {}
                }
            }
            wl_pointer::Event::Axis { axis: WEnum::Value(wl_pointer::Axis::VerticalScroll), value, .. } => {
                state.scroll = (state.scroll + value as f32).clamp(0.0, state.max_scroll());
                state.dirty = true;
            }
            _ => {}
        }
    }
}

// ───────────────────────────── main ─────────────────────────────

fn would_block(e: &wayland_client::backend::WaylandError) -> bool {
    matches!(e, wayland_client::backend::WaylandError::Io(io) if io.kind() == std::io::ErrorKind::WouldBlock)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    if env::args().nth(1).is_some_and(|a| a == "-h" || a == "--help") {
        println!("usage: hyprphone-rescue    open the rescue app picker (again: close it)");
        return Ok(());
    }
    let sock = env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("/tmp")).join("hyprphone-rescue.sock");
    // a second start closes the open picker, so the same gesture toggles it
    if let Ok(mut s) = UnixStream::connect(&sock) {
        let _ = s.write_all(b"close\n");
        return Ok(());
    }
    let _ = fs::remove_file(&sock);
    let listener = UnixListener::bind(&sock)?;
    listener.set_nonblocking(true)?;

    let conn = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<State>(&conn)?;
    let qh = queue.handle();
    let compositor: wl_compositor::WlCompositor = globals.bind(&qh, 4..=6, ())?;
    let shm: wl_shm::WlShm = globals.bind(&qh, 1..=1, ())?;
    let layer_shell: zwlr_layer_shell_v1::ZwlrLayerShellV1 = globals.bind(&qh, 1..=4, ())?;
    let _seat: wl_seat::WlSeat = globals.bind(&qh, 1..=7, ())?;
    for g in globals.contents().clone_list() {
        if g.interface == wl_output::WlOutput::interface().name {
            globals.registry().bind::<wl_output::WlOutput, _, _>(g.name, g.version.min(4), &qh, ());
        }
    }

    let surface = compositor.create_surface(&qh, ());
    let layer = layer_shell.get_layer_surface(&surface, None, zwlr_layer_shell_v1::Layer::Overlay, "hyprphone-rescue".into(), &qh, ());
    use zwlr_layer_surface_v1::Anchor;
    layer.set_anchor(Anchor::Top | Anchor::Bottom | Anchor::Left | Anchor::Right);
    layer.set_exclusive_zone(-1); // cover the bars too
    layer.set_keyboard_interactivity(zwlr_layer_surface_v1::KeyboardInteractivity::None);
    surface.commit();

    let s = strings();
    let ru = s.title.starts_with('А');
    let font = Font::ui().ok_or("no usable font found (install a sans font)")?;
    let mut layout = Layout::default();
    layout.lang = if ru { 1 } else { 0 };
    let mut state = State {
        qh: qh.clone(),
        shm,
        surface,
        _layer: layer,
        touch: None,
        pointer: None,
        configured: false,
        w: 0.0,
        h: 0.0,
        output_scale: 1,
        preferred_scale: None,
        buffers: Shm::default(),
        dirty: true,
        quit: false,
        s,
        theme: Theme::load(),
        font,
        icons: Font::icons(),
        apps: load_apps(ru),
        query: String::new(),
        keyboard: false,
        layout,
        placed: Vec::new(),
        power_menu: false,
        notice: None,
        scroll: 0.0,
        finger: None,
        press: Hit::None,
        press_y: 0.0,
        press_scroll: 0.0,
        dragging: false,
        pointer_pos: (0.0, 0.0),
        last_shift: -1.0,
        started: Instant::now(),
    };

    while !state.quit {
        queue.dispatch_pending(&mut state)?;
        if state.dirty {
            state.draw();
        }
        if let Err(e) = queue.flush()
            && !would_block(&e) {
                return Err(e.into());
            }
        if let Some(guard) = queue.prepare_read() {
            let mut fds = [
                libc::pollfd { fd: guard.connection_fd().as_raw_fd(), events: libc::POLLIN, revents: 0 },
                libc::pollfd { fd: listener.as_raw_fd(), events: libc::POLLIN, revents: 0 },
            ];
            // SAFETY: fds is a valid array of pollfd
            let n = unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, -1) };
            if n > 0 && fds[0].revents & libc::POLLIN != 0 {
                if let Err(e) = guard.read()
                    && !would_block(&e) {
                        return Err(e.into());
                    }
            } else {
                drop(guard);
            }
            if n > 0 && fds[1].revents & libc::POLLIN != 0 && listener.accept().is_ok() {
                state.quit = true;
            }
        }
    }
    let _ = fs::remove_file(&sock);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn field_codes_are_dropped() {
        assert_eq!(strip_field_codes("firefox %u"), "firefox");
        assert_eq!(strip_field_codes("app --x=%% %F"), "app --x=%");
    }

    #[test]
    fn desktop_entry_parsing() {
        let t = "[Desktop Entry]\nType=Application\nName=Files\nName[ru]=Файлы\nExec=nautilus %U\n[Desktop Action new]\nName=New\nExec=other\n";
        let a = parse_desktop(t, "org.gnome.Nautilus.desktop", true).unwrap();
        assert_eq!((a.name.as_str(), a.exec.as_str(), a.terminal), ("Файлы", "nautilus", false));
        assert_eq!(parse_desktop(t, "x", false).unwrap().name, "Files");
        assert!(parse_desktop("[Desktop Entry]\nType=Application\nName=X\nExec=x\nNoDisplay=true\n", "x", false).is_none());
        assert!(parse_desktop("[Desktop Entry]\nType=Link\nName=X\nURL=y\n", "x", false).is_none());
    }
}
