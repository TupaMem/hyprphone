//! Touch shell core. Touches: router (app or gesture), nav (home, Recents, Back), gestures
//! (several fingers, corners), engine (what then happens), virt (the apps' touchscreen),
//! stream (the shell's socket), desktop and hypr (Hyprland), back (rules per app), echo
//! (whether an app did anything about Back). And the power key's timing and backlight, evdev and drawing for the other programs.
pub mod actions;
pub mod back;
pub mod desktop;
pub mod echo;
pub mod engine;
pub mod gestures;
pub mod haptics;
pub mod hypr;
pub mod input;
pub mod nav;
pub mod router;
pub mod screen;
pub mod shm;
pub mod stream;
pub mod turn;
pub mod ui;
pub mod virt;
