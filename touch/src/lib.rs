//! Touch shell core: gesture recognition and gesture-to-action mapping, the power key's
//! timing and the backlight, plus what the programs share (Hyprland's socket, evdev, drawing).
pub mod actions;
pub mod gestures;
pub mod hypr;
pub mod input;
pub mod screen;
pub mod shm;
pub mod ui;
