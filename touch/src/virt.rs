//! The virtual touchscreen: a copy of the real one through which apps get their touches
//! while touch-shell holds the real one (needs /dev/uinput).
use std::collections::BTreeMap;
use std::io;

use evdev::uinput::VirtualDevice;
use evdev::{AbsoluteAxisCode as Abs, Device, EventType, InputEvent, KeyCode, SynchronizationCode, UinputAbsSetup};

use crate::router::Touch;

pub const NAME: &str = "hyprphone touchscreen";

/// What else the digitizer says about a finger (pressure, size), by axis code.
pub type Extras = BTreeMap<u16, i32>;

/// Touches to multitouch protocol B.
#[derive(Default)]
pub struct Encoder {
    down: BTreeMap<usize, (i32, i32)>,
    next_id: i32,
    single: bool, // the device also has plain ABS_X / ABS_Y
}

fn abs(axis: Abs, v: i32) -> InputEvent {
    InputEvent::new(EventType::ABSOLUTE.0, axis.0, v)
}

fn syn() -> InputEvent {
    InputEvent::new(EventType::SYNCHRONIZATION.0, SynchronizationCode::SYN_REPORT.0, 0)
}

impl Encoder {
    pub fn encode(&mut self, touches: &[Touch], extras: impl Fn(usize) -> Extras) -> Vec<InputEvent> {
        let mut out = Vec::new();
        let mut in_frame: Vec<usize> = Vec::new();
        for t in touches {
            let id = match t {
                Touch::Down { id, .. } | Touch::Move { id, .. } | Touch::Up { id } => *id,
            };
            // one frame says one thing about a finger: a tap is a frame down, a frame up
            if in_frame.contains(&id) {
                out.push(syn());
                in_frame.clear();
            }
            in_frame.push(id);
            let before = self.down.len();
            out.push(abs(Abs::ABS_MT_SLOT, id as i32));
            match *t {
                Touch::Down { x, y, .. } => {
                    self.next_id = (self.next_id + 1) & 0xffff;
                    out.push(abs(Abs::ABS_MT_TRACKING_ID, self.next_id));
                    self.place(id, x, y, extras(id), &mut out);
                }
                Touch::Move { x, y, .. } => self.place(id, x, y, extras(id), &mut out),
                Touch::Up { .. } => {
                    self.down.remove(&id);
                    out.push(abs(Abs::ABS_MT_TRACKING_ID, -1));
                }
            }
            if (before == 0) != self.down.is_empty() {
                out.push(InputEvent::new(EventType::KEY.0, KeyCode::BTN_TOUCH.0, i32::from(before == 0)));
            }
            if let (true, Some((x, y))) = (self.single, self.down.values().next()) {
                out.extend([abs(Abs::ABS_X, *x), abs(Abs::ABS_Y, *y)]);
            }
        }
        if !out.is_empty() {
            out.push(syn());
        }
        out
    }

    fn place(&mut self, id: usize, x: f64, y: f64, extras: Extras, out: &mut Vec<InputEvent>) {
        let (x, y) = (x.round() as i32, y.round() as i32);
        self.down.insert(id, (x, y));
        out.extend([abs(Abs::ABS_MT_POSITION_X, x), abs(Abs::ABS_MT_POSITION_Y, y)]);
        out.extend(extras.iter().map(|(code, v)| InputEvent::new(EventType::ABSOLUTE.0, *code, *v)));
    }
}

pub struct Virtual {
    dev: VirtualDevice,
    encoder: Encoder,
}

impl Virtual {
    /// Same axes, keys and properties as the real one, so libinput and Hyprland treat it alike.
    pub fn like(real: &Device) -> io::Result<Self> {
        let mut b = VirtualDevice::builder()?.name(NAME).input_id(real.input_id()).with_properties(real.properties())?;
        if let Some(keys) = real.supported_keys() {
            b = b.with_keys(keys)?;
        }
        let mut single = false;
        for (axis, info) in real.get_absinfo()? {
            // libinput refuses a whole device over one empty axis (ABS_PRESSURE on the OnePlus 13)
            if info.minimum() == info.maximum() {
                continue;
            }
            single |= axis == Abs::ABS_X;
            b = b.with_absolute_axis(&UinputAbsSetup::new(axis, info))?;
        }
        Ok(Virtual { dev: b.build()?, encoder: Encoder { single, ..Default::default() } })
    }

    pub fn send(&mut self, touches: &[Touch], extras: impl Fn(usize) -> Extras) -> io::Result<()> {
        let events = self.encoder.encode(touches, extras);
        if events.is_empty() { Ok(()) } else { self.dev.emit(&events) }
    }

    /// A key the touchscreen itself reports (some send one for a double tap).
    pub fn key(&mut self, ev: InputEvent) -> io::Result<()> {
        self.dev.emit(&[ev])
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn codes(evs: &[InputEvent]) -> Vec<(u16, i32)> {
        evs.iter().map(|e| if e.event_type() == EventType::SYNCHRONIZATION { (999, 0) } else { (e.code(), e.value()) }).collect()
    }

    #[test]
    fn a_tap_let_through_late_is_two_frames() {
        let mut e = Encoder::default();
        let evs = e.encode(&[Touch::Down { id: 2, x: 10.4, y: 20.6 }, Touch::Up { id: 2 }], |_| Extras::new());
        let (slot, track) = (Abs::ABS_MT_SLOT.0, Abs::ABS_MT_TRACKING_ID.0);
        let (x, y) = (Abs::ABS_MT_POSITION_X.0, Abs::ABS_MT_POSITION_Y.0);
        let touch = KeyCode::BTN_TOUCH.0;
        assert_eq!(
            codes(&evs),
            [(slot, 2), (track, 1), (x, 10), (y, 21), (touch, 1), (999, 0), (slot, 2), (track, -1), (touch, 0), (999, 0)]
        );
    }

    #[test]
    fn two_fingers_share_a_frame_and_btn_touch_follows_the_last() {
        let mut e = Encoder { single: true, ..Default::default() };
        let down = |id| Touch::Down { id, x: 1.0, y: 2.0 };
        let evs = codes(&e.encode(&[down(0), down(1)], |_| Extras::from([(Abs::ABS_MT_PRESSURE.0, 7)])));
        assert_eq!(evs.iter().filter(|c| c.0 == 999).count(), 1);
        assert_eq!(evs.iter().filter(|c| c.0 == KeyCode::BTN_TOUCH.0).count(), 1);
        assert_eq!(evs.iter().filter(|c| **c == (Abs::ABS_MT_PRESSURE.0, 7)).count(), 2);
        assert!(evs.contains(&(Abs::ABS_X.0, 1)));
        let up = codes(&e.encode(&[Touch::Up { id: 0 }], |_| Extras::new()));
        assert!(!up.contains(&(KeyCode::BTN_TOUCH.0, 0)));
        let up = codes(&e.encode(&[Touch::Up { id: 1 }], |_| Extras::new()));
        assert!(up.contains(&(KeyCode::BTN_TOUCH.0, 0)));
    }

    #[test]
    fn nothing_for_the_app_writes_nothing() {
        assert!(Encoder::default().encode(&[], |_| Extras::new()).is_empty());
    }
}
