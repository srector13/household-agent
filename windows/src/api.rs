//! Talks to the brain's HTTP API — the same endpoints and bodies as ios/SecondBrainKit/BrainAPI.swift.

use std::time::Duration;

use anyhow::{Result, anyhow};
use base64::Engine;
use reqwest::{Client, Method, StatusCode};
use serde::de::DeserializeOwned;
use serde_json::{Value, json};

use crate::conn::ServerConfig;
use crate::models::*;

#[derive(Clone)]
pub struct Api {
    cfg: ServerConfig,
    http: Client,
}

/// Encodes one path segment (event ids contain ":" and maybe "/").
pub fn seg(s: &str) -> String {
    let mut out = String::new();
    for b in s.bytes() {
        let c = b as char;
        if c.is_ascii_alphanumeric() || "-._~:@!$&'()*+,;=".contains(c) {
            out.push(c);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

fn query(pairs: &[(&str, Option<&str>)]) -> String {
    let mut parts: Vec<String> = pairs
        .iter()
        .filter_map(|(k, v)| v.map(|v| format!("{k}={}", seg(v).replace('&', "%26").replace('=', "%3D").replace('+', "%2B"))))
        .collect();
    parts.sort();
    if parts.is_empty() { String::new() } else { format!("?{}", parts.join("&")) }
}

impl Api {
    pub fn new(cfg: ServerConfig) -> Self {
        let http = Client::builder()
            .timeout(Duration::from_secs(20))
            .connect_timeout(Duration::from_secs(8))
            .user_agent(concat!("SecondBrain-Windows/", env!("CARGO_PKG_VERSION")))
            .build()
            .unwrap_or_default();
        Api { cfg, http }
    }

    pub fn config(&self) -> &ServerConfig {
        &self.cfg
    }

    fn url(&self, path: &str) -> String {
        format!("{}{}", self.cfg.base_url.trim_end_matches('/'), path)
    }

    async fn call(&self, method: Method, path: &str, body: Option<Value>) -> Result<Vec<u8>> {
        let mut req = self
            .http
            .request(method.clone(), self.url(path))
            .header("X-Requested-With", "fetch")
            .header("Accept", "application/json");
        if let Some(pw) = &self.cfg.password {
            let token = base64::engine::general_purpose::STANDARD.encode(format!("app:{pw}"));
            req = req.header("Authorization", format!("Basic {token}"));
        }
        if method != Method::GET {
            req = req.json(&body.unwrap_or_else(|| json!({})));
        }
        let resp = req.send().await.map_err(|e| anyhow!(describe(&e)))?;
        let status = resp.status();
        let bytes = resp.bytes().await.map_err(|e| anyhow!(describe(&e)))?.to_vec();
        if status == StatusCode::UNAUTHORIZED {
            return Err(anyhow!("Wrong password for this brain."));
        }
        let obj: Option<Value> = serde_json::from_slice(&bytes).ok();
        if !status.is_success() {
            return Err(anyhow!(message(obj.as_ref()).unwrap_or_else(|| format!("The brain said {}.", status.as_u16()))));
        }
        // Action endpoints answer 200 with {"ok": false, "error": …} in a few places.
        if let Some(Value::Object(o)) = &obj
            && o.get("ok") == Some(&Value::Bool(false)) {
                return Err(anyhow!(o.get("error").and_then(|e| e.as_str()).unwrap_or("That didn't work.").to_string()));
            }
        Ok(bytes)
    }

    async fn get<T: DeserializeOwned>(&self, path: &str) -> Result<T> {
        let b = self.call(Method::GET, path, None).await?;
        decode(&b)
    }

    async fn send<T: DeserializeOwned>(&self, method: Method, path: &str, body: Value) -> Result<T> {
        let b = self.call(method, path, Some(body)).await?;
        decode(&b)
    }

    async fn post(&self, path: &str, body: Value) -> Result<ActionReply> {
        self.send(Method::POST, path, body).await
    }

    /// Raw JSON text of a GET, for the offline copy.
    pub async fn get_raw(&self, path: &str) -> Result<String> {
        let b = self.call(Method::GET, path, None).await?;
        Ok(String::from_utf8_lossy(&b).into_owned())
    }

    // ---- screens ------------------------------------------------------------------------------
    pub async fn info(&self) -> Result<Info> {
        self.get("/api/v1/info").await
    }
    pub fn timeline_path(day: Option<&str>) -> String {
        format!("/api/v1/timeline{}", query(&[("day", day)]))
    }
    #[allow(dead_code)] // the pre-0.24 Lists; Lists v2 uses /lists
    pub fn items_path(tab: &str) -> String {
        format!("/api/v1/items{}", query(&[("tab", Some(tab))]))
    }
    #[allow(dead_code)] // the old list-style plan; Plan today uses /plan (cards) now
    pub async fn today_plan(&self) -> Result<TodayPlan> {
        self.get("/api/v1/today").await
    }
    /// Plan my day as cards (brain 0.23+).
    pub async fn plan(&self) -> Result<PlanCards> {
        self.get("/api/v1/plan").await
    }
    pub async fn notifications(&self, after: i64) -> Result<NotificationFeed> {
        self.get(&format!("/api/v1/notifications?after={after}")).await
    }
    pub async fn item(&self, id: &str) -> Result<Item> {
        // GET /api/v1/items/{id} answers {"item": …}
        let v: Value = self.get(&format!("/api/v1/items/{}", seg(id))).await?;
        item_from(v)
    }

    // ---- nightly learning: keep / ignore one thing at a time ---------------------------------
    pub async fn learning(&self) -> Result<Learning> {
        self.get("/api/v1/learning").await
    }
    pub async fn learned_action(&self, id: &str, keep: bool) -> Result<Learning> {
        self.send(Method::POST, &format!("/api/v1/learning/pending/{}", seg(id)), json!({"action": if keep { "keep" } else { "ignore" }}))
            .await
    }

    // ---- removing people (and undo) ---------------------------------------------------------
    pub async fn remove_person(&self, key: &str) -> Result<RemoveReply> {
        self.send(Method::DELETE, &format!("/api/v1/people/{}", seg(key)), json!({})).await
    }
    /// Messages the model couldn't read in the last 14 days (brain ≥ 0.30).
    pub async fn failed_reads(&self) -> Result<FailedReads> {
        self.get("/api/v1/activity/failed").await
    }
    pub async fn retry_failed(&self) -> Result<RetryReply> {
        self.send(Method::POST, "/api/v1/activity/retry-failed", json!({})).await
    }
    pub async fn removed_people(&self) -> Result<RemovedList> {
        self.get("/api/v1/people/removed").await
    }
    pub async fn restore_person(&self, label: &str) -> Result<()> {
        let _: Value = self.send(Method::POST, "/api/v1/people/restore", json!({"label": label})).await?;
        Ok(())
    }

    // ---- actions (same endpoints as the iPhone) -----------------------------------------------
    pub async fn capture(&self, text: &str) -> Result<ActionReply> {
        self.post("/api/capture", json!({"text": text})).await
    }
    pub async fn set_done(&self, item_id: &str, done: bool) -> Result<ActionReply> {
        self.post(&format!("/api/items/{}/done", seg(item_id)), json!({"done": done})).await
    }
    pub async fn apple_done(&self, apple_id: &str, done: bool) -> Result<ActionReply> {
        self.post(&format!("/api/v1/apple/{}/done", seg(apple_id)), json!({"done": done})).await
    }
    pub async fn snooze_options(&self, item_id: &str) -> Result<SnoozeOptions> {
        self.get(&format!("/api/items/{}/snooze-options", seg(item_id))).await
    }
    pub async fn snooze(&self, item_id: &str, key: &str) -> Result<ActionReply> {
        self.post(&format!("/api/items/{}/snooze", seg(item_id)), json!({"key": key})).await
    }
    /// Reminders: `due` YYYY-MM-DD + optional `due_time` HH:MM; None due removes the date.
    pub async fn reschedule(&self, item_id: &str, due: Option<&str>, due_time: Option<&str>) -> Result<ActionReply> {
        self.post(&format!("/api/items/{}/reschedule", seg(item_id)), json!({"due": due, "due_time": due_time, "start": null}))
            .await
    }
    /// Events: `start` local ISO "YYYY-MM-DDTHH:MM".
    pub async fn reschedule_event(&self, item_id: &str, start: &str) -> Result<ActionReply> {
        self.post(&format!("/api/items/{}/reschedule", seg(item_id)), json!({"due": null, "due_time": null, "start": start}))
            .await
    }
    /// `due` None takes the date off.
    pub async fn apple_move(&self, apple_id: &str, due: Option<&str>, due_time: Option<&str>) -> Result<ActionReply> {
        self.post(&format!("/api/v1/apple/{}/move", seg(apple_id)), json!({"due": due, "due_time": due_time})).await
    }
    pub async fn delete(&self, item_id: &str) -> Result<ActionReply> {
        self.post(&format!("/api/items/{}/delete", seg(item_id)), json!({})).await
    }
    /// Undo a delete.
    pub async fn restore(&self, item_id: &str) -> Result<ActionReply> {
        self.post(&format!("/api/items/{}/restore", seg(item_id)), json!({})).await
    }
    /// Where a to-do can go: Later today, This evening, Tomorrow, … (brain ≥ 0.32).
    pub async fn move_options(&self, due_time: Option<&str>) -> Result<MoveOptions> {
        self.get(&format!("/api/v1/move-options{}", query(&[("due_time", due_time)]))).await
    }
    /// A picture the brain serves ("/avatars/…"), as raw bytes.
    pub async fn picture(&self, path: &str) -> Result<Vec<u8>> {
        self.call(Method::GET, path, None).await
    }
    pub async fn breakdown(&self, item_id: &str) -> Result<()> {
        let _: Breakdown = self.breakdown_steps(item_id).await?;
        Ok(())
    }
    /// The same call, keeping the steps (Plan today shows them on the card).
    pub async fn breakdown_steps(&self, item_id: &str) -> Result<Breakdown> {
        self.send(Method::POST, &format!("/api/items/{}/breakdown", seg(item_id)), json!({})).await
    }
    /// Change title / person / notes (None = unchanged; `clear_person` unties it).
    pub async fn edit_item(&self, id: &str, title: Option<&str>, person: Option<&str>, clear_person: bool, notes: Option<&str>) -> Result<Item> {
        let mut o = serde_json::Map::new();
        if let Some(t) = title {
            o.insert("title".into(), json!(t));
        }
        if clear_person {
            o.insert("person".into(), Value::Null);
        } else if let Some(p) = person {
            o.insert("person".into(), json!(p));
        }
        if let Some(n) = notes {
            o.insert("notes".into(), json!(n));
        }
        let v: Value = self.send(Method::PATCH, &format!("/api/v1/items/{}", seg(id)), Value::Object(o)).await?;
        item_from(v)
    }
    pub async fn set_repeat(&self, id: &str, rule: Option<(&str, i64)>) -> Result<Item> {
        let r = rule.map(|(f, i)| json!({"freq": f, "interval": i})).unwrap_or(Value::Null);
        let v: Value = self.send(Method::PATCH, &format!("/api/v1/items/{}", seg(id)), json!({"repeat": r})).await?;
        item_from(v)
    }
    pub async fn step_toggle(&self, id: &str, index: i64) -> Result<Item> {
        let v: Value = self.send(Method::POST, &format!("/api/v1/items/{}/steps", seg(id)), json!({"toggle": index})).await?;
        item_from(v)
    }
    pub async fn step_add(&self, id: &str, text: &str) -> Result<Item> {
        let v: Value = self.send(Method::POST, &format!("/api/v1/items/{}/steps", seg(id)), json!({"add": text})).await?;
        item_from(v)
    }
    /// Add what's waiting for review, with the card's changes (new titles, who a saved thing is for).
    pub async fn approve(&self, event_id: &str, edits: &[ReviewEdit]) -> Result<ActionReply> {
        self.post("/api/v1/review/approve", json!({"event_id": event_id, "edits": edits_json(edits)})).await
    }
    /// approve | reject | undo | retry on a message.
    pub async fn event_action(&self, action: &str, event_id: &str) -> Result<ActionReply> {
        self.post(&format!("/actions/{action}/{}", seg(event_id)), json!({})).await
    }
    pub async fn ask(&self, question: &str) -> Result<AskAnswer> {
        self.send(Method::POST, "/api/v1/ask", json!({"question": question})).await
    }
    /// Ask about one person (brain 0.24): only their items, messages and profile.
    pub async fn ask_about(&self, question: &str, person_key: &str) -> Result<AskAnswer> {
        self.send(Method::POST, "/api/v1/ask", json!({"question": question, "person": person_key})).await
    }

    // ---- People v2 (brain 0.24) --------------------------------------------------------------
    /// Keep in touch every `days` (None = off).
    pub async fn set_cadence(&self, key: &str, days: Option<i64>) -> Result<()> {
        let _: Value = self.send(Method::PUT, &format!("/api/v1/people/{}/cadence", seg(key)), json!({"days": days})).await?;
        Ok(())
    }
    /// Make "Call/Text <name>" (due `due`, default today).
    pub async fn checkin(&self, key: &str, due: Option<&str>, due_time: Option<&str>, how: &str) -> Result<()> {
        let _: Value = self
            .send(Method::POST, &format!("/api/v1/people/{}/checkin", seg(key)), json!({"due": due, "due_time": due_time, "how": how}))
            .await?;
        Ok(())
    }
    /// Needs attention / a "Call Mom" card: `snooze` for `days` (default 1), `dismiss` (a keep-in-touch
    /// nudge waits one cycle; anything else is gone for good) or `clear` to bring it back. Brain 0.25.
    pub async fn nudge(&self, id: &str, action: &str, days: Option<u32>) -> Result<NudgeReply> {
        let mut body = json!({"id": id, "action": action});
        if let Some(d) = days {
            body["days"] = json!(d);
        }
        self.send(Method::POST, "/api/v1/people/attention", body).await
    }

    /// Pin to the top of People (eight at most) or unpin.
    pub async fn set_pinned(&self, key: &str, pinned: bool) -> Result<()> {
        let _: Value = self.send(Method::PUT, &format!("/api/v1/people/{}/pin", seg(key)), json!({"pinned": pinned})).await?;
        Ok(())
    }
    /// Renaming to someone who's already there merges the two.
    pub async fn rename_person(&self, key: &str, name: &str) -> Result<Value> {
        self.send(Method::POST, &format!("/api/v1/people/{}/rename", seg(key)), json!({"to": name})).await
    }
    /// Relationship, facts, gift_likes, dates …: only the fields in `fields` change.
    pub async fn set_profile(&self, key: &str, fields: Value) -> Result<()> {
        let _: Value = self.send(Method::PUT, &format!("/api/v1/people/{}/profile", seg(key)), fields).await?;
        Ok(())
    }
    pub async fn older_history(&self, key: &str, before: &str) -> Result<OlderHistory> {
        self.get(&format!("/api/v1/people/{}/timeline{}", seg(key), query(&[("before", Some(before)), ("limit", Some("40"))]))).await
    }

    // ---- Lists v2 (brain 0.24) ---------------------------------------------------------------
    pub fn smart_list_path(key: &str) -> String {
        format!("/api/v1/lists/smart/{}", seg(key))
    }
    pub fn my_list_path(name: &str) -> String {
        format!("/api/v1/lists/mine/{}", seg(name))
    }
    pub fn saved_path(key: &str) -> String {
        format!("/api/v1/lists/saved/{}", seg(key))
    }
    pub async fn set_list_hidden(&self, name: &str, hidden: bool) -> Result<()> {
        let _: Value = self.send(Method::PUT, &Self::my_list_path(name), json!({"hidden": hidden})).await?;
        Ok(())
    }
    /// Your choice for this list; it beats the guess from its name.
    pub async fn set_list_shopping(&self, name: &str, shopping: bool) -> Result<()> {
        let _: Value = self.send(Method::PUT, &Self::my_list_path(name), json!({"shopping": shopping})).await?;
        Ok(())
    }
    pub async fn set_list_order(&self, names: &[String]) -> Result<()> {
        let _: Value = self.send(Method::PUT, "/api/v1/lists/order", json!({"names": names})).await?;
        Ok(())
    }
    /// Add to one of your lists; `merged()` on the reply = it was already there and nothing was added.
    pub async fn list_add(&self, name: &str, title: &str, force: bool) -> Result<ListAddReply> {
        self.send(Method::POST, &format!("{}/items", Self::my_list_path(name)), json!({"title": title, "force": force})).await
    }
    pub async fn set_aisle(&self, name: &str, title: &str, aisle: &str) -> Result<()> {
        let _: Value = self.send(Method::POST, &format!("{}/aisle", Self::my_list_path(name)), json!({"title": title, "aisle": aisle})).await?;
        Ok(())
    }
    /// want | done | loved on a saved thing.
    pub async fn saved_status(&self, item_id: &str, status: &str) -> Result<()> {
        let _: Value = self.send(Method::POST, &format!("/api/v1/items/{}/saved_status", seg(item_id)), json!({"status": status})).await?;
        Ok(())
    }
    /// A link preview picture, as raw bytes (saved cards).
    pub async fn image_bytes(&self, url: &str) -> Result<Vec<u8>> {
        let resp = self.http.get(url).send().await.map_err(|e| anyhow!(describe(&e)))?;
        if !resp.status().is_success() {
            return Err(anyhow!("picture: {}", resp.status().as_u16()));
        }
        Ok(resp.bytes().await.map_err(|e| anyhow!(describe(&e)))?.to_vec())
    }

    pub async fn weather_suggestion(&self, id: &str, accept: bool) -> Result<()> {
        let _: Value = self
            .send(Method::POST, &format!("/api/v1/weather/suggestions/{}", seg(id)), json!({"action": if accept { "accept" } else { "dismiss" }}))
            .await?;
        Ok(())
    }
}

/// One proposal's changes on the review card.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct ReviewEdit {
    pub command_id: String,
    pub title: Option<String>,
    pub person: Option<String>,
}

/// `{command_id: {title?, person?}}` — empty changes are left out.
pub fn edits_json(edits: &[ReviewEdit]) -> Value {
    let mut e = serde_json::Map::new();
    for ed in edits {
        let mut o = serde_json::Map::new();
        if let Some(t) = ed.title.as_deref().map(str::trim).filter(|t| !t.is_empty()) {
            o.insert("title".into(), json!(t));
        }
        if let Some(p) = ed.person.as_deref().map(str::trim).filter(|p| !p.is_empty()) {
            o.insert("person".into(), json!(p));
        }
        if !o.is_empty() {
            e.insert(ed.command_id.clone(), Value::Object(o));
        }
    }
    Value::Object(e)
}

fn item_from(v: Value) -> Result<Item> {
    let inner = v.get("item").cloned().unwrap_or(v);
    Ok(serde_json::from_value(inner)?)
}

pub fn decode<T: DeserializeOwned>(b: &[u8]) -> Result<T> {
    serde_json::from_slice(b).map_err(|e| anyhow!("Unexpected reply from the brain ({e}). Is the brain up to date?"))
}

fn message(obj: Option<&Value>) -> Option<String> {
    let o = obj?.as_object()?;
    if let Some(e) = o.get("error").and_then(|e| e.as_str()) {
        return Some(e.to_string());
    }
    match o.get("detail") {
        Some(Value::String(s)) => Some(s.clone()),
        Some(Value::Array(a)) => a.first().and_then(|d| d.get("msg")).and_then(|m| m.as_str()).map(str::to_string),
        _ => None,
    }
}

fn describe(e: &reqwest::Error) -> String {
    if e.is_timeout() {
        "The brain didn't answer in time. Is Tailscale connected?".into()
    } else if e.is_connect() {
        "Can't reach the brain. Is Tailscale connected?".into()
    } else {
        e.to_string()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn path_segments_and_queries() {
        assert_eq!(seg("imessage:a1"), "imessage:a1");
        assert_eq!(seg("a/b c"), "a%2Fb%20c");
        assert_eq!(Api::timeline_path(None), "/api/v1/timeline");
        assert_eq!(Api::timeline_path(Some("2026-12-02")), "/api/v1/timeline?day=2026-12-02");
        assert_eq!(Api::items_path("todos"), "/api/v1/items?tab=todos");
        assert_eq!(Api::my_list_path("⏳ Waiting on"), "/api/v1/lists/mine/%E2%8F%B3%20Waiting%20on");
        assert_eq!(Api::my_list_path("Costco/Sam's"), "/api/v1/lists/mine/Costco%2FSam's");
        assert_eq!(Api::smart_list_path("today"), "/api/v1/lists/smart/today");
        assert_eq!(Api::saved_path("watch_read"), "/api/v1/lists/saved/watch_read");
    }

    #[test]
    fn error_messages() {
        assert_eq!(message(Some(&json!({"error": "nope"}))).as_deref(), Some("nope"));
        assert_eq!(message(Some(&json!({"detail": [{"msg": "bad day"}]}))).as_deref(), Some("bad day"));
        assert_eq!(message(Some(&json!({"x": 1}))), None);
    }

    #[test]
    fn item_envelope() {
        let it = item_from(json!({"item": {"id": "i1", "title": "T", "steps": null}})).unwrap();
        assert_eq!(it.id, "i1");
        let it = item_from(json!({"id": "i2", "title": "U"})).unwrap();
        assert_eq!(it.title, "U");
    }

    #[test]
    fn review_edits_leave_out_empty_changes() {
        let v = edits_json(&[
            ReviewEdit { command_id: "c1".into(), title: Some(" Lego set ".into()), person: None },
            ReviewEdit { command_id: "c2".into(), title: Some("  ".into()), person: Some("Nick".into()) },
            ReviewEdit { command_id: "c3".into(), title: None, person: None },
        ]);
        assert_eq!(v, json!({"c1": {"title": "Lego set"}, "c2": {"person": "Nick"}}));
    }
}
