//! Turns the brain's models into what the windows show. Pure functions, unit-tested.

use chrono::{Datelike, NaiveDate, NaiveDateTime, NaiveTime};
use slint::{Color, SharedString};

use crate::models::*;
use crate::{Chip, Day, Entry, Todo};

/// "15:00" → "3:00 PM".
pub fn hhmm_label(s: &str) -> String {
    NaiveTime::parse_from_str(s, "%H:%M").map(|t| t.format("%-I:%M %p").to_string()).unwrap_or_default()
}

/// The wall-clock date and time in a brain timestamp ("2026-12-02T15:00:00-06:00"), as written.
pub fn naive(iso: &str) -> Option<NaiveDateTime> {
    let s = iso.get(..16)?;
    NaiveDateTime::parse_from_str(s, "%Y-%m-%dT%H:%M").ok()
}

pub fn day(s: &str) -> Option<NaiveDate> {
    NaiveDate::parse_from_str(s.get(..10)?, "%Y-%m-%d").ok()
}

/// "Wednesday, December 2".
pub fn long_date(d: &str) -> String {
    day(d).map(|d| d.format("%A, %B %-d").to_string()).unwrap_or_default()
}

/// "Wed, Dec 2".
pub fn short_date(d: &str) -> String {
    day(d).map(|d| d.format("%a, %b %-d").to_string()).unwrap_or_default()
}

fn s(v: impl Into<SharedString>) -> SharedString {
    v.into()
}

/// The week strip from the timeline's `week` (Sun…Sat around the shown day).
pub fn week(t: &Timeline, rainy: &[String]) -> Vec<Day> {
    t.week
        .iter()
        .filter_map(|w| {
            let d = day(&w.date)?;
            Some(Day {
                label: s(d.format("%a").to_string()),
                num: s(d.day().to_string()),
                date: s(w.date.clone()),
                selected: w.date == t.date,
                today: w.date == t.today,
                rain: rainy.iter().any(|r| r == &w.date),
            })
        })
        .collect()
}

fn entry_sub(e: &TimelineEntry) -> String {
    let mut parts: Vec<String> = vec![];
    if e.carried && e.late
        && let Some(d) = e.due.as_deref().and_then(day)
            && Some(d) != e.at.as_deref().and_then(day) {
                parts.push(format!("Was due {}", d.format("%a")));
            }
    if let Some(p) = &e.person
        && !p.label.is_empty() {
            parts.push(p.label.clone());
        }
    if e.is_event() {
        if let (Some(a), Some(b)) = (e.start.as_deref().and_then(naive), e.end.as_deref().and_then(naive)) {
            let mins = (b - a).num_minutes();
            if mins > 0 && mins < 24 * 60 {
                parts.push(if mins % 60 == 0 { format!("{} hr", mins / 60) } else if mins > 60 { format!("{} hr {} min", mins / 60, mins % 60) } else { format!("{mins} min") });
            }
        }
        if let Some(l) = e.location.as_deref().filter(|l| !l.is_empty()) {
            parts.push(l.to_string());
        }
    }
    if parts.is_empty()
        && let Some(c) = e.calendar.as_deref().filter(|c| !c.is_empty()) {
            parts.push(c.to_string());
        }
    parts.join(" · ")
}

fn is_anytime(e: &TimelineEntry) -> bool {
    !e.is_event() && e.due_time.is_none()
}

/// What Today shows: timeline rows (with the now line), the Anytime to-dos and the all-day chips.
pub fn today(t: &Timeline, selected: &str) -> (Vec<Entry>, Vec<Todo>, Vec<Chip>) {
    let now = naive(&t.now);
    let mut rows = vec![];
    let mut placed_now = !t.is_today() || now.is_none();
    for e in t.entries.iter().filter(|e| !is_anytime(e)) {
        let at = e.at.as_deref().and_then(naive);
        if !placed_now
            && let (Some(at), Some(now)) = (at, now)
                && at > now && !e.carried {
                    rows.push(now_row(now));
                    placed_now = true;
                }
        let time = if e.is_event() {
            e.start.as_deref().and_then(naive).map(|d| d.format("%-I:%M %p").to_string()).unwrap_or_default()
        } else {
            e.due_time.as_deref().map(hhmm_label).unwrap_or_default()
        };
        let kind = if e.is_event() { "event" } else if e.category.as_deref() == Some("routine") { "routine" } else { "reminder" };
        rows.push(Entry {
            kind: s(kind),
            id: s(e.id.clone()),
            time: s(time),
            title: s(e.title.clone()),
            sub: s(entry_sub(e)),
            weather: s(e.weather.clone().unwrap_or_default()),
            done: e.done || e.past,
            late: e.late && !e.done,
            selected: e.id == selected,
        });
    }
    if !placed_now
        && let Some(now) = now {
            rows.push(now_row(now));
        }
    let anytime = t
        .entries
        .iter()
        .filter(|e| is_anytime(e))
        .map(|e| Todo { id: s(e.id.clone()), title: s(e.title.clone()), sub: s(entry_sub(e)), done: e.done })
        .collect();
    let chips = t.all_day.iter().map(|e| Chip { text: s(format!("All day · {}", e.title)) }).collect();
    (rows, anytime, chips)
}

fn now_row(now: NaiveDateTime) -> Entry {
    Entry { kind: s("now"), time: s(now.format("%-I:%M %p").to_string()), ..Default::default() }
}

/// The tray flyout: what's next (and when), what's later, what's anytime.
pub struct Upcoming {
    pub next: Option<(TimelineEntry, String)>,
    pub later: Vec<Entry>,
    pub anytime: Vec<Todo>,
    /// Open to-dos that aren't shown: faded ones plus any that didn't fit ("N more ›").
    pub more: usize,
}

/// The tray panel: what's next, later today and anytime to-dos. Faded entries (others' overdue to-dos)
/// are left out and counted in `more`, the same rule as the iPhone widget.
pub fn upcoming(t: &Timeline) -> Upcoming {
    let faded = t.entries.iter().filter(|e| e.faded && !e.done).count();
    let mut visible = t.clone();
    visible.entries.retain(|e| !e.faded);
    let mut up = upcoming_all(&visible);
    up.more += faded;
    up
}

fn upcoming_all(t: &Timeline) -> Upcoming {
    let now = naive(&t.now);
    let open: Vec<&TimelineEntry> = t
        .entries
        .iter()
        .filter(|e| !e.done && !e.past && !is_anytime(e))
        .filter(|e| match (e.at.as_deref().and_then(naive), now) {
            (Some(at), Some(now)) => at >= now || e.carried,
            _ => true,
        })
        .collect();
    let next = open.first().map(|e| {
        let when = match (e.at.as_deref().and_then(naive), now) {
            (Some(at), Some(now)) if at > now => {
                let m = (at - now).num_minutes();
                if m < 60 { format!("UP NEXT · IN {m} MIN") } else if m % 60 == 0 { format!("UP NEXT · IN {} HR", m / 60) } else { format!("UP NEXT · IN {} HR {} MIN", m / 60, m % 60) }
            }
            _ if e.late => "OVERDUE".to_string(),
            _ => "UP NEXT · NOW".to_string(),
        };
        ((*e).clone(), when)
    });
    let (rows, anytime, _) = today(t, "");
    let next_id = next.as_ref().map(|(e, _)| e.id.clone()).unwrap_or_default();
    let mut after = false;
    let later = rows
        .into_iter()
        .filter(|r| r.kind != "now" && !r.done)
        .filter(|r| {
            if r.id == next_id.as_str() {
                after = true;
                return false;
            }
            after
        })
        .take(4)
        .collect();
    let open: Vec<Todo> = anytime.into_iter().filter(|t: &Todo| !t.done).collect();
    let more = open.len().saturating_sub(5);
    Upcoming { next, later, anytime: open.into_iter().take(5).collect(), more }
}

/// "3:00 PM · Sarah asked yesterday" style subtitle for the flyout's next card.
pub fn next_sub(e: &TimelineEntry) -> String {
    let time = if e.is_event() {
        e.start.as_deref().and_then(naive).map(|d| d.format("%-I:%M %p").to_string())
    } else {
        e.due_time.as_deref().map(hhmm_label)
    };
    [time.unwrap_or_default(), entry_sub(e)].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" · ")
}

/// The small label over a learned card: "New rule", "About Nick", "Gift idea · Sarah", "Name · Mom".
pub fn learned_kind(p: &LearnedProposal) -> String {
    let who = p.person.as_ref().map(|x| x.label.clone()).unwrap_or_default();
    match (p.kind.as_str(), p.field.as_deref()) {
        ("lesson", _) => "New rule".into(),
        ("lesson_change", _) => "Change a rule".into(),
        ("lesson_drop", _) => "Drop a rule".into(),
        ("person", Some("gift_likes")) => format!("Gift idea · {who}"),
        ("person", Some("also_called")) => format!("Name · {who}"),
        ("person", _) if !who.is_empty() => format!("About {who}"),
        _ => "Learned".into(),
    }
}

/// The icon on a review proposal: event | gift | saved | todo.
pub fn review_kind(p: &Proposal) -> &'static str {
    if p.op == "create_event" {
        "event"
    } else if p.collection_key.as_deref() == Some("gift_ideas") {
        "gift"
    } else if p.collection_key.is_some() {
        "saved"
    } else {
        "todo"
    }
}

/// Saved things (gift ideas, places …) ask who they're for.
pub fn review_saved(p: &Proposal) -> bool {
    p.collection_key.is_some()
}

/// "Sat, Dec 5, 4:00 PM · Groceries" under a proposal.
pub fn review_sub(p: &Proposal, today: &str) -> String {
    let when = match p.start.as_deref().and_then(naive) {
        Some(s) if p.all_day => s.format("%a, %b %-d").to_string(),
        Some(s) => s.format("%a, %b %-d, %-I:%M %p").to_string(),
        None => due_label(p.due.as_deref(), p.due_time.as_deref(), today),
    };
    let place = p.collection.clone().or_else(|| p.list.clone()).unwrap_or_default();
    [when, place].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" · ")
}

/// Why it's asking, in a sentence (gift ideas ask on purpose, so say that instead of the raw reason).
pub fn review_why(e: &ReviewEntry) -> String {
    let gift = e.reasons.iter().any(|r| r.contains("check who this gift is for"));
    let rest: Vec<String> = e
        .reasons
        .iter()
        .filter(|r| !r.contains("check who this gift is for"))
        .map(|r| sure(r).unwrap_or_else(|| r.clone()))
        .collect();
    let mut parts = vec![];
    if !rest.is_empty() {
        let mut why = rest.join("; ");
        if let Some(c) = why.get(..1) {
            why = c.to_lowercase() + &why[1..];
        }
        parts.push(format!("Asking because {why}."));
    }
    if gift {
        parts.push("Gift ideas always ask who they're for — change it if it's for someone else.".to_string());
    }
    parts.join(" ")
}

/// "confidence 0.55 < 0.75" → "it was only 55% sure".
fn sure(reason: &str) -> Option<String> {
    let rest = reason.trim().strip_prefix("confidence ")?;
    let v: f64 = rest.split_whitespace().next()?.parse().ok()?;
    Some(format!("it was only {}% sure", (v * 100.0).round() as i64))
}

/// Who a saved thing can be for: whoever it says now, your people, then "Me" (no repeats).
pub fn review_people(e: &ReviewEntry, people: &[Person], edited: &[String]) -> Vec<String> {
    let mut out: Vec<String> = vec![];
    let names = e
        .proposals
        .iter()
        .filter_map(|p| p.person.clone())
        .chain(edited.iter().cloned())
        .chain(people.iter().filter(|p| !p.group).map(|p| p.label.clone()))
        .chain(std::iter::once("Me".to_string()));
    for n in names {
        if !n.trim().is_empty() && !out.iter().any(|o| o.eq_ignore_ascii_case(&n)) {
            out.push(n);
        }
    }
    out
}

/// The NEXT list under the review card: the message's first line.
pub fn first_line(text: &str, max: usize) -> String {
    let line = text.lines().find(|l| !l.trim().is_empty()).unwrap_or("").trim();
    if line.chars().count() > max {
        line.chars().take(max).collect::<String>() + "…"
    } else {
        line.to_string()
    }
}

/// "Tue night": the run is in the small hours, so it's named for the evening before.
pub fn learned_night_in<Tz: chrono::TimeZone>(at: &str, tz: &Tz) -> String
where
    Tz::Offset: std::fmt::Display,
{
    chrono::DateTime::parse_from_rfc3339(at)
        .map(|d| (d.with_timezone(tz) - chrono::Duration::hours(8)).format("%a night").to_string())
        .unwrap_or_default()
}

pub fn learned_night(at: &str) -> String {
    learned_night_in(at, &chrono::Local)
}

/// "Removed Dec 5 · 2 to-dos untied · was watched".
pub fn removed_sub(r: &RemovedPerson) -> String {
    let mut parts = vec![];
    if let Some(d) = r.at.as_deref().and_then(|a| chrono::DateTime::parse_from_rfc3339(a).ok()) {
        parts.push(format!("Removed {}", d.with_timezone(&chrono::Local).format("%b %-d")));
    }
    if r.untied > 0 {
        parts.push(format!("{} to-do{} untied", r.untied, if r.untied == 1 { "" } else { "s" }));
    }
    if r.watched {
        parts.push("was watched".into());
    }
    parts.join(" · ")
}

/// A stable, non-purple tint per person.
pub fn tint(label: &str) -> Color {
    const T: [u32; 8] = [0xD9865E, 0x4F8FD6, 0x4E9A5A, 0xC99A3C, 0x0E8C96, 0xC9574B, 0xA0805A, 0x3A7BD5];
    let h = label.bytes().fold(7u32, |h, b| h.wrapping_mul(31).wrapping_add(b as u32));
    Color::from_rgb_u8(((T[(h % 8) as usize] >> 16) & 255) as u8, ((T[(h % 8) as usize] >> 8) & 255) as u8, (T[(h % 8) as usize] & 255) as u8)
}

pub fn initial(label: &str) -> String {
    label.chars().find(|c| c.is_alphanumeric()).map(|c| c.to_uppercase().to_string()).unwrap_or_else(|| "?".into())
}

/// "Wife · 3 open · 2 gift ideas".
pub fn person_sub(p: &Person, relationship: Option<&str>) -> String {
    let mut parts = vec![];
    if let Some(r) = relationship.filter(|r| !r.is_empty()) {
        parts.push(r.to_string());
    }
    let open = p.todos + p.promises + p.waiting;
    if open > 0 {
        parts.push(format!("{open} open"));
    }
    if p.gifts > 0 {
        parts.push(format!("{} gift idea{}", p.gifts, if p.gifts == 1 { "" } else { "s" }));
    }
    if parts.is_empty() && p.mentioned {
        parts.push("Mentioned".into());
    }
    parts.join(" · ")
}

/// When something's due, briefly: "Today 3:00 PM", "Sat", "Dec 12".
pub fn due_label(due: Option<&str>, time: Option<&str>, today: &str) -> String {
    let Some(d) = due.and_then(day) else { return String::new() };
    let t = time.map(hhmm_label).unwrap_or_default();
    let base = match day(today) {
        Some(td) if d == td => "Today".to_string(),
        Some(td) if d == td.succ_opt().unwrap_or(td) => "Tomorrow".to_string(),
        Some(td) if d > td && (d - td).num_days() < 7 => d.format("%a").to_string(),
        _ => d.format("%b %-d").to_string(),
    };
    if t.is_empty() { base } else { format!("{base} {t}") }
}

/// Repeat rule ⇄ the details pane's choices (Never, Every day, Every week, Every 2 weeks, Every month, Every year).
pub fn repeat_index(r: Option<&RepeatRule>) -> i32 {
    match r.map(|r| (r.freq.as_str(), r.interval)) {
        None => 0,
        Some(("daily", _)) => 1,
        Some(("weekly", 2)) => 3,
        Some(("weekly", _)) => 2,
        Some(("monthly", _)) => 4,
        Some(("yearly", _)) => 5,
        _ => 0,
    }
}

pub fn repeat_rule(i: i32) -> Option<(&'static str, i64)> {
    match i {
        1 => Some(("daily", 1)),
        2 => Some(("weekly", 1)),
        3 => Some(("weekly", 2)),
        4 => Some(("monthly", 1)),
        5 => Some(("yearly", 1)),
        _ => None,
    }
}

// ---- Plan today / Wrap up (cards) ------------------------------------------------------------------

/// "you promised Sarah, 3 days late" → "You promised Sarah, 3 days late".
pub fn sentence(s: &str) -> String {
    let mut c = s.chars();
    match c.next() {
        Some(f) => f.to_uppercase().collect::<String>() + c.as_str(),
        None => String::new(),
    }
}

/// The suggested slot as the picker's starting values: ("2026-12-07", "10:30"); no slot → today, empty time.
pub fn pick_start(suggest_at: Option<&str>, today: &str) -> (String, String) {
    match suggest_at.and_then(naive) {
        Some(d) => (d.format("%Y-%m-%d").to_string(), d.format("%H:%M").to_string()),
        None => (today.get(..10).unwrap_or(today).to_string(), String::new()),
    }
}

/// What you typed in "Day & time": a YYYY-MM-DD day and an optional time ("14:30", "2:30 PM", "2pm").
pub fn parse_pick(day_s: &str, time_s: &str) -> Option<(String, Option<String>)> {
    let d = NaiveDate::parse_from_str(day_s.trim(), "%Y-%m-%d").ok()?;
    let t = time_s.trim().to_ascii_uppercase().replace('.', "");
    if t.is_empty() {
        return Some((d.format("%Y-%m-%d").to_string(), None));
    }
    let squeezed = t.replace(' ', "");
    let parsed = NaiveTime::parse_from_str(&t, "%H:%M")
        .or_else(|_| NaiveTime::parse_from_str(&squeezed, "%I:%M%p"))
        .or_else(|_| NaiveTime::parse_from_str(&format!("{}:00{}", squeezed.trim_end_matches(['A', 'P', 'M']), &squeezed[squeezed.len().saturating_sub(2)..]), "%I:%M%p"))
        .ok()?;
    Some((d.format("%Y-%m-%d").to_string(), Some(parsed.format("%H:%M").to_string())))
}

/// How a planned thing reads in the summary: "10:30 AM" today, "Tomorrow", "Fri", or "Anytime".
pub fn plan_when(day_s: &str, time: Option<&str>, today: &str) -> String {
    if day_s == today {
        return time.map(hhmm_label).filter(|s| !s.is_empty()).unwrap_or_else(|| "Anytime".into());
    }
    due_label(Some(day_s), None, today)
}

/// Wrap up: what's left from today — not events, not done, and carried, late or due today.
pub fn wrap_left(t: &Timeline) -> Vec<TimelineEntry> {
    t.entries
        .iter()
        .filter(|e| !e.is_event() && !e.done && (e.carried || e.late || e.due.as_deref() == Some(t.today.as_str())))
        .cloned()
        .collect()
}

/// "Due Tue · Sarah" under a wrap-up card's title.
pub fn wrap_sub(e: &TimelineEntry) -> String {
    let mut parts = vec![];
    if e.late
        && let Some(d) = e.due.as_deref().and_then(day)
    {
        parts.push(format!("Due {}", d.format("%a, %b %-d")));
    }
    if let Some(p) = &e.person {
        parts.push(p.label.clone());
    } else if let Some(c) = &e.calendar {
        parts.push(c.clone());
    }
    parts.join(" · ")
}

/// A day `n` days after `today` (YYYY-MM-DD).
pub fn day_after(today: &str, n: i64) -> String {
    day(today)
        .map(|d| (d + chrono::Duration::days(n)).format("%Y-%m-%d").to_string())
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn plan_and_wrap_helpers() {
        assert_eq!(sentence("you promised Sarah"), "You promised Sarah");
        assert_eq!(sentence(""), "");
        assert_eq!(pick_start(Some("2026-12-07T10:30:00-06:00"), "2026-12-07"), ("2026-12-07".into(), "10:30".into()));
        assert_eq!(pick_start(None, "2026-12-07"), ("2026-12-07".into(), String::new()));
        assert_eq!(parse_pick("2026-12-08", "14:30"), Some(("2026-12-08".into(), Some("14:30".into()))));
        assert_eq!(parse_pick("2026-12-08", "2:30 pm"), Some(("2026-12-08".into(), Some("14:30".into()))));
        assert_eq!(parse_pick("2026-12-08", "9am"), Some(("2026-12-08".into(), Some("09:00".into()))));
        assert_eq!(parse_pick("2026-12-08", ""), Some(("2026-12-08".into(), None)));
        assert_eq!(parse_pick("Dec 8", "9:00"), None);
        assert_eq!(parse_pick("2026-12-08", "25:00"), None);
        assert_eq!(plan_when("2026-12-07", Some("10:30"), "2026-12-07"), "10:30 AM");
        assert_eq!(plan_when("2026-12-07", None, "2026-12-07"), "Anytime");
        assert_eq!(plan_when("2026-12-08", Some("09:00"), "2026-12-07"), "Tomorrow");
        assert_eq!(day_after("2026-12-31", 1), "2027-01-01");
        let t = fixture();
        let left = wrap_left(&t);
        assert!(left.iter().all(|e| !e.is_event() && !e.done));
        assert!(left.iter().any(|e| e.title == "Return library books"), "late things are left over");
        let lib = left.iter().find(|e| e.title == "Return library books").unwrap();
        assert!(wrap_sub(lib).starts_with("Due "));
    }

    fn fixture() -> Timeline {
        let p = concat!(env!("CARGO_MANIFEST_DIR"), "/../ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures/timeline.json");
        serde_json::from_str(&std::fs::read_to_string(p).unwrap()).unwrap()
    }

    #[test]
    fn labels() {
        assert_eq!(hhmm_label("15:00"), "3:00 PM");
        assert_eq!(hhmm_label("09:05"), "9:05 AM");
        assert_eq!(hhmm_label("bad"), "");
        assert_eq!(long_date("2026-12-02"), "Wednesday, December 2");
        assert_eq!(short_date("2026-12-02"), "Wed, Dec 2");
        assert_eq!(naive("2026-12-01T23:12:09.521479-06:00").unwrap().format("%H:%M").to_string(), "23:12");
        assert_eq!(due_label(Some("2026-12-02"), Some("15:00"), "2026-12-02"), "Today 3:00 PM");
        assert_eq!(due_label(Some("2026-12-03"), None, "2026-12-02"), "Tomorrow");
        assert_eq!(due_label(Some("2026-12-05"), None, "2026-12-02"), "Sat");
        assert_eq!(due_label(Some("2027-01-15"), None, "2026-12-02"), "Jan 15");
        assert_eq!(initial("  émma"), "É");
    }

    #[test]
    fn review_card_pieces_from_the_fixture() {
        let p = concat!(env!("CARGO_MANIFEST_DIR"), "/../ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures/review.json");
        let r: ReviewList = serde_json::from_str(&std::fs::read_to_string(p).unwrap()).unwrap();
        let plain = &r.items[0];
        assert_eq!(review_kind(&plain.proposals[0]), "todo");
        assert!(!review_saved(&plain.proposals[0]));
        assert!(review_why(plain).starts_with("Asking because maybe paint the fence"), "{}", review_why(plain));
        let gift = Proposal {
            command_id: "c1".into(),
            op: "save_to_collection".into(),
            title: "Kindle".into(),
            collection_key: Some("gift_ideas".into()),
            person: Some("Sarah".into()),
            ..Default::default()
        };
        let e = ReviewEntry { proposals: vec![gift.clone()], reasons: vec!["Kindle: check who this gift is for".into()], ..Default::default() };
        assert_eq!(review_kind(&gift), "gift");
        assert!(review_saved(&gift));
        assert_eq!(review_why(&e), "Gift ideas always ask who they're for — change it if it's for someone else.");
        let people = vec![Person { key: "h-1".into(), label: "Wife".into(), ..Default::default() }];
        let names = review_people(&e, &people, &["Nick".to_string()]);
        assert_eq!(names[0], "Sarah");
        let unsure = ReviewEntry { reasons: vec!["confidence 0.55 < 0.75".into()], ..Default::default() };
        assert_eq!(review_why(&unsure), "Asking because it was only 55% sure.");
        assert_eq!(names.last().map(String::as_str), Some("Me"));
        assert!(names.iter().any(|n| n == "Nick") && names.iter().any(|n| n == "Wife"));
        assert_eq!(names.iter().filter(|n| n.eq_ignore_ascii_case("me")).count(), 1);
        assert_eq!(first_line("\n  hello there\nsecond", 5), "hello…");
        let ev = Proposal { op: "create_event".into(), start: Some("2026-12-05T16:00:00-06:00".into()), ..Default::default() };
        assert_eq!(review_kind(&ev), "event");
        assert_eq!(review_sub(&ev, "2026-12-05"), "Sat, Dec 5, 4:00 PM");
    }

    #[test]
    fn tray_panel_leaves_out_faded_todos_and_counts_them() {
        let mut t = fixture();
        let lib = t.entries.iter_mut().find(|e| e.title == "Return library books").expect("fixture has it");
        lib.faded = true;
        let up = upcoming(&t);
        assert!(up.anytime.iter().all(|x| x.title != "Return library books"), "faded to-dos leave the panel");
        assert!(up.more >= 1, "…and are counted in \"N more\"");
        let before = upcoming(&fixture());
        assert!(before.anytime.iter().any(|x| x.title == "Return library books"));
    }

    #[test]
    fn learned_labels() {
        let mut p = LearnedProposal { kind: "lesson".into(), ..Default::default() };
        assert_eq!(learned_kind(&p), "New rule");
        p.kind = "person".into();
        p.person = Some(PersonRef { key: "p-nick".into(), label: "Nick".into(), photo: None });
        p.field = Some("relationship".into());
        assert_eq!(learned_kind(&p), "About Nick");
        p.field = Some("gift_likes".into());
        assert_eq!(learned_kind(&p), "Gift idea · Nick");
        let chicago = chrono::FixedOffset::west_opt(6 * 3600).unwrap();
        // the 3 AM Wednesday run (09:00 UTC) learned things on Tuesday night
        assert_eq!(learned_night_in("2026-12-02T09:00:00+00:00", &chicago), "Tue night");
        assert_eq!(learned_night_in("bad", &chicago), "");
        let r = RemovedPerson { label: "Nick".into(), untied: 2, watched: true, ..Default::default() };
        assert_eq!(removed_sub(&r), "2 to-dos untied · was watched");
    }

    #[test]
    fn today_from_the_fixture() {
        let t = fixture();
        let (rows, anytime, _chips) = today(&t, "");
        assert_eq!(rows.iter().filter(|r| r.kind == "now").count(), 1, "one now line on today");
        assert!(rows.iter().any(|r| r.kind == "event" && r.title == "Early swim" && r.done), "ended events fade");
        // untimed reminders, even carried ones, are Anytime — not timeline rows
        assert!(anytime.iter().any(|t| t.title == "Return library books" && t.sub.contains("Was due")));
        assert!(rows.iter().all(|r| r.title != "Return library books"));
        let w = week(&t, &["2026-12-02".to_string()]);
        assert_eq!(w.len(), 7);
        assert!(w.iter().any(|d| d.selected && d.today));
        assert!(w.iter().any(|d| d.rain && d.date == "2026-12-02"));
    }

    #[test]
    fn now_line_goes_before_the_first_later_thing() {
        let mk = |id: &str, at: &str, kind: &str, time: Option<&str>| TimelineEntry {
            id: id.into(),
            kind: kind.into(),
            title: id.into(),
            at: Some(at.into()),
            start: if kind == "event" { Some(at.into()) } else { None },
            due: Some(at[..10].into()),
            due_time: time.map(str::to_string),
            ..Default::default()
        };
        let t = Timeline {
            date: "2026-12-02".into(),
            today: "2026-12-02".into(),
            now: "2026-12-02T13:15:00-06:00".into(),
            entries: vec![
                mk("lunch", "2026-12-02T12:00:00-06:00", "event", None),
                mk("plumber", "2026-12-02T15:00:00-06:00", "reminder", Some("15:00")),
                mk("soccer", "2026-12-02T17:30:00-06:00", "event", None),
            ],
            ..Default::default()
        };
        let (rows, anytime, _) = today(&t, "plumber");
        assert!(anytime.is_empty());
        let kinds: Vec<&str> = rows.iter().map(|r| r.kind.as_str()).collect();
        assert_eq!(kinds, vec!["event", "now", "reminder", "event"]);
        assert_eq!(rows[1].time, "1:15 PM");
        assert_eq!(rows[2].time, "3:00 PM");
        assert!(rows[2].selected);
        let up = upcoming(&t);
        let (next, when) = up.next.unwrap();
        assert_eq!(next.id, "plumber");
        assert_eq!(when, "UP NEXT · IN 1 HR 45 MIN");
        assert_eq!(up.later.len(), 1);
        assert_eq!(up.later[0].title, "soccer");
        assert_eq!(next_sub(&next), "3:00 PM");
        // another day: no now line
        let other = Timeline { date: "2026-12-03".into(), ..t };
        assert!(today(&other, "").0.iter().all(|r| r.kind != "now"));
    }

    #[test]
    fn repeat_and_people() {
        for i in 0..6 {
            let r = repeat_rule(i).map(|(f, n)| RepeatRule { freq: f.into(), interval: n });
            assert_eq!(repeat_index(r.as_ref()), i);
        }
        let p = Person { label: "Nick".into(), todos: 1, gifts: 2, ..Default::default() };
        assert_eq!(person_sub(&p, Some("Brother-in-law")), "Brother-in-law · 1 open · 2 gift ideas");
        assert_eq!(tint("Nick"), tint("Nick"));
    }
}
