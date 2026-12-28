//! Settings and the offline copy, under %APPDATA%\Second Brain (config) and %LOCALAPPDATA% (cache).
//! The brain password is kept encrypted for this Windows user (DPAPI); elsewhere (tests) it's plain.

use std::path::PathBuf;

use serde::{Deserialize, Serialize};

use crate::conn::ServerConfig;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    pub base_url: Option<String>,
    /// DPAPI-protected (base64) on Windows; plain elsewhere.
    pub password_protected: Option<String>,
    pub notifications: bool,
    pub start_with_windows: bool,
    /// "system" | "light" | "dark"
    pub theme: String,
    /// Windows 11 Mica behind the window (off by default: a plain Mica-colored background).
    pub mica: bool,
    /// The last notification-feed id already handled; None = never polled (first run shows nothing old).
    pub last_notification_id: Option<i64>,
    /// Plan today: the day `plan_left` is for, and the cards you left alone that day (not offered again).
    pub plan_left_day: String,
    pub plan_left: Vec<String>,
    /// Lists: how each list is grouped, where it's not the usual way ("mine:Household" → "person").
    pub group_by: std::collections::HashMap<String, String>,
}

impl Default for Settings {
    fn default() -> Self {
        Settings {
            base_url: None,
            password_protected: None,
            notifications: true,
            start_with_windows: true,
            theme: "system".into(),
            mica: false,
            last_notification_id: None,
            plan_left_day: String::new(),
            plan_left: Vec::new(),
            group_by: Default::default(),
        }
    }
}

impl Settings {
    /// Cards left alone in Plan today on `day` (another day's list doesn't count).
    pub fn left_on(&self, day: &str) -> &[String] {
        if self.plan_left_day == day { &self.plan_left } else { &[] }
    }

    /// "Leave it": no change to the to-do, and it isn't offered again today.
    pub fn leave(&mut self, day: &str, id: &str) {
        if self.plan_left_day != day {
            self.plan_left_day = day.to_string();
            self.plan_left.clear();
        }
        if !self.plan_left.iter().any(|x| x == id) {
            self.plan_left.push(id.to_string());
        }
    }

    pub fn server(&self) -> Option<ServerConfig> {
        let url = self.base_url.as_ref()?;
        let pw = self.password_protected.as_deref().and_then(unprotect);
        ServerConfig::parse(url, pw)
    }

    pub fn set_server(&mut self, cfg: Option<&ServerConfig>) {
        self.base_url = cfg.map(|c| c.base_url.clone());
        self.password_protected = cfg.and_then(|c| c.password.as_deref()).and_then(protect);
        self.last_notification_id = None;
    }
}

fn dirs() -> Option<directories::ProjectDirs> {
    directories::ProjectDirs::from("", "", "Second Brain")
}

fn config_path() -> Option<PathBuf> {
    std::env::var_os("SECOND_BRAIN_CONFIG")
        .map(PathBuf::from)
        .or_else(|| dirs().map(|d| d.config_dir().join("settings.json")))
}

pub fn cache_dir() -> Option<PathBuf> {
    dirs().map(|d| d.cache_dir().to_path_buf())
}

pub fn load() -> Settings {
    config_path()
        .and_then(|p| std::fs::read_to_string(p).ok())
        .and_then(|t| serde_json::from_str(&t).ok())
        .unwrap_or_default()
}

pub fn save(s: &Settings) {
    if let Some(p) = config_path() {
        if let Some(dir) = p.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        if let Ok(t) = serde_json::to_string_pretty(s) {
            let tmp = p.with_extension("json.tmp");
            if std::fs::write(&tmp, t).is_ok() {
                let _ = std::fs::rename(&tmp, &p);
            }
        }
    }
}

/// Offline copy: the last good JSON for a screen ("timeline-2026-12-02", "people", "lists").
pub fn cache_put(name: &str, json: &str) {
    if let Some(d) = cache_dir() {
        let _ = std::fs::create_dir_all(&d);
        let _ = std::fs::write(d.join(format!("{}.json", safe(name))), json);
    }
}

/// The saved JSON and when it was saved.
pub fn cache_get(name: &str) -> Option<(String, std::time::SystemTime)> {
    let p = cache_dir()?.join(format!("{}.json", safe(name)));
    let t = std::fs::read_to_string(&p).ok()?;
    let at = std::fs::metadata(&p).and_then(|m| m.modified()).unwrap_or(std::time::SystemTime::now());
    Some((t, at))
}

fn safe(name: &str) -> String {
    name.chars().map(|c| if c.is_ascii_alphanumeric() || c == '-' || c == '_' { c } else { '_' }).collect()
}

// ---- password protection ------------------------------------------------------------------------

#[cfg(windows)]
fn protect(plain: &str) -> Option<String> {
    use base64::Engine;
    crate::platform::dpapi_protect(plain.as_bytes()).map(|b| format!("dpapi:{}", base64::engine::general_purpose::STANDARD.encode(b)))
}

#[cfg(windows)]
fn unprotect(stored: &str) -> Option<String> {
    use base64::Engine;
    if let Some(rest) = stored.strip_prefix("dpapi:") {
        let data = base64::engine::general_purpose::STANDARD.decode(rest).ok()?;
        return crate::platform::dpapi_unprotect(&data).and_then(|b| String::from_utf8(b).ok());
    }
    Some(stored.to_string())
}

#[cfg(not(windows))]
fn protect(plain: &str) -> Option<String> {
    Some(plain.to_string())
}

#[cfg(not(windows))]
fn unprotect(stored: &str) -> Option<String> {
    Some(stored.to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn server_round_trip_and_defaults() {
        let mut s = Settings::default();
        assert!(s.notifications && s.start_with_windows && !s.mica);
        assert_eq!(s.server(), None);
        let cfg = ServerConfig { base_url: "http://brain:8080".into(), password: Some("pw".into()) };
        s.last_notification_id = Some(9);
        s.set_server(Some(&cfg));
        assert_eq!(s.server(), Some(cfg));
        assert_eq!(s.last_notification_id, None, "a new brain starts the feed fresh");
        let back: Settings = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
        assert_eq!(back, s);
        let old: Settings = serde_json::from_str(r#"{"base_url":"http://x:1","theme":null}"#).unwrap_or_default();
        let _ = old;
    }

    #[test]
    fn leave_it_is_remembered_for_today_only() {
        let mut s = Settings::default();
        assert!(s.left_on("2026-12-07").is_empty());
        s.leave("2026-12-07", "item:a");
        s.leave("2026-12-07", "item:a");   // twice: once
        s.leave("2026-12-07", "apple:b");
        assert_eq!(s.left_on("2026-12-07"), ["item:a".to_string(), "apple:b".to_string()]);
        assert!(s.left_on("2026-12-08").is_empty(), "a new day offers them again");
        let back: Settings = serde_json::from_str(&serde_json::to_string(&s).unwrap()).unwrap();
        assert_eq!(back.left_on("2026-12-07").len(), 2, "kept across a restart");
        s.leave("2026-12-08", "item:c");
        assert_eq!(s.left_on("2026-12-08"), ["item:c".to_string()]);
        assert!(s.left_on("2026-12-07").is_empty(), "yesterday's list is dropped");
        let older: Settings = serde_json::from_str(r#"{"base_url":"http://x:1"}"#).unwrap();
        assert!(older.plan_left.is_empty(), "settings saved before this still load");
    }
}
