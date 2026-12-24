//! Finding the input devices (evdev); needs the "input" group.
use std::env;
use std::io;

use evdev::{AbsoluteAxisCode, Device, KeyCode};

/// The touchscreen: TS_DEVICE, else the first multitouch device.
pub fn open_touchscreen() -> io::Result<Device> {
    if let Ok(path) = env::var("TS_DEVICE") {
        return Device::open(path);
    }
    evdev::enumerate()
        .map(|(_, dev)| dev)
        // not the copy that touch-shell makes for the apps
        .filter(|dev| dev.name() != Some(crate::virt::NAME))
        .find(|dev| {
            dev.supported_absolute_axes()
                .is_some_and(|axes| axes.contains(AbsoluteAxisCode::ABS_MT_POSITION_X))
        })
        .ok_or_else(|| {
            // evdev::enumerate skips devices it may not open, so a missing permission looks
            // like no device at all
            let readable = std::fs::read_dir("/dev/input").map(|d| d.flatten().any(|e| std::fs::File::open(e.path()).is_ok())).unwrap_or(false);
            io::Error::other(if readable {
                "no multitouch device found; set TS_DEVICE"
            } else {
                "cannot open /dev/input/event*: add your user to the input group (sudo usermod -aG input $USER) and reboot"
            })
        })
}

/// Every device with a power key.
pub fn open_power_keys() -> Vec<Device> {
    evdev::enumerate()
        .map(|(_, dev)| dev)
        .filter(|dev| dev.supported_keys().is_some_and(|k| k.contains(KeyCode::KEY_POWER)))
        .collect()
}
