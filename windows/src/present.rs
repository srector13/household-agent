//! Turns the brain's models into what the windows show. Pure functions, unit-tested.

use chrono::{Datelike, NaiveDate, NaiveDateTime, NaiveTime};
use slint::{Color, SharedString};

use crate::models::*;
use crate::{Day, Entry, Meta, Todo, photos};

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
                dot: w.count > 0,
            })
        })
        .collect()
}

/// A day in the words every row uses: Today, Tomorrow, Yesterday, the weekday within six days,
/// otherwise "Thu, Dec 24" (the same rule as the iPhone's DayWords).
pub fn day_words(d: NaiveDate, today: NaiveDate) -> String {
    match (d - today).num_days() {
        0 => "Today".into(),
        1 => "Tomorrow".into(),
        -1 => "Yesterday".into(),
        -6..=6 => d.format("%A").to_string(),
        _ if d.year() == today.year() => d.format("%a, %b %-d").to_string(),
        _ => d.format("%a, %b %-d, %Y").to_string(),
    }
}

/// "Tomorrow, 3:00 PM"; "" with no date.
pub fn due_words(due: Option<&str>, time: Option<&str>, today: NaiveDate) -> String {
    let Some(d) = due.and_then(day) else { return String::new() };
    let clock = time.map(hhmm_label).unwrap_or_default();
    [day_words(d, today), clock].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(", ")
}

/// What goes on the line under a to-do's title. Leave out what the page already says.
#[derive(Default, Clone)]
pub struct Facts<'a> {
    pub overdue: bool,
    /// promise | waiting | anything else
    pub category: Option<&'a str>,
    pub when: String,
    pub list: Option<&'a str>,
    pub who: Option<&'a str>,
    pub photo: Option<&'a str>,
}

/// In the one order: status · when · list · who. Only the status word is coloured.
pub fn meta(f: Facts) -> Meta {
    let who = f.who.filter(|w| !w.is_empty());
    let mut words: Vec<String> = vec![];
    let (mut status, mut ink) = ("", "");
    let mut show_who = who;
    let promise = f.category == Some("promise");
    let waiting = f.category == Some("waiting");
    if f.overdue {
        (status, ink) = ("Overdue", "red");
    } else if promise {
        (status, ink) = ("You promised", "teal");
    }
    let waiting_on = || match who {
        Some(w) => format!("Waiting on {w}"),
        None => "Waiting".to_string(),
    };
    if waiting {
        show_who = None;
        if !f.overdue {
            words.push(waiting_on());
        }
    }
    if !f.when.is_empty() {
        words.push(f.when.clone());
    }
    if f.overdue && promise {
        words.push("You promised".into());
    }
    if f.overdue && waiting {
        words.push(waiting_on());
    }
    if let Some(l) = f.list.filter(|l| !l.is_empty()) {
        words.push(l.to_string());
    }
    Meta {
        status: s(status),
        ink: s(ink),
        text: s(words.join(" · ")),
        who: s(show_who.unwrap_or_default()),
        face: show_who.map(|w| photos::face(w, f.photo, false, 20)).unwrap_or_default(),
    }
}

/// The ring's colour: red when late, teal for a promise, orange while waiting, else the list's.
pub fn ring(late: bool, category: Option<&str>, color: Option<&str>) -> &'static str {
    match category {
        _ if late => "red",
        Some("promise") => "teal",
        Some("waiting") => "orange",
        _ if color.is_some() => "list",
        _ => "accent",
    }
}

const GREY: Color = Color::from_rgb_u8(0x8E, 0x8E, 0x93);

fn tint_of(e: &TimelineEntry) -> Color {
    hex_color(e.color.as_deref()).unwrap_or(if e.is_event() { GREY } else { ACCENT })
}

/// Late, and a day has passed. Late on its own day is "Earlier today": grey words, red ring.
pub fn overdue(e: &TimelineEntry, today: NaiveDate) -> bool {
    e.late && !e.done && e.due.as_deref().and_then(day).is_some_and(|d| d < today)
}

/// On Today: the date only when it's not today's, the list only when nobody's attached.
fn today_meta(e: &TimelineEntry, today: NaiveDate) -> Meta {
    let late = overdue(e, today);
    let when = if late {
        e.due.as_deref().and_then(day).map(|d| day_words(d, today)).unwrap_or_default()
    } else if e.late && !e.done {
        "Earlier today".into()
    } else {
        String::new()
    };
    let who = e.person.as_ref().filter(|p| !p.label.is_empty());
    meta(Facts {
        overdue: late,
        category: e.category.as_deref(),
        when,
        list: if who.is_none() { e.calendar.as_deref() } else { None },
        who: who.map(|p| p.label.as_str()),
        photo: who.and_then(|p| p.photo.as_deref()),
    })
}

/// "until 5:00 PM · Ms. Lee's · Also on Family".
pub fn event_sub(e: &TimelineEntry) -> String {
    let mut parts: Vec<String> = vec![];
    if let (Some(a), Some(b)) = (e.start.as_deref().and_then(naive), e.end.as_deref().and_then(naive))
        && b > a
    {
        let until = b.format("%-I:%M %p");
        parts.push(if a.date() == b.date() { format!("until {until}") } else { format!("until {} {until}", b.format("%a")) });
    }
    if let Some(l) = e.location.as_deref().filter(|l| !l.is_empty()) {
        parts.push(l.to_string());
    }
    if !e.also_on.is_empty() {
        // its twin on the family calendar is left out of Today
        parts.push(format!("Also on {}", e.also_on.join(" & ")));
    }
    parts.join(" · ")
}

/// Under the title in the details pane: "Today, 4:00 PM – 5:00 PM · Ms. Lee's · Family · Also on Work";
/// a to-do: "Overdue · Yesterday · Household".
pub fn detail_line(e: &TimelineEntry, today: NaiveDate) -> String {
    let mut parts: Vec<String> = vec![];
    if e.is_event() {
        if let Some(a) = e.start.as_deref().and_then(naive) {
            let d = day_words(a.date(), today);
            let end = e.end.as_deref().and_then(naive).filter(|b| *b > a);
            parts.push(match end {
                _ if e.all_day => format!("{d}, all day"),
                Some(b) => format!("{d}, {} – {}", a.format("%-I:%M %p"), b.format("%-I:%M %p")),
                None => format!("{d}, {}", a.format("%-I:%M %p")),
            });
        }
        parts.extend(e.location.clone().filter(|l| !l.is_empty()));
        parts.extend(e.calendar.clone().filter(|c| !c.is_empty()));
        if !e.also_on.is_empty() {
            parts.push(format!("Also on {}", e.also_on.join(" & ")));
        }
    } else {
        if overdue(e, today) {
            parts.push("Overdue".into());
        }
        parts.push(due_words(e.due.as_deref(), e.due_time.as_deref(), today));
        parts.extend(e.list.clone().or_else(|| e.calendar.clone()));
    }
    parts.retain(|p| !p.is_empty());
    parts.join(" · ")
}

/// The words of a to-do's line as plain text (the tray panel).
fn plain(m: &Meta) -> String {
    [m.status.as_str(), m.text.as_str(), m.who.as_str()].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" · ")
}

fn is_anytime(e: &TimelineEntry) -> bool {
    !e.is_event() && e.due_time.is_none()
}

fn clock(e: &TimelineEntry) -> String {
    if e.is_event() {
        e.start.as_deref().and_then(naive).map(|d| d.format("%-I:%M %p").to_string()).unwrap_or_default()
    } else {
        e.due_time.as_deref().map(hhmm_label).unwrap_or_default()
    }
}

fn row(e: &TimelineEntry, today: NaiveDate, selected: &str) -> Entry {
    Entry {
        kind: s(if e.is_event() { "event" } else { "todo" }),
        id: s(e.id.clone()),
        time: s(clock(e)),
        ahead: !e.late && !e.past && !e.done,
        title: s(e.title.clone()),
        sub: s(if e.is_event() { event_sub(e) } else { String::new() }),
        weather: s(e.weather.clone().unwrap_or_default()),
        done: e.done,
        selected: e.id == selected,
        tint: tint_of(e),
        ring: s(if e.is_event() { "" } else { ring(e.late && !e.done, e.category.as_deref(), e.color.as_deref()) }),
        meta: if e.is_event() { Meta::default() } else { today_meta(e, today) },
        sparkle: !e.is_event() && e.origin_event_id.is_some(),
        own: e.item_id.is_some(),
    }
}

/// Which long groups are opened up.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Open {
    pub earlier: bool,
    pub due: bool,
}

pub const FOLD_EARLIER: &str = "fold:earlier";
pub const FOLD_DUE: &str = "fold:due";

fn fold(id: &str, title: String) -> Entry {
    Entry { kind: s("fold"), id: s(id), title: s(title), ..Default::default() }
}

/// Today's rows, top to bottom: all-day, what's behind you (one line each), the now line, what's due now,
/// then the rest of the day. Another day: its events and timed to-dos, then "Anytime".
pub fn today(t: &Timeline, selected: &str, open: Open) -> Vec<Entry> {
    let base = day(&t.today).or_else(|| day(&t.date)).unwrap_or_default();
    let mut rows: Vec<Entry> = t
        .all_day
        .iter()
        .enumerate()
        .map(|(i, e)| Entry { kind: s("all-day"), time: s(if i == 0 { "All day" } else { "" }), ..row(e, base, selected) })
        .collect();
    let all_day = rows.len();
    let now = naive(&t.now).filter(|_| t.is_today());
    let mut last = String::new();
    let mut push = |rows: &mut Vec<Entry>, mut r: Entry| {
        // entries at the same time say it once
        if r.time.as_str() == last && !last.is_empty() {
            r.time = s("");
        } else {
            last = r.time.to_string();
        }
        rows.push(r);
    };

    let Some(now) = now else {
        let (untimed, timed): (Vec<_>, Vec<_>) = t.entries.iter().partition(|e| is_anytime(e));
        for e in timed {
            push(&mut rows, row(e, base, selected));
        }
        for e in untimed {
            push(&mut rows, Entry { time: s("Anytime"), ahead: false, ..row(e, base, selected) });
        }
        if rows.is_empty() {
            rows.push(Entry { kind: s("empty"), title: s("Nothing planned"), ..Default::default() });
        }
        return rows;
    };

    let started = |e: &TimelineEntry| e.at.as_deref().and_then(naive).is_some_and(|at| at <= now);
    let due: Vec<&TimelineEntry> = t.entries.iter().filter(|e| e.carried && !e.done).collect();
    let others: Vec<&TimelineEntry> = t.entries.iter().filter(|e| !(e.carried && !e.done)).collect();
    let behind: Vec<&TimelineEntry> = others.iter().filter(|e| started(e)).copied().collect();

    // behind you: ended events and ticked to-dos are one line; an event still going keeps its full row
    let small = |e: &TimelineEntry| if e.is_event() { e.past } else { e.done };
    let lines = behind.iter().filter(|e| small(e)).count();
    let mut skip = if lines >= 6 && !open.earlier { lines - 3 } else { 0 };
    if lines >= 6 {
        rows.push(fold(FOLD_EARLIER, if open.earlier { "Show less".into() } else { "Show earlier".into() }));
    }
    for e in &behind {
        if small(e) {
            if skip > 0 {
                skip -= 1;
                continue;
            }
            push(&mut rows, Entry { kind: s("past"), ahead: false, ..row(e, base, selected) });
        } else {
            push(&mut rows, row(e, base, selected));
        }
    }

    rows.push(Entry { kind: s("now"), time: s(now.format("%-I:%M %p").to_string()), ..Default::default() });

    // due now: older things from other people, and all past the eighth of a long list, wait behind a fold
    let (faded, mine): (Vec<_>, Vec<_>) = due.iter().partition(|e| e.faded);
    let cut = if mine.len() > 10 { 8 } else { mine.len() };
    let hidden = faded.len() + mine.len() - cut;
    let folds = hidden >= 3;
    let shown: Vec<&&TimelineEntry> = if folds && !open.due { mine[..cut].to_vec() } else { due.iter().collect() };
    for (i, e) in shown.iter().enumerate() {
        rows.push(Entry { time: s(if i == 0 { "Due now" } else { "" }), ahead: false, ..row(e, base, selected) });
    }
    if folds {
        rows.push(fold(FOLD_DUE, if open.due { "Show less".into() } else { format!("{hidden} more") }));
    }

    let mut left = !due.is_empty();
    for e in others.iter().filter(|e| !started(e)) {
        left |= !e.done;
        push(&mut rows, row(e, base, selected));
    }
    if !left && !behind.iter().any(|e| !small(e)) {
        let nothing = rows.len() == all_day + 1;
        if nothing {
            rows.pop(); // no now line on an empty page
        }
        rows.push(Entry { kind: s("empty"), title: s("The rest of today is yours"), ..Default::default() });
    }
    rows
}

/// The first line of a model error, short enough for a settings card ("" when there's none).
pub fn short_error(e: Option<&str>) -> String {
    let line = e.unwrap_or("").lines().next().unwrap_or("").trim();
    if line.chars().count() > 90 { format!("{}…", line.chars().take(89).collect::<String>()) } else { line.to_string() }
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
/// Character budgets for the tight spots (Segoe UI at the flyout's sizes; approximate on purpose — the
/// text still elides if a wide title slips past).
pub const TOAST_TITLE: usize = 40;
pub const TOOLTIP_NEXT: usize = 24;

/// The longest of title / short (≤ 21) / tiny (≤ 12) that fits `max` characters, else the shortest
/// one there is. Titles are only shortened when they'd otherwise be cut off (same rule as the iPhone
/// widgets' ViewThatFits).
pub fn fit_title(full: &str, short: Option<&str>, tiny: Option<&str>, max: usize) -> String {
    let mut forms: Vec<&str> = vec![full];
    for f in [short, tiny].into_iter().flatten().map(str::trim) {
        if !f.is_empty() && !forms.contains(&f) {
            forms.push(f);
        }
    }
    forms.iter().find(|f| f.chars().count() <= max).unwrap_or(forms.last().unwrap()).to_string()
}

/// `fit_title` for a timeline entry.
pub fn fit(e: &TimelineEntry, max: usize) -> String {
    fit_title(&e.title, e.short_title.as_deref(), e.tiny_title.as_deref(), max)
}

/// "tomorrow" / "Thursday" / "Mon, Dec 21" for a snooze toast.
pub fn snooze_until(days: u32, today: NaiveDate) -> String {
    let d = today + chrono::Duration::days(days as i64);
    match days {
        0 | 1 => "tomorrow".into(),
        2..=6 => d.format("%A").to_string(),
        _ => d.format("%a, %b %-d").to_string(),
    }
}

pub fn upcoming(t: &Timeline) -> Upcoming {
    let base = day(&t.today).unwrap_or_default();
    let now = naive(&t.now);
    let faded = t.entries.iter().filter(|e| e.faded && !e.done).count();
    let ahead = |e: &TimelineEntry| match (e.at.as_deref().and_then(naive), now) {
        (Some(at), Some(now)) => at >= now || e.carried,
        _ => true,
    };
    let open: Vec<&TimelineEntry> = t.entries.iter().filter(|e| !e.faded && !e.done && !e.past && !is_anytime(e) && ahead(e)).collect();
    let next = open.first().map(|e| {
        let when = match (e.at.as_deref().and_then(naive), now) {
            (Some(at), Some(now)) if at > now => {
                let m = (at - now).num_minutes();
                if m < 60 { format!("Up next · in {m} min") } else if m % 60 == 0 { format!("Up next · in {} hr", m / 60) } else { format!("Up next · in {} hr {} min", m / 60, m % 60) }
            }
            _ if overdue(e, base) => "Overdue".to_string(),
            _ if e.late => "Earlier today".to_string(),
            _ => "Up next · now".to_string(),
        };
        ((*e).clone(), when)
    });
    let next_id = next.as_ref().map(|(e, _)| e.id.clone()).unwrap_or_default();
    // Later today: events. Reminders — timed or not — are all in the to-do list below.
    let later = open.iter().filter(|e| e.is_event() && e.id != next_id).take(4).map(|e| row(e, base, "")).collect();
    let todos: Vec<Todo> = today_todos(t)
        .into_iter()
        .filter(|e| !e.faded && e.id != next_id)
        .map(|e| Todo { title: s(todo_title(e, usize::MAX)), ..todo(e, today_meta(e, base)) })
        .collect();
    let more = todos.len().saturating_sub(5) + faded;
    Upcoming { next, later, anytime: todos.into_iter().take(5).collect(), more }
}

/// A to-do as a card's row.
pub fn todo(e: &TimelineEntry, meta: Meta) -> Todo {
    Todo {
        id: s(e.id.clone()),
        title: s(e.title.clone()),
        done: e.done,
        ring: s(ring(e.late && !e.done, e.category.as_deref(), e.color.as_deref())),
        tint: tint_of(e),
        meta,
        sparkle: e.origin_event_id.is_some(),
        own: e.item_id.is_some(),
        ..Default::default()
    }
}

/// Every open reminder for the day — the ones with a time later today too — overdue first, then the
/// timed ones by time, then the rest (the iPhone widget's to-do list, same order).
pub fn today_todos(t: &Timeline) -> Vec<&TimelineEntry> {
    let mut v: Vec<&TimelineEntry> = t.entries.iter().filter(|e| !e.is_event() && !e.done).collect();
    v.sort_by_key(|e| {
        let timed = e.due_time.is_some() && !e.carried && !e.late;
        (!e.late, !timed, if timed { e.at.clone().unwrap_or_default() } else { String::new() })
    });
    v
}

/// "5:00 PM Pick up dry cleaning" for a reminder later today, the plain title otherwise; the title gets
/// the form that fits in `max` characters with the time in front.
pub fn todo_title(e: &TimelineEntry, max: usize) -> String {
    match e.due_time.as_deref().filter(|_| !e.carried && !e.late).map(hhmm_label).filter(|t| !t.is_empty()) {
        Some(time) => format!("{time} {}", fit(e, max.saturating_sub(time.chars().count() + 1))),
        None => fit(e, max),
    }
}

/// "3:00 PM · Sarah asked yesterday" style subtitle for the flyout's next card.
pub fn next_sub(e: &TimelineEntry) -> String {
    let today = e.at.as_deref().and_then(day).unwrap_or_default();
    let sub = if e.is_event() { event_sub(e) } else { plain(&today_meta(e, today)) };
    [clock(e), sub].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" · ")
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

/// "Sarah" → S, "Dr. Lee's office" → DL: the first two words that start with a capital.
pub fn initials(name: &str) -> String {
    let caps: String = name.split_whitespace().filter_map(|w| w.chars().next()).filter(|c| c.is_uppercase()).take(2).collect();
    if caps.is_empty() { initial(name) } else { caps }
}

/// Where a to-do can go when the brain doesn't say (before 0.32): the same presets, from this PC's clock.
pub fn move_options(now: NaiveDateTime) -> Vec<MoveOption> {
    let today = now.date();
    let mk = |key: &str, label: &str, d: NaiveDate, t: &str| MoveOption {
        key: key.into(),
        label: label.into(),
        sub: format!("{}, {}", d.format("%a %b %-d"), hhmm_label(t)),
        due: Some(d.format("%Y-%m-%d").to_string()),
        due_time: Some(t.into()),
    };
    let ahead = |weekday: i64| {
        let n = (weekday - today.weekday().num_days_from_monday() as i64).rem_euclid(7);
        today + chrono::Duration::days(if n == 0 { 7 } else { n })
    };
    let mut v = vec![];
    if now.time() < NaiveTime::from_hms_opt(17, 30, 0).unwrap_or_default() {
        v.push(mk("tonight", "This evening", today, "19:00"));
    }
    v.push(mk("tomorrow", "Tomorrow", today + chrono::Duration::days(1), "08:00"));
    if ahead(5) > today + chrono::Duration::days(1) {
        v.push(mk("weekend", "This weekend", ahead(5), "08:00"));
    }
    v.push(mk("nextweek", "Next week", ahead(0), "08:00"));
    v
}

/// What the banner says after a move: "Moved to Tomorrow", "Moved to 5:30 PM", "Moved to Someday".
pub fn moved_to(due: Option<&str>, time: Option<&str>, today: NaiveDate) -> String {
    match due.and_then(day) {
        None => "Moved to Someday".into(),
        Some(d) if d == today && time.is_some() => format!("Moved to {}", hhmm_label(time.unwrap_or_default())),
        Some(d) => format!("Moved to {}", day_words(d, today)),
    }
}

/// A place a map can find: not "Zoom", "Phone call" or a link.
pub fn map_query(place: Option<&str>) -> Option<String> {
    const VIRTUAL: [&str; 15] = [
        "facetime", "zoom", "teams", "meet", "webex", "phone", "skype", "google", "microsoft", "call", "video", "audio", "meeting", "online",
        "virtual",
    ];
    let p = place?.trim();
    let low = p.to_lowercase();
    if p.is_empty() || low.contains("://") || low.starts_with("www.") || low.starts_with("tel:") {
        return None;
    }
    if !low.contains(' ') && low.contains('.') && low.contains('/') {
        return None;
    }
    let mut words = low.split(|c: char| !c.is_alphabetic()).filter(|w| !w.is_empty()).peekable();
    if words.peek().is_some() && words.all(|w| VIRTUAL.contains(&w)) {
        return None;
    }
    Some(p.to_string())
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

// ---- People v2 -------------------------------------------------------------------------------------

/// A brain timestamp as a local wall-clock time (handles "…Z", "+00:00" and offsets).
pub fn local(iso: &str) -> Option<NaiveDateTime> {
    chrono::DateTime::parse_from_rfc3339(iso)
        .ok()
        .map(|d| d.with_timezone(&chrono::Local).naive_local())
        .or_else(|| naive(iso))
}

/// How long since: "just now", "2h", "today", "yesterday", "Sun", "18 days".
pub fn ago(at: NaiveDateTime, now: NaiveDateTime) -> String {
    let mins = (now - at).num_minutes();
    let days = (now.date() - at.date()).num_days();
    if mins < 5 {
        "just now".into()
    } else if mins < 60 {
        format!("{mins} min")
    } else if mins < 12 * 60 {
        format!("{}h", mins / 60)
    } else if days == 0 {
        "today".into()
    } else if days == 1 {
        "yesterday".into()
    } else if days < 7 {
        at.format("%a").to_string()
    } else {
        format!("{days} days")
    }
}

/// Under a name in People: "Wife · 2h" (relationship, last talked), else the older "3 open · 2 gift ideas".
pub fn person_line(p: &Person, now: NaiveDateTime) -> String {
    let mut parts = vec![];
    if let Some(r) = p.relationship.as_deref().filter(|r| !r.is_empty()) {
        parts.push(r.to_string());
    }
    if let Some(t) = p.last_talked.as_deref().and_then(local) {
        parts.push(ago(t, now));
    }
    if parts.is_empty() { person_sub(p, None) } else { parts.join(" · ") }
}

/// "Today", "Tomorrow", "In 5 days" (it starts a line on the person page).
pub fn in_days(n: i64) -> String {
    match n {
        0 => "Today".into(),
        1 => "Tomorrow".into(),
        n => format!("In {n} days"),
    }
}

/// The weather card's two lines: "Move “Mow the lawn” to tomorrow?" and "Rain 70% Monday · Tomorrow dry,
/// 61°" (`suggest_reason` is "Tomorrow — dry, 61°").
pub fn weather_tip(reason: &str, title: &str, suggest_reason: &str) -> (String, String) {
    let whole = suggest_reason.trim().trim_end_matches('.');
    let (day, detail) = whole.split_once(" — ").unwrap_or((whole, ""));
    let day = day.trim();
    let soon = ["today", "tomorrow", "tonight"].contains(&day.to_lowercase().as_str());
    let ask = format!("Move “{title}” to {}?", if soon { day.to_lowercase() } else { day.to_string() });
    let why = reason.trim().trim_end_matches('.');
    (ask, if detail.is_empty() { why.to_string() } else { format!("{why} · {day} {}", detail.trim()) })
}

/// "1985-12-10" / "12-10" → "Dec 10".
pub fn month_day(d: &str) -> String {
    let parts: Vec<&str> = d.trim_start_matches('-').split('-').collect();
    let (m, dd) = match parts.as_slice() {
        [_, m, d] | [m, d] => (m.parse::<u32>().ok(), d.parse::<u32>().ok()),
        _ => (None, None),
    };
    match (m, dd) {
        (Some(m), Some(d)) => NaiveDate::from_ymd_opt(2000, m, d).map(|x| x.format("%b %-d").to_string()).unwrap_or_default(),
        _ => d.to_string(),
    }
}

/// Dates card: "Birthday · Dec 10" / "in 5 days · Contacts".
pub fn date_row(d: &PersonDate) -> Todo {
    let mut sub = vec![];
    if let Some(n) = d.days {
        sub.push(in_days(n));
    }
    sub.push(if d.source == "contacts" { "Contacts".to_string() } else { "learned".to_string() });
    Todo { id: s(""), title: s(format!("{} · {}", d.label, month_day(&d.date))), sub: s(sub.join(" · ")), done: false, ..Default::default() }
}

/// Coming up: "Birthday · Dec 10" / "in 5 days".
pub fn coming_row(c: &ComingUp) -> Todo {
    let mut sub = vec![];
    if let Some(n) = c.days {
        sub.push(in_days(n));
    }
    if let Some(d) = c.detail.as_deref().filter(|d| !d.is_empty()) {
        sub.push(d.to_string());
    }
    Todo { id: s(""), title: s(c.title.clone()), sub: s(sub.join(" · ")), done: false, ..Default::default() }
}

/// When on a timeline: "Today 2:14 PM", "Mon 12:00 PM", "Dec 3".
pub fn when_label(at: NaiveDateTime, now: NaiveDateTime) -> String {
    let days = (now.date() - at.date()).num_days();
    let t = at.format("%-I:%M %p");
    match days {
        0 => format!("Today {t}"),
        1 => format!("Yesterday {t}"),
        d if (-6..7).contains(&d) => format!("{} {t}", at.format("%a")),
        _ => at.format("%b %-d").to_string(),
    }
}

/// One line of someone's timeline: a message (“…”), what you sent, what was added, an event, done.
pub fn moment_row(m: &PersonMoment, now: NaiveDateTime) -> Todo {
    let quote = |t: &str| format!("“{}”", t.chars().take(120).collect::<String>());
    let title = match m.kind.as_str() {
        "message" => quote(&m.title),
        "sent" => format!("You: {}", quote(&m.title)),
        "added" => format!("Added “{}”", m.title),
        "done" => format!("Done: {}", m.title),
        _ => m.title.clone(),
    };
    let sub = local(&m.at).map(|t| when_label(t, now)).unwrap_or_default();
    Todo { id: s(m.item_id.clone().unwrap_or_default()), title: s(title), sub: s(sub), done: m.kind == "done", ..Default::default() }
}

/// Keep in touch: Off, Every week, Every 2 weeks, Every month, Every 3 months.
pub const CADENCES: [Option<i64>; 5] = [None, Some(7), Some(14), Some(30), Some(90)];

pub fn cadence_index(days: Option<i64>) -> i32 {
    match days {
        None => 0,
        Some(d) => CADENCES
            .iter()
            .enumerate()
            .skip(1)
            .min_by_key(|(_, c)| (c.unwrap_or(0) - d).abs())
            .map(|(i, _)| i as i32)
            .unwrap_or(0),
    }
}

pub fn cadence_days(i: i32) -> Option<i64> {
    CADENCES.get(i.max(0) as usize).copied().flatten()
}

// ---- Lists v2 --------------------------------------------------------------------------------------

/// Under an item on a list: who it came from ("from Sarah"), else when it's due.
pub fn list_entry_sub(e: &TimelineEntry, today: &str) -> String {
    if let Some(f) = e.from_label.as_deref().filter(|f| !f.is_empty()) {
        return format!("from {f}");
    }
    let due = due_label(e.due.as_deref(), e.due_time.as_deref(), today);
    match (due.is_empty(), e.list.as_deref()) {
        (true, Some(l)) => l.to_string(),
        (false, Some(l)) => format!("{due} · {l}"),
        _ => due,
    }
}

/// Splits aisle sections into two columns of about the same height (cards keep their order).
pub fn two_columns<T: Clone>(sections: &[(T, usize)]) -> (Vec<T>, Vec<T>) {
    let total: usize = sections.iter().map(|(_, n)| n + 2).sum();
    let (mut left, mut right) = (vec![], vec![]);
    let mut acc = 0;
    for (t, n) in sections {
        if acc * 2 < total || left.is_empty() {
            left.push(t.clone());
            acc += n + 2;
        } else {
            right.push(t.clone());
        }
    }
    (left, right)
}

/// The Windows accent (Fluent light), for lists without a color of their own.
pub const ACCENT: Color = Color::from_rgb_u8(0x00, 0x5F, 0xB8);

/// "1 thing" / "4 things".
pub fn things(n: usize) -> String {
    format!("{n} {}", if n == 1 { "thing" } else { "things" })
}

/// Only http(s) links are opened in the browser.
pub fn is_web_link(u: &str) -> bool {
    u.starts_with("https://") || u.starts_with("http://")
}

/// One row of the Lists column.
#[derive(Debug, Clone, PartialEq)]
pub struct NavRow {
    pub key: String,
    pub label: String,
    pub count: i64,
    pub header: String,
    pub dim: bool,
    pub tint: Color,
}

fn smart_tint(key: &str) -> Color {
    match key {
        "today" => Color::from_rgb_u8(0x0A, 0x7A, 0xFF),
        "upcoming" => Color::from_rgb_u8(0xE5, 0x48, 0x4D),
        "waiting" => Color::from_rgb_u8(0xF0, 0x8C, 0x00),
        _ => Color::from_rgb_u8(0x8E, 0x8E, 0x93),
    }
}

/// SMART (Today, Upcoming, Waiting On, Someday), YOUR LISTS (hidden ones last, faded), SAVED.
pub fn list_nav(o: &ListsOverview) -> Vec<NavRow> {
    let mut out = vec![];
    for (i, s) in o.smart.iter().enumerate() {
        out.push(NavRow {
            key: format!("smart:{}", s.key),
            label: s.title.clone(),
            count: s.count,
            header: if i == 0 { "SMART".into() } else { String::new() },
            dim: false,
            tint: smart_tint(&s.key),
        });
    }
    let mut mine: Vec<&MyList> = o.mine.iter().collect();
    mine.sort_by_key(|m| m.hidden); // stable: the brain's order within shown / hidden
    for (i, m) in mine.iter().enumerate() {
        out.push(NavRow {
            key: format!("mine:{}", m.name),
            label: m.name.clone(),
            count: m.count,
            header: if i == 0 { "YOUR LISTS".into() } else { String::new() },
            dim: m.hidden,
            tint: hex_color(m.color.as_deref()).unwrap_or(ACCENT),
        });
    }
    for (i, s) in o.saved.iter().enumerate() {
        out.push(NavRow {
            key: format!("saved:{}", s.key),
            label: s.label.clone(),
            count: s.count,
            header: if i == 0 { "SAVED".into() } else { String::new() },
            dim: false,
            tint: Color::from_rgb_u8(0x0E, 0x8C, 0x96),
        });
    }
    out
}

pub fn list_key_exists(o: &ListsOverview, key: &str) -> bool {
    !key.is_empty() && list_nav(o).iter().any(|r| r.key == key)
}

/// Where Lists opens: the first shopping list you haven't hidden, else Today.
pub fn default_list_key(o: &ListsOverview) -> String {
    o.mine
        .iter()
        .find(|m| m.shopping && !m.hidden)
        .map(|m| format!("mine:{}", m.name))
        .unwrap_or_else(|| "smart:today".into())
}

/// A file name for a downloaded link picture (stable per URL).
pub fn picture_file(url: &str) -> String {
    let h = url.bytes().fold(0xcbf29ce484222325u64, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3));
    let ext = url.rsplit('.').next().map(|e| e.split(['?', '#']).next().unwrap_or("").to_ascii_lowercase()).filter(|e| ["jpg", "jpeg", "png", "webp", "gif"].contains(&e.as_str())).unwrap_or_else(|| "img".into());
    format!("{h:016x}.{ext}")
}

/// People in section order (Family, Friends, …), each with the section title above the first one.
/// Older brains (no sections): everyone but group chats, as before, no titles.
pub fn people_rows<'a>(people: &'a [Person], sections: &[PeopleSection]) -> Vec<(&'a Person, String)> {
    if sections.is_empty() {
        return people.iter().filter(|p| !p.group).map(|p| (p, String::new())).collect();
    }
    let pos = |p: &Person| sections.iter().position(|s| Some(s.key.as_str()) == p.section.as_deref()).unwrap_or(sections.len());
    let mut sorted: Vec<&Person> = people.iter().collect();
    sorted.sort_by_key(|p| pos(p));
    let mut last = usize::MAX;
    sorted
        .into_iter()
        .map(|p| {
            let i = pos(p);
            let header = if i != last { sections.get(i).map(|s| s.title.to_uppercase()).unwrap_or_else(|| "OTHERS".into()) } else { String::new() };
            last = i;
            (p, header)
        })
        .collect()
}

/// "#FF9500" → a color (the list's own, from Reminders).
pub fn hex_color(h: Option<&str>) -> Option<Color> {
    let h = h?.trim_start_matches('#');
    if h.len() < 6 {
        return None;
    }
    let v = u32::from_str_radix(&h[..6], 16).ok()?;
    Some(Color::from_rgb_u8((v >> 16) as u8, (v >> 8) as u8, v as u8))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(s: &str) -> NaiveDateTime {
        NaiveDateTime::parse_from_str(s, "%Y-%m-%d %H:%M").unwrap()
    }

    #[test]
    fn also_on_family_in_the_event_line() {
        let e: TimelineEntry = serde_json::from_str(r#"{"id":"item:1","kind":"event","title":"Luca's haircut",
            "start":"2026-12-15T16:00:00-06:00","end":"2026-12-15T17:00:00-06:00","location":"Legacy Barber Shop",
            "also_on":["Family"]}"#).unwrap();
        assert!(event_sub(&e).ends_with("Legacy Barber Shop · Also on Family"), "{}", event_sub(&e));
        let old: TimelineEntry = serde_json::from_str(r#"{"id":"x","kind":"event","title":"Book club"}"#).unwrap();
        assert!(old.also_on.is_empty());
    }

    #[test]
    fn people_v2_helpers() {
        let now = at("2026-12-05 14:00");
        assert_eq!(ago(at("2026-12-05 13:58"), now), "just now");
        assert_eq!(ago(at("2026-12-05 12:00"), now), "2h");
        assert_eq!(ago(at("2026-12-04 09:00"), now), "yesterday");
        assert_eq!(ago(at("2026-11-29 09:00"), now), "Sun");
        assert_eq!(ago(at("2026-11-17 09:00"), now), "18 days");
        assert_eq!(month_day("1985-12-10"), "Dec 10");
        assert_eq!(month_day("--03-03"), "Mar 3");
        assert_eq!(month_day("06-14"), "Jun 14");
        let d = PersonDate { label: "Birthday".into(), date: "1985-12-10".into(), source: "contacts".into(), on: Some("2026-12-10".into()), days: Some(5) };
        let r = date_row(&d);
        assert_eq!((r.title.as_str(), r.sub.as_str()), ("Birthday · Dec 10", "In 5 days · Contacts"));
        let gone = PersonDate { label: "Surgery".into(), date: "2026-12-01".into(), source: "learned".into(), on: None, days: None };
        assert_eq!(date_row(&gone).sub.as_str(), "learned");
        assert_eq!(cadence_index(None), 0);
        assert_eq!(cadence_index(Some(14)), 2);
        assert_eq!(cadence_index(Some(28)), 3);
        assert_eq!(cadence_days(4), Some(90));
        assert_eq!(cadence_days(0), None);
        let m = PersonMoment { kind: "message".into(), title: "Can you pick up Emma at 3?".into(), at: "2026-12-05T14:14:00".into(), ..Default::default() };
        let r = moment_row(&m, at("2026-12-05 16:00"));
        assert_eq!((r.title.as_str(), r.sub.as_str()), ("“Can you pick up Emma at 3?”", "Today 2:14 PM"));
        let p = Person { label: "Sarah".into(), relationship: Some("Wife".into()), last_talked: Some("2026-12-05T12:00:00".into()), ..Default::default() };
        assert_eq!(person_line(&p, now), "Wife · 2h");
        let old = Person { label: "Nick".into(), todos: 2, ..Default::default() };
        assert_eq!(person_line(&old, now), "2 open");
    }

    #[test]
    fn fit_title_picks_the_longest_form_that_fits() {
        let (full, short, tiny) = ("Call the plumber about the sink", Some("Call plumber re: sink"), Some("Plumber sink"));
        assert_eq!(fit_title(full, short, tiny, 40), full);
        assert_eq!(fit_title(full, short, tiny, 21), "Call plumber re: sink");
        assert_eq!(fit_title(full, short, tiny, 15), "Plumber sink");
        assert_eq!(fit_title(full, short, tiny, 5), "Plumber sink");          // nothing fits: the shortest
        assert_eq!(fit_title("Milk", None, None, 2), "Milk");                 // no forms: the title
        assert_eq!(fit_title(full, Some("  "), Some(full), 10), full);       // blanks / repeats ignored
        assert_eq!(fit_title("Soccer practice", None, Some("Soccer"), 8), "Soccer"); // older brain: no short
        let e = TimelineEntry { title: full.into(), short_title: short.map(Into::into), tiny_title: tiny.map(Into::into), ..Default::default() };
        assert_eq!(fit(&e, TOOLTIP_NEXT), "Call plumber re: sink");
    }

    #[test]
    fn flyout_rows_show_the_whole_title() {
        let mut t = Timeline { date: "2026-12-05".into(), today: "2026-12-05".into(), now: "2026-12-05T08:00".into(), ..Default::default() };
        t.entries.push(TimelineEntry {
            id: "a".into(), kind: "reminder".into(), title: "Remember to pick up the dry cleaning from Main Street".into(),
            short_title: Some("Get the dry cleaning".into()), tiny_title: Some("Dry cleaning".into()), ..Default::default()
        });
        let up = upcoming(&t);
        assert_eq!(up.anytime[0].title.as_str(), "Remember to pick up the dry cleaning from Main Street", "the panel wraps; nothing is shortened");
    }

    #[test]
    fn weather_tip_and_snooze_wording() {
        assert_eq!(weather_tip("Rain 70% Monday", "Mow the lawn", "Tomorrow — dry, 61°"),
                   ("Move “Mow the lawn” to tomorrow?".to_string(), "Rain 70% Monday · Tomorrow dry, 61°".to_string()));
        assert_eq!(weather_tip("Frost Friday.", "Plant bulbs", "Thursday"), ("Move “Plant bulbs” to Thursday?".to_string(), "Frost Friday".to_string()));
        let d = NaiveDate::from_ymd_opt(2026, 12, 15).unwrap();   // a Tuesday
        assert_eq!(snooze_until(1, d), "tomorrow");
        assert_eq!(snooze_until(3, d), "Friday");
        assert_eq!(snooze_until(7, d), "Tue, Dec 22");
        assert_eq!(in_days(0), "Today");
        assert_eq!(in_days(9), "In 9 days");
    }

    #[test]
    fn lists_v2_helpers() {
        let e = TimelineEntry { title: "Oat milk".into(), from_label: Some("Sarah".into()), ..Default::default() };
        assert_eq!(list_entry_sub(&e, "2026-12-05"), "from Sarah");
        let e = TimelineEntry { title: "Renew".into(), due: Some("2026-12-05".into()), list: Some("Work".into()), ..Default::default() };
        assert_eq!(list_entry_sub(&e, "2026-12-05"), "Today · Work");
        let (l, r) = two_columns(&[("Produce", 2), ("Dairy", 2), ("Household", 2)]);
        assert_eq!((l, r), (vec!["Produce", "Dairy"], vec!["Household"]));
        let (l, r) = two_columns(&[("Only", 5)]);
        assert_eq!((l.len(), r.len()), (1, 0));
        assert_eq!(hex_color(Some("#FF9500")), Some(Color::from_rgb_u8(255, 149, 0)));
        assert_eq!(hex_color(None), None);
        let o = ListsOverview {
            smart: vec![SmartList { key: "today".into(), title: "Today".into(), count: 2, ..Default::default() }, SmartList { key: "someday".into(), title: "Someday".into(), count: 1, ..Default::default() }],
            mine: vec![
                MyList { name: "Work".into(), hidden: true, ..Default::default() },
                MyList { name: "Groceries".into(), shopping: true, count: 3, ..Default::default() },
                MyList { name: "Household".into(), ..Default::default() },
            ],
            saved: vec![SavedSummary { key: "watch_read".into(), label: "Watch & read".into(), count: 4, preview: vec![] }],
            ..Default::default()
        };
        let nav = list_nav(&o);
        assert_eq!(nav.iter().map(|r| r.key.as_str()).collect::<Vec<_>>(),
                   ["smart:today", "smart:someday", "mine:Groceries", "mine:Household", "mine:Work", "saved:watch_read"]);
        assert_eq!(nav.iter().map(|r| r.header.as_str()).collect::<Vec<_>>(), ["SMART", "", "YOUR LISTS", "", "", "SAVED"]);
        assert!(nav[4].dim && !nav[2].dim);
        assert_eq!(default_list_key(&o), "mine:Groceries");
        assert!(list_key_exists(&o, "saved:watch_read") && !list_key_exists(&o, "mine:Nope") && !list_key_exists(&o, ""));
        assert_eq!(default_list_key(&ListsOverview::default()), "smart:today");
        assert!(picture_file("https://x.com/a/bear.JPG?w=2").ends_with(".jpg"));
        assert!(picture_file("https://x.com/pic").ends_with(".img"));
        assert_ne!(picture_file("https://a/1.png"), picture_file("https://a/2.png"));
        assert!(is_web_link("https://fx.com") && !is_web_link("file:///c:/x") && !is_web_link("javascript:1"));
        assert_eq!(things(1), "1 thing");
    }

    #[test]
    fn people_grouped_by_section() {
        let p = |l: &str, s: Option<&str>| Person { key: l.to_lowercase(), label: l.into(), section: s.map(Into::into), ..Default::default() };
        let people = vec![p("Nick", Some("other")), p("Sarah", Some("family")), p("Mom", Some("family")), p("Jen", Some("friends"))];
        let secs: Vec<PeopleSection> = [("family", "Family"), ("friends", "Friends"), ("other", "Others")]
            .iter()
            .map(|(k, t)| PeopleSection { key: (*k).into(), title: (*t).into() })
            .collect();
        let rows: Vec<(String, String)> = people_rows(&people, &secs).into_iter().map(|(p, h)| (p.label.clone(), h)).collect();
        assert_eq!(rows, [("Sarah", "FAMILY"), ("Mom", ""), ("Jen", "FRIENDS"), ("Nick", "OTHERS")].map(|(a, b)| (a.to_string(), b.to_string())));
        let mut group = p("Book club", None);
        group.group = true;
        let both = [group, p("Nick", None)];
        let old = people_rows(&both, &[]);
        assert_eq!(old.len(), 1);
        assert_eq!(old[0].1, "");
    }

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
        assert!(plain.reasons_text.is_some(), "the brain says why in words");
        let gift = Proposal {
            command_id: "c1".into(),
            op: "save_to_collection".into(),
            title: "Kindle".into(),
            collection_key: Some("gift_ideas".into()),
            person: Some("Sarah".into()),
            ..Default::default()
        };
        let e = ReviewEntry { proposals: vec![gift.clone()], ..Default::default() };
        assert_eq!(review_kind(&gift), "gift");
        assert!(review_saved(&gift));
        let people = vec![Person { key: "h-1".into(), label: "Wife".into(), ..Default::default() }];
        let names = review_people(&e, &people, &["Nick".to_string()]);
        assert_eq!(names[0], "Sarah");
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
    fn tray_lists_every_reminder_for_today() {
        let t = fixture();
        let up = upcoming(&t);
        let timed: Vec<&TimelineEntry> = t.entries.iter()
            .filter(|e| !e.is_event() && !e.done && !e.faded && e.due_time.is_some() && !e.carried && !e.late)
            .collect();
        let next = up.next.as_ref().map(|(e, _)| e.id.clone()).unwrap_or_default();
        for e in timed.iter().filter(|e| e.id != next) {
            let row = up.anytime.iter().find(|r| r.id.as_str() == e.id);
            assert!(row.is_some() || up.more > 0, "{} is on the to-do list", e.title);
            if let Some(r) = row {
                assert!(r.title.starts_with(&hhmm_label(e.due_time.as_deref().unwrap())), "{}", r.title);
            }
        }
        assert!(up.later.iter().all(|r| r.kind == "event"), "later today holds events only");
        let order = today_todos(&t);
        if let Some(first) = order.first() {
            assert!(first.late || order.iter().all(|e| !e.late), "overdue first");
        }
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
        let rows = today(&t, "", Open { earlier: true, due: true });
        assert_eq!(rows.iter().filter(|r| r.kind == "now").count(), 1, "one now line on today");
        assert!(rows.iter().any(|r| r.kind == "past" && r.title == "Early swim"), "ended events are one line");
        let now = rows.iter().position(|r| r.kind == "now").unwrap();
        let lib = rows.iter().position(|r| r.title == "Return library books").expect("untimed to-dos are on the timeline");
        assert!(lib > now, "what's due now is under the now line");
        assert_eq!(rows[lib].meta.status.as_str(), "Overdue");
        assert_eq!(rows[lib].ring.as_str(), "red");
        assert_eq!(rows.iter().filter(|r| r.time == "Due now").count(), 1, "said once");
        // the fixture is regenerated with real dates: take a rainy day from its own week
        let rainy = t.week[2].date.clone();
        let w = week(&t, std::slice::from_ref(&rainy));
        assert_eq!(w.len(), 7);
        assert!(w.iter().any(|d| d.selected && d.today));
        assert!(w.iter().any(|d| d.rain && d.date == rainy.as_str()));
    }

    fn mk(id: &str, at: &str, kind: &str, time: Option<&str>) -> TimelineEntry {
        TimelineEntry {
            id: id.into(),
            kind: kind.into(),
            title: id.into(),
            at: Some(at.into()),
            start: if kind == "event" { Some(at.into()) } else { None },
            due: Some(at[..10].into()),
            due_time: time.map(str::to_string),
            ..Default::default()
        }
    }

    fn afternoon(entries: Vec<TimelineEntry>) -> Timeline {
        Timeline { date: "2026-12-02".into(), today: "2026-12-02".into(), now: "2026-12-02T13:15:00-06:00".into(), entries, ..Default::default() }
    }

    fn kinds(rows: &[Entry]) -> Vec<&str> {
        rows.iter().map(|r| r.kind.as_str()).collect()
    }

    #[test]
    fn now_line_goes_before_the_first_later_thing() {
        let mut lunch = mk("lunch", "2026-12-02T12:00:00-06:00", "event", None);
        lunch.past = true;
        let t = afternoon(vec![
            lunch,
            mk("plumber", "2026-12-02T15:00:00-06:00", "reminder", Some("15:00")),
            mk("bank", "2026-12-02T15:00:00-06:00", "reminder", Some("15:00")),
            mk("soccer", "2026-12-02T17:30:00-06:00", "event", None),
        ]);
        let rows = today(&t, "plumber", Open::default());
        assert_eq!(kinds(&rows), vec!["past", "now", "todo", "todo", "event"]);
        assert_eq!(rows[1].time, "1:15 PM");
        assert_eq!((rows[2].time.as_str(), rows[3].time.as_str()), ("3:00 PM", ""), "the same time is said once");
        assert!(rows[2].selected && rows[2].ahead && !rows[0].ahead);
        let up = upcoming(&t);
        let (next, when) = up.next.unwrap();
        assert_eq!(next.id, "plumber");
        assert_eq!(when, "Up next · in 1 hr 45 min");
        assert_eq!(up.later.len(), 1);
        assert_eq!(up.later[0].title, "soccer");
        assert_eq!(next_sub(&next), "3:00 PM");
        // another day: no now line
        let other = Timeline { date: "2026-12-03".into(), ..t };
        assert!(today(&other, "", Open::default()).iter().all(|r| r.kind != "now"));
    }

    #[test]
    fn an_event_still_going_keeps_its_whole_row() {
        let t = afternoon(vec![mk("offsite", "2026-12-02T09:00:00-06:00", "event", None)]);
        assert_eq!(kinds(&today(&t, "", Open::default())), ["event", "now"]);
    }

    #[test]
    fn long_groups_fold() {
        let mut v: Vec<TimelineEntry> = (0..7)
            .map(|i| TimelineEntry { past: true, ..mk(&format!("e{i}"), &format!("2026-12-02T0{}:00:00-06:00", i + 1), "event", None) })
            .collect();
        v.extend((0..12).map(|i| TimelineEntry { carried: true, ..mk(&format!("t{i}"), "2026-12-02T00:00:00-06:00", "reminder", None) }));
        let t = afternoon(v);
        let rows = today(&t, "", Open::default());
        assert_eq!((rows[0].id.as_str(), rows[0].title.as_str()), (FOLD_EARLIER, "Show earlier"));
        assert_eq!(rows.iter().filter(|r| r.kind == "past").count(), 3, "the latest three stay");
        assert_eq!(rows[1].title, "e4");
        assert_eq!(rows.iter().filter(|r| r.kind == "todo").count(), 8);
        let last = rows.last().unwrap();
        assert_eq!((last.id.as_str(), last.title.as_str()), (FOLD_DUE, "4 more"));
        let all = today(&t, "", Open { earlier: true, due: true });
        assert_eq!(all.iter().filter(|r| r.kind == "todo").count(), 12);
        assert_eq!(all.iter().filter(|r| r.title == "Show less").count(), 2);
    }

    #[test]
    fn nothing_left_says_so_in_full() {
        let done = TimelineEntry { past: true, ..mk("swim", "2026-12-02T07:00:00-06:00", "event", None) };
        let rows = today(&afternoon(vec![done]), "", Open::default());
        assert_eq!(kinds(&rows), ["past", "now", "empty"]);
        assert_eq!(rows[2].title, "The rest of today is yours");
        assert_eq!(kinds(&today(&afternoon(vec![]), "", Open::default())), ["empty"]);
        let tomorrow = Timeline { date: "2026-12-03".into(), ..afternoon(vec![]) };
        assert_eq!(today(&tomorrow, "", Open::default())[0].title, "Nothing planned");
        let loose = Timeline { date: "2026-12-03".into(), ..afternoon(vec![mk("call", "2026-12-03T00:00:00-06:00", "reminder", None)]) };
        assert_eq!(today(&loose, "", Open::default())[0].time, "Anytime");
    }

    #[test]
    fn the_line_under_a_todo() {
        let day = NaiveDate::from_ymd_opt(2026, 12, 2).unwrap();
        let say = |f: Facts| { let m = meta(f); (m.status.to_string(), m.text.to_string(), m.who.to_string()) };
        let t = |a: &str, b: &str, c: &str| (a.to_string(), b.to_string(), c.to_string());
        assert_eq!(say(Facts { overdue: true, when: "Yesterday".into(), list: Some("Household"), ..Default::default() }), t("Overdue", "Yesterday · Household", ""));
        assert_eq!(say(Facts { category: Some("promise"), who: Some("Sarah"), ..Default::default() }), t("You promised", "", "Sarah"));
        assert_eq!(say(Facts { overdue: true, category: Some("promise"), when: "Yesterday".into(), who: Some("Sarah"), ..Default::default() }), t("Overdue", "Yesterday · You promised", "Sarah"));
        assert_eq!(say(Facts { category: Some("waiting"), who: Some("Sarah"), ..Default::default() }), t("", "Waiting on Sarah", ""));
        assert_eq!(say(Facts::default()), t("", "", ""));
        assert_eq!((ring(true, Some("promise"), None), ring(false, Some("promise"), Some("#fff")), ring(false, Some("waiting"), None), ring(false, None, Some("#fff"))), ("red", "teal", "orange", "list"));
        assert_eq!(day_words(day - chrono::Duration::days(1), day), "Yesterday");
        assert_eq!(day_words(day + chrono::Duration::days(3), day), "Saturday");
        assert_eq!(day_words(NaiveDate::from_ymd_opt(2026, 12, 24).unwrap(), day), "Thu, Dec 24");
        assert_eq!(due_words(Some("2026-12-03"), Some("15:00"), day), "Tomorrow, 3:00 PM");
        // late, but only since this morning
        let mut e = mk("pills", "2026-12-02T09:00:00-06:00", "reminder", Some("09:00"));
        e.late = true;
        assert!(!overdue(&e, day));
        assert_eq!(today_meta(&e, day).text, "Earlier today");
    }

    #[test]
    fn moves_names_and_places() {
        let day = NaiveDate::from_ymd_opt(2026, 12, 2).unwrap();
        assert_eq!(moved_to(None, None, day), "Moved to Someday");
        assert_eq!(moved_to(Some("2026-12-02"), Some("17:30"), day), "Moved to 5:30 PM");
        assert_eq!(moved_to(Some("2026-12-03"), Some("08:00"), day), "Moved to Tomorrow");
        let o = move_options(at("2026-12-02 13:00"));   // a Wednesday
        assert_eq!(o.iter().map(|o| o.key.as_str()).collect::<Vec<_>>(), ["tonight", "tomorrow", "weekend", "nextweek"]);
        assert_eq!((o[2].due.as_deref(), o[3].due.as_deref()), (Some("2026-12-05"), Some("2026-12-07")));
        assert_eq!(move_options(at("2026-12-04 20:00")).iter().map(|o| o.key.as_str()).collect::<Vec<_>>(), ["tomorrow", "nextweek"]);
        assert_eq!((initials("Sarah"), initials("Dr. Lee's office"), initials("nick"), initials("Family group")), ("S".into(), "DL".into(), "N".into(), "F".into()));
        for v in ["Zoom", "Phone call", "https://zoom.us/j/1", "meet.google.com/abc", "", "Google Meet"] {
            assert_eq!(map_query(Some(v)), None, "{v}");
        }
        assert_eq!(map_query(Some("Meeting House, 12 Oak St")).as_deref(), Some("Meeting House, 12 Oak St"));
    }

    #[test]
    fn repeat_and_people() {
        for i in 0..6 {
            let r = repeat_rule(i).map(|(f, n)| RepeatRule { freq: f.into(), interval: n });
            assert_eq!(repeat_index(r.as_ref()), i);
        }
        let p = Person { label: "Nick".into(), todos: 1, gifts: 2, ..Default::default() };
        assert_eq!(person_sub(&p, Some("Brother-in-law")), "Brother-in-law · 1 open · 2 gift ideas");
    }
}
