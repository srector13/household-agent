//! What the People page shows: pinned faces, who needs you, everyone else, and one person as cards of
//! lines. Each thing is on their page once. Pure functions.

use std::collections::HashSet;

use chrono::{NaiveDate, NaiveDateTime};
use slint::{Color, ModelRc, SharedString, VecModel};

use crate::lists::Marks;
use crate::models::*;
use crate::present::{self, Facts};
use crate::{Block, Line, Meta, NeedRow, PersonRow, PinFace, PinRow, blocks, photos};

const GREY: Color = Color::from_rgb_u8(0x8A, 0x8A, 0x8A);

fn s(v: impl Into<SharedString>) -> SharedString {
    v.into()
}

/// "just now", "21 min ago", "2 h ago", "yesterday", "3 days ago", then "Dec 3" (as on the iPhone).
pub fn ago(at: NaiveDateTime, now: NaiveDateTime) -> String {
    let mins = (now - at).num_minutes();
    match mins {
        m if m < 1 => "just now".into(),
        m if m < 60 => format!("{m} min ago"),
        m if m < 1440 => format!("{} h ago", m / 60),
        m if m < 2880 => "yesterday".into(),
        m if m < 14 * 1440 => format!("{} days ago", m / 1440),
        _ => at.format("%b %-d").to_string(),
    }
}

fn ago_iso(at: Option<&str>, now: NaiveDateTime) -> Option<String> {
    at.and_then(present::local).map(|a| ago(a, now))
}

fn join(parts: impl IntoIterator<Item = Option<String>>) -> String {
    parts.into_iter().flatten().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" · ")
}

fn talked(p: &Person, now: NaiveDateTime) -> Option<String> {
    if p.mentioned {
        return None;
    }
    ago_iso(p.last_talked.as_deref().or(p.last.as_deref()), now).map(|a| format!("Talked {a}"))
}

fn who_words(p: &Person) -> Option<String> {
    p.relationship_short.clone().or_else(|| p.section_label.clone()).or_else(|| p.relationship.clone()).filter(|r| !r.is_empty()).map(|r| present::sentence(&r))
}

/// "Provider · 1 open", "Brother-in-law · Talked 5 days ago".
pub fn caption(p: &Person, now: NaiveDateTime) -> String {
    let soon = p.next_date.as_ref().and_then(|d| d.days.filter(|n| (0..=30).contains(n)).map(|n| format!("{} {}", d.label, present::in_days(n).to_lowercase())));
    let then = if p.between_you > 0 { Some(format!("{} open", p.between_you)) } else { soon.or_else(|| talked(p, now)) };
    join([who_words(p), then])
}

/// The pinned ones in your order, four to a row.
pub fn pins(people: &[Person]) -> Vec<PinRow> {
    let mut p: Vec<&Person> = people.iter().filter(|p| p.pinned).collect();
    p.sort_by_key(|p| p.pin_order.unwrap_or(i64::MAX));
    p.chunks(4)
        .map(|row| PinRow {
            faces: ModelRc::new(VecModel::from(
                row.iter()
                    .map(|p| PinFace { key: s(p.key.clone()), label: s(p.label.clone()), face: photos::face(&p.label, p.photo.as_deref(), p.group, 40), count: p.between_you as i32 })
                    .collect::<Vec<_>>(),
            )),
        })
        .collect()
}

pub fn rest(people: &[Person], now: NaiveDateTime) -> Vec<PersonRow> {
    people.iter().filter(|p| !p.pinned).map(|p| person_row(p, now)).collect()
}

fn person_row(p: &Person, now: NaiveDateTime) -> PersonRow {
    PersonRow { key: s(p.key.clone()), label: s(p.label.clone()), sub: s(caption(p, now)), face: photos::face(&p.label, p.photo.as_deref(), p.group, 32) }
}

/// By name, relationship or name in Contacts.
pub fn found(people: &[Person], query: &str, now: NaiveDateTime) -> Vec<PersonRow> {
    let words: Vec<String> = query.to_lowercase().split_whitespace().map(str::to_string).collect();
    people
        .iter()
        .filter(|p| {
            let all = [Some(p.label.as_str()), p.relationship.as_deref(), p.contact_name.as_deref(), p.section_label.as_deref()].into_iter().flatten().collect::<Vec<_>>().join(" ").to_lowercase();
            words.iter().all(|w| all.contains(w.as_str()))
        })
        .map(|p| person_row(p, now))
        .collect()
}

/// What this PC can do about it: it can't text or call, so it ticks, reminds, or shows gifts.
pub fn verb(a: &Attention) -> &'static str {
    match a.kind.as_str() {
        "date" => "Gifts",
        "callback" | "promise" if a.item_id.is_some() => "Done",
        _ => "Remind me",
    }
}

/// How a "Remind me" is worded: a question wants a text, a lapsed friend a call.
pub fn remind_how(a: &Attention) -> &'static str {
    if a.kind == "checkin" || a.kind == "callback" { "call" } else { "text" }
}

pub fn need_id(a: &Attention) -> String {
    a.nudge_id.clone().unwrap_or_else(|| format!("{}:{}", a.kind, a.key))
}

pub fn needs(attention: &[Attention], all: bool, now: NaiveDateTime) -> Vec<NeedRow> {
    let few = if all || attention.len() <= 4 { attention.len() } else { 3 };
    attention
        .iter()
        .take(few)
        .map(|a| {
            let asked = a.question_short.as_deref().filter(|q| !q.is_empty()).map(|q| format!("“{q}”"));
            NeedRow {
                id: s(need_id(a)),
                key: s(a.key.clone()),
                title: s(a.title.clone()),
                sub: s(join([asked.or_else(|| Some(a.subtitle.clone())), ago_iso(a.at.as_deref(), now)])),
                face: photos::face(&a.label, a.photo.as_deref(), false, 32),
                action: s(verb(a)),
                more: a.nudge_id.is_some(),
            }
        })
        .collect()
}

pub fn header(d: &PersonDetail, listed: Option<&Person>, now: NaiveDateTime) -> String {
    let whole = d.profile.as_ref().and_then(|p| p.relationship.clone()).filter(|r| !r.is_empty()).map(|r| present::sentence(&r));
    join([whole.or_else(|| who_words(&d.person)), talked(&d.person, now).or_else(|| listed.and_then(|p| talked(p, now)))])
}

// ---- one person --------------------------------------------------------------------------------------

/// Which long groups are opened up.
#[derive(Default, Clone)]
pub struct Open(pub HashSet<String>);

impl Open {
    pub fn has(&self, id: &str) -> bool {
        self.0.contains(id)
    }
    pub fn flip(&mut self, id: &str) {
        if !self.0.remove(id) {
            self.0.insert(id.to_string());
        }
    }
}

/// The first `few`, then "Show all 9"; one more than `few` is simply shown.
fn folded(id: &str, lines: Vec<Line>, few: usize, open: &Open) -> Vec<Line> {
    let n = lines.len();
    if n <= few + 1 {
        return lines;
    }
    let id = format!("f|{id}");
    let all = open.has(&id);
    let mut out: Vec<Line> = if all { lines } else { lines.into_iter().take(few).collect() };
    out.push(blocks::link(&id, if all { "Show fewer".into() } else { format!("Show all {n}") }, ""));
    out
}

fn item_line(i: &Item, meta: Meta, late: bool, marks: &Marks) -> Line {
    let id = format!("i|{}", i.id);
    let done = marks.get(&id).copied().unwrap_or(i.is_done());
    Line {
        kind: s("row"),
        id: s(id),
        title: s(i.title.clone()),
        lead: s("ring"),
        ring: s(present::ring(late && !done, i.category.as_deref(), None)),
        done,
        sparkle: i.origin_event_id.is_some(),
        meta,
        moves: i.is_reminder(),
        own: true,
        ..Default::default()
    }
}

/// Status, then when: the page already says who, and the list isn't needed here.
fn todo_line(i: &Item, marks: &Marks, now: NaiveDateTime) -> Line {
    let today = now.date();
    let due = i.due.as_deref().and_then(present::day);
    let past = due == Some(today) && i.due_time.as_deref().is_some_and(|t| t < now.format("%H:%M").to_string().as_str());
    let overdue = i.is_open() && due.is_some_and(|d| d < today);
    let when = if past && i.is_open() { "Earlier today".into() } else { present::due_words(i.due.as_deref(), i.due_time.as_deref(), today) };
    item_line(i, present::meta(Facts { overdue, category: i.category.as_deref(), when, ..Default::default() }), overdue || past, marks)
}

fn row(id: String, title: String, glyph: &str, tint: Color, text: String) -> Line {
    Line { kind: s("row"), id: s(id), title: s(title), lead: s("glyph"), glyph: s(glyph), tint, meta: Meta { text: s(text), ..Default::default() }, ..Default::default() }
}

fn titled(title: &str, count: usize, lines: Vec<Line>) -> Option<Block> {
    if lines.is_empty() {
        return None;
    }
    Some(Block { id: s(title), title: s(title), count: s(if count > 0 { count.to_string() } else { String::new() }), ..blocks::card(lines) })
}

fn plain(t: &str) -> String {
    t.to_lowercase().chars().filter(|c| c.is_alphanumeric()).collect()
}

/// Left: Between you, Coming up, To-dos. Right: Gift ideas, About, Things to remember, Saved.
pub fn overview(d: &PersonDetail, cadence: Option<i64>, open: &Open, marks: &Marks, now: NaiveDateTime) -> (Vec<Block>, Vec<Block>) {
    let today = now.date();
    let mut between: Vec<Line> = vec![];
    if let Some(r) = &d.owes_reply {
        let title = match r.question_short.as_deref().filter(|q| !q.is_empty()) {
            Some(q) => format!("“{q}”"),
            None => format!("{} asked you something", d.person.label),
        };
        // "⋯": remind me again later, or dismiss it (the same as on its Needs attention row)
        between.push(Line { still: true, more: true, ..row(format!("q|{}", r.event_id), title, "\u{E8BD}", GREY, ago_iso(Some(&r.at), now).map(|a| format!("Asked {a}")).unwrap_or_default()) });
    }
    for c in &d.callbacks {
        let words = join([Some("Missed call".into()), ago_iso(c.at.as_deref(), now)]);
        between.push(item_line(&c.item, Meta { text: s(words), ..Default::default() }, false, marks));
    }
    between.extend(d.promises.iter().chain(&d.waiting).map(|i| todo_line(i, marks, now)));

    let coming: Vec<Line> = d
        .coming_up
        .iter()
        .filter(|c| c.kind != "date" || c.days.unwrap_or(0) <= 30)
        .map(|c| {
            if c.kind == "date" {
                let label = c.date_label.clone().unwrap_or_else(|| c.title.clone());
                let glyph = if label.to_lowercase().contains("anniversary") { "\u{EB52}" } else { "\u{E88C}" };
                let words = join([c.on.as_deref().map(present::month_day), c.days.map(present::in_days)]);
                Line { action: s("Gifts"), still: true, ..row(format!("d|{label}"), present::sentence(&label), glyph, Color::from_rgb_u8(0xD3, 0x2F, 0x5C), words) }
            } else {
                let at = c.on.as_deref().and_then(|x| if x.contains('T') { present::naive(x) } else { None });
                let day = c.on.as_deref().and_then(present::day).map(|x| present::day_words(x, today)).unwrap_or_default();
                let words = match at {
                    Some(a) if c.all_day != Some(true) => format!("{day}, {}", a.format("%-I:%M %p")),
                    _ => day,
                };
                let id = c.item_id.clone();
                Line { still: id.is_none(), ..row(format!("o|{}", id.unwrap_or_default()), c.title.clone(), "\u{E787}", present::hex_color(c.color.as_deref()).unwrap_or(GREY), words) }
            }
        })
        .collect();
    // an older brain sends every to-do in `todos` only
    let rest = if d.open_todos.is_empty() { d.todos.iter().filter(|i| i.is_open() && i.is_reminder()).collect::<Vec<_>>() } else { d.open_todos.iter().collect() };
    let todos: Vec<Line> = rest.iter().map(|i| todo_line(i, marks, now)).collect();
    let (nb, nt) = (between.len(), todos.len());
    let left = [
        titled("Between you", nb, folded("between", between, 5, open)),
        titled("Coming up", 0, folded("coming", coming, 3, open)),
        titled("To-dos", nt, folded("todos", todos, 5, open)),
    ];

    let prof = d.profile.clone().unwrap_or_default();
    let text = |sub: &str, t: String| Line { kind: s("text"), sub: s(sub), title: s(t), ..Default::default() };
    let kv = |k: &str, v: String| Line { kind: s("kv"), title: s(k), detail: s(v), ..Default::default() };
    let mut gifts: Vec<Line> = d
        .gifts
        .iter()
        .map(|g| {
            let said = g.origin.as_ref().filter(|o| !o.from_me).and_then(|o| o.sender.clone()).map(|w| format!("{w} said"));
            let when = g.created_at.as_deref().and_then(present::local).map(|a| present::day_words(a.date(), today));
            Line { moves: false, ..item_line(g, Meta { text: s(join([said, when])), ..Default::default() }, false, marks) }
        })
        .collect();
    let likes: Vec<String> = prof.gift_likes.iter().filter(|l| !l.is_empty()).map(|l| present::sentence(l)).collect();
    if !likes.is_empty() {
        gifts.push(text("Likes", likes.join(" · ")));
    }
    if !d.gifts_given.is_empty() {
        let is = open.has("f|given");
        gifts.push(blocks::fold("f|given", "Given", d.gifts_given.len(), is));
        if is {
            gifts.extend(d.gifts_given.iter().map(|g| {
                let when = g.at.as_deref().and_then(present::local).map(|a| present::day_words(a.date(), today)).unwrap_or_default();
                row(format!("o|{}", g.item_id), g.title.clone(), "\u{E88C}", GREY, when)
            }));
        }
    }
    gifts.push(blocks::link("+|idea", "Add idea", "\u{E710}"));

    let mut about: Vec<Line> = vec![];
    if !d.person.group {
        if let Some(t) = prof.summary.clone().filter(|t| !t.is_empty()) {
            about.push(text("", t));
        }
        if let Some(r) = prof.relationship.clone().or_else(|| d.person.relationship.clone()).filter(|r| !r.is_empty()) {
            about.push(kv("Relationship", present::sentence(&r)));
        }
        if !prof.also_called.is_empty() {
            about.push(kv("Also called", prof.also_called.join(", ")));
        }
        about.extend(d.dates.iter().map(|x| kv(&present::sentence(&x.label), present::month_day(x.on.as_deref().unwrap_or(&x.date)))));
        if d.person.handle.is_some() && !d.person.mentioned {
            about.push(Line { kind: s("combo"), id: s("cadence"), title: s("Keep in touch"), index: present::cadence_index(cadence), ..Default::default() });
        }
        about.push(blocks::link("+|date", "Add a date", "\u{E710}"));
    }

    let mut seen: HashSet<String> = HashSet::new();
    let mut facts: Vec<Line> = vec![];
    for f in &d.facts {
        if seen.insert(plain(&f.title)) {
            facts.push(Line { kind: s("row"), id: s(format!("o|{}", f.id)), title: s(f.title.clone()), sparkle: f.origin_event_id.is_some(), ..Default::default() });
        }
    }
    for f in &prof.facts {
        if !plain(f).is_empty() && seen.insert(plain(f)) {
            facts.push(Line { kind: s("row"), title: s(present::sentence(f)), sparkle: true, still: true, ..Default::default() });
        }
    }
    let nf = facts.len();
    let mut facts = folded("facts", facts, 5, open);
    if nf > 0 {
        facts.push(blocks::link("+|fact", "Add", "\u{E710}"));
    }
    let saved: Vec<Line> = d
        .other
        .iter()
        .map(|i| Line { moves: false, ..item_line(i, Meta { text: s(i.collection_label.clone().unwrap_or_default()), ..Default::default() }, false, marks) })
        .collect();
    let ns = saved.len();
    let right = [
        titled("Gift ideas", d.gifts.len(), gifts),
        titled("About", 0, about).map(|b| Block { link: s("Edit"), ..b }),
        titled("Things to remember", nf, facts),
        titled("Saved", ns, folded("saved", saved, 3, open)),
    ];
    (left.into_iter().flatten().collect(), right.into_iter().flatten().collect())
}

/// Texts, what they turned into, events and what got done, by day, newest first. A text and what it made
/// are one row. `limit` rows, then "Show earlier".
pub fn history(d: &PersonDetail, older: &[PersonMoment], more: bool, limit: usize, now: NaiveDateTime) -> Vec<Block> {
    let mut all: Vec<PersonMoment> = d.timeline.iter().chain(older).cloned().collect();
    if all.is_empty() {
        all = d
            .messages
            .iter()
            .map(|m| PersonMoment { kind: if m.from_me { "sent" } else { "message" }.into(), title: m.text.clone(), at: m.at.clone(), event_id: Some(m.event_id.clone()), status: Some(m.status.clone()), ..Default::default() })
            .collect();
    }
    let is_text = |m: &PersonMoment| m.kind == "message" || m.kind == "sent";
    let texts: HashSet<String> = all.iter().filter(|m| is_text(m)).filter_map(|m| m.event_id.clone()).collect();
    let made = |id: &str| {
        let mut out: Vec<&PersonMoment> = vec![];
        for m in all.iter().filter(|m| !is_text(m) && m.kind != "done" && m.event_id.as_deref() == Some(id)) {
            if !out.iter().any(|x| x.title == m.title) {
                out.push(m);
            }
        }
        out
    };
    let mut seen: HashSet<String> = HashSet::new();
    let mut rows: Vec<(Option<NaiveDateTime>, &PersonMoment)> = all
        .iter()
        .filter(|m| is_text(m) || m.kind == "done" || !m.event_id.as_ref().is_some_and(|e| texts.contains(e)))
        .filter(|m| {
            let who = if is_text(m) { m.event_id.clone() } else { m.item_id.clone() }.unwrap_or_else(|| format!("{}{}", m.at, m.title));
            seen.insert(format!("{}|{who}", if is_text(m) { "text" } else { m.kind.as_str() }))
        })
        .map(|m| (present::local(&m.at), m))
        .collect();
    rows.sort_by_key(|(at, _)| std::cmp::Reverse(*at));
    let total = rows.len();
    let mut lines: Vec<Line> = vec![];
    let mut label = String::new();
    for (at, m) in rows.into_iter().take(limit) {
        let day = at.map(|a| present::day_words(a.date(), now.date())).unwrap_or_else(|| "Earlier".into());
        if day != label {
            label = day.clone();
            lines.push(Line { kind: s("label"), title: s(day), ..Default::default() });
        }
        let time = at.map(|a| a.format("%-I:%M %p").to_string());
        let opens = m.item_id.clone();
        let line = if is_text(m) {
            let got = m.event_id.as_deref().map(made).unwrap_or_default();
            let review = m.status.as_deref() == Some("needs_review");
            let then = match got.as_slice() {
                _ if review => Some("To review".to_string()),
                [] => None,
                [one] => Some(format!("Added {}", one.title)),
                many => Some(format!("Added {} things", many.len())),
            };
            let words = m.preview.clone().filter(|p| !p.is_empty()).unwrap_or_else(|| m.title.clone());
            let id = if review { "review|".to_string() } else { format!("o|{}", got.first().and_then(|g| g.item_id.clone()).unwrap_or_default()) };
            let from = if m.kind == "sent" { Some("You".to_string()) } else { None };
            Line { still: id == "o|", ..row(id, format!("“{words}”"), "\u{E8BD}", GREY, join([from, time, then])) }
        } else {
            let (glyph, what) = match m.kind.as_str() {
                "event" => ("\u{E787}", "Event".to_string()),
                "done" => ("\u{E73E}", "Done".into()),
                _ => ("\u{E710}", m.from.as_deref().filter(|f| !f.is_empty()).map(|f| format!("From {f}")).unwrap_or_else(|| "Added".into())),
            };
            Line { still: opens.is_none(), ..row(format!("o|{}", opens.unwrap_or_default()), m.title.clone(), glyph, GREY, join([Some(what), time])) }
        };
        lines.push(line);
    }
    if total > limit || more {
        lines.push(blocks::link("earlier", "Show earlier", ""));
    }
    if lines.is_empty() { vec![] } else { vec![blocks::card(lines)] }
}

/// "Anniversary" + "Jun 14" / "6/14" / "2020-06-14" → "Anniversary: 06-14" as the brain keeps it.
pub fn date_line(what: &str, when: &str) -> Option<String> {
    let what = what.replace(':', "").trim().to_string();
    let when = when.trim();
    if what.is_empty() || when.is_empty() {
        return None;
    }
    // a leap year, so Feb 29 is a day
    let yearly = |x: &str, f: &str| NaiveDate::parse_from_str(&format!("2000 {x}"), &format!("%Y {f}")).ok();
    let day = ["%b %d", "%B %d", "%d %b", "%d %B", "%m/%d", "%m-%d"].iter().find_map(|f| yearly(when, f)).map(|d| d.format("%m-%d").to_string());
    let full = || ["%Y-%m-%d", "%m/%d/%Y", "%b %d, %Y", "%B %d, %Y"].iter().find_map(|f| NaiveDate::parse_from_str(when, f).ok()).map(|d| d.format("%Y-%m-%d").to_string());
    day.or_else(full).map(|d| format!("{}: {d}", present::sentence(&what)))
}

/// The other way round: commas, or semicolons when one of them has a comma in it.
pub fn joined(words: &[String]) -> String {
    words.join(if words.iter().any(|w| w.contains(',')) { "; " } else { ", " })
}

/// "pottery, water bottles" → each one (at the semicolons only, if there are any).
pub fn words_list(t: &str) -> Vec<String> {
    t.split(if t.contains(';') { ';' } else { ',' }).map(str::trim).filter(|x| !x.is_empty()).map(str::to_string).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use slint::Model;

    const FIX: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures");

    fn fixture<T: serde::de::DeserializeOwned>(name: &str) -> T {
        serde_json::from_slice(&std::fs::read(format!("{FIX}/{name}.json")).unwrap()).unwrap()
    }
    fn at(x: &str) -> NaiveDateTime {
        present::naive(x).unwrap()
    }
    fn lines(b: &[Block]) -> Vec<Line> {
        b.iter().flat_map(|b| b.lines.iter().collect::<Vec<_>>()).collect()
    }

    #[test]
    fn ago_in_words() {
        let now = at("2026-12-26T12:00");
        for (when, want) in [("2026-12-26T12:00", "just now"), ("2026-12-26T11:39", "21 min ago"), ("2026-12-26T10:00", "2 h ago"), ("2026-12-25T10:00", "yesterday"), ("2026-12-20T10:00", "6 days ago"), ("2026-11-03T10:00", "Nov 3")] {
            assert_eq!(ago(at(when), now), want);
        }
    }

    #[test]
    fn faces_rows_and_captions() {
        let p = |label: &str, pin: Option<i64>, open: i64| Person { key: label.into(), label: label.into(), pinned: pin.is_some(), pin_order: pin, between_you: open, relationship_short: Some("Provider".into()), ..Default::default() };
        let people = [p("Nick", None, 0), p("Sarah", Some(1), 2), p("Family group", Some(0), 0), p("Dr. Lee’s office", None, 1)];
        let faces: Vec<PinFace> = pins(&people)[0].faces.iter().collect();
        assert_eq!(faces.iter().map(|f| f.label.as_str()).collect::<Vec<_>>(), ["Family group", "Sarah"]);
        assert_eq!(faces[1].count, 2);
        let now = at("2026-12-26T12:00");
        assert_eq!(rest(&people, now)[1].sub, "Provider · 1 open");
        assert_eq!(found(&people, "lee off", now).len(), 1);
        assert_eq!(found(&people, "zz", now).len(), 0);
    }

    #[test]
    fn attention_buttons() {
        let a = |kind: &str, item: Option<&str>| Attention { kind: kind.into(), key: "k".into(), item_id: item.map(Into::into), ..Default::default() };
        assert_eq!(verb(&a("callback", Some("i"))), "Done");
        assert_eq!(verb(&a("date", None)), "Gifts");
        assert_eq!(verb(&a("reply", None)), "Remind me");
        assert_eq!(remind_how(&a("checkin", None)), "call");
        let many: Vec<Attention> = (0..6).map(|_| a("reply", None)).collect();
        assert_eq!(needs(&many, false, at("2026-12-26T12:00")).len(), 3);
        assert_eq!(needs(&many, true, at("2026-12-26T12:00")).len(), 6);
    }

    #[test]
    fn person_page_says_each_thing_once() {
        let d: PersonDetail = fixture("person_v3");
        let (l, r) = overview(&d, None, &Open::default(), &Marks::new(), at("2026-12-26T12:00"));
        let titles: Vec<String> = l.iter().chain(&r).map(|b| b.title.to_string()).collect();
        assert!(titles.contains(&"About".to_string()) && titles.contains(&"Gift ideas".to_string()));
        assert!(l.iter().chain(&r).all(|b| b.lines.row_count() > 0));
        let mut ids: Vec<String> = lines(&l).iter().filter(|x| x.id.starts_with("i|")).map(|x| x.id.to_string()).collect();
        let n = ids.len();
        ids.sort();
        ids.dedup();
        assert_eq!(n, ids.len());
    }

    #[test]
    fn long_groups_fold() {
        let many: Vec<Line> = (0..9).map(|i| Line { title: s(i.to_string()), ..Default::default() }).collect();
        let mut open = Open::default();
        let short = folded("todos", many.clone(), 5, &open);
        assert_eq!((short.len(), short[5].title.as_str()), (6, "Show all 9"));
        open.flip("f|todos");
        assert_eq!(folded("todos", many, 5, &open).last().unwrap().title, "Show fewer");
    }

    #[test]
    fn history_merges_a_text_with_what_it_made() {
        let m = |kind: &str, title: &str, at: &str, ev: &str, item: &str| PersonMoment { kind: kind.into(), title: title.into(), at: at.into(), event_id: Some(ev.into()), item_id: Some(item.into()).filter(|x: &String| !x.is_empty()), ..Default::default() };
        let d = PersonDetail { timeline: vec![m("message", "Can you grab eggs?", "2026-12-26T09:00", "e1", ""), m("added", "Pick up eggs", "2026-12-26T09:00", "e1", "i1"), m("done", "Pick up milk", "2026-12-25T09:00", "e2", "i2")], ..Default::default() };
        let l = lines(&history(&d, &[], true, 10, at("2026-12-26T12:00")));
        assert_eq!(l.iter().map(|x| x.title.to_string()).collect::<Vec<_>>(), ["Today", "“Can you grab eggs?”", "Yesterday", "Pick up milk", "Show earlier"]);
        assert_eq!(l[1].meta.text, "9:00 AM · Added Pick up eggs");
        assert_eq!(l[1].id, "o|i1");
    }

    #[test]
    fn dates_you_type() {
        for (typed, want) in [("Jun 14", "Anniversary: 06-14"), ("6/14", "Anniversary: 06-14"), ("June 14, 2015", "Anniversary: 2015-06-14"), ("Feb 29", "Anniversary: 02-29")] {
            assert_eq!(date_line("anniversary", typed).as_deref(), Some(want));
        }
        assert_eq!(date_line("Anniversary", "soon"), None);
        assert_eq!(words_list("pottery, water bottles ,"), ["pottery", "water bottles"]);
        let odd = ["Tea, green".to_string(), "Pottery".to_string()];
        assert_eq!(words_list(&joined(&odd)), odd);
    }
}
