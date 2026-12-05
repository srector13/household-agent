//! Shapes of the brain's /api/v1 responses — the same as ios/SecondBrainKit/Models.swift.
//! Lenient on purpose: every field has a default, `null` reads as the default, unknown fields are
//! ignored, so an older or newer brain never breaks the app.

use serde::{Deserialize, Deserializer, Serialize};

/// `null` or missing → `T::default()`.
fn nn<'de, D, T>(d: D) -> Result<T, D::Error>
where
    D: Deserializer<'de>,
    T: Deserialize<'de> + Default,
{
    Ok(Option::<T>::deserialize(d)?.unwrap_or_default())
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Profile {
    pub name: Option<String>,
    pub photo: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct LearnedBadge {
    #[serde(deserialize_with = "nn")]
    pub count: i64,
    pub at: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Info {
    #[serde(deserialize_with = "nn")]
    pub app_name: String,
    #[serde(deserialize_with = "nn")]
    pub version: String,
    #[serde(deserialize_with = "nn")]
    pub timezone: String,
    #[serde(deserialize_with = "nn")]
    pub now: String,
    #[serde(deserialize_with = "nn")]
    pub badge: i64,
    #[serde(deserialize_with = "nn")]
    pub review_count: i64,
    #[serde(deserialize_with = "nn")]
    pub agent_online: bool,
    #[serde(deserialize_with = "nn")]
    pub llm_ok: bool,
    pub me: Option<Profile>,
    pub learned: Option<LearnedBadge>,
}

// ---- Today timeline -------------------------------------------------------------------------------

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct WeekDay {
    #[serde(deserialize_with = "nn")]
    pub date: String,
    #[serde(deserialize_with = "nn")]
    pub count: i64,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonRef {
    #[serde(deserialize_with = "nn")]
    pub key: String,
    #[serde(deserialize_with = "nn")]
    pub label: String,
    pub photo: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct TimelineEntry {
    #[serde(deserialize_with = "nn")]
    pub id: String,
    /// "event" | "reminder"
    #[serde(deserialize_with = "nn")]
    pub kind: String,
    #[serde(deserialize_with = "nn")]
    pub title: String,
    pub at: Option<String>,
    pub start: Option<String>,
    pub end: Option<String>,
    pub due: Option<String>,
    pub due_time: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub all_day: bool,
    #[serde(deserialize_with = "nn")]
    pub done: bool,
    #[serde(deserialize_with = "nn")]
    pub late: bool,
    #[serde(deserialize_with = "nn")]
    pub carried: bool,
    #[serde(deserialize_with = "nn")]
    pub past: bool,
    #[serde(deserialize_with = "nn")]
    pub ours: bool,
    pub item_id: Option<String>,
    pub apple_id: Option<String>,
    pub color: Option<String>,
    pub calendar: Option<String>,
    pub location: Option<String>,
    pub category: Option<String>,
    pub person: Option<PersonRef>,
    pub origin_event_id: Option<String>,
    pub short_title: Option<String>,
    pub weather: Option<String>,
    /// Overdue and tied to someone else for a while (brain `rules.fade_others_days`): the tray panel
    /// leaves it out and counts it in "N more", like the iPhone widget. Today still shows it.
    #[serde(deserialize_with = "nn")]
    pub faded: bool,
}

impl TimelineEntry {
    pub fn is_event(&self) -> bool {
        self.kind == "event"
    }
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ReviewBanner {
    #[serde(deserialize_with = "nn")]
    pub count: i64,
    pub entry: Option<ReviewEntry>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Timeline {
    #[serde(deserialize_with = "nn")]
    pub date: String,
    #[serde(deserialize_with = "nn")]
    pub today: String,
    #[serde(deserialize_with = "nn")]
    pub now: String,
    #[serde(deserialize_with = "nn")]
    pub week: Vec<WeekDay>,
    #[serde(deserialize_with = "nn")]
    pub added_today: i64,
    pub banner: Option<ReviewBanner>,
    #[serde(deserialize_with = "nn")]
    pub all_day: Vec<TimelineEntry>,
    #[serde(deserialize_with = "nn")]
    pub entries: Vec<TimelineEntry>,
    #[serde(deserialize_with = "nn")]
    pub weather_suggestions: Vec<WeatherSuggestion>,
}

impl Timeline {
    pub fn is_today(&self) -> bool {
        self.today.is_empty() || self.date == self.today
    }
}

// ---- Review ---------------------------------------------------------------------------------------

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Message {
    #[serde(deserialize_with = "nn")]
    pub id: String,
    #[serde(deserialize_with = "nn")]
    pub source: String,
    pub sender: Option<String>,
    pub sender_handle: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub from_me: bool,
    #[serde(deserialize_with = "nn")]
    pub text: String,
    pub subject: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub received_at: String,
    #[serde(deserialize_with = "nn")]
    pub status: String,
    pub photo: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Proposal {
    #[serde(deserialize_with = "nn")]
    pub command_id: String,
    #[serde(deserialize_with = "nn")]
    pub op: String,
    #[serde(deserialize_with = "nn")]
    pub title: String,
    pub due: Option<String>,
    pub due_time: Option<String>,
    pub start: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub all_day: bool,
    pub list: Option<String>,
    pub collection: Option<String>,
    pub person: Option<String>,
    pub summary: Option<String>,
    pub collection_key: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ReviewEntry {
    pub event: Message,
    #[serde(deserialize_with = "nn")]
    pub proposals: Vec<Proposal>,
    #[serde(deserialize_with = "nn")]
    pub reasons: Vec<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ReviewList {
    #[serde(deserialize_with = "nn")]
    pub items: Vec<ReviewEntry>,
}

// ---- Items ----------------------------------------------------------------------------------------

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RepeatRule {
    #[serde(deserialize_with = "nn")]
    pub freq: String,
    #[serde(deserialize_with = "nn")]
    pub interval: i64,
}

impl Default for RepeatRule {
    fn default() -> Self {
        RepeatRule { freq: "weekly".into(), interval: 1 }
    }
}

impl RepeatRule {
    /// "Every week", "Every 2 weeks" (same wording as iOS).
    pub fn label(&self) -> String {
        let unit = match self.freq.as_str() {
            "daily" => "day",
            "weekly" => "week",
            "monthly" => "month",
            "yearly" => "year",
            other => other,
        };
        let n = self.interval.max(1);
        if n == 1 { format!("Every {unit}") } else { format!("Every {n} {unit}s") }
    }
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Origin {
    #[serde(deserialize_with = "nn")]
    pub text: String,
    pub sender: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub from_me: bool,
    pub at: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Item {
    #[serde(deserialize_with = "nn")]
    pub id: String,
    #[serde(deserialize_with = "nn")]
    pub title: String,
    #[serde(deserialize_with = "nn")]
    pub kind: String,
    pub category: Option<String>,
    pub collection: Option<String>,
    pub collection_label: Option<String>,
    pub person: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub status: String,
    pub due: Option<String>,
    pub due_time: Option<String>,
    pub start: Option<String>,
    pub end: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub all_day: bool,
    pub location: Option<String>,
    pub list: Option<String>,
    pub url: Option<String>,
    pub first_step: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub steps: Vec<String>,
    #[serde(deserialize_with = "nn")]
    pub steps_done: Vec<i64>,
    pub notes: Option<String>,
    pub my_notes: Option<String>,
    pub short_title: Option<String>,
    #[serde(rename = "repeat")]
    pub repeat_rule: Option<RepeatRule>,
    pub origin_event_id: Option<String>,
    pub origin: Option<Origin>,
    pub why: Option<String>,
}

impl Item {
    pub fn is_open(&self) -> bool {
        matches!(self.status.as_str(), "planned" | "active" | "proposed")
    }
    pub fn is_done(&self) -> bool {
        self.status == "completed"
    }
    pub fn is_reminder(&self) -> bool {
        self.kind != "event"
    }
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonItems {
    #[serde(deserialize_with = "nn")]
    pub person: String,
    #[serde(deserialize_with = "nn")]
    pub items: Vec<Item>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemGroup {
    #[serde(deserialize_with = "nn")]
    pub key: String,
    pub label: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub people: Vec<PersonItems>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ItemsPage {
    #[serde(deserialize_with = "nn")]
    pub tab: String,
    #[serde(deserialize_with = "nn")]
    pub items: Vec<Item>,
    #[serde(deserialize_with = "nn")]
    pub groups: Vec<ItemGroup>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct TodayPlan {
    #[serde(deserialize_with = "nn")]
    pub date: String,
    #[serde(deserialize_with = "nn")]
    pub candidates: Vec<Item>,
}

/// GET /api/v1/plan — Plan my day: every loose to-do as a card with a suggested free time today.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PlanCards {
    #[serde(deserialize_with = "nn")]
    pub date: String,
    #[serde(deserialize_with = "nn")]
    pub now: String,
    #[serde(deserialize_with = "nn")]
    pub cards: Vec<PlanSuggestion>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PlanSuggestion {
    #[serde(deserialize_with = "nn")]
    pub entry: TimelineEntry,
    /// "due today", "you promised Sarah, 3 days late" …
    pub why: Option<String>,
    pub first_step: Option<String>,
    /// Local ISO of a free half hour today; None = "Anytime today".
    pub suggest_at: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub suggest_label: String,
}

/// POST /api/items/{id}/breakdown → the tiny first step and the rest.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Breakdown {
    #[serde(deserialize_with = "nn")]
    pub first_step: String,
    #[serde(deserialize_with = "nn")]
    pub steps: Vec<String>,
}

// ---- People ---------------------------------------------------------------------------------------

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Person {
    #[serde(deserialize_with = "nn")]
    pub key: String,
    #[serde(deserialize_with = "nn")]
    pub label: String,
    pub handle: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub group: bool,
    pub photo: Option<String>,
    pub contact_name: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub mentioned: bool,
    pub last: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub promises: i64,
    #[serde(deserialize_with = "nn")]
    pub waiting: i64,
    #[serde(deserialize_with = "nn")]
    pub gifts: i64,
    #[serde(deserialize_with = "nn")]
    pub facts: i64,
    #[serde(deserialize_with = "nn")]
    pub todos: i64,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PeopleList {
    #[serde(deserialize_with = "nn")]
    pub people: Vec<Person>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonProfile {
    pub relationship: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub also_called: Vec<String>,
    #[serde(deserialize_with = "nn")]
    pub gift_likes: Vec<String>,
    #[serde(deserialize_with = "nn")]
    pub facts: Vec<String>,
    pub summary: Option<String>,
    pub updated_at: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ChatMessage {
    #[serde(deserialize_with = "nn")]
    pub event_id: String,
    #[serde(deserialize_with = "nn")]
    pub text: String,
    #[serde(deserialize_with = "nn")]
    pub from_me: bool,
    #[serde(deserialize_with = "nn")]
    pub at: String,
    #[serde(deserialize_with = "nn")]
    pub status: String,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct PersonDetail {
    pub person: Person,
    #[serde(deserialize_with = "nn")]
    pub promises: Vec<Item>,
    #[serde(deserialize_with = "nn")]
    pub waiting: Vec<Item>,
    #[serde(deserialize_with = "nn")]
    pub todos: Vec<Item>,
    #[serde(deserialize_with = "nn")]
    pub gifts: Vec<Item>,
    #[serde(deserialize_with = "nn")]
    pub facts: Vec<Item>,
    #[serde(deserialize_with = "nn")]
    pub messages: Vec<ChatMessage>,
    pub profile: Option<PersonProfile>,
}

// ---- Nightly learning: things learned wait for keep / ignore (brain 0.22) ---------------------------

/// One thing the night learned, waiting for you. `kind`: lesson | lesson_change | lesson_drop | person.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct LearnedProposal {
    #[serde(deserialize_with = "nn")]
    pub id: String,
    #[serde(deserialize_with = "nn")]
    pub kind: String,
    /// The night it came from (ISO).
    #[serde(deserialize_with = "nn")]
    pub at: String,
    #[serde(deserialize_with = "nn")]
    pub text: String,
    pub detail: Option<String>,
    pub person: Option<PersonRef>,
    /// relationship | summary | also_called | gift_likes | facts
    pub field: Option<String>,
    pub value: Option<String>,
    pub lesson_id: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Learning {
    #[serde(deserialize_with = "nn")]
    pub enabled: bool,
    pub last_run: Option<String>,
    /// Oldest first; they stay until kept or ignored.
    #[serde(deserialize_with = "nn")]
    pub pending: Vec<LearnedProposal>,
}

// ---- People you removed (undo) ----------------------------------------------------------------------

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RemovedPerson {
    #[serde(deserialize_with = "nn")]
    pub label: String,
    pub key: Option<String>,
    pub at: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub watched: bool,
    #[serde(deserialize_with = "nn")]
    pub untied: i64,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RemovedList {
    #[serde(deserialize_with = "nn")]
    pub removed: Vec<RemovedPerson>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RemoveReply {
    pub removed: Option<RemovedPerson>,
}

// ---- Notifications, actions, ask, weather ----------------------------------------------------------

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct FeedEntry {
    #[serde(deserialize_with = "nn")]
    pub id: i64,
    #[serde(deserialize_with = "nn")]
    pub kind: String,
    pub title: Option<String>,
    pub body: Option<String>,
    pub url: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub at: String,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct NotificationFeed {
    #[serde(deserialize_with = "nn")]
    pub items: Vec<FeedEntry>,
    #[serde(deserialize_with = "nn")]
    pub last_id: i64,
    #[serde(deserialize_with = "nn")]
    pub badge: i64,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SnoozeOption {
    #[serde(deserialize_with = "nn")]
    pub key: String,
    #[serde(deserialize_with = "nn")]
    pub label: String,
    #[serde(deserialize_with = "nn")]
    pub sub: String,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct SnoozeOptions {
    #[serde(deserialize_with = "nn")]
    pub options: Vec<SnoozeOption>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct ActionReply {
    pub ok: Option<bool>,
    pub error: Option<String>,
    pub label: Option<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct AskSource {
    #[serde(deserialize_with = "nn")]
    pub kind: String,
    #[serde(deserialize_with = "nn")]
    pub id: String,
    #[serde(deserialize_with = "nn")]
    pub title: String,
    pub subtitle: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct AskAnswer {
    #[serde(deserialize_with = "nn")]
    pub answer: String,
    #[serde(deserialize_with = "nn")]
    pub sources: Vec<AskSource>,
    pub ok: Option<bool>,
}

impl Default for AskAnswer {
    fn default() -> Self {
        AskAnswer { answer: String::new(), sources: vec![], ok: Some(true) }
    }
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct WeatherDay {
    #[serde(deserialize_with = "nn")]
    pub date: String,
    pub high: Option<i64>,
    pub low: Option<i64>,
    #[serde(deserialize_with = "nn")]
    pub rain_pct: i64,
    pub code: Option<i64>,
    #[serde(deserialize_with = "nn")]
    pub summary: String,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct WeatherSuggestion {
    #[serde(deserialize_with = "nn")]
    pub id: String,
    pub item_id: Option<String>,
    pub apple_id: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub title: String,
    pub due: Option<String>,
    #[serde(deserialize_with = "nn")]
    pub reason: String,
    #[serde(deserialize_with = "nn")]
    pub suggest_due: String,
    #[serde(deserialize_with = "nn")]
    pub suggest_reason: String,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct WeatherInfo {
    #[serde(deserialize_with = "nn")]
    pub enabled: bool,
    #[serde(deserialize_with = "nn")]
    pub days: Vec<WeatherDay>,
    #[serde(deserialize_with = "nn")]
    pub suggestions: Vec<WeatherSuggestion>,
}

#[cfg(test)]
mod tests {
    use super::*;

    const FIX: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures");

    fn fixture<T: serde::de::DeserializeOwned>(name: &str) -> T {
        let text = std::fs::read_to_string(format!("{FIX}/{name}.json")).expect(name);
        serde_json::from_str(&text).unwrap_or_else(|e| panic!("{name}: {e}"))
    }

    #[test]
    fn decodes_learned_things_waiting_for_you() {
        let l: Learning = fixture("learning_pending");
        assert_eq!(l.pending.len(), 2);
        assert_eq!(l.pending[0].kind, "lesson");
        let p = &l.pending[1];
        assert_eq!(p.kind, "person");
        assert_eq!(p.field.as_deref(), Some("relationship"));
        assert!(!p.person.as_ref().unwrap().key.is_empty());
        assert!(!p.id.is_empty() && !p.at.is_empty());
        let none: Learning = fixture("learning");
        assert!(none.pending.is_empty());
        let r: RemovedList = serde_json::from_str(r#"{"removed": [{"label": "Nick", "key": "p-nick", "watched": false, "untied": 2}]}"#).unwrap();
        assert_eq!(r.removed[0].untied, 2);
        let rr: RemoveReply = serde_json::from_str(r#"{"ok": true, "status": "removed", "removed": {"label": "Nick", "watched": null}}"#).unwrap();
        assert_eq!(rr.removed.unwrap().label, "Nick");
    }

    #[test]
    fn decodes_the_ios_fixtures() {
        let t: Timeline = fixture("timeline");
        // The fixtures are regenerated with real dates; check the shape, not the day.
        assert_eq!(t.date, t.today);
        assert_eq!(t.date.len(), 10);
        assert_eq!(t.week.len(), 7);
        assert!(t.entries.iter().any(|e| e.is_event()));
        assert!(t.entries.iter().any(|e| e.carried && e.late));
        let tw: Timeline = fixture("timeline_weather");
        let _ = tw.weather_suggestions.len();
        let i: Info = fixture("info");
        assert!(!i.version.is_empty());
        let p: PeopleList = fixture("people");
        assert!(!p.people.is_empty());
        let d: PersonDetail = fixture("person");
        assert!(d.profile.is_some());
        let r: ReviewList = fixture("review");
        assert!(!r.items.is_empty());
        let n: NotificationFeed = fixture("notifications");
        assert_eq!(n.last_id, 1);
        let todos: ItemsPage = fixture("items_todos");
        assert!(!todos.items.is_empty());
        let cols: ItemsPage = fixture("items_collections");
        assert!(!cols.groups.is_empty());
        let a: AskAnswer = fixture("ask");
        assert!(!a.answer.is_empty());
        let w: WeatherInfo = fixture("weather");
        let _ = w.days.len();
        let today: TodayPlan = fixture("today");
        assert!(!today.candidates.is_empty());
        let plan: PlanCards = fixture("plan");
        assert!(!plan.cards.is_empty());
        assert!(plan.cards.iter().any(|c| c.entry.title.starts_with("Call the plumber")));
        assert!(plan.cards.iter().all(|c| !c.suggest_label.is_empty()));
        assert!(plan.cards.iter().all(|c| c.entry.item_id.is_some() || c.entry.apple_id.is_some()));
        let it: Item = fixture("item_repeat");
        assert!(it.repeat_rule.is_some());
    }

    #[test]
    fn lenient_on_nulls_missing_and_unknown() {
        let e: TimelineEntry = serde_json::from_str(
            r#"{"id":"item:1","kind":null,"title":"Call","done":null,"brand_new_field":{"x":1}}"#,
        )
        .unwrap();
        assert_eq!(e.title, "Call");
        assert_eq!(e.kind, "");
        assert!(!e.done);
        let t: Timeline = serde_json::from_str(r#"{"date":"2026-12-02","entries":null}"#).unwrap();
        assert!(t.entries.is_empty());
        assert!(t.is_today());
        let r: RepeatRule = serde_json::from_str(r#"{"freq":"monthly","interval":3}"#).unwrap();
        assert_eq!(r.label(), "Every 3 months");
        let f: NotificationFeed = serde_json::from_str("{}").unwrap();
        assert_eq!(f.last_id, 0);
    }
}
