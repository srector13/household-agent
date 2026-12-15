//! When to show a toast: the brain's notification feed (the same feed web push and the iPhone use),
//! and local "it's time" toasts for today's reminders with a due time. Pure logic, unit-tested.

use std::collections::HashSet;

use chrono::{DateTime, NaiveDate, NaiveDateTime, NaiveTime, Utc};

use crate::models::{FeedEntry, NotificationFeed, Timeline, TimelineEntry};

/// Feed entries older than this are never shown (no pile of stale toasts after sleep).
pub const FEED_MAX_AGE_MIN: i64 = 15;
/// A due reminder still toasts if the app was asleep for up to this long past its time.
pub const DUE_GRACE_MIN: i64 = 10;

/// Which feed entries to show now, and the new "last seen" id.
/// First run (`last` None): show nothing old, remember the feed's newest id.
/// A brain whose ids went backwards (database restored) starts over the same way.
pub fn select(last: Option<i64>, feed: &NotificationFeed, now: DateTime<Utc>) -> (Vec<FeedEntry>, i64) {
    let newest = feed.items.iter().map(|e| e.id).max().unwrap_or(0).max(feed.last_id);
    let Some(last) = last else { return (vec![], newest) };
    if newest < last {
        return (vec![], newest);
    }
    let mut seen = HashSet::new();
    let mut show: Vec<FeedEntry> = feed
        .items
        .iter()
        .filter(|e| e.id > last && seen.insert(e.id))
        .filter(|e| match DateTime::parse_from_rfc3339(&e.at) {
            Ok(at) => (now - at.with_timezone(&Utc)).num_minutes() < FEED_MAX_AGE_MIN,
            Err(_) => true,
        })
        .cloned()
        .collect();
    show.sort_by_key(|e| e.id);
    (show, newest.max(last))
}

/// A reminder whose time has come.
#[derive(Debug, Clone, PartialEq)]
pub struct DueToast {
    /// Fired once per entry + due date + time (moving it re-arms it).
    pub key: String,
    pub entry_id: String,
    pub item_id: Option<String>,
    pub apple_id: Option<String>,
    pub title: String,
    pub body: String,
    pub at: NaiveDateTime,
}

fn due_at(e: &TimelineEntry) -> Option<NaiveDateTime> {
    let d = NaiveDate::parse_from_str(e.due.as_deref()?, "%Y-%m-%d").ok()?;
    let t = NaiveTime::parse_from_str(e.due_time.as_deref()?, "%H:%M").ok()?;
    Some(d.and_time(t))
}

fn due_key(e: &TimelineEntry) -> String {
    format!("{}@{}T{}", e.id, e.due.as_deref().unwrap_or(""), e.due_time.as_deref().unwrap_or(""))
}

/// Reminders due now (within the grace window) that haven't toasted yet. `now` is local wall-clock time.
pub fn due_now(t: &Timeline, now: NaiveDateTime, fired: &HashSet<String>) -> Vec<DueToast> {
    let mut out = vec![];
    for e in &t.entries {
        if e.is_event() || e.done {
            continue;
        }
        let Some(at) = due_at(e) else { continue };
        let key = due_key(e);
        if at > now || (now - at).num_minutes() >= DUE_GRACE_MIN || fired.contains(&key) {
            continue;
        }
        let mut parts = vec![at.format("%-I:%M %p").to_string()];
        if let Some(p) = &e.person {
            parts.push(p.label.clone());
        } else if let Some(c) = &e.calendar {
            parts.push(c.clone());
        }
        out.push(DueToast {
            key,
            entry_id: e.id.clone(),
            item_id: e.item_id.clone(),
            apple_id: e.apple_id.clone(),
            title: crate::present::fit(e, crate::present::TOAST_TITLE),
            body: parts.join(" · "),
            at,
        });
    }
    out
}

/// Where a snooze from a toast or the flyout moves a reminder: "1h" (rounded up to 5 minutes),
/// "tonight" (7 PM, or an hour from now if it's already evening), "tomorrow" (same time, else 9 AM).
pub fn snooze_target(choice: &str, now: NaiveDateTime, due_time: Option<&str>) -> (NaiveDate, String) {
    let in_an_hour = || {
        let t = now + chrono::Duration::hours(1);
        let extra = (5 - (t.time().format("%M").to_string().parse::<i64>().unwrap_or(0) % 5)) % 5;
        let t = t + chrono::Duration::minutes(extra);
        (t.date(), t.format("%H:%M").to_string())
    };
    match choice {
        "tonight" => {
            if now.time() < NaiveTime::from_hms_opt(18, 30, 0).unwrap_or_default() {
                (now.date(), "19:00".into())
            } else {
                in_an_hour()
            }
        }
        "tomorrow" => {
            let keep = due_time.filter(|t| NaiveTime::parse_from_str(t, "%H:%M").is_ok()).unwrap_or("09:00");
            (now.date().succ_opt().unwrap_or(now.date()), keep.to_string())
        }
        _ => in_an_hour(),
    }
}

/// When the next reminder comes due (to know how soon to look again).
#[cfg_attr(not(test), allow(dead_code))]
pub fn next_due(t: &Timeline, now: NaiveDateTime) -> Option<NaiveDateTime> {
    t.entries.iter().filter(|e| !e.is_event() && !e.done).filter_map(due_at).filter(|at| *at > now).min()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::FeedEntry;

    fn entry(id: i64, at: &str) -> FeedEntry {
        FeedEntry { id, kind: "review".into(), title: Some(format!("n{id}")), at: at.into(), ..Default::default() }
    }

    fn now() -> DateTime<Utc> {
        DateTime::parse_from_rfc3339("2026-12-02T19:15:00Z").unwrap().with_timezone(&Utc)
    }

    #[test]
    fn first_run_shows_nothing_old() {
        let feed = NotificationFeed { items: vec![entry(4, "2026-12-02T19:14:00Z"), entry(5, "2026-12-02T19:14:30Z")], last_id: 5, badge: 0 };
        let (show, last) = select(None, &feed, now());
        assert!(show.is_empty());
        assert_eq!(last, 5);
    }

    #[test]
    fn shows_new_recent_ones_once_in_order() {
        let feed = NotificationFeed {
            items: vec![entry(7, "2026-12-02T19:14:00Z"), entry(6, "2026-12-02T19:10:00Z"), entry(6, "2026-12-02T19:10:00Z"), entry(5, "2026-12-02T19:00:00Z")],
            last_id: 7,
            badge: 1,
        };
        let (show, last) = select(Some(5), &feed, now());
        assert_eq!(show.iter().map(|e| e.id).collect::<Vec<_>>(), vec![6, 7]);
        assert_eq!(last, 7);
        let (again, last2) = select(Some(last), &feed, now());
        assert!(again.is_empty());
        assert_eq!(last2, 7);
    }

    #[test]
    fn skips_stale_and_handles_a_reset_brain() {
        let feed = NotificationFeed { items: vec![entry(9, "2026-12-02T18:00:00+00:00"), entry(10, "2026-12-02T13:10:00-06:00")], last_id: 10, badge: 0 };
        let (show, _) = select(Some(8), &feed, now());
        assert_eq!(show.iter().map(|e| e.id).collect::<Vec<_>>(), vec![10], "an hour-old one is dropped; 13:10 CST is 19:10Z");
        let reset = NotificationFeed { items: vec![entry(2, "2026-12-02T19:14:00Z")], last_id: 2, badge: 0 };
        let (show, last) = select(Some(40), &reset, now());
        assert!(show.is_empty());
        assert_eq!(last, 2);
    }

    fn reminder(id: &str, due: &str, time: Option<&str>) -> TimelineEntry {
        TimelineEntry {
            id: id.into(),
            kind: "reminder".into(),
            title: format!("T {id}"),
            due: Some(due.into()),
            due_time: time.map(str::to_string),
            item_id: Some(id.into()),
            ..Default::default()
        }
    }

    #[test]
    fn snooze_targets() {
        let at = |h: u32, m: u32| NaiveDate::from_ymd_opt(2026, 12, 2).unwrap().and_hms_opt(h, m, 0).unwrap();
        let d = |n: u32| NaiveDate::from_ymd_opt(2026, 12, n).unwrap();
        assert_eq!(snooze_target("1h", at(15, 2), None), (d(2), "16:05".into()));
        assert_eq!(snooze_target("1h", at(15, 10), None), (d(2), "16:10".into()));
        assert_eq!(snooze_target("1h", at(23, 30), None), (d(3), "00:30".into()));
        assert_eq!(snooze_target("tonight", at(13, 0), None), (d(2), "19:00".into()));
        assert_eq!(snooze_target("tonight", at(20, 0), None), (d(2), "21:00".into()));
        assert_eq!(snooze_target("tomorrow", at(13, 0), Some("15:00")), (d(3), "15:00".into()));
        assert_eq!(snooze_target("tomorrow", at(13, 0), None), (d(3), "09:00".into()));
    }

    #[test]
    fn due_toasts_fire_once_inside_the_window() {
        let mut ev = reminder("e", "2026-12-02", Some("15:00"));
        ev.kind = "event".into();
        let mut done = reminder("d", "2026-12-02", Some("15:00"));
        done.done = true;
        let t = Timeline {
            date: "2026-12-02".into(),
            entries: vec![
                reminder("a", "2026-12-02", Some("15:00")),
                reminder("b", "2026-12-02", Some("16:00")),
                reminder("c", "2026-12-02", None),
                reminder("old", "2026-12-02", Some("14:30")),
                ev,
                done,
            ],
            ..Default::default()
        };
        let at = |h: u32, m: u32| NaiveDate::from_ymd_opt(2026, 12, 2).unwrap().and_hms_opt(h, m, 0).unwrap();
        assert!(due_now(&t, at(14, 59), &HashSet::new()).iter().all(|d| d.entry_id != "a"));
        let now = at(15, 2);
        let due = due_now(&t, now, &HashSet::new());
        assert_eq!(due.iter().map(|d| d.entry_id.as_str()).collect::<Vec<_>>(), vec!["a"]);
        assert_eq!(due[0].body, "3:00 PM");
        let fired: HashSet<String> = due.iter().map(|d| d.key.clone()).collect();
        assert!(due_now(&t, now, &fired).is_empty(), "fires once");
        assert_eq!(next_due(&t, now), Some(at(16, 0)));
        // moved to 15:30 → a new key, fires again then
        let mut moved = t.clone();
        moved.entries[0].due_time = Some("15:30".into());
        assert_eq!(due_now(&moved, at(15, 31), &fired).len(), 1);
    }
}
