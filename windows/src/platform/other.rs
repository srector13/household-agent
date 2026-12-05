//! Stand-ins so the app builds and its tests run off Windows. No tray, hotkey or toasts here.

use super::{Signal, Toast};

pub struct Platform;

impl Platform {
    pub fn init() -> Platform {
        Platform
    }
    pub fn poll(&self) -> Vec<Signal> {
        vec![]
    }
    pub fn set_tooltip(&self, _text: &str) {}
    pub fn toast(&self, t: &Toast) {
        eprintln!("[toast] {} — {}", t.title, t.body);
    }
    pub fn hotkey_label(&self) -> String {
        String::new()
    }
}

pub fn open_web(_url: &str) -> anyhow::Result<()> {
    Err(anyhow::anyhow!("opening links needs Windows"))
}

pub fn set_autostart(_on: bool) -> anyhow::Result<()> {
    Ok(())
}

pub fn icon_font() -> &'static str {
    "Segoe Fluent Icons"
}

pub fn system_dark() -> bool {
    false
}

pub fn apply_mica(_window: &slint::Window, _dark: bool) -> bool {
    false
}

/// The screen's work area (left, top, right, bottom) in physical pixels.
pub fn work_area() -> Option<(i32, i32, i32, i32)> {
    None
}

/// Another running copy already owns the tray: tell it to show itself and quit.
pub fn single_instance() -> bool {
    true
}
