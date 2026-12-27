//! hyprphone-kbd: the phone's on-screen keyboard, outside the Quickshell shell, so it keeps
//! working if the shell crashes.
//!
//! - It is the Wayland input method (zwp_input_method_v2): when a text field gets focus the
//!   compositor activates it and the keyboard slides up; when focus leaves it hides again.
//!   Typed text goes to the field with commit_string.
//! - Backspace, Enter and typing into apps with no text-input support go through a virtual
//!   keyboard (zwp_virtual_keyboard_v1).
//! - Its window is a layer-shell surface that never takes keyboard focus, so tapping a key
//!   leaves focus in the app being typed into.
//! - `hyprphone-kbd ctl show|hide|toggle|status` drives it over
//!   $XDG_RUNTIME_DIR/hyprphone-kbd.sock; the shell and `hyprphone-keyboard` use that.
//! - $XDG_RUNTIME_DIR/hyprphone-kbd.visible holds "1" and the height in logical px, or "0",
//!   for the shell to watch; hyprphone-kbd.touch holds the time of the last key touch.
//! - HYPRPHONE_KBD_DEBUG=1 logs text-input focus changes and key presses.
use std::collections::HashMap;
use std::env;
use std::fs;
use std::io::{BufRead, BufReader, Read, Write};
use std::os::fd::{AsFd, AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::time::{Duration, Instant};

use tiny_skia::Pixmap;
use touch_shell::shm::{Shm, now_ms};
use touch_shell::ui::{self, Act, Font, Layout, Placed, Theme};
use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_buffer, wl_compositor, wl_output, wl_pointer, wl_registry, wl_seat, wl_shm, wl_shm_pool, wl_surface, wl_touch};
use wayland_client::{Connection, Dispatch, Proxy, QueueHandle, WEnum, delegate_noop};
use wayland_protocols_misc::zwp_input_method_v2::client::{zwp_input_method_manager_v2, zwp_input_method_v2};
use wayland_protocols_misc::zwp_virtual_keyboard_v1::client::{zwp_virtual_keyboard_manager_v1, zwp_virtual_keyboard_v1};
use wayland_protocols_wlr::layer_shell::v1::client::{zwlr_layer_shell_v1, zwlr_layer_surface_v1};

/// Focus moving from one field to the next sends deactivate then activate; hiding waits this long.
const HIDE_DELAY: Duration = Duration::from_millis(350);
const REPEAT_DELAY: Duration = Duration::from_millis(420);
const REPEAT_EVERY: Duration = Duration::from_millis(55);

/// Logical sizes.
const BAR: f32 = 30.0;
const ROW: f32 = 54.0;
const PAD: f32 = 4.0;
/// Under the keys, the strip the swipe up starts in (router.rs KEYBOARD_EDGE).
const BOTTOM: f32 = 32.0;
const GAP: f32 = 6.0;

fn height() -> u32 {
    (BAR + ROW * 4.0 + BOTTOM) as u32
}

fn debug() -> bool {
    env::var_os("HYPRPHONE_KBD_DEBUG").is_some()
}

fn runtime_dir() -> PathBuf {
    env::var_os("XDG_RUNTIME_DIR").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("/tmp"))
}

fn socket_path() -> PathBuf {
    runtime_dir().join("hyprphone-kbd.sock")
}

// ───────────────────────────── virtual keyboard keymap ─────────────────────────────

/// One keycode per character the layouts can type, plus BackSpace and Return,
/// each on a single level so no modifier is ever needed.
struct Keymap {
    text: String,
    codes: HashMap<String, u32>,
}

impl Keymap {
    fn build() -> Self {
        let mut syms: Vec<(String, String)> = vec![("BackSpace".into(), "BackSpace".into()), ("Return".into(), "Return".into())];
        let mut chars: Vec<char> = Vec::new();
        let mut push = |s: &str| {
            for c in s.chars() {
                for c in [c, c.to_uppercase().next().unwrap_or(c)] {
                    if !chars.contains(&c) {
                        chars.push(c);
                    }
                }
            }
        };
        push("qwertyuiopasdfghjklzxcvbnm");
        push("йцукенгшщзхфывапролджэячсмитьбюёъ");
        push("1234567890@#$_&-+()/%=*\"':;!?,. ");
        for c in chars {
            syms.push((c.to_string(), format!("U{:04X}", c as u32)));
        }
        let mut codes = HashMap::new();
        let mut kc = String::new();
        let mut sy = String::new();
        for (i, (name, sym)) in syms.iter().enumerate() {
            let code = 9 + i as u32; // xkb keycode; evdev code is code - 8
            kc.push_str(&format!("    <K{i}> = {code};\n"));
            sy.push_str(&format!("    key <K{i}> {{ [ {sym} ] }};\n"));
            codes.insert(name.clone(), code);
        }
        let text = format!(
            "xkb_keymap {{\n  xkb_keycodes \"hyprphone\" {{\n    minimum = 8;\n    maximum = 255;\n{kc}  }};\n  xkb_types \"hyprphone\" {{ include \"complete\" }};\n  xkb_compat \"hyprphone\" {{ include \"complete\" }};\n  xkb_symbols \"hyprphone\" {{\n{sy}  }};\n}};\n"
        );
        Keymap { text, codes }
    }

    fn fd(&self) -> Option<(OwnedFd, u32)> {
        let mut bytes = self.text.clone().into_bytes();
        bytes.push(0);
        // SAFETY: plain libc calls on a fresh memfd
        unsafe {
            let raw = libc::memfd_create(c"hyprphone-keymap".as_ptr(), libc::MFD_CLOEXEC);
            if raw < 0 {
                return None;
            }
            let fd = OwnedFd::from_raw_fd(raw);
            let mut f = fs::File::from(fd.try_clone().ok()?);
            f.write_all(&bytes).ok()?;
            Some((fd, bytes.len() as u32))
        }
    }
}

// ───────────────────────────── state ─────────────────────────────

struct Ime {
    obj: zwp_input_method_v2::ZwpInputMethodV2,
    pending_active: bool,
    pending_activate: bool,
    pending_purpose: u32,
    active: bool,
    serial: u32,
    /// Text and cursor around the caret as the field last reported them. A tap in a field
    /// that already has focus sends no new activate, only a new cursor position.
    pending_surrounding: Option<(String, u32)>,
    surrounding: Option<(String, u32)>,
}

impl Ime {
    fn new(obj: zwp_input_method_v2::ZwpInputMethodV2) -> Self {
        Ime { obj, pending_active: false, pending_activate: false, pending_purpose: 0, active: false, serial: 0, pending_surrounding: None, surrounding: None }
    }
}

/// After "unavailable" (another input method holds the seat), ask again this often, so the
/// keyboard takes over once the other one is gone instead of opening only on request.
const IME_RETRY: Duration = Duration::from_secs(3);

struct State {
    qh: QueueHandle<State>,
    compositor: wl_compositor::WlCompositor,
    shm: wl_shm::WlShm,
    layer_shell: zwlr_layer_shell_v1::ZwlrLayerShellV1,
    vk: Option<zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1>,
    keymap: Keymap,
    ime: Option<Ime>,
    touch: Option<wl_touch::WlTouch>,
    pointer: Option<wl_pointer::WlPointer>,

    surface: Option<wl_surface::WlSurface>,
    layer: Option<zwlr_layer_surface_v1::ZwlrLayerSurfaceV1>,
    configured: bool,
    width: u32,
    output_scale: i32,
    preferred_scale: Option<i32>,
    buffers: Shm,
    dirty: bool,

    theme: Theme,
    font: Font,
    icons: Option<Font>,
    layout: Layout,
    placed: Vec<Placed>,
    pressed: Option<usize>,
    hide_pressed: bool,
    finger: Option<i32>,
    pointer_pos: (f32, f32),
    last_shift: f64,
    started: Instant,
    repeat_at: Option<Instant>,
    hide_at: Option<Instant>,
    ime_manager: Option<zwp_input_method_manager_v2::ZwpInputMethodManagerV2>,
    seat: wl_seat::WlSeat,
    ime_retry_at: Option<Instant>,
}

impl State {
    fn visible(&self) -> bool {
        self.surface.is_some()
    }

    fn scale(&self) -> i32 {
        self.preferred_scale.unwrap_or(self.output_scale).max(1)
    }

    fn write_visible(&self) {
        // "1" and the height in logical px, or "0"
        let text = if self.visible() { format!("1\n{}\n", height()) } else { "0\n".to_string() };
        let _ = fs::write(runtime_dir().join("hyprphone-kbd.visible"), text);
    }

    /// Shows the keyboard on top of every other overlay surface. A surface cannot be
    /// restacked, so one that is already up is mapped again (a panel opened after it,
    /// such as the app picker, would otherwise cover it).
    fn show(&mut self) {
        self.hide_at = None;
        if self.visible() {
            self.unmap();
        }
        self.theme = Theme::load();
        let surface = self.compositor.create_surface(&self.qh, ());
        let layer = self.layer_shell.get_layer_surface(&surface, None, zwlr_layer_shell_v1::Layer::Overlay, "hyprphone-keyboard".into(), &self.qh, ());
        let h = height();
        layer.set_size(0, h);
        layer.set_anchor(zwlr_layer_surface_v1::Anchor::Bottom | zwlr_layer_surface_v1::Anchor::Left | zwlr_layer_surface_v1::Anchor::Right);
        layer.set_exclusive_zone(h as i32);
        layer.set_keyboard_interactivity(zwlr_layer_surface_v1::KeyboardInteractivity::None);
        surface.commit();
        self.surface = Some(surface);
        self.layer = Some(layer);
        self.configured = false;
        self.write_visible();
    }

    fn hide(&mut self) {
        self.unmap();
        self.layout.shift = false;
        self.write_visible();
    }

    fn unmap(&mut self) {
        self.hide_at = None;
        self.repeat_at = None;
        self.pressed = None;
        self.hide_pressed = false;
        self.finger = None;
        if let Some(l) = self.layer.take() {
            l.destroy();
        }
        if let Some(s) = self.surface.take() {
            s.destroy();
        }
        self.buffers.clear();
        self.configured = false;
    }

    fn relayout(&mut self) {
        let w = self.width as f32;
        self.placed = ui::place(&self.layout.rows(), PAD, BAR, w - 2.0 * PAD, ROW * 4.0, GAP);
        self.dirty = true;
    }

    fn draw(&mut self) {
        if !self.configured || self.width == 0 {
            return;
        }
        let s = self.scale();
        let (bw, bh) = (self.width * s as u32, height() * s as u32);
        let Some(mut pm) = Pixmap::new(bw, bh) else { return };
        let sf = s as f32;
        ui::fill(&mut pm, self.theme.bg);
        // top bar: a small handle in the middle and the hide key on the right
        let w = self.width as f32;
        ui::rounded(&mut pm, (w / 2.0 - 18.0) * sf, 8.0 * sf, 36.0 * sf, 4.0 * sf, 2.0 * sf, self.theme.subtext);
        let hide_bg = if self.hide_pressed { self.theme.key_pressed } else { self.theme.bg };
        ui::rounded(&mut pm, (w - 52.0) * sf, 2.0 * sf, 46.0 * sf, (BAR - 4.0) * sf, 12.0 * sf, hide_bg);
        match self.icons.as_ref().filter(|f| f.has(ui::icon::HIDE)) {
            Some(f) => f.draw_centered(&mut pm, &ui::icon::HIDE.to_string(), (w - 29.0) * sf, (BAR / 2.0) * sf, 22.0 * sf, self.theme.subtext, 46.0 * sf),
            None => self.font.draw_centered(&mut pm, "▾", (w - 29.0) * sf, (BAR / 2.0) * sf, 18.0 * sf, self.theme.subtext, 46.0 * sf),
        }
        ui::draw_keys(&mut pm, &self.placed, self.pressed, &self.layout, &self.theme, &self.font, self.icons.as_ref(), sf);

        let (Some(surface), shm, qh) = (self.surface.clone(), self.shm.clone(), self.qh.clone()) else { return };
        let Some(buf) = self.buffers.get(&shm, &qh, bw, bh) else { return }; // redrawn on release
        ui::to_argb(&pm, buf.data());
        buf.busy = true;
        surface.set_buffer_scale(s);
        surface.attach(Some(&buf.buffer), 0, 0);
        surface.damage_buffer(0, 0, bw as i32, bh as i32);
        surface.commit();
        self.dirty = false;
    }

    fn key_at(&self, x: f32, y: f32) -> Option<usize> {
        if y < BAR {
            return None;
        }
        ui::hit(&self.placed, x, y, GAP)
    }

    fn on_hide_key(&self, x: f32, y: f32) -> bool {
        y < BAR && x > self.width as f32 - 60.0
    }

    fn down(&mut self, x: f32, y: f32) {
        // the shell reads this to tell a tap on the keyboard from a tap outside its panel
        let ms = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0);
        let _ = fs::write(runtime_dir().join("hyprphone-kbd.touch"), format!("{ms}\n"));
        self.hide_pressed = self.on_hide_key(x, y);
        self.pressed = self.key_at(x, y);
        if let Some(i) = self.pressed
            && self.placed[i].key.act == Act::Back {
                self.send_key("BackSpace");
                self.repeat_at = Some(Instant::now() + REPEAT_DELAY);
            }
        self.dirty = true;
    }

    fn motion(&mut self, x: f32, y: f32) {
        // sliding off the hide key cancels it; on the keys, the key under the finger at
        // lift is the one typed, and lifting outside every key types nothing
        if self.hide_pressed && !self.on_hide_key(x, y) {
            self.hide_pressed = false;
            self.dirty = true;
        }
        let now = self.key_at(x, y);
        if now != self.pressed {
            // sliding off the held backspace stops the repeat
            self.repeat_at = None;
            self.pressed = now;
            self.dirty = true;
        }
    }

    fn up(&mut self) {
        self.repeat_at = None;
        if std::mem::take(&mut self.hide_pressed) {
            self.hide();
            return;
        }
        if let Some(i) = self.pressed.take() {
            let act = self.placed[i].key.act.clone();
            self.activate(act);
        }
        self.dirty = true;
    }

    fn activate(&mut self, act: Act) {
        if env::var_os("HYPRPHONE_KBD_DEBUG").is_some() {
            eprintln!("hyprphone-kbd: key {act:?} (input method {})", self.ime.as_ref().is_some_and(|i| i.active));
        }
        match &act {
            Act::Text(t) => self.type_text(&t.clone()),
            Act::Space => self.type_text(" "),
            Act::Enter => self.send_key("Return"),
            Act::Back => {} // sent on press
            Act::Hide => {
                self.hide();
                return;
            }
            _ => {}
        }
        let t = self.started.elapsed().as_secs_f64();
        if self.layout.press(&act, t, &mut self.last_shift) {
            self.relayout();
        }
    }

    fn type_text(&mut self, text: &str) {
        if let Some(ime) = self.ime.as_ref().filter(|i| i.active) {
            ime.obj.commit_string(text.to_string());
            ime.obj.commit(ime.serial);
            return;
        }
        for c in text.chars() {
            self.send_key(&c.to_string());
        }
    }

    fn send_key(&mut self, name: &str) {
        let (Some(vk), Some(code)) = (self.vk.as_ref(), self.keymap.codes.get(name)) else { return };
        let t = now_ms();
        vk.key(t, code - 8, 1);
        vk.key(t, code - 8, 0);
    }

    fn tick(&mut self) {
        let now = Instant::now();
        if self.ime_retry_at.is_some_and(|t| now >= t) {
            self.ime_retry_at = None;
            if self.ime.is_none()
                && let Some(m) = &self.ime_manager {
                    self.ime = Some(Ime::new(m.get_input_method(&self.seat, &self.qh, ())));
                }
        }
        if self.hide_at.is_some_and(|t| now >= t) {
            self.hide();
        }
        if self.repeat_at.is_some_and(|t| now >= t) {
            self.send_key("BackSpace");
            self.repeat_at = Some(now + REPEAT_EVERY);
        }
    }

    fn next_deadline(&self) -> Option<Instant> {
        [self.hide_at, self.repeat_at, self.ime_retry_at].into_iter().flatten().min()
    }

    fn control(&mut self, cmd: &str) -> String {
        match cmd.trim() {
            "show" => self.show(),
            "hide" => self.hide(),
            "toggle" => {
                if self.visible() {
                    self.hide()
                } else {
                    self.show()
                }
            }
            "status" => {}
            other => return format!("unknown command: {other}\n"),
        }
        if self.visible() { "visible\n".into() } else { "hidden\n".into() }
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
delegate_noop!(State: ignore zwp_input_method_manager_v2::ZwpInputMethodManagerV2);
delegate_noop!(State: ignore zwp_virtual_keyboard_manager_v1::ZwpVirtualKeyboardManagerV1);
delegate_noop!(State: ignore zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1);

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
            zwlr_layer_surface_v1::Event::Configure { serial, width, .. } => {
                layer.ack_configure(serial);
                state.configured = true;
                if width != state.width {
                    state.width = width;
                    state.relayout();
                }
                state.dirty = true;
            }
            zwlr_layer_surface_v1::Event::Closed => state.hide(),
            _ => {}
        }
    }
}

impl Dispatch<wl_seat::WlSeat, ()> for State {
    fn event(state: &mut Self, seat: &wl_seat::WlSeat, event: wl_seat::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_seat::Event::Capabilities { capabilities: WEnum::Value(caps) } = event {
            // a device can come and go (a virtual pointer, a docked touch panel): objects
            // from before a capability was lost stay dead, so make new ones each time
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
                if state.surface.as_ref().is_some_and(|s| s.id() == surface.id()) && state.finger.is_none() {
                    state.finger = Some(id);
                    state.down(x as f32, y as f32);
                }
            }
            wl_touch::Event::Motion { id, x, y, .. } if state.finger == Some(id) => state.motion(x as f32, y as f32),
            wl_touch::Event::Up { id, .. } if state.finger == Some(id) => {
                state.finger = None;
                state.up();
            }
            wl_touch::Event::Cancel => {
                state.finger = None;
                state.pressed = None;
                state.hide_pressed = false;
                state.repeat_at = None;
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
                if state.pressed.is_some() {
                    state.motion(surface_x as f32, surface_y as f32);
                }
            }
            wl_pointer::Event::Button { state: WEnum::Value(b), .. } => {
                let (x, y) = state.pointer_pos;
                match b {
                    wl_pointer::ButtonState::Pressed => state.down(x, y),
                    wl_pointer::ButtonState::Released => state.up(),
                    _ => {}
                }
            }
            wl_pointer::Event::Leave { .. } => {
                state.pressed = None;
                state.repeat_at = None;
                state.dirty = true;
            }
            _ => {}
        }
    }
}

impl Dispatch<zwp_input_method_v2::ZwpInputMethodV2, ()> for State {
    fn event(state: &mut Self, _: &zwp_input_method_v2::ZwpInputMethodV2, event: zwp_input_method_v2::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        use zwp_input_method_v2::Event as E;
        let shown = state.visible();
        let Some(ime) = state.ime.as_mut() else { return };
        match event {
            E::Activate => {
                ime.pending_active = true;
                ime.pending_activate = true;
                ime.pending_purpose = 0;
            }
            E::Deactivate => ime.pending_active = false,
            E::SurroundingText { text, cursor, .. } => ime.pending_surrounding = Some((text, cursor)),
            E::ContentType { purpose, .. } => {
                ime.pending_purpose = match purpose {
                    WEnum::Value(p) => p.into(),
                    WEnum::Unknown(u) => u,
                };
            }
            E::Done => {
                ime.serial += 1;
                let was = ime.active;
                ime.active = ime.pending_active;
                let purpose = ime.pending_purpose;
                let activated = std::mem::take(&mut ime.pending_activate);
                // a new cursor or text in the field while the keyboard is down: the user
                // tapped the field again after hiding the keyboard (no activate comes then)
                if activated || !ime.active {
                    ime.surrounding = None; // a new field: its first report is the baseline
                }
                let surrounding = ime.pending_surrounding.take();
                let moved = surrounding.is_some() && ime.surrounding.is_some() && surrounding != ime.surrounding;
                if surrounding.is_some() {
                    ime.surrounding = surrounding;
                }
                if debug() {
                    eprintln!("hyprphone-kbd: text input {} (purpose {purpose}, activate {activated})", if ime.active { "active" } else { "inactive" });
                }
                let retap = ime.active && was && !activated && moved && !shown;
                if debug() && retap {
                    eprintln!("hyprphone-kbd: field tapped again (cursor moved): showing");
                }
                if ime.active && (activated || !was || retap) {
                    // digits (2), number (3), phone (4), pin (9) open on the symbols page
                    state.layout.sym = matches!(purpose, 2 | 3 | 4 | 9);
                    state.layout.shift = false;
                    state.relayout();
                    state.show();
                } else if !ime.active && was {
                    state.hide_at = Some(Instant::now() + HIDE_DELAY);
                }
            }
            E::Unavailable => {
                eprintln!("hyprphone-kbd: another input method holds the seat (fcitx5, ibus, wvkbd, squeekboard or a second hyprphone-kbd?); opening only on request, trying again every {}s", IME_RETRY.as_secs());
                if let Some(ime) = state.ime.take() {
                    ime.obj.destroy();
                }
                state.ime_retry_at = Some(Instant::now() + IME_RETRY);
            }
            _ => {}
        }
    }
}

// ───────────────────────────── main ─────────────────────────────

fn ctl(cmd: &str) -> i32 {
    match UnixStream::connect(socket_path()) {
        Ok(mut s) => {
            let _ = s.set_read_timeout(Some(Duration::from_secs(2)));
            let _ = s.write_all(format!("{cmd}\n").as_bytes());
            let _ = s.shutdown(std::net::Shutdown::Write);
            let mut out = String::new();
            let _ = s.read_to_string(&mut out);
            print!("{out}");
            if out.starts_with("unknown") { 2 } else { 0 }
        }
        Err(_) => {
            eprintln!("hyprphone-kbd is not running");
            1
        }
    }
}

fn serve(listener: &UnixListener, state: &mut State) {
    while let Ok((stream, _)) = listener.accept() {
        let _ = stream.set_nonblocking(false);
        let _ = stream.set_read_timeout(Some(Duration::from_millis(300)));
        let mut line = String::new();
        let mut reader = BufReader::new(&stream);
        if reader.read_line(&mut line).is_ok() {
            let reply = state.control(&line);
            let _ = (&stream).write_all(reply.as_bytes());
        }
    }
}

static QUIT: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

extern "C" fn on_signal(_: libc::c_int) {
    QUIT.store(true, std::sync::atomic::Ordering::SeqCst);
}

fn would_block(e: &wayland_client::backend::WaylandError) -> bool {
    matches!(e, wayland_client::backend::WaylandError::Io(io) if io.kind() == std::io::ErrorKind::WouldBlock)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("ctl") => std::process::exit(ctl(args.get(1).map(String::as_str).unwrap_or("status"))),
        Some("-h") | Some("--help") => {
            println!("usage: hyprphone-kbd            run the keyboard\n       hyprphone-kbd ctl CMD    show | hide | toggle | status");
            return Ok(());
        }
        _ => {}
    }

    let path = socket_path();
    if UnixStream::connect(&path).is_ok() {
        eprintln!("hyprphone-kbd: already running");
        return Ok(());
    }
    let _ = fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    listener.set_nonblocking(true)?;

    let conn = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<State>(&conn)?;
    let qh = queue.handle();
    let compositor: wl_compositor::WlCompositor = globals.bind(&qh, 4..=6, ())?;
    let shm: wl_shm::WlShm = globals.bind(&qh, 1..=1, ())?;
    let layer_shell: zwlr_layer_shell_v1::ZwlrLayerShellV1 = globals.bind(&qh, 1..=4, ())?;
    let seat: wl_seat::WlSeat = globals.bind(&qh, 1..=7, ())?;
    for g in globals.contents().clone_list() {
        if g.interface == wl_output::WlOutput::interface().name {
            globals.registry().bind::<wl_output::WlOutput, _, _>(g.name, g.version.min(4), &qh, ());
        }
    }

    let keymap = Keymap::build();
    let vk = match globals.bind::<zwp_virtual_keyboard_manager_v1::ZwpVirtualKeyboardManagerV1, _, _>(&qh, 1..=1, ()) {
        Ok(m) => {
            let vk = m.create_virtual_keyboard(&seat, &qh, ());
            if let Some((fd, size)) = keymap.fd() {
                vk.keymap(1, fd.as_fd(), size); // 1 = xkb_v1
                vk.modifiers(0, 0, 0, 0);
            }
            Some(vk)
        }
        Err(_) => {
            eprintln!("hyprphone-kbd: no virtual keyboard support; Backspace and Enter will not work");
            None
        }
    };
    let ime_manager = globals.bind::<zwp_input_method_manager_v2::ZwpInputMethodManagerV2, _, _>(&qh, 1..=1, ()).ok();
    let ime = ime_manager.as_ref().map(|m| Ime::new(m.get_input_method(&seat, &qh, ())));
    if ime.is_none() {
        eprintln!("hyprphone-kbd: no input method support; the keyboard opens only on request");
    }

    let font = Font::ui().ok_or("no usable font found (install a sans font)")?;
    let mut state = State {
        qh: qh.clone(),
        compositor,
        shm,
        layer_shell,
        vk,
        keymap,
        ime,
        touch: None,
        pointer: None,
        surface: None,
        layer: None,
        configured: false,
        width: 0,
        output_scale: 1,
        preferred_scale: None,
        buffers: Shm::default(),
        dirty: false,
        theme: Theme::load(),
        font,
        icons: Font::icons(),
        layout: Layout::default(),
        placed: Vec::new(),
        pressed: None,
        hide_pressed: false,
        finger: None,
        pointer_pos: (0.0, 0.0),
        last_shift: -1.0,
        started: Instant::now(),
        repeat_at: None,
        hide_at: None,
        ime_manager,
        seat: seat.clone(),
        ime_retry_at: None,
    };
    state.write_visible();
    // SAFETY: the handler only stores to an atomic
    unsafe {
        libc::signal(libc::SIGTERM, on_signal as *const () as libc::sighandler_t);
        libc::signal(libc::SIGINT, on_signal as *const () as libc::sighandler_t);
    }
    eprintln!("hyprphone-kbd: ready");

    loop {
        queue.dispatch_pending(&mut state)?;
        if state.dirty && state.visible() {
            state.draw();
        }
        if let Err(e) = queue.flush()
            && !would_block(&e) {
                return Err(e.into());
            }
        let timeout = match state.next_deadline() {
            Some(t) => t.saturating_duration_since(Instant::now()).as_millis().min(i32::MAX as u128) as i32,
            None => -1,
        };
        if let Some(guard) = queue.prepare_read() {
            let mut fds = [
                libc::pollfd { fd: guard.connection_fd().as_raw_fd(), events: libc::POLLIN, revents: 0 },
                libc::pollfd { fd: listener.as_raw_fd(), events: libc::POLLIN, revents: 0 },
            ];
            // SAFETY: fds is a valid array of pollfd
            let n = unsafe { libc::poll(fds.as_mut_ptr(), fds.len() as libc::nfds_t, timeout) };
            if n > 0 && fds[0].revents & libc::POLLIN != 0 {
                if let Err(e) = guard.read()
                    && !would_block(&e) {
                        return Err(e.into());
                    }
            } else {
                drop(guard);
            }
            if n > 0 && fds[1].revents & libc::POLLIN != 0 {
                serve(&listener, &mut state);
            }
        }
        state.tick();
        if QUIT.load(std::sync::atomic::Ordering::SeqCst) {
            state.hide();
            let _ = fs::remove_file(&path);
            return Ok(());
        }
    }
}
