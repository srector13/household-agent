//! The Windows side: tray icon (tray-icon/muda), Win+Shift+Space (global-hotkey), WinRT toasts with
//! Done / Snooze / Open, Start with Windows (HKCU Run key), DPAPI for the password, Mica, dark mode.

use std::sync::mpsc::{Receiver, Sender, channel};
use std::sync::{Arc, Mutex};

use global_hotkey::hotkey::{Code, HotKey, Modifiers};
use global_hotkey::{GlobalHotKeyEvent, GlobalHotKeyManager, HotKeyState};
use tray_icon::menu::{Menu, MenuEvent, MenuItem, PredefinedMenuItem};
use tray_icon::{MouseButton, MouseButtonState, TrayIcon, TrayIconBuilder, TrayIconEvent};
use windows::Data::Xml::Dom::XmlDocument;
use windows::Foundation::{IReference, TypedEventHandler};
use windows::UI::Notifications::{ToastActivatedEventArgs, ToastNotification, ToastNotificationManager, ToastNotifier};
use windows::core::{HSTRING, IInspectable, Interface, PCWSTR};
use winreg::RegKey;
use winreg::enums::HKEY_CURRENT_USER;

use super::{Signal, Toast, parse_args, toast_xml};

pub const AUMID: &str = "SecondBrain.Windows";
const RUN_KEY: &str = r"Software\Microsoft\Windows\CurrentVersion\Run";
const RUN_NAME: &str = "Second Brain";

pub struct Platform {
    _tray: Option<TrayIcon>,
    _hotkeys: Option<GlobalHotKeyManager>,
    hotkey_id: Option<u32>,
    hotkey_label: String,
    open_id: String,
    capture_id: String,
    quit_id: String,
    notifier: Option<ToastNotifier>,
    toast_rx: Receiver<Signal>,
    toast_tx: Sender<Signal>,
    /// Keep shown toasts alive so their Activated handlers keep firing.
    live: Arc<Mutex<Vec<ToastNotification>>>,
}

impl Platform {
    pub fn init() -> Platform {
        // Toasts: an AppUserModelID registered for this user, so Windows shows our name and icon.
        register_aumid();
        unsafe {
            let _ = windows::Win32::UI::Shell::SetCurrentProcessExplicitAppUserModelID(&HSTRING::from(AUMID));
        }
        let notifier = ToastNotificationManager::CreateToastNotifierWithId(&HSTRING::from(AUMID)).ok();

        // Tray icon with Open / Capture / Quit on right-click; left-click opens the Today flyout.
        let menu = Menu::new();
        let open = MenuItem::new("Open Second Brain", true, None);
        let capture = MenuItem::new("Capture…\tWin+Shift+Space", true, None);
        let quit = MenuItem::new("Quit", true, None);
        let _ = menu.append(&open);
        let _ = menu.append(&capture);
        let _ = menu.append(&PredefinedMenuItem::separator());
        let _ = menu.append(&quit);
        let icon = tray_icon::Icon::from_resource(1, Some((32, 32))).ok();
        let mut builder = TrayIconBuilder::new()
            .with_tooltip("Second Brain")
            .with_menu(Box::new(menu))
            .with_menu_on_left_click(false);
        if let Some(icon) = icon {
            builder = builder.with_icon(icon);
        }
        let tray = builder.build().ok();

        // Win+Shift+Space; if Windows keeps that one (it switches keyboard layouts on some PCs), Ctrl+Alt+Space.
        let mut hotkey_id = None;
        let mut hotkey_label = String::new();
        let hotkeys = GlobalHotKeyManager::new().ok();
        if let Some(m) = &hotkeys {
            for (mods, label) in [(Modifiers::META | Modifiers::SHIFT, "Win+Shift+Space"), (Modifiers::CONTROL | Modifiers::ALT, "Ctrl+Alt+Space")] {
                let hk = HotKey::new(Some(mods), Code::Space);
                if m.register(hk).is_ok() {
                    hotkey_id = Some(hk.id());
                    hotkey_label = label.to_string();
                    break;
                }
            }
        }

        let (toast_tx, toast_rx) = channel();
        Platform {
            _tray: tray,
            _hotkeys: hotkeys,
            hotkey_id,
            hotkey_label,
            open_id: open.id().0.clone(),
            capture_id: capture.id().0.clone(),
            quit_id: quit.id().0.clone(),
            notifier,
            toast_rx,
            toast_tx,
            live: Arc::new(Mutex::new(Vec::new())),
        }
    }

    /// Drains tray, menu, hotkey and toast events (call from a UI-thread timer).
    pub fn poll(&self) -> Vec<Signal> {
        let mut out = vec![];
        while let Ok(ev) = TrayIconEvent::receiver().try_recv() {
            match ev {
                TrayIconEvent::Click { button: MouseButton::Left, button_state: MouseButtonState::Up, position, .. } => {
                    out.push(Signal::TrayClick { x: position.x as i32, y: position.y as i32 });
                }
                TrayIconEvent::DoubleClick { button: MouseButton::Left, .. } => out.push(Signal::OpenApp),
                _ => {}
            }
        }
        while let Ok(ev) = MenuEvent::receiver().try_recv() {
            let id = ev.id.0;
            if id == self.open_id {
                out.push(Signal::OpenApp);
            } else if id == self.capture_id {
                out.push(Signal::Capture);
            } else if id == self.quit_id {
                out.push(Signal::Quit);
            }
        }
        while let Ok(ev) = GlobalHotKeyEvent::receiver().try_recv() {
            if Some(ev.id()) == self.hotkey_id && ev.state == HotKeyState::Pressed {
                out.push(Signal::Hotkey);
            }
        }
        while let Ok(s) = self.toast_rx.try_recv() {
            out.push(s);
        }
        out
    }

    pub fn set_tooltip(&self, text: &str) {
        if let Some(t) = &self._tray {
            let _ = t.set_tooltip(Some(text));
        }
    }

    pub fn hotkey_label(&self) -> String {
        self.hotkey_label.clone()
    }

    pub fn toast(&self, t: &Toast) {
        let Some(notifier) = &self.notifier else { return };
        let shown = (|| -> windows::core::Result<ToastNotification> {
            let doc = XmlDocument::new()?;
            doc.LoadXml(&HSTRING::from(toast_xml(t)))?;
            let toast = ToastNotification::CreateToastNotification(&doc)?;
            let tag: String = t.tag.chars().filter(|c| c.is_ascii_alphanumeric()).take(60).collect();
            if !tag.is_empty() {
                toast.SetTag(&HSTRING::from(tag))?;
                toast.SetGroup(&HSTRING::from("SecondBrain"))?;
            }
            let tx = Mutex::new(self.toast_tx.clone());
            toast.Activated(&TypedEventHandler::<ToastNotification, IInspectable>::new(move |_, args| {
                let Ok(args) = args.ok() else { return Ok(()) };
                let Ok(args) = args.cast::<ToastActivatedEventArgs>() else { return Ok(()) };
                let raw = args.Arguments().map(|h| h.to_string_lossy()).unwrap_or_default();
                let (action, entry, url) = parse_args(&raw);
                let choice = args
                    .UserInput()
                    .ok()
                    .and_then(|set| set.Lookup(&HSTRING::from("snooze")).ok())
                    .and_then(|v| v.cast::<IReference<HSTRING>>().ok())
                    .and_then(|r| r.Value().ok())
                    .map(|h| h.to_string_lossy())
                    .unwrap_or_else(|| "1h".into());
                if let Ok(tx) = tx.lock() {
                    let _ = tx.send(Signal::Toast { action, entry, url, choice });
                }
                Ok(())
            }))?;
            notifier.Show(&toast)?;
            Ok(toast)
        })();
        if let Ok(toast) = shown
            && let Ok(mut live) = self.live.lock() {
                live.push(toast);
                let n = live.len();
                if n > 40 {
                    live.drain(0..n - 40);
                }
            }
    }
}

fn register_aumid() {
    let hk = RegKey::predef(HKEY_CURRENT_USER);
    if let Ok((key, _)) = hk.create_subkey(format!(r"Software\Classes\AppUserModelId\{AUMID}")) {
        let _ = key.set_value("DisplayName", &"Second Brain");
        if let Some(dir) = crate::store::cache_dir() {
            let _ = std::fs::create_dir_all(&dir);
            let icon = dir.join("toast-icon.png");
            if std::fs::write(&icon, include_bytes!("../../assets/logo.png")).is_ok() {
                let _ = key.set_value("IconUri", &icon.to_string_lossy().to_string());
            }
        }
    }
}

/// Opens a web link (http/https only — the caller checks) in the default browser.
pub fn open_web(url: &str) -> anyhow::Result<()> {
    std::process::Command::new("rundll32.exe").args(["url.dll,FileProtocolHandler", url]).spawn()?;
    Ok(())
}

/// Start with Windows: a per-user Run entry that starts the app in the tray.
pub fn set_autostart(on: bool) -> anyhow::Result<()> {
    let hk = RegKey::predef(HKEY_CURRENT_USER);
    let (key, _) = hk.create_subkey(RUN_KEY)?;
    if on {
        let exe = std::env::current_exe()?;
        key.set_value(RUN_NAME, &format!("\"{}\" --tray", exe.display()))?;
    } else {
        let _ = key.delete_value(RUN_NAME);
    }
    Ok(())
}

/// Segoe Fluent Icons ships with Windows 11 (build 22000+); Windows 10 has Segoe MDL2 Assets, which uses
/// the same code points for the icons this app draws.
pub fn icon_font() -> &'static str {
    let build = RegKey::predef(winreg::enums::HKEY_LOCAL_MACHINE)
        .open_subkey(r"SOFTWARE\Microsoft\Windows NT\CurrentVersion")
        .and_then(|k| k.get_value::<String, _>("CurrentBuildNumber"))
        .ok()
        .and_then(|b| b.trim().parse::<u32>().ok())
        .unwrap_or(22000);
    if build >= 22000 { "Segoe Fluent Icons" } else { "Segoe MDL2 Assets" }
}

/// Windows' app mode: AppsUseLightTheme = 0 means dark.
pub fn system_dark() -> bool {
    RegKey::predef(HKEY_CURRENT_USER)
        .open_subkey(r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize")
        .and_then(|k| k.get_value::<u32, _>("AppsUseLightTheme"))
        .map(|v| v == 0)
        .unwrap_or(false)
}

pub fn apply_mica(window: &slint::Window, dark: bool) -> bool {
    window_vibrancy::apply_mica(window.window_handle(), Some(dark)).is_ok()
}

/// The primary screen's work area (left, top, right, bottom) in physical pixels (excludes the taskbar).
pub fn work_area() -> Option<(i32, i32, i32, i32)> {
    use windows::Win32::Foundation::RECT;
    use windows::Win32::UI::WindowsAndMessaging::{SPI_GETWORKAREA, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS, SystemParametersInfoW};
    let mut r = RECT::default();
    unsafe {
        SystemParametersInfoW(SPI_GETWORKAREA, 0, Some(&mut r as *mut RECT as *mut core::ffi::c_void), SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0))
            .ok()?;
    }
    Some((r.left, r.top, r.right, r.bottom))
}

/// True if this is the only running copy (a second launch just exits; the first is in the tray).
pub fn single_instance() -> bool {
    use windows::Win32::Foundation::{ERROR_ALREADY_EXISTS, GetLastError};
    use windows::Win32::System::Threading::CreateMutexW;
    let name: Vec<u16> = "Local\\SecondBrain.Windows.Instance\0".encode_utf16().collect();
    unsafe {
        match CreateMutexW(None, true, PCWSTR(name.as_ptr())) {
            // The handle is never closed, so the mutex lives as long as the process.
            Ok(_handle) => GetLastError() != ERROR_ALREADY_EXISTS,
            Err(_) => true,
        }
    }
}

/// Encrypts for this Windows user (DPAPI).
pub fn dpapi_protect(data: &[u8]) -> Option<Vec<u8>> {
    use windows::Win32::Security::Cryptography::{CRYPT_INTEGER_BLOB, CryptProtectData};
    let input = CRYPT_INTEGER_BLOB { cbData: data.len() as u32, pbData: data.as_ptr() as *mut u8 };
    let mut out = CRYPT_INTEGER_BLOB::default();
    unsafe {
        CryptProtectData(&input, PCWSTR::null(), None, None, None, 0, &mut out).ok()?;
        Some(take_blob(out))
    }
}

pub fn dpapi_unprotect(data: &[u8]) -> Option<Vec<u8>> {
    use windows::Win32::Security::Cryptography::{CRYPT_INTEGER_BLOB, CryptUnprotectData};
    let input = CRYPT_INTEGER_BLOB { cbData: data.len() as u32, pbData: data.as_ptr() as *mut u8 };
    let mut out = CRYPT_INTEGER_BLOB::default();
    unsafe {
        CryptUnprotectData(&input, None, None, None, None, 0, &mut out).ok()?;
        Some(take_blob(out))
    }
}

unsafe fn take_blob(b: windows::Win32::Security::Cryptography::CRYPT_INTEGER_BLOB) -> Vec<u8> {
    use windows::Win32::Foundation::{HLOCAL, LocalFree};
    let v = unsafe { std::slice::from_raw_parts(b.pbData, b.cbData as usize) }.to_vec();
    unsafe {
        let _ = LocalFree(Some(HLOCAL(b.pbData as *mut core::ffi::c_void)));
    }
    v
}
