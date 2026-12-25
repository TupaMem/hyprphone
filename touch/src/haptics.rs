//! A short tick from the vibration motor, when the kernel offers it as a force-feedback
//! input device. Without one every call does nothing.
use evdev::{Device, FFEffect, FFEffectCode, FFEffectData, FFEffectKind, FFReplay, FFTrigger};

pub struct Haptics(Option<(Device, FFEffect)>);

impl Haptics {
    pub fn open() -> Self {
        let found = evdev::enumerate().map(|(_, d)| d).find(|d| d.supported_ff().is_some_and(|f| f.contains(FFEffectCode::FF_RUMBLE)));
        let Some(mut dev) = found else { return Haptics(None) };
        let tick = FFEffectData {
            direction: 0,
            trigger: FFTrigger::default(),
            replay: FFReplay { length: 12, delay: 0 },
            kind: FFEffectKind::Rumble { strong_magnitude: 0x6000, weak_magnitude: 0x6000 },
        };
        match dev.upload_ff_effect(tick) {
            Ok(effect) => Haptics(Some((dev, effect))),
            Err(e) => {
                eprintln!("touch-shell: no vibration: {e}");
                Haptics(None)
            }
        }
    }

    pub fn tick(&mut self) {
        if let Some((_, effect)) = &mut self.0
            && let Err(e) = effect.play(1)
        {
            eprintln!("touch-shell: vibration: {e}");
            self.0 = None;
        }
    }
}
