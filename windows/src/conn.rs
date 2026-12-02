//! Where the brain lives and how to sign in — the same `sb1:` connection code the iPhone app shows
//! (Settings → Notifications & Connection → Copy connection code), or a bare address.

use base64::Engine;
use serde::{Deserialize, Serialize};

pub const PREFIX: &str = "sb1:";

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ServerConfig {
    /// "http://brain:8080" — no trailing slash.
    pub base_url: String,
    /// The dashboard password, if the brain has one.
    #[serde(default)]
    pub password: Option<String>,
}

impl ServerConfig {
    /// Accepts "brain:8080", "100.64.0.1:8080", "https://brain.tail1234.ts.net" … (like the iOS `ServerConfig.parse`).
    pub fn parse(text: &str, password: Option<String>) -> Option<ServerConfig> {
        let mut s = text.trim().to_string();
        if s.is_empty() {
            return None;
        }
        if !s.contains("://") {
            s = format!("http://{s}");
        }
        while s.ends_with('/') {
            s.pop();
        }
        let (scheme, rest) = s.split_once("://")?;
        if scheme != "http" && scheme != "https" {
            return None;
        }
        let host = rest.split(['/', '?', '#']).next().unwrap_or("");
        let host_only = host.rsplit('@').next().unwrap_or("");
        let host_name = host_only.split(':').next().unwrap_or("");
        if host_name.is_empty() || host_name.contains(' ') {
            return None;
        }
        let password = password.filter(|p| !p.is_empty());
        Some(ServerConfig { base_url: s, password })
    }

    /// The code to paste into another device (same shape the iPhone makes).
    #[cfg_attr(not(test), allow(dead_code))]
    pub fn code(&self) -> String {
        let mut obj = serde_json::Map::new();
        if let Some(p) = &self.password {
            obj.insert("p".into(), serde_json::Value::String(p.clone()));
        }
        obj.insert("u".into(), serde_json::Value::String(self.base_url.clone()));
        let json = serde_json::to_vec(&serde_json::Value::Object(obj)).unwrap_or_default();
        format!("{PREFIX}{}", base64::engine::general_purpose::STANDARD.encode(json))
    }

    /// Host part for display ("192.168.1.20:8080").
    pub fn host(&self) -> String {
        self.base_url.split_once("://").map(|(_, r)| r.to_string()).unwrap_or_else(|| self.base_url.clone())
    }
}

/// Reads a pasted connection code (`sb1:` + base64 JSON `{"u": url, "p": password}`) or a bare address.
pub fn parse_code(code: &str) -> Option<ServerConfig> {
    let s = code.trim();
    if s.is_empty() {
        return None;
    }
    if let Some(rest) = s.strip_prefix(PREFIX) {
        let rest: String = rest.chars().filter(|c| !c.is_whitespace()).collect();
        let data = base64::engine::general_purpose::STANDARD
            .decode(rest.as_bytes())
            .or_else(|_| base64::engine::general_purpose::STANDARD_NO_PAD.decode(rest.trim_end_matches('=').as_bytes()))
            .or_else(|_| base64::engine::general_purpose::URL_SAFE_NO_PAD.decode(rest.trim_end_matches('=').as_bytes()))
            .ok()?;
        let obj: serde_json::Value = serde_json::from_slice(&data).ok()?;
        let u = obj.get("u")?.as_str()?;
        let p = obj.get("p").and_then(|p| p.as_str()).map(str::to_string);
        return ServerConfig::parse(u, p);
    }
    ServerConfig::parse(s, None)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bare_addresses() {
        let c = parse_code("brain:8080").unwrap();
        assert_eq!(c.base_url, "http://brain:8080");
        assert_eq!(c.password, None);
        assert_eq!(parse_code("https://brain.tail1234.ts.net/").unwrap().base_url, "https://brain.tail1234.ts.net");
        assert_eq!(parse_code("  100.64.0.1:8080  ").unwrap().host(), "100.64.0.1:8080");
        assert!(parse_code("").is_none());
        assert!(parse_code("ftp://brain").is_none());
        assert!(parse_code("http://").is_none());
    }

    #[test]
    fn sb1_round_trip() {
        let c = ServerConfig { base_url: "http://192.168.1.20:8000".into(), password: Some("hunter2".into()) };
        let code = c.code();
        assert!(code.starts_with("sb1:"));
        assert_eq!(parse_code(&code), Some(c));
    }

    #[test]
    fn sb1_from_the_iphone() {
        // What the iOS app makes: JSONSerialization with sorted keys, standard base64.
        let json = r#"{"p":"pw","u":"http://brain:8080"}"#;
        let code = format!("sb1:{}", base64::engine::general_purpose::STANDARD.encode(json));
        let c = parse_code(&code).unwrap();
        assert_eq!(c.base_url, "http://brain:8080");
        assert_eq!(c.password.as_deref(), Some("pw"));
        // pasted with a line break in the middle, and without a password
        let json = r#"{"u":"brain.local:8080"}"#;
        let enc = base64::engine::general_purpose::STANDARD.encode(json);
        let (a, b) = enc.split_at(6);
        let c = parse_code(&format!("sb1:{a}\n{b}")).unwrap();
        assert_eq!(c.base_url, "http://brain.local:8080");
        assert_eq!(c.password, None);
    }

    #[test]
    fn bad_codes() {
        assert!(parse_code("sb1:not base64!!").is_none());
        let enc = base64::engine::general_purpose::STANDARD.encode(r#"{"x":1}"#);
        assert!(parse_code(&format!("sb1:{enc}")).is_none());
    }
}
