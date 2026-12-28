//! What the Lists page shows: the left column, and the open list as cards of lines. Pure functions.

use std::collections::{HashMap, HashSet};

use chrono::{Datelike, NaiveDate, NaiveDateTime};
use slint::{Color, Image, SharedString};

use crate::models::*;
use crate::present::{self, Facts};
use crate::{Block, Line, Meta, NavLine, blocks};

pub const DONE: &str = "done";
pub const FOLD_HIDDEN: &str = "fold:hidden";
pub const FOLD_DONE: &str = "f|done";
pub const FOLD_REMOVED: &str = "f|removed";
pub const OVERDUE: &str = "overdue";

fn s(v: impl Into<SharedString>) -> SharedString {
    v.into()
}

/// What was ticked here and not settled yet: line id → done.
pub type Marks = HashMap<String, bool>;

// ---- the left column ---------------------------------------------------------------------------------

fn smart_look(key: &str) -> (&'static str, Color) {
    match key {
        "today" => ("\u{E706}", Color::default()),
        "upcoming" => ("\u{E787}", Color::from_rgb_u8(0x5B, 0x5F, 0xC7)),
        "waiting" => ("\u{F16A}", Color::from_rgb_u8(0xC2, 0x6A, 0x00)),
        _ => ("\u{E715}", Color::from_rgb_u8(0x8A, 0x8A, 0x8A)),
    }
}

pub fn saved_glyph(key: &str) -> &'static str {
    match key {
        "gift_ideas" => "\u{E88C}",
        "about_person" => "\u{E779}",
        "places" => "\u{E707}",
        "watch_read" => "\u{E714}",
        "recipes" => "\u{ED56}",
        _ => "\u{EA80}",
    }
}

/// "Waiting On" → "Waiting on": this app writes in sentence case.
pub fn smart_title(l: &SmartList) -> String {
    present::sentence(&l.title.to_lowercase())
}

pub fn list_title(l: &MyList) -> String {
    if l.title.is_empty() { l.name.clone() } else { l.title.clone() }
}

pub fn nav(o: &ListsOverview, hidden_open: bool) -> Vec<NavLine> {
    let row = |key: String, label: String, glyph: &str, tint: Color| NavLine { kind: s("row"), key: s(key), label: s(label), glyph: s(glyph), tint, ..Default::default() };
    let head = |label: &str| NavLine { kind: s("header"), label: s(label), ..Default::default() };
    let mine = |l: &MyList| NavLine {
        detail: s(l.count.to_string()),
        more: true,
        ..row(
            format!("mine:{}", l.name),
            list_title(l),
            if l.shopping { "\u{E7BF}" } else { "\u{E8FD}" },
            present::hex_color(l.color.as_deref()).unwrap_or(present::ACCENT),
        )
    };
    let mut out: Vec<NavLine> = o
        .smart
        .iter()
        .map(|l| {
            let (glyph, tint) = smart_look(&l.key);
            NavLine {
                detail: s(l.count.to_string()),
                alert: s(if l.key == "today" && l.overdue > 0 { format!("{} overdue", l.overdue) } else { String::new() }),
                ..row(format!("smart:{}", l.key), smart_title(l), glyph, tint)
            }
        })
        .collect();
    let (shown, hidden): (Vec<&MyList>, Vec<&MyList>) = o.mine.iter().filter(|l| !l.system).partition(|l| !l.hidden);
    if !shown.is_empty() || !hidden.is_empty() {
        out.push(head("Your lists"));
        out.extend(shown.into_iter().map(mine));
        if !hidden.is_empty() {
            out.push(NavLine { kind: s("fold"), key: s(FOLD_HIDDEN), label: s(format!("{} hidden", hidden.len())), open: hidden_open, ..Default::default() });
            if hidden_open {
                out.extend(hidden.into_iter().map(mine));
            }
        }
    }
    if o.saved.iter().any(|c| c.count > 0) {
        out.push(head("Saved"));
        out.extend(
            o.saved
                .iter()
                .filter(|c| c.count > 0)
                .map(|c| NavLine { detail: s(c.count.to_string()), ..row(format!("saved:{}", c.key), c.label.clone(), saved_glyph(&c.key), Color::default()) }),
        );
    }
    out.push(NavLine { kind: s("gap"), ..Default::default() });
    let done = if o.done_today > 0 { format!("{} today", o.done_today) } else { String::new() };
    out.push(NavLine { detail: s(done), small: true, ..row(DONE.into(), "Completed".into(), "\u{E73E}", Color::from_rgb_u8(0x8A, 0x8A, 0x8A)) });
    out
}

/// The key is still there (a list can be renamed or deleted in Reminders).
pub fn key_exists(o: &ListsOverview, key: &str) -> bool {
    match key.split_once(':') {
        Some(("smart", k)) => o.smart.iter().any(|l| l.key == k),
        Some(("mine", n)) => o.mine.iter().any(|l| l.name == n),
        Some(("saved", k)) => o.saved.iter().any(|c| c.key == k),
        _ => key == DONE,
    }
}

/// The page opens on the first of your lists.
pub fn default_key(o: &ListsOverview) -> String {
    let mine = o.mine.iter().find(|l| !l.hidden && !l.system).map(|l| format!("mine:{}", l.name));
    mine.unwrap_or_else(|| "smart:today".into())
}

/// Moves `name` one up or down among the lists you see; the whole order to send, or None at the end.
pub fn moved(o: &ListsOverview, name: &str, up: bool) -> Option<Vec<String>> {
    let mut names: Vec<String> = o.mine.iter().filter(|l| !l.system && !l.hidden).map(|l| l.name.clone()).collect();
    let i = names.iter().position(|n| n == name)?;
    let j = if up { i.checked_sub(1)? } else { i + 1 };
    if j >= names.len() {
        return None;
    }
    // shopping lists stay first as a group: a swap across the two groups would do nothing
    let shops = |n: &str| o.mine.iter().find(|l| l.name == n).is_some_and(|l| l.shopping);
    if shops(&names[i]) != shops(&names[j]) {
        return None;
    }
    names.swap(i, j);
    Some(names)
}

/// A list's colour as words: darkened (or lightened) until it reads against the page, 3 to 1.
pub fn stroke(c: Color, dark: bool) -> Color {
    fn lum(c: Color) -> f32 {
        let f = |v: u8| {
            let v = v as f32 / 255.0;
            if v <= 0.03928 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
        };
        0.2126 * f(c.red()) + 0.7152 * f(c.green()) + 0.0722 * f(c.blue())
    }
    let page = if dark { 0.0203 } else { 0.947 };
    let ok = |c: Color| {
        let l = lum(c);
        (f32::max(l, page) + 0.05) / (f32::min(l, page) + 0.05) >= 3.0
    };
    let mut out = c;
    for _ in 0..20 {
        if ok(out) {
            break;
        }
        let f = |v: u8| if dark { v as f32 + (255.0 - v as f32) * 0.1 } else { v as f32 * 0.93 };
        out = Color::from_rgb_u8(f(out.red()) as u8, f(out.green()) as u8, f(out.blue()) as u8);
    }
    out
}

// ---- grouping ----------------------------------------------------------------------------------------

/// The "Group by" choices of a list ("" = none), the usual one first in `usual_group`.
pub fn groupings(key: &str, shopping: bool) -> Vec<&'static str> {
    match key.split_once(':') {
        Some(("smart", _)) => vec!["day", "person", "list"],
        Some(("mine", _)) if !shopping => vec!["day", "person"],
        _ => vec![],
    }
}

pub fn usual_group(key: &str) -> &'static str {
    match key {
        "smart:waiting" => "person",
        "smart:someday" => "list",
        _ => "day",
    }
}

#[derive(Clone, Copy, PartialEq)]
enum When {
    /// The label says it.
    No,
    /// Under a day: the time.
    Time,
    /// Under Overdue and a month: the day and the time.
    Date,
    /// Under a person or a list: everything, "Overdue" too.
    Full,
}

struct Group<'a> {
    title: String,
    detail: String,
    overdue: bool,
    when: When,
    rows: Vec<&'a TimelineEntry>,
}

fn list_of(e: &TimelineEntry) -> String {
    e.list.clone().or_else(|| e.calendar.clone()).filter(|l| !l.is_empty()).unwrap_or_else(|| "Reminders".into())
}

fn month(d: NaiveDate, today: NaiveDate) -> String {
    d.format(if d.year() == today.year() { "%B" } else { "%B %Y" }).to_string()
}

fn grouped<'a>(entries: &'a [TimelineEntry], by: &str, today: NaiveDate) -> Vec<Group<'a>> {
    let mut out: Vec<(i64, Group)> = vec![];
    let mut put = |rank: i64, title: String, detail: String, overdue: bool, when: When, e: &'a TimelineEntry| {
        match out.iter_mut().find(|(r, g)| *r == rank && g.title == title) {
            Some((_, g)) => g.rows.push(e),
            None => out.push((rank, Group { title, detail, overdue, when, rows: vec![e] })),
        }
    };
    for e in entries {
        match by {
            "person" => match e.person.as_ref().filter(|p| !p.label.is_empty()) {
                Some(p) => put(0, p.label.clone(), String::new(), false, When::Full, e),
                None => put(1, "Just you".into(), String::new(), false, When::Full, e),
            },
            "list" => put(0, list_of(e), String::new(), false, When::Full, e),
            _ => {
                let day = e.due.as_deref().or(e.start.as_deref()).and_then(present::day);
                let Some(d) = day else {
                    put(i64::MAX, "No date".into(), String::new(), false, When::No, e);
                    continue;
                };
                let short = || d.format("%b %-d").to_string();
                match (d - today).num_days() {
                    n if n < 0 => put(-1, "Overdue".into(), String::new(), true, When::Date, e),
                    0 => put(0, "Today".into(), String::new(), false, When::Time, e),
                    1 => put(1, "Tomorrow".into(), short(), false, When::Time, e),
                    n if n <= 6 => put(n, d.format("%A").to_string(), short(), false, When::Time, e),
                    _ => put(100 + d.year() as i64 * 12 + d.month() as i64, month(d, today), String::new(), false, When::Date, e),
                }
            }
        }
    }
    out.sort_by_key(|(r, _)| *r);
    out.into_iter().map(|(_, g)| g).collect()
}

/// What a row leaves out because the page or its label says it.
#[derive(Clone, Copy, Default)]
struct Said {
    list: bool,
    person: bool,
    waiting: bool,
}

fn entry_meta(e: &TimelineEntry, when: When, said: Said, today: NaiveDate) -> Meta {
    let time = e.due_time.as_deref().map(present::hhmm_label).unwrap_or_default();
    let words = match when {
        When::No => String::new(),
        When::Time => time,
        When::Date | When::Full => present::due_words(e.due.as_deref(), e.due_time.as_deref(), today),
    };
    let list = list_of(e);
    let who = e.person.as_ref().filter(|p| !said.person && !p.label.is_empty());
    present::meta(Facts {
        overdue: when == When::Full && present::overdue(e, today),
        category: e.category.as_deref().filter(|c| !(said.waiting && *c == "waiting")),
        when: words,
        list: if said.list { None } else { Some(&list) },
        who: who.map(|p| p.label.as_str()),
        photo: who.and_then(|p| p.photo.as_deref()),
    })
}

fn entry_line(e: &TimelineEntry, meta: Meta, marks: &Marks) -> Line {
    let id = format!("e|{}", e.id);
    let done = marks.get(&id).copied().unwrap_or(e.done);
    let todo = present::todo(e, meta);
    if e.is_event() {
        return Line { kind: s("row"), id: s(id), title: todo.title, lead: s("glyph"), glyph: s("\u{E787}"), tint: todo.tint, meta: todo.meta, sparkle: todo.sparkle, ..Default::default() };
    }
    Line {
        kind: s("row"),
        id: s(id),
        title: todo.title,
        lead: s("ring"),
        tint: todo.tint,
        ring: todo.ring,
        done,
        sparkle: todo.sparkle,
        meta: todo.meta,
        moves: true,
        own: todo.own,
        ..Default::default()
    }
}

/// Labels as the first lines of two cards of about the same height; one card when it's short.
fn in_columns(groups: Vec<Vec<Line>>) -> (Vec<Block>, Vec<Block>) {
    let total: usize = groups.iter().map(Vec::len).sum();
    let card = |lines: Vec<Line>| if lines.is_empty() { vec![] } else { vec![blocks::card(lines)] };
    if total < 9 || groups.len() < 2 {
        return (card(groups.into_iter().flatten().collect()), vec![]);
    }
    let mut cut = 1;
    let mut best = usize::MAX;
    let mut before = 0;
    for (i, g) in groups.iter().enumerate().take(groups.len() - 1) {
        before += g.len();
        let tall = before.max(total - before);
        if tall < best {
            (best, cut) = (tall, i + 1);
        }
    }
    let right = groups[cut..].iter().flatten().cloned().collect();
    let left = groups[..cut].iter().flatten().cloned().collect();
    (card(left), card(right))
}

/// A smart list or one of your to-do lists.
pub fn todos(key: &str, entries: &[TimelineEntry], by: &str, marks: &Marks, today: NaiveDate) -> (Vec<Block>, Vec<Block>) {
    let one = entries.iter().map(list_of).collect::<HashSet<_>>().len() <= 1;
    let said = Said { list: key.starts_with("mine:") || by == "list" || one, person: by == "person", waiting: key == "smart:waiting" };
    // Today's own list needs no "Today" over it when nothing else is there
    let groups = grouped(entries, by, today);
    let bare = groups.len() == 1 && !groups[0].overdue && (by == "list" || groups[0].title == "Today" || groups[0].title == "No date" || groups[0].title == "Just you");
    let cards = groups
        .into_iter()
        .map(|g| {
            let mut lines = vec![];
            if !bare {
                lines.push(Line {
                    kind: s("label"),
                    id: s(if g.overdue { OVERDUE } else { "" }),
                    title: s(g.title),
                    detail: s(g.detail),
                    alert: g.overdue,
                    link: s(if g.overdue && g.rows.len() > 1 { "Move all" } else { "" }),
                    ..Default::default()
                });
            }
            lines.extend(g.rows.iter().map(|e| entry_line(e, entry_meta(e, g.when, said, today), marks)));
            lines
        })
        .collect();
    in_columns(cards)
}

/// Everything behind "Overdue", for Move all.
pub fn late<'a>(entries: &'a [TimelineEntry], marks: &Marks, today: NaiveDate) -> Vec<&'a TimelineEntry> {
    entries
        .iter()
        .filter(|e| !e.done && marks.get(&format!("e|{}", e.id)) != Some(&true))
        .filter(|e| e.due.as_deref().and_then(present::day).is_some_and(|d| d < today))
        .collect()
}

pub fn checked_id(c: &CheckedItem) -> String {
    match c.apple_id.as_deref().filter(|_| c.item_id.is_empty()) {
        Some(a) => format!("ca|{a}"),
        None => format!("c|{}", c.item_id),
    }
}

fn checked_line(c: &CheckedItem, tint: Color, marks: &Marks) -> Line {
    let id = checked_id(c);
    let done = marks.get(&id).copied().unwrap_or(true);
    Line { kind: s("row"), id: s(id), title: s(c.title.clone()), lead: s("ring"), ring: s("list"), tint, done, settled: true, still: true, ..Default::default() }
}

/// "Completed 2 ⌄", under a to-do list.
pub fn completed_card(checked: &[CheckedItem], tint: Color, open: bool, marks: &Marks) -> Option<Block> {
    if checked.is_empty() {
        return None;
    }
    let mut lines = vec![blocks::fold(FOLD_DONE, "Completed", checked.len(), open)];
    if open {
        lines.extend(checked.iter().map(|c| checked_line(c, tint, marks)));
    }
    Some(blocks::card(lines))
}

/// A shopping list. `cards`: an aisle on each card (eight things or more), else one card with the aisle
/// under each thing. It's chosen once when the list opens, so ticking never rearranges the page.
pub fn shopping(d: &ListDetail, cards: bool, earlier_open: bool, marks: &Marks) -> (Vec<Block>, Vec<Block>) {
    let line = |e: &TimelineEntry, aisle: Option<&str>| Line {
        ring: s("list"),
        meta: Meta { text: s(aisle.unwrap_or_default()), ..Default::default() },
        moves: false,
        ticks: true,
        more: true,
        ..entry_line(e, Meta::default(), marks)
    };
    let sections: Vec<&ListSection> = d.sections.iter().filter(|x| !x.entries.is_empty()).collect();
    let (mut left, mut right) = if cards {
        let made: Vec<(Block, usize)> = sections
            .iter()
            .map(|x| {
                let mut lines = vec![Line { kind: s("label"), title: s(x.title.clone().unwrap_or_else(|| "Other".into())), ..Default::default() }];
                lines.extend(x.entries.iter().map(|e| line(e, None)));
                (blocks::card(lines), x.entries.len())
            })
            .collect();
        present::two_columns(&made)
    } else {
        let lines: Vec<Line> = sections.iter().flat_map(|x| x.entries.iter().map(|e| line(e, e.aisle.as_deref().or(x.title.as_deref())))).collect();
        (if lines.is_empty() { vec![] } else { vec![blocks::card(lines)] }, vec![])
    };
    let tint = present::hex_color(d.color.as_deref()).unwrap_or(present::ACCENT);
    let (cart, earlier): (Vec<&CheckedItem>, Vec<&CheckedItem>) = d.checked.iter().partition(|c| c.today.unwrap_or(true));
    let mut tail = vec![];
    if !cart.is_empty() {
        tail.push(Block { title: s("In cart"), count: s(cart.len().to_string()), ..blocks::card(cart.into_iter().map(|c| Line { ticks: true, still: false, ..checked_line(c, tint, marks) }).collect()) });
    }
    if !earlier.is_empty() {
        let mut lines = vec![blocks::fold(FOLD_DONE, "Bought earlier", earlier.len(), earlier_open)];
        if earlier_open {
            lines.extend(earlier.iter().map(|c| Line {
                kind: s("row"),
                id: s(format!("r|{}", c.title)),
                title: s(c.title.clone()),
                lead: s("glyph"),
                glyph: s("\u{E710}"),
                ..Default::default()
            }));
        }
        tail.push(blocks::card(lines));
    }
    if right.is_empty() { left.extend(tail) } else { right.extend(tail) }
    (left, right)
}

// ---- saved -------------------------------------------------------------------------------------------

fn saved_line(c: &SavedCard, facts: bool, marks: &Marks, picture: Option<Image>) -> Line {
    let id = format!("s|{}", c.item_id);
    let was = c.status == "done" || c.status == "loved";
    let done = marks.get(&id).copied().unwrap_or(was);
    // a gift is for someone; anything else came from someone
    let gift = c.collection.as_deref() == Some("gift_ideas");
    let known = c.who_ref.as_ref().map(|p| p.label.as_str()).or(c.who.as_deref());
    let who = if gift || facts { c.person.as_deref().or(known) } else { known }.filter(|w| !w.is_empty() && *w != "Me");
    let photo = c.who_ref.as_ref().filter(|p| Some(p.label.as_str()) == who).and_then(|p| p.photo.as_deref());
    let words = match who {
        Some(w) if gift => format!("For {w}"),
        _ => String::new(),
    };
    let text = [words, c.site.clone().unwrap_or_default()].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" · ");
    let quote = c.quote_short.as_deref().filter(|q| !q.is_empty() && !facts).map(|q| format!("“{q}”")).unwrap_or_default();
    Line {
        kind: s("row"),
        id: s(id),
        title: s(c.title.clone()),
        lead: s(if facts { "" } else { "ring" }),
        ring: s("accent"),
        done: done && !facts,
        settled: was,
        meta: present::meta(Facts { when: text, who: who.filter(|_| !gift), photo, ..Default::default() }),
        sub: s(quote),
        action: s(if c.url.as_deref().is_some_and(present::is_web_link) { "Open" } else { "" }),
        heart: s(if facts || !done { "" } else if c.status == "loved" { "on" } else { "off" }),
        has_picture: picture.is_some(),
        picture: picture.unwrap_or_default(),
        ..Default::default()
    }
}

pub fn saved(p: &SavedPage, done_open: bool, marks: &Marks, picture: impl Fn(&SavedCard) -> Option<Image>) -> Vec<Block> {
    let facts = p.tracks_status == Some(false);
    let with = |status: &str| p.cards.iter().filter(|c| facts || (if c.status.is_empty() { "want" } else { c.status.as_str() }) == status).map(|c| saved_line(c, facts, marks, picture(c))).collect::<Vec<_>>();
    let mut out = vec![];
    let open = with("want");
    if !open.is_empty() {
        out.push(blocks::card(open));
    }
    if facts {
        return out;
    }
    let (loved, done) = (with("loved"), with("done"));
    if !loved.is_empty() {
        out.push(Block { title: s("Loved"), count: s(loved.len().to_string()), ..blocks::card(loved) });
    }
    if !done.is_empty() {
        let mut lines = vec![blocks::fold(FOLD_DONE, "Done", done.len(), done_open)];
        if done_open {
            lines.extend(done);
        }
        out.push(blocks::card(lines));
    }
    out
}

// ---- completed ---------------------------------------------------------------------------------------

fn finished_at(i: &Item) -> Option<NaiveDateTime> {
    [&i.completed_at, &i.updated_at, &i.created_at].into_iter().find_map(|x| x.as_deref().and_then(present::local))
}

pub fn completed(items: &[Item], removed_open: bool, marks: &Marks, today: NaiveDate) -> Vec<Block> {
    let mut sorted: Vec<&Item> = items.iter().filter(|i| i.is_reminder()).collect();
    sorted.sort_by_key(|i| std::cmp::Reverse(finished_at(i)));
    let list = |i: &Item| i.list.clone().or_else(|| i.collection_label.clone()).unwrap_or_default();
    let mut lines: Vec<Line> = vec![];
    let mut label = String::new();
    for i in sorted.iter().filter(|i| i.is_done()) {
        let at = finished_at(i);
        let away = at.map(|a| (today - a.date()).num_days());
        let (title, detail) = match (at, away) {
            (Some(_), Some(n)) if n <= 0 => ("Today".to_string(), String::new()),
            (Some(_), Some(1)) => ("Yesterday".into(), String::new()),
            (Some(a), Some(n)) if n <= 6 => (a.format("%A").to_string(), a.format("%b %-d").to_string()),
            (Some(a), _) => (month(a.date(), today), String::new()),
            _ => ("Earlier".into(), String::new()),
        };
        if title != label {
            label = title.clone();
            lines.push(Line { kind: s("label"), title: s(title), detail: s(detail), ..Default::default() });
        }
        let id = match i.apple_id.as_deref().filter(|_| i.id.starts_with("apple:")) {
            Some(a) => format!("ca|{a}"),
            None => format!("c|{}", i.id),
        };
        let time = at.map(|a| if away.unwrap_or(9) <= 6 { a.format("%-I:%M %p").to_string() } else { a.format("%a, %b %-d").to_string() }).unwrap_or_default();
        let l = list(i);
        lines.push(Line {
            kind: s("row"),
            done: marks.get(&id).copied().unwrap_or(true),
            settled: true,
            still: id.starts_with("ca|"),
            id: s(id),
            title: s(i.title.clone()),
            lead: s("ring"),
            ring: s("accent"),
            sparkle: i.origin_event_id.is_some(),
            meta: present::meta(Facts { when: time, list: Some(&l), who: i.person.as_deref().filter(|p| *p != "Me"), ..Default::default() }),
            ..Default::default()
        });
    }
    let mut out = if lines.is_empty() { vec![] } else { vec![blocks::card(lines)] };
    let removed: Vec<&&Item> = sorted.iter().filter(|i| i.status == "cancelled" || i.status == "deleted").collect();
    if !removed.is_empty() {
        let mut lines = vec![blocks::fold(FOLD_REMOVED, "Removed", removed.len(), removed_open)];
        if removed_open {
            lines.extend(removed.iter().map(|i| {
                let l = list(i);
                Line {
                    kind: s("row"),
                    id: s(format!("x|{}", i.id)),
                    title: s(i.title.clone()),
                    lead: s("glyph"),
                    glyph: s("\u{E74D}"),
                    tint: Color::from_rgb_u8(0x8A, 0x8A, 0x8A),
                    still: true,
                    meta: present::meta(Facts { when: finished_at(i).map(|a| present::day_words(a.date(), today)).unwrap_or_default(), list: Some(&l), ..Default::default() }),
                    // only what was deleted here can come back
                    action: s(if i.status == "cancelled" { "Restore" } else { "" }),
                    ..Default::default()
                }
            }));
        }
        out.push(blocks::card(lines));
    }
    out
}

// ---- search ------------------------------------------------------------------------------------------

fn has(words: &[String], parts: &[&str]) -> bool {
    let all = parts.join(" ").to_lowercase();
    words.iter().all(|w| all.contains(w.as_str()))
}

/// Everything open that has all the words, under the list it's on.
pub fn search(all: &Everything, query: &str, marks: &Marks, today: NaiveDate) -> (Vec<Block>, Vec<Block>) {
    let words: Vec<String> = query.to_lowercase().split_whitespace().map(str::to_string).collect();
    if words.is_empty() {
        return (vec![], vec![]);
    }
    let hits: Vec<TimelineEntry> = all
        .entries
        .iter()
        .filter(|e| has(&words, &[&e.title, &list_of(e), e.person.as_ref().map(|p| p.label.as_str()).unwrap_or(""), e.notes.as_deref().unwrap_or("")]))
        .cloned()
        .collect();
    let mut groups: Vec<Vec<Line>> = vec![];
    let label = |t: &str| Line { kind: s("label"), title: s(t), ..Default::default() };
    for g in grouped(&hits, "list", today) {
        let mut lines = vec![label(&g.title)];
        lines.extend(g.rows.iter().map(|e| entry_line(e, entry_meta(e, When::Full, Said { list: true, ..Default::default() }, today), marks)));
        groups.push(lines);
    }
    let saved: Vec<Line> = all
        .saved
        .iter()
        .filter(|c| has(&words, &[&c.title, c.collection_label.as_deref().unwrap_or(""), c.who.as_deref().unwrap_or(""), c.person.as_deref().unwrap_or(""), c.quote.as_deref().unwrap_or("")]))
        .map(|c| {
            let facts = c.collection.as_deref() == Some("about_person");
            Line { sub: s(c.collection_label.clone().unwrap_or_default()), heart: s(""), ..saved_line(c, facts, marks, None) }
        })
        .collect();
    if !saved.is_empty() {
        groups.push(std::iter::once(label("Saved")).chain(saved).collect());
    }
    let item = |i: &Item, glyph: &str, prefix: &str| Line {
        kind: s("row"),
        id: s(format!("{prefix}|{}", i.id)),
        title: s(i.title.clone()),
        lead: s("glyph"),
        glyph: s(glyph),
        meta: Meta {
            text: s(i.start.as_deref().and_then(present::naive).map(|a| format!("{}, {}", present::day_words(a.date(), today), a.format("%-I:%M %p"))).unwrap_or_default()),
            ..Default::default()
        },
        ..Default::default()
    };
    for (title, items, glyph, prefix) in [("Events", &all.events, "\u{E787}", "i"), ("To review", &all.review, "\u{E715}", "review")] {
        let found: Vec<Line> = items.iter().filter(|i| has(&words, &[&i.title, i.person.as_deref().unwrap_or("")])).map(|i| item(i, glyph, prefix)).collect();
        if !found.is_empty() {
            groups.push(std::iter::once(label(title)).chain(found).collect());
        }
    }
    in_columns(groups)
}

// ---- adding ------------------------------------------------------------------------------------------

/// "milk, eggs and butter" on a shopping list is one thing per comma.
pub fn split_add(text: &str, shopping: bool) -> Vec<String> {
    let whole = present::sentence(text.trim());
    if !shopping {
        return vec![whole];
    }
    let parts: Vec<String> = whole.split(',').map(str::trim).filter(|x| !x.is_empty()).map(present::sentence).collect();
    if parts.is_empty() { vec![whole] } else { parts }
}

/// "Milk is already on the list", "Milk and Eggs are already on the list".
pub fn already(titles: &[String]) -> String {
    match titles {
        [] => String::new(),
        [one] => format!("{one} is already on the list"),
        [most @ .., last] => format!("{} and {last} are already on the list", most.join(", ")),
    }
}

/// The first shopping list you see: where "Add to Groceries" goes.
pub fn first_shop(o: &ListsOverview) -> Option<&MyList> {
    o.mine.iter().find(|l| l.shopping && !l.hidden && !l.system)
}

#[cfg(test)]
mod tests {
    use super::*;
    use slint::Model;

    const FIX: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures");

    fn fixture<T: serde::de::DeserializeOwned>(name: &str) -> T {
        serde_json::from_slice(&std::fs::read(format!("{FIX}/{name}.json")).unwrap()).unwrap()
    }
    fn entry(id: &str, title: &str, due: Option<&str>) -> TimelineEntry {
        TimelineEntry { id: id.into(), kind: "reminder".into(), title: title.into(), due: due.map(Into::into), list: Some("Household".into()), ..Default::default() }
    }
    fn lines(b: &[Block]) -> Vec<Line> {
        b.iter().flat_map(|b| b.lines.iter().collect::<Vec<_>>()).collect()
    }
    fn titles(b: &[Block]) -> Vec<String> {
        lines(b).iter().map(|l| l.title.to_string()).collect()
    }
    fn d(x: &str) -> NaiveDate {
        present::day(x).unwrap()
    }

    #[test]
    fn left_column() {
        let list = |name: &str, shopping: bool, hidden: bool, system: bool| MyList { name: name.into(), title: name.into(), shopping, hidden, system, count: 2, ..Default::default() };
        let o = ListsOverview {
            smart: vec![SmartList { key: "today".into(), title: "Today".into(), count: 6, overdue: 2 }, SmartList { key: "waiting".into(), title: "Waiting On".into(), count: 1, overdue: 0 }],
            mine: vec![list("Groceries", true, false, false), list("Household", false, false, false), list("Work", false, false, false), list("Old", false, true, false), list("⏳ Waiting on", false, true, true)],
            saved: vec![SavedSummary { key: "places".into(), label: "Places to try".into(), count: 1, ..Default::default() }, SavedSummary { key: "recipes".into(), label: "Recipes".into(), ..Default::default() }],
            done_today: 5,
        };
        let shown = |open| nav(&o, open).iter().map(|l| l.label.to_string()).collect::<Vec<_>>();
        assert_eq!(shown(false), ["Today", "Waiting on", "Your lists", "Groceries", "Household", "Work", "1 hidden", "Saved", "Places to try", "", "Completed"]);
        assert_eq!(shown(true)[7], "Old");
        let rows = nav(&o, false);
        assert_eq!(rows[0].alert, "2 overdue");
        assert_eq!(rows.last().unwrap().detail, "5 today");
        assert_eq!(moved(&o, "Work", true).unwrap(), ["Groceries", "Work", "Household"]);
        assert_eq!(moved(&o, "Household", true), None); // shopping lists stay first
        assert_eq!(moved(&o, "Work", false), None);
        assert_eq!(default_key(&o), "mine:Groceries");
        assert_eq!(default_key(&ListsOverview::default()), "smart:today");
        assert!(key_exists(&o, "mine:Old") && key_exists(&o, "done") && !key_exists(&o, "mine:Gone"));
        assert_eq!(first_shop(&o).unwrap().name, "Groceries");
    }

    #[test]
    fn grouped_by_day() {
        let e = [entry("a", "Books", Some("2026-12-24")), entry("b", "Plumber", Some("2026-12-26")), entry("c", "Eggs", Some("2026-12-27")), entry("d", "Lawn", Some("2026-12-28")), entry("e", "Taxes", Some("2027-01-20")), entry("f", "Paint", None)];
        let (l, r) = todos("mine:Household", &e, "day", &Marks::new(), d("2026-12-26"));
        let all: Vec<String> = titles(&l).into_iter().chain(titles(&r)).collect();
        assert_eq!(all, ["Overdue", "Books", "Today", "Plumber", "Tomorrow", "Eggs", "Monday", "Lawn", "January 2027", "Taxes", "No date", "Paint"]);
        assert!(!r.is_empty()); // long enough for two columns
        let first = lines(&l);
        assert_eq!(first[1].meta.text, "Thursday");
        assert_eq!(first[1].meta.status, ""); // the label says Overdue
        assert_eq!(first[0].link, ""); // one row: nothing to "Move all"
        assert_eq!(first[4].detail, "Dec 27");
        assert_eq!(late(&e, &Marks::new(), d("2026-12-26")).len(), 1);
        // a list that's only for today needs no label
        let (l, _) = todos("smart:today", &e[1..2], "day", &Marks::new(), d("2026-12-26"));
        assert_eq!(titles(&l), ["Plumber"]);
    }

    #[test]
    fn grouped_by_person_and_ticked_in_place() {
        let mut a = entry("a", "Photos", None);
        a.person = Some(PersonRef { label: "Sarah".into(), ..Default::default() });
        let e = [entry("b", "Gutters", None), a];
        let marks = Marks::from([("e|b".to_string(), true)]);
        let (l, _) = todos("mine:Household", &e, "person", &marks, d("2026-12-26"));
        assert_eq!(titles(&l), ["Sarah", "Photos", "Just you", "Gutters"]);
        let l = lines(&l);
        assert!(l[3].done && !l[1].done);
        assert_eq!(l[1].meta.who, ""); // the label says who
    }

    #[test]
    fn shopping_by_size() {
        let mut p: ListDetail = fixture("list_detail");
        p.shopping = true;
        let (one, none) = shopping(&p, false, false, &Marks::new());
        assert!(none.is_empty() && lines(&one).iter().all(|l| l.kind != "label"));
        let (l, _) = shopping(&p, true, false, &Marks::new());
        assert_eq!(lines(&l)[0].kind, "label");
        assert!(lines(&l)[1].ticks);
        assert_eq!(split_add("milk, eggs , ", true), ["Milk", "Eggs"]);
        assert_eq!(already(&["Milk".into()]), "Milk is already on the list");
        assert_eq!(already(&["Milk".into(), "Eggs".into(), "Soap".into()]), "Milk, Eggs and Soap are already on the list");
        assert_eq!(split_add("Call Jen, then Nick", false), ["Call Jen, then Nick"]);
    }

    #[test]
    fn saved_groups() {
        let card = |id: &str, status: &str| SavedCard { item_id: id.into(), title: id.into(), status: status.into(), ..Default::default() };
        let p = SavedPage { cards: vec![card("a", "want"), card("b", "done"), card("c", "loved")], ..Default::default() };
        let b = saved(&p, false, &Marks::new(), |_| None);
        assert_eq!(titles(&b), ["a", "c", "Done"]);
        assert_eq!(b[1].title, "Loved");
        assert_eq!(lines(&b)[1].heart, "on");
        let facts = SavedPage { tracks_status: Some(false), ..p };
        let l = lines(&saved(&facts, false, &Marks::new(), |_| None));
        assert!(l.len() == 3 && l.iter().all(|x| x.lead.is_empty() && x.heart.is_empty()));
    }

    #[test]
    fn completed_and_removed() {
        let it = |id: &str, status: &str, at: &str| Item { id: id.into(), title: id.into(), kind: "reminder".into(), status: status.into(), completed_at: Some(at.into()), ..Default::default() };
        let items = [it("old", "completed", "2026-11-02T12:00"), it("new", "completed", "2026-12-26T09:00"), it("gone", "cancelled", "2026-12-25T09:00")];
        let b = completed(&items, true, &Marks::new(), d("2026-12-26"));
        assert_eq!(titles(&b), ["Today", "new", "November", "old", "Removed", "gone"]);
        assert_eq!(lines(&b)[5].action, "Restore");
    }

    #[test]
    fn search_finds_everything() {
        let all: Everything = fixture("lists_all");
        let word = all.entries[0].title.split_whitespace().next().unwrap().to_string();
        let (l, r) = search(&all, &word, &Marks::new(), d("2026-12-26"));
        assert!(titles(&l).iter().chain(titles(&r).iter()).any(|t| *t == all.entries[0].title));
        assert!(search(&all, "zzzz", &Marks::new(), d("2026-12-26")).0.is_empty());
        assert!(search(&all, "  ", &Marks::new(), d("2026-12-26")).0.is_empty());
    }

    #[test]
    fn title_colour_reads() {
        let orange = Color::from_rgb_u8(0xFF, 0x95, 0x00);
        assert_ne!(stroke(orange, false), orange); // too light on white
        assert_eq!(stroke(orange, true), orange);
        let navy = Color::from_rgb_u8(0, 0, 0x60);
        assert_ne!(stroke(navy, true), navy);
    }
}
