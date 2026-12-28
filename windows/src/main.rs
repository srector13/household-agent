// Second Brain for Windows: your brain's Today, people and lists in a native window, a tray flyout,
// and a Win+Shift+Space capture box. It talks to the same brain (and the same /api/v1) as the iPhone.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

slint::include_modules!();

mod api;
mod app;
mod blocks;
mod conn;
mod feed;
mod lists;
mod models;
mod people;
mod photos;
mod platform;
mod present;
mod store;

fn main() {
    if !platform::single_instance() {
        // Already running: it lives in the tray (left-click it, or press Win+Shift+Space).
        return;
    }
    let args: Vec<String> = std::env::args().collect();
    if let Err(e) = app::start(app::Launch::from_args(&args)) {
        eprintln!("Second Brain couldn't start: {e:#}");
        std::process::exit(1);
    }
}
