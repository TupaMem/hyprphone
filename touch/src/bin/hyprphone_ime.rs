//! hyprphone-ime: opens the on-screen keyboard when a text field gets focus and closes it
//! when focus leaves, like Android. It is a Wayland input method (zwp_input_method_v2):
//! the compositor sends `activate` when a text input gains focus and `deactivate` when it
//! loses it. Showing and hiding go through `hyprphone-keyboard`.
use std::process::Command;
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::thread;
use std::time::Duration;

use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_registry, wl_seat};
use wayland_client::{Connection, Dispatch, QueueHandle, delegate_noop};
use wayland_protocols_misc::zwp_input_method_v2::client::{zwp_input_method_manager_v2, zwp_input_method_v2};

/// Focus moving between two fields sends deactivate then activate; hiding waits this long,
/// so the keyboard does not flicker.
const HIDE_DELAY: Duration = Duration::from_millis(400);

struct State {
    /// Bumped on every activate or deactivate; a pending hide runs only if nothing changed since.
    generation: Arc<AtomicU64>,
}

impl State {
    fn bump(&self) -> u64 {
        self.generation.fetch_add(1, Ordering::SeqCst) + 1
    }

    fn show(&self) {
        self.bump();
        keyboard("show");
    }

    fn hide_later(&self) {
        let ticket = self.bump();
        let generation = Arc::clone(&self.generation);
        thread::spawn(move || {
            thread::sleep(HIDE_DELAY);
            if generation.load(Ordering::SeqCst) == ticket {
                keyboard("hide");
            }
        });
    }
}

/// Runs `hyprphone-keyboard <cmd>`. `show` execs the keyboard and stays running, so the child is waited on a thread.
fn keyboard(cmd: &str) {
    let Ok(home) = std::env::var("HOME") else {
        eprintln!("hyprphone-ime: HOME is not set");
        return;
    };
    match Command::new(format!("{home}/.local/bin/hyprphone-keyboard")).arg(cmd).spawn() {
        Ok(mut child) => {
            thread::spawn(move || child.wait());
        }
        Err(e) => eprintln!("hyprphone-ime: hyprphone-keyboard {cmd}: {e}"),
    }
}

impl Dispatch<zwp_input_method_v2::ZwpInputMethodV2, ()> for State {
    fn event(
        state: &mut Self,
        _: &zwp_input_method_v2::ZwpInputMethodV2,
        event: zwp_input_method_v2::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            zwp_input_method_v2::Event::Activate => state.show(),
            zwp_input_method_v2::Event::Deactivate => state.hide_later(),
            zwp_input_method_v2::Event::Unavailable => {
                eprintln!("hyprphone-ime: another input method is active; keyboard stays manual");
            }
            _ => {}
        }
    }
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &wl_registry::WlRegistry, _: wl_registry::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}

delegate_noop!(State: ignore wl_seat::WlSeat);
delegate_noop!(State: ignore zwp_input_method_manager_v2::ZwpInputMethodManagerV2);

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let conn = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<State>(&conn)?;
    let qh = queue.handle();
    let seat: wl_seat::WlSeat = globals.bind(&qh, 1..=9, ())?;
    let manager: zwp_input_method_manager_v2::ZwpInputMethodManagerV2 = globals.bind(&qh, 1..=1, ())?;
    // the input method object must stay alive for the events to keep coming
    let _ime = manager.get_input_method(&seat, &qh, ());
    let mut state = State { generation: Arc::new(AtomicU64::new(0)) };
    eprintln!("hyprphone-ime: listening for text focus");
    loop {
        queue.blocking_dispatch(&mut state)?;
    }
}
