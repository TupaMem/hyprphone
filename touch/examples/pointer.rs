//! For the cloud render only (tests/motion/motion.sh): the recorded touches of a file, given to
//! the compositor as one mouse, since there is no /dev/uinput for a touchscreen. For what
//! the shell itself does with a finger: the cards in Recents, buttons.
//! Same lines as `touch-shell --replay`; finger ids are ignored.
use std::time::Duration;

use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_pointer::ButtonState, wl_registry::WlRegistry, wl_seat::WlSeat};
use wayland_client::{Connection, Dispatch, QueueHandle, delegate_noop};
use wayland_protocols_wlr::virtual_pointer::v1::client::{
    zwlr_virtual_pointer_manager_v1::ZwlrVirtualPointerManagerV1 as Manager, zwlr_virtual_pointer_v1::ZwlrVirtualPointerV1 as Pointer,
};

const BTN_LEFT: u32 = 0x110;

struct State;
delegate_noop!(State: ignore WlSeat);
delegate_noop!(State: Manager);
delegate_noop!(State: Pointer);
impl Dispatch<WlRegistry, GlobalListContents> for State {
    fn event(_: &mut Self, _: &WlRegistry, _: <WlRegistry as wayland_client::Proxy>::Event, _: &GlobalListContents, _: &Connection, _: &QueueHandle<Self>) {}
}

fn main() {
    let text = std::fs::read_to_string(std::env::args().nth(1).expect("usage: pointer FILE")).expect("file");
    let conn = Connection::connect_to_env().expect("wayland");
    let (globals, queue) = registry_queue_init::<State>(&conn).expect("registry");
    let qh = queue.handle();
    let manager: Manager = globals.bind(&qh, 1..=2, ()).expect("no virtual pointer protocol");
    let pointer = manager.create_virtual_pointer(None, &qh, ());
    let start = std::time::Instant::now();
    let (mut size, mut at) = ((1.0, 1.0), (0.0, 0.0));
    let sleep = |ms: f64| std::thread::sleep(Duration::from_secs_f64(ms / 1000.0));
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty() && !l.starts_with('#')) {
        let p: Vec<&str> = line.split_whitespace().collect();
        let n = |i: usize| p.get(i).and_then(|v| v.parse::<f64>().ok()).unwrap_or(0.0);
        let ms = || start.elapsed().as_millis() as u32;
        let to = |x: f64, y: f64| {
            pointer.motion_absolute(ms(), x as u32, y as u32, size.0 as u32, size.1 as u32);
            pointer.frame();
            conn.flush().unwrap();
        };
        let press = |state| {
            pointer.button(ms(), BTN_LEFT, state);
            pointer.frame();
            conn.flush().unwrap();
        };
        match p[0] {
            "size" => size = (n(1), n(2)),
            "sleep" => sleep(n(1)),
            "down" => {
                at = (n(2), n(3));
                to(at.0, at.1);
                sleep(20.0);
                press(ButtonState::Pressed);
            }
            "drag" => {
                let steps = (n(4) / 8.0).ceil().max(1.0);
                for i in 1..=steps as u32 {
                    let f = f64::from(i) / steps;
                    sleep(n(4) / steps);
                    to(at.0 + (n(2) - at.0) * f, at.1 + (n(3) - at.1) * f);
                }
                at = (n(2), n(3));
            }
            "up" => press(ButtonState::Released),
            other => panic!("unknown line {other}"),
        }
    }
    sleep(50.0);
}
