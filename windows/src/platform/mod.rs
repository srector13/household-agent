//! Windows integration: tray icon, global hotkey, toasts, Start with Windows, DPAPI, Mica, theme.
//! Everything here is cfg(windows); other platforms get no-op stand-ins so tests build on Linux.
#![cfg_attr(not(windows), allow(dead_code))]

/// Something the tray, the hotkey or a toast asks the app to do.
#[derive(Debug, Clone, PartialEq)]
pub enum Signal {
    /// Left click on the tray icon (physical screen coords of the click).
    TrayClick { x: i32, y: i32 },
    OpenApp,
    Capture,
    Quit,
    Hotkey,
    /// A toast was clicked: `action` is "open" | "done" | "snooze", `entry` the timeline entry id
    /// (or "" for a feed notification, with `url`), `choice` the snooze selection.
    Toast { action: String, entry: String, url: String, choice: String },
}

/// A toast to show.
#[derive(Debug, Clone, PartialEq)]
pub struct Toast {
    pub tag: String,
    pub title: String,
    pub body: String,
    /// Some(entry id): a reminder toast with Done / Snooze / Open. None: an informational toast.
    pub entry: Option<String>,
    pub url: String,
}

/// Escapes text for toast XML.
pub fn xml_escape(s: &str) -> String {
    s.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;").replace('"', "&quot;").replace('\'', "&apos;")
}

/// "action=done&entry=item:abc" — escaped for an XML attribute.
pub fn toast_args(action: &str, entry: &str, url: &str) -> String {
    let enc = |v: &str| v.replace('%', "%25").replace('&', "%26").replace('=', "%3D");
    xml_escape(&format!("action={action}&entry={}&url={}", enc(entry), enc(url)))
}

/// Reads "action=…&entry=…&url=…" back.
pub fn parse_args(args: &str) -> (String, String, String) {
    let dec = |v: &str| v.replace("%3D", "=").replace("%26", "&").replace("%25", "%");
    let (mut a, mut e, mut u) = (String::new(), String::new(), String::new());
    for part in args.split('&') {
        if let Some((k, v)) = part.split_once('=') {
            match k {
                "action" => a = dec(v),
                "entry" => e = dec(v),
                "url" => u = dec(v),
                _ => {}
            }
        }
    }
    (a, e, u)
}

/// The toast's XML (ToastGeneric). Reminder toasts stay until dismissed and carry Done / Snooze / Open.
pub fn toast_xml(t: &Toast) -> String {
    let title = xml_escape(&t.title);
    let body = xml_escape(&t.body);
    match &t.entry {
        Some(entry) => format!(
            r#"<toast launch="{open}" scenario="reminder"><visual><binding template="ToastGeneric"><text>{title}</text><text>{body}</text></binding></visual><actions><input id="snooze" type="selection" defaultInput="1h"><selection id="1h" content="In 1 hour"/><selection id="tonight" content="This evening"/><selection id="tomorrow" content="Tomorrow morning"/></input><action content="Done" arguments="{done}" activationType="foreground"/><action content="Snooze" arguments="{snooze}" activationType="foreground"/><action content="Open" arguments="{open}" activationType="foreground"/></actions></toast>"#,
            open = toast_args("open", entry, &t.url),
            done = toast_args("done", entry, &t.url),
            snooze = toast_args("snooze", entry, &t.url),
        ),
        None => format!(
            r#"<toast launch="{open}"><visual><binding template="ToastGeneric"><text>{title}</text><text>{body}</text></binding></visual></toast>"#,
            open = toast_args("open", "", &t.url),
        ),
    }
}

#[cfg(windows)]
mod win;
#[cfg(windows)]
pub use win::*;

#[cfg(not(windows))]
mod other;
#[cfg(not(windows))]
pub use other::*;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn toast_args_round_trip() {
        let raw = toast_args("snooze", "item:a&b=c", "/review");
        assert!(!raw.contains("&entry") || raw.contains("&amp;"));
        let unescaped = raw.replace("&amp;", "&");
        assert_eq!(parse_args(&unescaped), ("snooze".into(), "item:a&b=c".into(), "/review".into()));
    }

    #[test]
    fn toast_xml_is_escaped_and_has_actions() {
        let t = Toast { tag: "x".into(), title: "Call <Joe> & Sarah".into(), body: "3:00 PM".into(), entry: Some("item:1".into()), url: "/".into() };
        let xml = toast_xml(&t);
        assert!(xml.contains("Call &lt;Joe&gt; &amp; Sarah"));
        assert!(xml.contains(r#"content="Done""#) && xml.contains(r#"content="Snooze""#) && xml.contains(r#"id="snooze""#));
        let info = toast_xml(&Toast { entry: None, ..t });
        assert!(!info.contains("<actions>"));
    }
}
