//! The screen turned on its side: Hyprland's monitor transform (0 to 3, quarter turns). The
//! touchscreen goes on reporting along the panel, and Hyprland turns that for the apps itself
//! (`input:touchdevice:transform`, set with the monitor's by services/AutoRotate.qml). The
//! gestures need the same turn: the bottom edge is where the bottom of the picture is.

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Turn {
    by: u8,
    /// The panel's own width and height.
    w: f64,
    h: f64,
}

impl Turn {
    /// Mirrored transforms (4 to 7) are nothing a phone does: as if upright.
    pub fn new(by: u8, w: f64, h: f64) -> Self {
        Turn { by: if by < 4 { by } else { 0 }, w, h }
    }

    /// Width and height of the picture.
    pub fn size(&self) -> (f64, f64) {
        if self.by % 2 == 1 { (self.h, self.w) } else { (self.w, self.h) }
    }

    /// From the panel to the picture, as Hyprland's own matrices for touch devices.
    pub fn to_picture(&self, x: f64, y: f64) -> (f64, f64) {
        match self.by {
            1 => (self.h - y, x),
            2 => (self.w - x, self.h - y),
            3 => (y, self.w - x),
            _ => (x, y),
        }
    }

    pub fn to_panel(&self, x: f64, y: f64) -> (f64, f64) {
        match self.by {
            1 => (y, self.h - x),
            2 => (self.w - x, self.h - y),
            3 => (self.w - y, x),
            _ => (x, y),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn there_and_back() {
        for by in 0..4 {
            let t = Turn::new(by, 1440.0, 3168.0);
            for (x, y) in [(0.0, 0.0), (100.0, 3000.0), (1440.0, 3168.0)] {
                let (px, py) = t.to_picture(x, y);
                let (w, h) = t.size();
                assert!((0.0..=w).contains(&px) && (0.0..=h).contains(&py), "{by}: {px} {py}");
                assert_eq!(t.to_panel(px, py), (x, y), "{by}");
            }
        }
    }

    /// Hyprland's MATRICES in src/input/DeviceConfig.cpp, on fractions of each side.
    #[test]
    fn the_same_as_hyprland() {
        let m = [[1.0, 0.0, 0.0, 0.0, 1.0, 0.0], [0.0, -1.0, 1.0, 1.0, 0.0, 0.0], [-1.0, 0.0, 1.0, 0.0, -1.0, 1.0], [0.0, 1.0, 0.0, -1.0, 0.0, 1.0]];
        let (x, y) = (0.25, 0.125);
        for (by, m) in m.iter().enumerate() {
            let t = Turn::new(by as u8, 1440.0, 3168.0);
            let (w, h) = t.size();
            let (px, py) = t.to_picture(x * 1440.0, y * 3168.0);
            assert!((px / w - (m[0] * x + m[1] * y + m[2])).abs() < 1e-9, "{by}");
            assert!((py / h - (m[3] * x + m[4] * y + m[5])).abs() < 1e-9, "{by}");
        }
    }
}
