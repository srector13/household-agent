//! The app: three windows (main, tray flyout, capture palette), the brain client, timers, and the
//! actions every button calls. UI objects live on the UI thread; network calls run on a Tokio runtime
//! and hop back with `slint::invoke_from_event_loop`.

use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::future::Future;
use std::rc::Rc;
use std::sync::OnceLock;
use std::time::{Duration, SystemTime};

use anyhow::Result;
use chrono::{Local, NaiveDate, Utc};
use slint::{ComponentHandle, ModelRc, SharedString, Timer, TimerMode, VecModel};

use crate::api::{Api, ReviewEdit};
use crate::conn;
use crate::feed;
use crate::lists;
use crate::models::*;
use crate::platform::{self, Platform, Signal, Toast};
use crate::people;
use crate::photos;
use crate::present;
use crate::store::{self, Settings};
use crate::{
    CapturePalette, Face, MenuItem, LearnedCard, LearnedRow, MainWindow, PlanCardView, PlanNext, RemovedRow, ReviewCard,
    ReviewNext, ReviewProp, Step, Todo, TrayFlyout, WrapCardView,
};

static RT: OnceLock<tokio::runtime::Runtime> = OnceLock::new();

thread_local! {
    static CTX: RefCell<Option<Rc<Ctx>>> = const { RefCell::new(None) };
}

fn rt() -> &'static tokio::runtime::Runtime {
    RT.get_or_init(|| tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build().expect("tokio runtime"))
}

fn with_ctx(f: impl FnOnce(&Rc<Ctx>)) {
    let ctx = CTX.with(|c| c.borrow().clone());
    if let Some(ctx) = ctx {
        f(&ctx);
    }
}

/// Runs `fut` off the UI thread, then `done` back on it.
fn run<T: Send + 'static>(fut: impl Future<Output = T> + Send + 'static, done: impl FnOnce(&Rc<Ctx>, T) + Send + 'static) {
    rt().spawn(async move {
        let v = fut.await;
        let _ = slint::invoke_from_event_loop(move || with_ctx(|ctx| done(ctx, v)));
    });
}

fn model<T: Clone + 'static>(v: Vec<T>) -> ModelRc<T> {
    ModelRc::new(VecModel::from(v))
}

fn ss(s: impl Into<SharedString>) -> SharedString {
    s.into()
}

/// What the item-details pane is showing.
#[derive(Default, Clone)]
struct Detail {
    item_id: Option<String>,
    apple_id: Option<String>,
    due: Option<String>,
    due_time: Option<String>,
    item: Option<Item>,
    is_event: bool,
    /// The event's row on Today: its calendar, place and twin.
    event: Option<TimelineEntry>,
}

/// A to-do from any page: enough to tick, move, delete it and take that back.
#[derive(Default, Clone)]
struct Target {
    item_id: Option<String>,
    apple_id: Option<String>,
    due: Option<String>,
    due_time: Option<String>,
}

impl Target {
    fn of(e: &TimelineEntry) -> Target {
        Target { item_id: e.item_id.clone(), apple_id: e.apple_id.clone(), due: e.due.clone(), due_time: e.due_time.clone() }
    }
    fn item(i: &Item) -> Target {
        Target { item_id: Some(i.id.clone()), apple_id: None, due: i.due.clone(), due_time: i.due_time.clone() }
    }
}

enum Undo {
    Person(String),
    Nudge(String),
    /// Back to the day and time each had.
    Moved(Vec<Target>),
    Deleted(String),
    /// Ticked by the Done button of Needs attention.
    Done(String),
}

#[derive(Clone)]
enum MenuFor {
    Move(Vec<Target>),
    /// One of your lists, by name.
    List(String),
    /// A thing on a shopping list, by entry id.
    Shop(String),
    /// A Needs attention row, by its nudge id.
    Need(String),
    /// The open person's Remind me / Add / ⋯ / Edit.
    Person,
}

/// What the small typing window is for.
#[derive(Clone)]
enum Prompt {
    /// Sent to your brain as "<this> <what you typed>".
    Say(String),
    Rename,
    Profile(&'static str),
    Date,
}

#[derive(Default)]
struct State {
    settings: Settings,
    api: Option<Api>,
    /// The day Today shows (None = today on the brain's clock).
    day: Option<String>,
    timeline: Option<Timeline>,
    today: Option<Timeline>,
    weather: Option<WeatherInfo>,
    review: Vec<ReviewEntry>,
    review_count: i64,
    /// Changes made on the top review card before Add: command id → (title, who it's for).
    review_edits: HashMap<String, (Option<String>, Option<String>)>,
    /// Things the night learned, waiting for keep / ignore (oldest first).
    learned: Vec<LearnedProposal>,
    /// People you removed (Settings → Removed people).
    removed: Vec<RemovedPerson>,
    /// What the banner's button does ("Undo", or "Add anyway").
    undo: Option<Undo>,
    /// What the open pop-up menu acts on, and the moves it offers.
    menu: Option<MenuFor>,
    moves: Vec<MoveOption>,
    /// Which long groups on Today are opened up.
    open: present::Open,
    people: Vec<Person>,
    person: Option<PersonDetail>,
    /// Needs attention, most urgent first.
    attention: Vec<Attention>,
    people_query: String,
    needs_all: bool,
    person_open: people::Open,
    older: Vec<PersonMoment>,
    older_more: Option<bool>,
    history_rows: usize,
    /// `list_key` is smart:<key>, mine:<name>, saved:<key> or done.
    lists: Option<ListsOverview>,
    list_key: String,
    list_loaded: bool,
    list_entries: Vec<TimelineEntry>,
    list_detail: Option<ListDetail>,
    saved: Option<SavedPage>,
    history: Vec<Item>,
    /// Aisle cards or one card, chosen when a shopping list opens so ticking never rearranges it.
    list_cards: Option<bool>,
    /// Opened groups: Completed, Bought earlier, Removed, the hidden lists.
    list_open: HashSet<String>,
    list_query: String,
    everything: Option<Everything>,
    /// "Milk is already on the list": what "Add anyway" adds.
    list_again: Vec<String>,
    /// Link pictures for saved cards: url → downloaded file (None = couldn't load).
    saved_images: HashMap<String, Option<std::path::PathBuf>>,
    /// The entry the aisle picker is for.
    aisle_entry: Option<String>,
    /// What was ticked on People and Lists and still shows where it was (line id → done).
    marks: lists::Marks,
    marks_at: u64,
    prompt: Option<Prompt>,
    detail: Option<Detail>,
    selected_entry: String,
    /// Plan today: the cards still to decide (best first), how many were handled, what went on today,
    /// steps from "Break it down" (item id → steps), and the card the Day & time picker is for.
    plan: Vec<PlanSuggestion>,
    plan_handled: usize,
    plan_summary: Vec<(String, String)>,
    plan_steps: HashMap<String, Vec<String>>,
    plan_picking: Option<String>,
    plan_busy: bool,
    plan_breaking: bool,
    /// Wrap up: today's leftovers still to decide, and how many were handled.
    wrap: Vec<TimelineEntry>,
    wrap_handled: usize,
    wrap_busy: bool,
    fired: HashSet<String>,
    online: bool,
    /// The last try to reach the brain failed.
    unreachable: bool,
    last_sync: Option<chrono::DateTime<Local>>,
    offline_since: Option<SystemTime>,
    banner_dismissed: bool,
    dark: bool,
    hotkey: String,
    shown: bool,
}

pub struct Ctx {
    main: MainWindow,
    flyout: TrayFlyout,
    palette: CapturePalette,
    platform: Platform,
    st: RefCell<State>,
    timers: RefCell<Vec<Timer>>,
}

/// How the app was started: `--tray` (no window), `--page people`, `--open capture|ask|flyout`.
#[derive(Default)]
pub struct Launch {
    pub hidden: bool,
    pub page: Option<String>,
    pub open: Option<String>,
}

impl Launch {
    pub fn from_args(args: &[String]) -> Launch {
        let value = |flag: &str| args.iter().position(|a| a == flag).and_then(|i| args.get(i + 1)).cloned();
        Launch {
            hidden: args.iter().any(|a| a == "--tray"),
            page: value("--page").filter(|p| ["today", "people", "lists", "review", "ask", "settings"].contains(&p.as_str())),
            open: value("--open"),
        }
    }
}

pub fn start(launch: Launch) -> Result<()> {
    let start_hidden = launch.hidden;
    // The software renderer: no dependence on OpenGL drivers (VMs, remote desktop, old GPUs), and
    // plenty fast for this UI. SLINT_BACKEND still overrides it (e.g. "winit-femtovg").
    if std::env::var_os("SLINT_BACKEND").is_none() {
        let _ = slint::BackendSelector::new().backend_name("winit".into()).renderer_name("software".into()).select();
    }
    let settings = store::load();
    let main = MainWindow::new()?;
    let flyout = TrayFlyout::new()?;
    let palette = CapturePalette::new()?;
    let platform = Platform::init();
    let api = settings.server().map(Api::new);
    let hotkey = platform.hotkey_label();
    let ctx = Rc::new(Ctx {
        main,
        flyout,
        palette,
        platform,
        st: RefCell::new(State { settings, api, hotkey, ..Default::default() }),
        timers: RefCell::new(vec![]),
    });
    CTX.with(|c| *c.borrow_mut() = Some(ctx.clone()));

    wire_main(&ctx);
    wire_flyout(&ctx);
    wire_palette(&ctx);
    let font = ss(platform::icon_font());
    ctx.main.global::<crate::Theme>().set_icon_font(font.clone());
    ctx.flyout.global::<crate::Theme>().set_icon_font(font.clone());
    ctx.palette.global::<crate::Theme>().set_icon_font(font);
    apply_theme(&ctx);
    settings_to_ui(&ctx);

    // Closing the main window keeps the app running in the tray.
    ctx.main.window().on_close_requested(|| slint::CloseRequestResponse::HideWindow);
    ctx.flyout.window().on_close_requested(|| slint::CloseRequestResponse::HideWindow);
    ctx.palette.window().on_close_requested(|| slint::CloseRequestResponse::HideWindow);

    let configured = ctx.st.borrow().api.is_some();
    if !configured {
        ctx.main.set_page(ss("settings"));
        ctx.main.set_banner(ss("Connect to your brain: paste the connection code from your iPhone (Settings → Widgets & Share)."));
        ctx.main.set_banner_error(false);
    }
    if !start_hidden || !configured {
        show_main(&ctx);
    }
    load_cached(&ctx);
    if let (Some(p), true) = (&launch.page, configured) {
        nav(&ctx, p);
    }
    refresh_all(&ctx);
    start_timers(&ctx);
    match launch.open.as_deref() {
        Some("capture") => show_palette(&ctx, "capture"),
        Some("ask") => show_palette(&ctx, "ask"),
        Some("flyout") => toggle_flyout(&ctx, 1200, 0),
        _ => {}
    }
    slint::run_event_loop_until_quit()?;
    Ok(())
}

// =====================================================================================================
// timers
// =====================================================================================================

fn start_timers(ctx: &Rc<Ctx>) {
    let mut timers = ctx.timers.borrow_mut();

    // tray, menu, hotkey and toast clicks
    let t = Timer::default();
    t.start(TimerMode::Repeated, Duration::from_millis(200), || {
        with_ctx(|ctx| {
            for s in ctx.platform.poll() {
                handle_signal(ctx, s);
            }
        })
    });
    timers.push(t);

    // notifications (the brain's feed + due reminders), status line, theme
    let t = Timer::default();
    t.start(TimerMode::Repeated, Duration::from_secs(30), || {
        with_ctx(|ctx| {
            poll_feed(ctx);
            due_toasts(ctx);
            update_status(ctx);
            if ctx.st.borrow().settings.theme == "system" {
                apply_theme(ctx);
            }
        })
    });
    timers.push(t);

    // keep today fresh (flyout, due toasts, badge) and the visible page current
    let t = Timer::default();
    t.start(TimerMode::Repeated, Duration::from_secs(5 * 60), || with_ctx(refresh_all));
    timers.push(t);
}

fn handle_signal(ctx: &Rc<Ctx>, s: Signal) {
    match s {
        Signal::TrayClick { x, y } => toggle_flyout(ctx, x, y),
        Signal::OpenApp => show_main(ctx),
        Signal::Capture | Signal::Hotkey => show_palette(ctx, "capture"),
        Signal::Quit => {
            let _ = slint::quit_event_loop();
        }
        Signal::Toast { action, entry, url, choice } => {
            if entry.is_empty() {
                show_main(ctx);
                open_url(ctx, &url);
            } else {
                match action.as_str() {
                    "done" => entry_done(ctx, &entry),
                    "snooze" => entry_snooze(ctx, &entry, &choice),
                    _ => {
                        show_main(ctx);
                        nav(ctx, "today");
                        open_entry(ctx, &entry);
                    }
                }
            }
        }
    }
}

fn open_url(ctx: &Rc<Ctx>, url: &str) {
    // the morning "Learned N things" notification
    if url.starts_with("/learned") {
        ctx.main.set_review_tab(ss("learned"));
        nav(ctx, "review");
        return;
    }
    let page = if url.starts_with("/review") {
        ctx.main.set_review_tab(ss("messages"));
        "review"
    } else if url.starts_with("/people") {
        "people"
    } else if url.starts_with("/lists") || url.starts_with("/items") {
        "lists"
    } else {
        "today"
    };
    nav(ctx, page);
}

// =====================================================================================================
// windows
// =====================================================================================================

fn resolve_dark(theme: &str) -> bool {
    match theme {
        "dark" => true,
        "light" => false,
        _ => platform::system_dark(),
    }
}

fn apply_theme(ctx: &Rc<Ctx>) {
    let dark = resolve_dark(&ctx.st.borrow().settings.theme);
    ctx.st.borrow_mut().dark = dark;
    ctx.main.set_dark_mode(dark);
    ctx.flyout.set_dark_mode(dark);
    ctx.palette.set_dark_mode(dark);
}

fn show_main(ctx: &Rc<Ctx>) {
    let first = !ctx.st.borrow().shown;
    let _ = ctx.main.show();
    ctx.main.window().set_minimized(false);
    if first {
        ctx.st.borrow_mut().shown = true;
        // 1280×800, or the work area if the screen is smaller
        let scale = ctx.main.window().scale_factor();
        photos::set_scale(scale);
        let (mut w, mut h) = (1280.0_f32, 800.0_f32);
        if let Some((l, t, r, b)) = platform::work_area() {
            w = w.min((r - l) as f32 / scale - 40.0);
            h = h.min((b - t) as f32 / scale - 40.0);
        }
        let size = slint::LogicalSize::new(w.max(900.0), h.max(600.0));
        ctx.main.window().set_size(size);
        // Slint sizes a new window to its content first; set ours again once it's on screen.
        Timer::single_shot(Duration::from_millis(250), move || with_ctx(|ctx| ctx.main.window().set_size(size)));
    }
    let (mica, dark) = {
        let st = ctx.st.borrow();
        (st.settings.mica, st.dark)
    };
    if mica && !ctx.main.get_mica_on() {
        let ok = platform::apply_mica(ctx.main.window(), dark);
        ctx.main.set_mica_on(ok);
    }
}

fn toggle_flyout(ctx: &Rc<Ctx>, x: i32, _y: i32) {
    if ctx.flyout.window().is_visible() {
        let _ = ctx.flyout.hide();
        return;
    }
    fill_flyout(ctx);
    let _ = ctx.flyout.show();
    let scale = ctx.flyout.window().scale_factor();
    let (w, h) = ((380.0 * scale) as i32, (600.0 * scale) as i32);
    if let Some((left, _top, right, bottom)) = platform::work_area() {
        let px = (x - w / 2).clamp(left + 12, right - w - 12);
        ctx.flyout.window().set_position(slint::PhysicalPosition::new(px, bottom - h - 12));
    }
    ctx.flyout.invoke_focus_capture();
    // refresh what it shows
    refresh_today(ctx);
}

fn show_palette(ctx: &Rc<Ctx>, mode: &str) {
    let _ = ctx.flyout.hide();
    ctx.palette.set_mode(ss(mode));
    ctx.palette.set_text(ss(""));
    ctx.palette.set_result(ss(""));
    ctx.palette.set_result_error(false);
    ctx.palette.set_sources(model(vec![]));
    let _ = ctx.palette.show();
    let scale = ctx.palette.window().scale_factor();
    let w = (680.0 * scale) as i32;
    if let Some((left, top, right, _bottom)) = platform::work_area() {
        ctx.palette.window().set_position(slint::PhysicalPosition::new(left + (right - left - w) / 2, top + (150.0 * scale) as i32));
    }
    ctx.palette.invoke_focus_input();
}

fn show_error(ctx: &Rc<Ctx>, msg: &str) {
    ctx.main.set_banner(ss(msg));
    ctx.main.set_banner_error(true);
    ctx.main.set_banner_action(ss(""));
}

fn show_note(ctx: &Rc<Ctx>, msg: &str) {
    ctx.main.set_banner(ss(msg));
    ctx.main.set_banner_error(false);
    ctx.main.set_banner_action(ss(""));
}

/// A note with a button ("Undo") that runs `banner-act`.
fn show_note_action(ctx: &Rc<Ctx>, msg: &str, action: &str) {
    show_note(ctx, msg);
    ctx.main.set_banner_action(ss(action));
}

/// The Review badge and tray tooltip: messages to review plus learned things waiting.
fn update_badge(ctx: &Rc<Ctx>) {
    let (msgs, learned) = {
        let st = ctx.st.borrow();
        (st.review_count, st.learned.len() as i64)
    };
    let n = msgs + learned;
    ctx.main.set_review_count(n as i32);
    let mut tip = match (msgs, learned) {
        (0, 0) => "Second Brain".to_string(),
        (m, 0) => format!("Second Brain — {m} to review"),
        (0, l) => format!("Second Brain — {l} learned to look at"),
        (m, l) => format!("Second Brain — {m} to review, {l} learned"),
    };
    // "Next: 3:00 PM Plumber sink" — the short form, so it fits the tooltip's one line
    if let Some(next) = ctx.st.borrow().today.as_ref().and_then(|t| present::upcoming(t).next) {
        let time = present::next_sub(&next.0).split(" · ").next().unwrap_or("").to_string();
        let title = present::fit(&next.0, present::TOOLTIP_NEXT);
        tip = format!("{tip}\nNext: {}", [time, title].into_iter().filter(|x| !x.is_empty()).collect::<Vec<_>>().join(" "));
    }
    ctx.platform.set_tooltip(&tip.chars().take(127).collect::<String>());
}

// =====================================================================================================
// loading
// =====================================================================================================

fn api(ctx: &Rc<Ctx>) -> Option<Api> {
    ctx.st.borrow().api.clone()
}

/// GET + decode, saving the JSON for offline use; on a network error, the saved copy.
async fn fetch<T: serde::de::DeserializeOwned>(api: Api, path: String, cache: String) -> Result<(T, bool)> {
    match api.get_raw(&path).await {
        Ok(text) => {
            let v: T = crate::api::decode(text.as_bytes())?;
            store::cache_put(&cache, &text);
            Ok((v, true))
        }
        Err(e) => match store::cache_get(&cache) {
            Some((text, _)) => Ok((crate::api::decode(text.as_bytes())?, false)),
            None => Err(e),
        },
    }
}

fn load_cached(ctx: &Rc<Ctx>) {
    if let Some((text, at)) = store::cache_get("timeline-today")
        && let Ok(t) = serde_json::from_str::<Timeline>(&text) {
            let mut st = ctx.st.borrow_mut();
            st.today = Some(t.clone());
            st.timeline = Some(t);
            st.offline_since = Some(at);
        }
    show_today(ctx);
}

fn refresh_all(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else {
        update_status(ctx);
        return;
    };
    ctx.main.set_busy(true);
    let a = api.clone();
    run(async move { a.info().await }, |ctx, r| {
        ctx.main.set_busy(false);
        match r {
            Ok(info) => {
                {
                    let mut st = ctx.st.borrow_mut();
                    st.online = true;
                    st.unreachable = false;
                    st.review_count = info.review_count;
                    st.last_sync = Some(Local::now());
                    st.offline_since = None;
                }
                update_badge(ctx);
                if !ctx.st.borrow().banner_dismissed && ctx.main.get_banner_error() {
                    ctx.main.set_banner(ss(""));
                }
            }
            Err(e) => {
                {
                    let mut st = ctx.st.borrow_mut();
                    st.online = false;
                    st.unreachable = true;
                }
                show_today(ctx);
                let saved = store::cache_get("timeline-today").map(|(_, at)| at);
                ctx.st.borrow_mut().offline_since = saved;
                let when = saved
                    .map(|t| chrono::DateTime::<Local>::from(t).format(" from %-I:%M %p").to_string())
                    .unwrap_or_default();
                show_error(ctx, &if saved.is_some() { format!("{e} Showing your saved copy{when}.") } else { e.to_string() });
            }
        }
        update_status(ctx);
    });
    refresh_today(ctx);
    load_timeline(ctx);
    load_review(ctx);
    load_learning(ctx);
    load_weather(ctx);
    let page = ctx.main.get_page();
    match page.as_str() {
        "people" => load_people(ctx),
        "lists" => load_lists(ctx),
        _ => {}
    }
    if page != "lists" {
        // the tray's "Add to Groceries" needs the lists' names, whatever page is open
        run(fetch::<ListsOverview>(api, "/api/v1/lists".into(), "lists-v2".into()), |ctx, r| {
            if let Ok((o, _)) = r {
                ctx.st.borrow_mut().lists = Some(o);
                show_list_nav(ctx);
            }
        });
    }
}

/// Today's timeline (for the flyout, due toasts and the badge), whatever day the main window shows.
fn refresh_today(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<Timeline>(api, Api::timeline_path(None), "timeline-today".into()), |ctx, r| {
        if let Ok((t, _)) = r {
            let showing_today = ctx.st.borrow().day.is_none();
            {
                let mut st = ctx.st.borrow_mut();
                st.today = Some(t.clone());
                if showing_today {
                    st.timeline = Some(t);
                }
            }
            if showing_today {
                show_today(ctx);
            }
            if ctx.flyout.window().is_visible() {
                fill_flyout(ctx);
            }
            due_toasts(ctx);
            update_badge(ctx);   // the tooltip's "Next: …"
        }
    });
}

fn load_timeline(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    let day = ctx.st.borrow().day.clone();
    let Some(d) = day else { return }; // today comes from refresh_today
    let cache = format!("timeline-{d}");
    run(fetch::<Timeline>(api, Api::timeline_path(Some(&d)), cache), move |ctx, r| match r {
        Ok((t, _)) => {
            if ctx.st.borrow().day.as_deref() == Some(t.date.as_str()) {
                ctx.st.borrow_mut().timeline = Some(t);
                show_today(ctx);
            }
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn load_review(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<ReviewList>(api, "/api/v1/review".into(), "review".into()), |ctx, r| {
        if let Ok((list, _)) = r {
            let n = list.items.len() as i64;
            {
                let mut st = ctx.st.borrow_mut();
                st.review = list.items;
                st.review_count = n;
            }
            update_badge(ctx);
            show_review(ctx);
            show_today(ctx);
        }
    });
}

/// What the night learned and is waiting for keep / ignore.
fn load_learning(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(async move { api.learning().await }, |ctx, r| {
        if let Ok(l) = r {
            ctx.st.borrow_mut().learned = l.pending;
            show_learned(ctx);
        }
    });
}

fn show_learned(ctx: &Rc<Ctx>) {
    {
        let st = ctx.st.borrow();
        let m = &ctx.main;
        m.set_learned_count(st.learned.len() as i32);
        m.set_learned_has(!st.learned.is_empty());
        if let Some(p) = st.learned.first() {
            let who = p.person.as_ref().map(|x| x.label.clone()).unwrap_or_default();
            m.set_learned_top(LearnedCard {
                id: ss(p.id.clone()),
                kind_label: ss(present::learned_kind(p)),
                has_person: !who.is_empty(),
                face: photos::face(&who, p.person.as_ref().and_then(|x| x.photo.as_deref()), false, 28),
                night: ss(present::learned_night(&p.at)),
                text: ss(p.text.clone()),
                detail: ss(p.detail.clone().unwrap_or_default()),
                editable: ss(present::learned_editable(p).unwrap_or_default()),
            });
            m.set_learned_position(ss(format!("1 of {}", st.learned.len())));
        }
        m.set_learned_next(model(
            st.learned
                .iter()
                .skip(1)
                .take(5)
                .map(|p| LearnedRow { text: ss(p.text.clone()), night: ss(present::learned_night(&p.at)) })
                .collect(),
        ));
    }
    update_badge(ctx);
}

/// Keep (used from the next message on) or ignore (never suggested again, in those words or others) one
/// learned thing. `text` is your own wording of it, from the card's Edit.
fn learned_act(ctx: &Rc<Ctx>, id: &str, keep: bool, text: Option<String>) {
    let Some(api) = api(ctx) else { return };
    // Take it off the card right away; the brain's answer is the new list.
    ctx.st.borrow_mut().learned.retain(|p| p.id != id);
    ctx.main.set_learned_editing(false);
    show_learned(ctx);
    let id = id.to_string();
    let mine = text.is_some();
    run(async move { api.learned_action(&id, keep, text.as_deref()).await }, move |ctx, r| match r {
        Ok(l) => {
            ctx.st.borrow_mut().learned = l.pending;
            show_learned(ctx);
            show_note(ctx, match (keep, mine) {
                (true, true) => "Kept in your words — your brain uses it from now on.",
                (true, false) => "Kept — your brain uses it from now on.",
                _ => "Ignored — it won't come up again.",
            });
        }
        Err(e) => {
            show_error(ctx, &e.to_string());
            load_learning(ctx);
        }
    });
}

/// Settings: messages the model couldn't read (an older brain has no endpoint: the card stays hidden).
fn load_failed(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(async move { api.failed_reads().await }, |ctx, r| {
        let f = r.unwrap_or_default();
        ctx.main.set_failed_reads(f.count as i32);
        ctx.main.set_failed_error(ss(present::short_error(f.last_error.as_deref())));
    });
}

fn retry_failed(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(async move { api.retry_failed().await }, |ctx, r| match r {
        Ok(reply) => {
            ctx.main.set_failed_reads(0);
            show_note(ctx, &match reply.retried {
                0 => "Nothing to read again.".to_string(),
                1 => "Reading 1 message again.".to_string(),
                n => format!("Reading {n} messages again."),
            });
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn load_removed(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(async move { api.removed_people().await }, |ctx, r| {
        if let Ok(list) = r {
            let rows = list
                .removed
                .iter()
                .map(|p| RemovedRow { label: ss(p.label.clone()), sub: ss(present::removed_sub(p)) })
                .collect();
            ctx.main.set_removed(model(rows));
            ctx.st.borrow_mut().removed = list.removed;
        }
    });
}

fn restore_person(ctx: &Rc<Ctx>, label: &str) {
    let Some(api) = api(ctx) else { return };
    let label = label.to_string();
    let l2 = label.clone();
    run(async move { api.restore_person(&l2).await }, move |ctx, r| match r {
        Ok(()) => {
            show_note(ctx, &format!("{label} is back."));
            load_people(ctx);
            load_removed(ctx);
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn load_weather(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<WeatherInfo>(api, "/api/v1/weather".into(), "weather".into()), |ctx, r| {
        if let Ok((w, _)) = r {
            ctx.st.borrow_mut().weather = Some(w);
            show_today(ctx);
        }
    });
}

fn load_people(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<PeopleList>(api, "/api/v1/people".into(), "people".into()), |ctx, r| match r {
        Ok((list, _)) => {
            {
                let mut st = ctx.st.borrow_mut();
                st.people = list.people;
                st.attention = list.attention;
            }
            show_people(ctx);
            let key = ctx.main.get_person_key().to_string();
            let first = {
                let st = ctx.st.borrow();
                let mut pinned: Vec<&Person> = st.people.iter().filter(|p| p.pinned).collect();
                pinned.sort_by_key(|p| p.pin_order.unwrap_or(i64::MAX));
                pinned.first().copied().or(st.people.first()).map(|p| p.key.clone())
            };
            if let Some(k) = if key.is_empty() { first } else { Some(key) } {
                select_person(ctx, &k);
            }
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// The left column (GET /api/v1/lists), then the open list.
fn load_lists(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<ListsOverview>(api, "/api/v1/lists".into(), "lists-v2".into()), |ctx, r| match r {
        Ok((o, _)) => {
            {
                let mut st = ctx.st.borrow_mut();
                if !lists::key_exists(&o, &st.list_key) {
                    st.list_key = lists::default_key(&o);
                    st.list_cards = None;
                }
                st.lists = Some(o);
            }
            show_list_nav(ctx);
            load_list(ctx);
            if !ctx.st.borrow().list_query.is_empty() {
                load_everything(ctx);
            }
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// The open list's contents.
fn load_list(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    let key = ctx.st.borrow().list_key.clone();
    let cache = format!("list-{key}");
    /// Puts what came in place, if that list is still the one on screen.
    fn got<T>(ctx: &Rc<Ctx>, key: &str, r: Result<(T, bool)>, put: impl FnOnce(&mut State, T)) {
        match r {
            Ok((v, _)) if ctx.st.borrow().list_key == key => {
                {
                    let mut st = ctx.st.borrow_mut();
                    st.list_entries.clear();
                    st.list_detail = None;
                    st.saved = None;
                    st.history.clear();
                    st.list_loaded = true;
                    put(&mut st, v);
                }
                show_list(ctx);
            }
            Ok(_) => {}
            Err(e) => show_error(ctx, &e.to_string()),
        }
    }
    let k = key.clone();
    match key.split_once(':') {
        Some(("smart", name)) => run(fetch::<SmartListPage>(api, Api::smart_list_path(name), cache), move |ctx, r| got(ctx, &k, r, |st, p| st.list_entries = p.entries)),
        Some(("mine", name)) => run(fetch::<ListDetail>(api, Api::my_list_path(name), cache), move |ctx, r| {
            got(ctx, &k, r, |st, d| {
                st.list_entries = d.sections.iter().flat_map(|s| s.entries.iter().cloned()).collect();
                let many = st.list_entries.len() >= 8;
                st.list_cards.get_or_insert(many);
                st.list_detail = Some(d);
            })
        }),
        Some(("saved", name)) => run(fetch::<SavedPage>(api, Api::saved_path(name), cache), move |ctx, r| {
            got(ctx, &k, r, |st, p| st.saved = Some(p));
            load_saved_images(ctx);
        }),
        _ if key == lists::DONE => run(fetch::<ItemsPage>(api, Api::history_path(), cache), move |ctx, r| got(ctx, &k, r, |st, p| st.history = p.items)),
        _ => {}
    }
}

/// Everything open, for the search box.
fn load_everything(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<Everything>(api, "/api/v1/lists/all".into(), "lists-all".into()), |ctx, r| match r {
        Ok((all, _)) => {
            ctx.st.borrow_mut().everything = Some(all);
            if !ctx.st.borrow().list_query.is_empty() {
                show_list(ctx);
            }
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// Link pictures for the saved cards, downloaded once into the cache folder.
fn load_saved_images(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    let todo: Vec<String> = {
        let st = ctx.st.borrow();
        let all = st.saved.iter().flat_map(|p| p.cards.iter()).filter_map(|c| c.image.clone());
        all.filter(|u| present::is_web_link(u) && !st.saved_images.contains_key(u)).take(12).collect()
    };
    if todo.is_empty() {
        return;
    }
    for u in &todo {
        ctx.st.borrow_mut().saved_images.insert(u.clone(), None);
    }
    run(
        async move {
            let mut out = vec![];
            for u in todo {
                let path = store::cache_dir().map(|d| d.join("pictures").join(present::picture_file(&u)));
                let ok = match &path {
                    Some(p) if p.exists() => true,
                    Some(p) => match api.image_bytes(&u).await {
                        Ok(b) if b.len() < 4_000_000 => {
                            let _ = std::fs::create_dir_all(p.parent().unwrap_or(p));
                            std::fs::write(p, b).is_ok()
                        }
                        _ => false,
                    },
                    None => false,
                };
                out.push((u, if ok { path } else { None }));
            }
            out
        },
        |ctx, got| {
            ctx.st.borrow_mut().saved_images.extend(got);
            show_list(ctx);
        },
    );
}

// =====================================================================================================
// showing
// =====================================================================================================

fn update_status(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let text = if st.api.is_none() {
        "Not connected".to_string()
    } else if st.online {
        match st.last_sync {
            Some(t) => {
                let m = (Local::now() - t).num_minutes();
                if m < 1 { "Connected · synced just now".into() } else { format!("Connected · synced {m} min ago") }
            }
            None => "Connecting…".into(),
        }
    } else {
        "Offline · showing a saved copy".into()
    };
    ctx.main.set_connected(st.api.is_some() && st.online);
    ctx.main.set_status_text(ss(text));
    let host = st.api.as_ref().map(|a| a.config().host()).unwrap_or_default();
    ctx.main.set_s_host(ss(host));
    let sync = st.last_sync.map(|t| format!("last sync {}", t.format("%-I:%M %p"))).unwrap_or_default();
    ctx.main.set_s_sync(ss(sync));
}

fn rainy_days(st: &State) -> Vec<String> {
    st.weather.as_ref().map(|w| w.days.iter().filter(|d| d.rain_pct >= 60).map(|d| d.date.clone()).collect()).unwrap_or_default()
}

fn weather_line(st: &State, date: &str) -> String {
    let Some(w) = &st.weather else { return String::new() };
    let Some(d) = w.days.iter().find(|d| d.date == date) else { return String::new() };
    let mut s = String::new();
    if let Some(h) = d.high {
        s.push_str(&format!("{h}°"));
    }
    if !d.summary.is_empty() {
        if !s.is_empty() {
            s.push(' ');
        }
        s.push_str(&d.summary.to_lowercase());
    }
    if d.rain_pct >= 40 {
        s.push_str(&format!(" · {}% rain", d.rain_pct));
    }
    s
}

/// Someone's face by name, when only the name is known: their picture from People.
fn face_of(st: &State, label: &str, size: u32) -> Face {
    let p = st.people.iter().find(|p| p.label.eq_ignore_ascii_case(label));
    photos::face(label, p.and_then(|p| p.photo.as_deref()), p.is_some_and(|p| p.group), size)
}

/// Downloads the pictures the page just asked for, then draws the page again.
fn load_faces(ctx: &Rc<Ctx>) {
    let want = photos::wanted();
    let Some(api) = api(ctx).filter(|_| !want.is_empty()) else { return };
    run(
        async move {
            let mut any = false;
            for path in want {
                let Some(file) = photos::file(&path) else { continue };
                if let Ok(b) = api.picture(&path).await
                    && b.len() < 4_000_000
                {
                    let _ = std::fs::create_dir_all(file.parent().unwrap_or(&file));
                    any |= std::fs::write(&file, b).is_ok();
                }
            }
            any
        },
        |ctx, any| {
            if any {
                show_today(ctx);
                show_review(ctx);
                show_people(ctx);
                show_list(ctx);
            }
        },
    );
}

fn review_card(e: &ReviewEntry) -> ReviewCard {
    let who = e.event.sender.clone().filter(|s| !s.is_empty()).unwrap_or_else(|| if e.event.from_me { "You".into() } else { "Someone".into() });
    let first = e.proposals.first();
    let more: Vec<String> = e.proposals.iter().skip(1).map(|p| format!("+ {}", p.title)).collect();
    let title = first
        .map(|p| match p.collection_key.as_deref() {
            Some("gift_ideas") => format!("Gift idea: {}", p.title),
            _ => p.title.clone(),
        })
        .unwrap_or_else(|| "Check this message".into());
    let when = present::naive(&e.event.received_at).map(|d| d.format("%a %-I:%M %p").to_string()).unwrap_or_default();
    ReviewCard {
        event_id: ss(e.event.id.clone()),
        command_id: ss(first.map(|p| p.command_id.clone()).unwrap_or_default()),
        who: ss(who.clone()),
        face: photos::face(&who, e.event.photo.as_deref(), false, 32),
        quote: ss(e.event.text.trim().to_string()),
        title: ss(title),
        more: ss(more.join("\n")),
        when: ss(when),
    }
}

fn show_today(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let Some(t) = &st.timeline else {
        ctx.main.set_empty_text(ss(if st.api.is_none() {
            "Connect to your brain in Settings."
        } else if st.unreachable {
            "Can't reach your brain"
        } else {
            "Loading…"
        }));
        ctx.main.set_empty_retry(st.unreachable);
        return;
    };
    ctx.main.set_header_date(ss(present::long_date(&t.date)));
    ctx.main.set_header_weather(ss(weather_line(&st, &t.date)));
    // The light behind Today, and the one bright panel: what is next.
    let wet = st.weather.as_ref().and_then(|w| w.days.iter().find(|d| d.date == t.today))
        .is_some_and(|d| d.rain_pct >= 60 || d.code.is_some_and(|c| c >= 51));
    let hour = present::naive(&t.now).map(|n| chrono::Timelike::hour(&n)).unwrap_or(12);
    ctx.main.set_today_light(ss(if t.date == t.today { present::light(hour, wet) } else { "neutral" }));
    let next = present::next_up(t);
    ctx.main.set_has_next(next.is_some());
    let next = next.unwrap_or_default();
    ctx.main.set_next_label(ss(next.label.to_uppercase()));
    ctx.main.set_next_title(ss(next.title));
    ctx.main.set_next_detail(ss(next.detail));
    ctx.main.set_next_color(present::hex_color(next.color.as_deref()).unwrap_or(slint::Color::from_rgb_u8(0x10, 0x7C, 0x10)));
    ctx.main.set_next_id(ss(next.id));
    ctx.main.set_week(model(present::week(t, &rainy_days(&st))));
    ctx.main.set_rows(model(present::today(t, &st.selected_entry, st.open)));
    match t.weather_suggestions.first() {
        Some(s) => {
            let (ask, why) = present::weather_tip(&s.reason, &s.title, &s.suggest_reason);
            ctx.main.set_tip_id(ss(s.id.clone()));
            ctx.main.set_tip_text(ss(ask));
            ctx.main.set_tip_sub(ss(why));
            let n = t.weather_suggestions.len();
            ctx.main.set_tip_position(ss(if n > 1 { format!("1 of {n}") } else { String::new() }));
        }
        None => ctx.main.set_tip_id(ss("")),
    }
    let top = st.review.first().cloned().or_else(|| t.banner.as_ref().and_then(|b| b.entry.clone()));
    ctx.main.set_has_review(top.is_some());
    if let Some(e) = top {
        ctx.main.set_review_top(review_card(&e));
    }
    drop(st);
    load_faces(ctx);
}

/// Review → Messages: the oldest message as one card (Add → / ← Skip), then a NEXT list.
fn show_review(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let m = &ctx.main;
    m.set_reviews(model(st.review.iter().map(review_card).collect()));
    m.set_review_has(!st.review.is_empty());
    if let Some(e) = st.review.first() {
        let edited: Vec<String> = st.review_edits.values().filter_map(|(_, p)| p.clone()).collect();
        let people = present::review_people(e, &st.people, &edited);
        let props = e
            .proposals
            .iter()
            .map(|p| {
                let (title, who) = st.review_edits.get(&p.command_id).cloned().unwrap_or_default();
                let person = who.or_else(|| p.person.clone()).unwrap_or_else(|| "Me".into());
                ReviewProp {
                    command_id: ss(p.command_id.clone()),
                    kind: ss(present::review_kind(p)),
                    title: ss(title.unwrap_or_else(|| p.title.clone())),
                    sub: ss(present::review_sub(p, &today_str(&st))),
                    saved: present::review_saved(p),
                    person_index: people.iter().position(|n| n.eq_ignore_ascii_case(&person)).unwrap_or(0) as i32,
                    person: ss(person),
                }
            })
            .collect();
        m.set_review_current(review_card(e));
        m.set_review_props(model(props));
        m.set_review_people(model(people.into_iter().map(ss).collect()));
        m.set_review_why(ss(e.reasons_text.clone().unwrap_or_default()));
        m.set_review_position(ss(format!("1 of {}", st.review.len())));
    }
    m.set_review_next(model(
        st.review
            .iter()
            .skip(1)
            .take(5)
            .map(|e| ReviewNext {
                who: ss(e.event.sender.clone().filter(|s| !s.is_empty()).unwrap_or_else(|| "Someone".into())),
                line: ss(present::first_line(&e.event.text, 90)),
            })
            .collect(),
    ));
}

/// People for the "For" picker, without opening someone's page.
fn load_people_quiet(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    run(fetch::<PeopleList>(api, "/api/v1/people".into(), "people".into()), |ctx, r| {
        if let Ok((list, _)) = r {
            ctx.st.borrow_mut().people = list.people;
            show_review(ctx);
        }
    });
}

/// Add (with the card's edits) or skip the top message. It leaves the card right away; the brain's
/// list then replaces ours.
fn review_decide(ctx: &Rc<Ctx>, event_id: &str, add: bool) {
    let Some(api) = api(ctx) else { return };
    let edits: Vec<ReviewEdit> = {
        let mut st = ctx.st.borrow_mut();
        let edits = st
            .review
            .iter()
            .find(|e| e.event.id == event_id)
            .map(|e| {
                e.proposals
                    .iter()
                    .filter_map(|p| {
                        let (title, person) = st.review_edits.get(&p.command_id).cloned()?;
                        Some(ReviewEdit {
                            command_id: p.command_id.clone(),
                            title: title.filter(|t| *t != p.title),
                            person: person.filter(|w| Some(w) != p.person.as_ref()),
                        })
                    })
                    .collect()
            })
            .unwrap_or_default();
        st.review.retain(|e| e.event.id != event_id);
        st.review_count = st.review.len() as i64;
        st.review_edits.clear();
        edits
    };
    show_review(ctx);
    update_badge(ctx);
    let event = event_id.to_string();
    run(
        async move {
            if add {
                api.approve(&event, &edits).await.map(|_| ())
            } else {
                api.event_action("reject", &event).await.map(|_| ())
            }
        },
        move |ctx, r| match r {
            Ok(()) => after_change(ctx, Some(if add { "Added.".into() } else { "Skipped.".into() })),
            Err(e) => {
                show_error(ctx, &e.to_string());
                load_review(ctx);
            }
        },
    );
}

fn today_str(st: &State) -> String {
    st.today.as_ref().map(|t| t.today.clone()).unwrap_or_else(|| Local::now().format("%Y-%m-%d").to_string())
}

// =====================================================================================================
// ticks on People and Lists: the row stays where it is, dimmed, for two seconds
// =====================================================================================================

fn person_item(st: &State, id: &str) -> Option<Item> {
    let d = st.person.as_ref()?;
    d.callbacks
        .iter()
        .map(|c| &c.item)
        .chain(d.promises.iter())
        .chain(&d.waiting)
        .chain(&d.open_todos)
        .chain(&d.todos)
        .chain(&d.gifts)
        .chain(&d.other)
        .find(|i| i.id == id)
        .cloned()
}

fn saved_card(st: &State, id: &str) -> Option<SavedCard> {
    let page = st.saved.iter().flat_map(|p| p.cards.iter());
    page.chain(st.everything.iter().flat_map(|a| a.saved.iter())).find(|c| c.item_id == id).cloned()
}

fn redraw(ctx: &Rc<Ctx>) {
    if ctx.main.get_page() == "people" { show_person(ctx) } else { show_list(ctx) }
}

/// Sent at once; pressing again within two seconds takes it back. Then the page loads again and the row
/// moves to where finished things are.
fn tick(ctx: &Rc<Ctx>, line: &str) {
    let Some(api) = api(ctx) else { return };
    let Some((kind, id)) = line.split_once('|') else { return };
    let (kind, id) = (kind.to_string(), id.to_string());
    let (entry, was) = {
        let st = ctx.st.borrow();
        let entry = if kind == "e" { find_entry(&st, &id) } else { None };
        let was = match kind.as_str() {
            "e" => entry.as_ref().is_some_and(|e| e.done),
            "i" => person_item(&st, &id).is_some_and(|i| i.is_done()),
            "s" => saved_card(&st, &id).is_some_and(|c| c.status == "done" || c.status == "loved"),
            _ => true,
        };
        (entry, st.marks.get(line).copied().unwrap_or(was))
    };
    let on = !was;
    let at = {
        let mut st = ctx.st.borrow_mut();
        st.marks.insert(line.to_string(), on);
        st.marks_at += 1;
        st.marks_at
    };
    redraw(ctx);
    let line = line.to_string();
    run(
        async move {
            match kind.as_str() {
                "e" => match entry.map(|e| (e.item_id, e.apple_id)) {
                    Some((Some(i), _)) => api.set_done(&i, on).await.map(|_| ()),
                    Some((None, Some(a))) => api.apple_done(&a, on).await.map(|_| ()),
                    _ => Err(anyhow::anyhow!("This one can't be ticked off from here.")),
                },
                "s" => api.saved_status(&id, if on { "done" } else { "want" }).await,
                "ca" => api.apple_done(&id, on).await.map(|_| ()),
                _ => api.set_done(&id, on).await.map(|_| ()),
            }
        },
        move |ctx, r| {
            if let Err(e) = r {
                ctx.st.borrow_mut().marks.remove(&line);
                redraw(ctx);
                show_error(ctx, &e.to_string());
            }
        },
    );
    Timer::single_shot(Duration::from_secs(2), move || {
        with_ctx(|ctx| {
            if ctx.st.borrow().marks_at == at {
                ctx.st.borrow_mut().marks.clear();
                refresh_all(ctx);
            }
        })
    });
}

// =====================================================================================================
// Lists
// =====================================================================================================

fn show_list_nav(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let Some(o) = &st.lists else { return };
    ctx.main.set_lists(model(lists::nav(o, st.list_open.contains(lists::FOLD_HIDDEN))));
    ctx.main.set_list_key(ss(st.list_key.clone()));
    // the tray's "Add to Groceries"
    ctx.flyout.set_grocery_list(ss(lists::first_shop(o).map(|l| l.name.clone()).unwrap_or_default()));
}

/// The list on screen among yours (None for smart lists and saved things).
fn current_list(st: &State) -> Option<MyList> {
    let name = st.list_key.strip_prefix("mine:")?;
    st.lists.as_ref()?.mine.iter().find(|l| l.name == name).cloned()
}

fn group_word(g: &str) -> &'static str {
    match g {
        "person" => "Person",
        "list" => "List",
        _ => "Day",
    }
}

fn show_list(ctx: &Rc<Ctx>) {
    {
        let st = ctx.st.borrow();
        let m = &ctx.main;
        let today = today_date(&st);
        let key = st.list_key.clone();
        let o = st.lists.clone().unwrap_or_default();
        let (kind, name) = key.split_once(':').unwrap_or((key.as_str(), ""));
        let searching = !st.list_query.is_empty();
        let mine = current_list(&st);
        let shopping = st.list_detail.as_ref().map(|d| d.shopping).unwrap_or(mine.as_ref().is_some_and(|l| l.shopping));
        let open = |id: &str| st.list_open.contains(id);

        let mut title = String::new();
        let mut tint = None;
        let (mut left, mut right) = (vec![], vec![]);
        let mut empty = "";
        let mut action = String::new();
        let mut groups: Vec<&str> = vec![];
        let by = st.settings.group_by.get(&key).cloned().unwrap_or_else(|| lists::usual_group(&key).to_string());
        if searching {
            title = "Search".into();
            if let Some(all) = &st.everything {
                (left, right) = lists::search(all, &st.list_query, &st.marks, today);
                empty = "No results";
                action = lists::first_shop(&o).map(|l| format!("Add “{}” to {}", st.list_query.trim(), lists::list_title(l))).unwrap_or_default();
            }
        } else if kind == "smart" {
            title = o.smart.iter().find(|l| l.key == name).map(lists::smart_title).unwrap_or_default();
            groups = lists::groupings(&key, false);
            (left, right) = lists::todos(&key, &st.list_entries, &by, &st.marks, today);
            empty = "All clear";
        } else if kind == "mine" {
            title = mine.as_ref().map(lists::list_title).unwrap_or_else(|| name.to_string());
            let color = st.list_detail.as_ref().and_then(|d| d.color.clone()).or_else(|| mine.as_ref().and_then(|l| l.color.clone()));
            tint = present::hex_color(color.as_deref()).map(|c| lists::stroke(c, st.dark));
            groups = lists::groupings(&key, shopping);
            if let Some(d) = &st.list_detail {
                if shopping {
                    (left, right) = lists::shopping(d, st.list_cards.unwrap_or(false), open(lists::FOLD_DONE), &st.marks);
                } else {
                    (left, right) = lists::todos(&key, &st.list_entries, &by, &st.marks, today);
                    if let Some(c) = lists::completed_card(&d.checked, present::hex_color(color.as_deref()).unwrap_or(present::ACCENT), open(lists::FOLD_DONE), &st.marks) {
                        if right.is_empty() { left.push(c) } else { right.push(c) }
                    }
                }
                m.set_aisle_names(model(d.aisles.iter().cloned().map(ss).collect()));
            }
            empty = if shopping { "Nothing to get" } else { "All clear" };
        } else if kind == "saved" {
            title = o.saved.iter().find(|c| c.key == name).map(|c| c.label.clone()).unwrap_or_default();
            if let Some(p) = &st.saved {
                left = lists::saved(p, open(lists::FOLD_DONE), &st.marks, |c| {
                    let path = c.image.as_ref().and_then(|u| st.saved_images.get(u).cloned().flatten())?;
                    slint::Image::load_from_path(&path).ok()
                });
            }
            empty = "Nothing saved yet";
        } else if kind == lists::DONE {
            title = "Completed".into();
            left = lists::completed(&st.history, open(lists::FOLD_REMOVED), &st.marks, today);
            empty = "Nothing completed yet";
        }
        let nothing = left.is_empty() && right.is_empty() && (if searching { st.everything.is_some() } else { st.list_loaded });
        m.set_list_key(ss(key.clone()));
        m.set_list_searching(searching);
        m.set_list_plain(tint.is_none());
        m.set_list_tint(tint.unwrap_or(present::ACCENT));
        m.set_list_group(groups.iter().position(|g| *g == by).unwrap_or(0) as i32);
        m.set_list_groups(model(groups.into_iter().map(|g| ss(group_word(g))).collect()));
        m.set_list_more(mine.is_some() && !searching);
        m.set_list_add_to(ss(match (searching, kind) {
            (false, "mine") => format!("Add to {title}"),
            (false, "smart") if name != "waiting" => "Add a to-do".into(),
            _ => String::new(),
        }));
        m.set_list_title(ss(title));
        m.set_list_left(model(left));
        m.set_list_right(model(right));
        m.set_list_empty(ss(if nothing { empty } else { "" }));
        m.set_list_empty_action(ss(if nothing { action } else { String::new() }));
    }
    load_faces(ctx);
}

fn select_list(ctx: &Rc<Ctx>, key: &str) {
    if key == lists::FOLD_HIDDEN {
        flip_fold(ctx, key);
        show_list_nav(ctx);
        return;
    }
    {
        let mut st = ctx.st.borrow_mut();
        st.list_query.clear();
        if st.list_key != key {
            st.list_key = key.to_string();
            st.list_loaded = false;
            st.list_entries.clear();
            st.list_detail = None;
            st.saved = None;
            st.history.clear();
            st.marks.clear();
            st.list_open.retain(|f| f == lists::FOLD_HIDDEN);
        }
        st.list_cards = None;
        st.list_again.clear();
    }
    ctx.main.set_list_note(ss(""));
    show_list(ctx);
    load_list(ctx);
}

fn flip_fold(ctx: &Rc<Ctx>, id: &str) {
    let open = &mut ctx.st.borrow_mut().list_open;
    if !open.remove(id) {
        open.insert(id.to_string());
    }
}

fn search_lists(ctx: &Rc<Ctx>, text: &str) {
    ctx.st.borrow_mut().list_query = text.trim().to_string();
    if !text.trim().is_empty() && ctx.st.borrow().everything.is_none() {
        load_everything(ctx);
    }
    show_list(ctx);
}

fn set_list_group(ctx: &Rc<Ctx>, i: i32) {
    {
        let mut st = ctx.st.borrow_mut();
        let key = st.list_key.clone();
        let Some(by) = lists::groupings(&key, false).get(i as usize).copied() else { return };
        if by == lists::usual_group(&key) {
            st.settings.group_by.remove(&key);
        } else {
            st.settings.group_by.insert(key, by.to_string());
        }
        store::save(&st.settings);
    }
    show_list(ctx);
}

/// "⋯" on one of your lists.
fn list_menu(ctx: &Rc<Ctx>, key: &str, x: f32, y: f32) {
    let Some(name) = key.strip_prefix("mine:") else { return };
    let items = {
        let st = ctx.st.borrow();
        let Some(o) = &st.lists else { return };
        let Some(l) = o.mine.iter().find(|l| l.name == name) else { return };
        let mut items = vec![];
        if lists::moved(o, name, true).is_some() {
            items.push(menu_item("up", "Move up", "\u{E70E}"));
        }
        if lists::moved(o, name, false).is_some() {
            items.push(menu_item("down", "Move down", "\u{E70D}"));
        }
        items.push(menu_item("shopping", "Shopping list", if l.shopping { "\u{E73E}" } else { " " }));
        items.push(menu_item("hide", if l.hidden { "Show in lists" } else { "Hide from lists" }, " "));
        items
    };
    open_menu(ctx, MenuFor::List(name.to_string()), "", items, x, y);
}

fn list_menu_pick(ctx: &Rc<Ctx>, name: String, key: &str) {
    let Some(api) = api(ctx) else { return };
    let (list, order) = {
        let st = ctx.st.borrow();
        let Some(o) = &st.lists else { return };
        let Some(l) = o.mine.iter().find(|l| l.name == name).cloned() else { return };
        (l, if key == "up" || key == "down" { lists::moved(o, &name, key == "up") } else { None })
    };
    if key == "shopping" {
        ctx.st.borrow_mut().list_cards = None;
    }
    let key = key.to_string();
    run(
        async move {
            match (key.as_str(), order) {
                ("shopping", _) => api.set_list_shopping(&name, !list.shopping).await,
                ("hide", _) => api.set_list_hidden(&name, !list.hidden).await,
                (_, Some(names)) => api.set_list_order(&names).await,
                _ => Ok(()),
            }
        },
        |ctx, r| match r {
            Ok(()) => load_lists(ctx),
            Err(e) => show_error(ctx, &e.to_string()),
        },
    );
}

/// The "Add to …" box: one of yours goes straight there (a shopping list takes several, by commas);
/// a smart list goes through your brain.
fn add_to_list(ctx: &Rc<Ctx>, text: String, force: bool) {
    let list = current_list(&ctx.st.borrow());
    let Some(list) = list else {
        capture(ctx, text, |ctx, r| match r {
            Ok(_) => {
                show_note(ctx, "Added. Your brain is filing it.");
                load_lists(ctx);
            }
            Err(e) => show_error(ctx, &e.to_string()),
        });
        return;
    };
    let shopping = ctx.st.borrow().list_detail.as_ref().map(|d| d.shopping).unwrap_or(list.shopping);
    let parts = if force { vec![text] } else { lists::split_add(&text, shopping) };
    add_all(ctx, list.name, parts, force);
}

fn add_all(ctx: &Rc<Ctx>, name: String, parts: Vec<String>, force: bool) {
    let Some(api) = api(ctx) else { return };
    ctx.main.set_list_note(ss(""));
    run(
        async move {
            let mut have = vec![];
            for t in parts {
                let r = api.list_add(&name, &t, force).await?;
                if r.merged() {
                    have.push((r.existing.map(|e| e.title).unwrap_or_else(|| t.clone()), t));
                }
            }
            Ok::<_, anyhow::Error>(have)
        },
        |ctx, r| match r {
            Ok(have) => {
                let (titles, typed): (Vec<String>, Vec<String>) = have.into_iter().unzip();
                ctx.main.set_list_note(ss(lists::already(&titles)));
                ctx.st.borrow_mut().list_again = typed;
                load_lists(ctx);
            }
            Err(e) => show_error(ctx, &e.to_string()),
        },
    );
}

fn list_act(ctx: &Rc<Ctx>, verb: &str, line: &str, x: f32, y: f32) {
    let (kind, id) = line.split_once('|').unwrap_or((line, ""));
    let entry = || find_entry(&ctx.st.borrow(), id);
    match (verb, kind) {
        ("link", _) => {
            let late: Vec<Target> = {
                let st = ctx.st.borrow();
                lists::late(&st.list_entries, &st.marks, today_date(&st)).into_iter().map(Target::of).collect()
            };
            open_move(ctx, late, "Move all", x, y);
        }
        ("tick", _) => tick(ctx, line),
        ("open", "f") => {
            flip_fold(ctx, line);
            show_list(ctx);
        }
        ("open", "e") => open_entry(ctx, id),
        ("open", "r") => add_to_list(ctx, id.to_string(), true),
        ("open", "review") => nav(ctx, "review"),
        ("open", "c" | "s" | "i") => open_item(ctx, id),
        ("move", _) => {
            if let Some(e) = entry() {
                open_move(ctx, vec![Target::of(&e)], "Move to", x, y);
            }
        }
        ("delete", _) => {
            if let Some(e) = entry() {
                delete_target(ctx, Target::of(&e));
            }
        }
        ("more", _) => {
            let Some(e) = entry() else { return };
            let mut items = vec![];
            if ctx.st.borrow().list_detail.as_ref().is_some_and(|d| !d.aisles.is_empty()) {
                items.push(menu_item("aisle", "Change aisle…", ""));
            }
            items.push(menu_item("open", "Details", ""));
            if e.item_id.is_some() {
                items.push(menu_item("delete", "Delete", "\u{E74D}"));
            }
            open_menu(ctx, MenuFor::Shop(id.to_string()), "", items, x, y);
        }
        ("love", _) => {
            let Some(api) = api(ctx) else { return };
            let Some(c) = saved_card(&ctx.st.borrow(), id) else { return };
            let to = if c.status == "loved" { "done" } else { "loved" };
            if let Some(c) = ctx.st.borrow_mut().saved.as_mut().and_then(|p| p.cards.iter_mut().find(|c| c.item_id == id)) {
                c.status = to.into();
            }
            show_list(ctx);
            let id = id.to_string();
            run(async move { api.saved_status(&id, to).await }, |ctx, r| {
                if let Err(e) = r {
                    show_error(ctx, &e.to_string());
                }
                load_list(ctx);
            });
        }
        ("action", "s") => {
            let url = saved_card(&ctx.st.borrow(), id).and_then(|c| c.url);
            if let Some(Err(e)) = url.filter(|u| present::is_web_link(u)).map(|u| platform::open_web(&u)) {
                show_error(ctx, &format!("Couldn't open the link: {e}"));
            }
        }
        ("action", "x") => {
            let Some(api) = api(ctx) else { return };
            let id = id.to_string();
            act(ctx, async move { api.restore(&id).await.map(|_| ()) }, Some("It's back.".into()));
        }
        _ => {}
    }
}

fn shop_menu_pick(ctx: &Rc<Ctx>, id: String, key: &str) {
    let Some(e) = find_entry(&ctx.st.borrow(), &id) else { return };
    match key {
        "aisle" => {
            ctx.st.borrow_mut().aisle_entry = Some(id);
            ctx.main.set_aisle_pick_title(ss(e.title));
            ctx.main.set_aisle_pick_open(true);
        }
        "delete" => delete_target(ctx, Target::of(&e)),
        _ => open_entry(ctx, &id),
    }
}

/// Move the picked item to an aisle; the brain remembers it for that item from now on.
fn set_aisle(ctx: &Rc<Ctx>, aisle: &str) {
    ctx.main.set_aisle_pick_open(false);
    let Some(api) = api(ctx) else { return };
    let Some(list) = current_list(&ctx.st.borrow()) else { return };
    let id = ctx.st.borrow_mut().aisle_entry.take();
    let Some(e) = id.and_then(|i| find_entry(&ctx.st.borrow(), &i)) else { return };
    let aisle = aisle.to_string();
    run(async move { api.set_aisle(&list.name, &e.title, &aisle).await }, |ctx, r| match r {
        Ok(()) => load_list(ctx),
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

// =====================================================================================================
// People
// =====================================================================================================

fn show_people(ctx: &Rc<Ctx>) {
    {
        let st = ctx.st.borrow();
        let m = &ctx.main;
        let now = Local::now().naive_local();
        let query = st.people_query.trim();
        if query.is_empty() {
            let rest = people::rest(&st.people, now);
            m.set_pins(model(people::pins(&st.people)));
            m.set_needs(model(people::needs(&st.attention, st.needs_all, now)));
            m.set_need_count(ss(st.attention.len().to_string()));
            m.set_need_fold(ss(match st.attention.len() {
                n if n <= 4 => String::new(),
                _ if st.needs_all => "Show fewer".into(),
                n => format!("Show all {n}"),
            }));
            m.set_people_title(ss(if rest.len() < st.people.len() || !st.attention.is_empty() { "Everyone else" } else { "" }));
            m.set_people_none(ss(if st.people.is_empty() { "Nobody here yet" } else { "" }));
            m.set_people(model(rest));
        } else {
            let hits = people::found(&st.people, query, now);
            m.set_pins(model(vec![]));
            m.set_needs(model(vec![]));
            m.set_people_title(ss(""));
            m.set_people_none(ss(if hits.is_empty() { "No results" } else { "" }));
            m.set_people(model(hits));
        }
    }
    load_faces(ctx);
}

fn search_people(ctx: &Rc<Ctx>, text: &str) {
    ctx.st.borrow_mut().people_query = text.to_string();
    show_people(ctx);
}

fn select_person(ctx: &Rc<Ctx>, key: &str) {
    if ctx.main.get_person_key().as_str() != key {
        let m = &ctx.main;
        m.set_p_ask_answer(ss(""));
        m.set_p_ask_busy(false);
        m.set_p_tab(ss("overview"));
        let mut st = ctx.st.borrow_mut();
        st.person = None;
        st.person_open = Default::default();
        st.older.clear();
        st.older_more = None;
        st.history_rows = 30;
        st.marks.clear();
    }
    ctx.main.set_person_key(ss(key));
    let Some(api) = api(ctx) else { return };
    let k = key.to_string();
    let cache = format!("person-{k}");
    run(fetch::<PersonDetail>(api, format!("/api/v1/people/{}", crate::api::seg(&k)), cache), move |ctx, r| match r {
        Ok((d, _)) => {
            if ctx.main.get_person_key().as_str() != k {
                return;
            }
            ctx.st.borrow_mut().person = Some(d);
            show_person(ctx);
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn show_person(ctx: &Rc<Ctx>) {
    {
        let st = ctx.st.borrow();
        let Some(d) = &st.person else { return };
        let m = &ctx.main;
        let now = Local::now().naive_local();
        let listed = st.people.iter().find(|p| p.key == m.get_person_key().as_str());
        m.set_p_watched(d.person.handle.is_some() && !d.person.mentioned);
        m.set_p_label(ss(d.person.label.clone()));
        m.set_p_sub(ss(people::header(d, listed, now)));
        m.set_p_face(photos::face(&d.person.label, d.person.photo.as_deref(), d.person.group, 64));
        let (left, right) = people::overview(d, listed.and_then(|p| p.cadence_days), &st.person_open, &st.marks, now);
        m.set_p_left(model(left));
        m.set_p_right(model(right));
        let more = st.older_more.unwrap_or(d.timeline_more);
        m.set_p_history(model(people::history(d, &st.older, more, st.history_rows.max(30), now)));
    }
    load_faces(ctx);
}

/// "Show earlier": the rows already here first, then the brain's.
fn show_earlier(ctx: &Rc<Ctx>) {
    let before = {
        let mut st = ctx.st.borrow_mut();
        st.history_rows = st.history_rows.max(30) + 30;
        let more = st.older_more.unwrap_or(st.person.as_ref().is_some_and(|d| d.timeline_more));
        let last = st.older.last().or(st.person.as_ref().and_then(|d| d.timeline.last())).map(|m| m.at.clone());
        last.filter(|_| more)
    };
    show_person(ctx);
    let (Some(before), Some(api)) = (before, api(ctx)) else { return };
    let key = ctx.main.get_person_key().to_string();
    let k2 = key.clone();
    run(async move { api.older_history(&key, &before).await }, move |ctx, r| match r {
        Ok(o) if ctx.main.get_person_key().as_str() == k2 => {
            {
                let mut st = ctx.st.borrow_mut();
                st.older_more = Some(o.more && !o.timeline.is_empty());
                st.older.extend(o.timeline);
            }
            show_person(ctx);
        }
        Ok(_) => {}
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// The one button of a Needs attention row.
fn need_act(ctx: &Rc<Ctx>, id: &str) {
    let Some(a) = ctx.st.borrow().attention.iter().find(|a| people::need_id(a) == id).cloned() else { return };
    let Some(api) = api(ctx) else { return };
    match people::verb(&a) {
        "Gifts" => {
            select_person(ctx, &a.key);
            ctx.main.set_p_tab(ss("overview"));
        }
        "Done" => {
            let Some(item) = a.item_id.clone() else { return };
            let i2 = item.clone();
            ctx.st.borrow_mut().attention.retain(|x| people::need_id(x) != id);
            show_people(ctx);
            run(async move { api.set_done(&i2, true).await }, move |ctx, r| {
                match r {
                    Ok(_) => {
                        ctx.st.borrow_mut().undo = Some(Undo::Done(item));
                        show_note_action(ctx, "Done", "Undo");
                    }
                    Err(e) => show_error(ctx, &e.to_string()),
                }
                after_change(ctx, None);
            });
        }
        _ => remind(ctx, a.key.clone(), a.label.clone(), people::remind_how(&a), 0),
    }
}

/// "Text Nick" / "Call Jen" on Today (or `days` from now), tied to them.
fn remind(ctx: &Rc<Ctx>, key: String, label: String, how: &'static str, days: i64) {
    let Some(api) = api(ctx) else { return };
    let due = present::day_after(&today_str(&ctx.st.borrow()), days);
    run(async move { api.checkin(&key, Some(&due), None, how).await }, move |ctx, r| match r {
        Ok(()) => {
            let verb = present::sentence(how);
            show_note(ctx, &format!("Added “{verb} {label}” for {}.", if days == 0 { "today" } else { "tomorrow" }));
            after_change(ctx, None);
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn need_menu(ctx: &Rc<Ctx>, id: &str, x: f32, y: f32) {
    let checkin = id.starts_with("checkin:");
    let mut items = vec![menu_item("1", "Tomorrow", ""), menu_item("3", "In 3 days", ""), menu_item("7", "Next week", "")];
    items.push(menu_item("dismiss", if checkin { "Not this time" } else { "Dismiss" }, ""));
    open_menu(ctx, MenuFor::Need(id.to_string()), "Remind me again", items, x, y);
}

/// Not now: snooze a Needs attention row for `days`, or dismiss it (a keep-in-touch one comes back next
/// cycle). It leaves People and Plan my day; the banner offers Undo.
fn nudge(ctx: &Rc<Ctx>, id: String, days: Option<u32>) {
    let Some(api) = api(ctx) else { return };
    let checkin = id.starts_with("checkin:");
    let id2 = id.clone();
    run(async move { api.nudge(&id2, if days.is_some() { "snooze" } else { "dismiss" }, days).await }, move |ctx, r| match r {
        Ok(_) => {
            let msg = match days {
                Some(d) => format!("Snoozed until {}.", present::snooze_until(d, Local::now().date_naive())),
                None if checkin => "It'll come back next cycle.".to_string(),
                None => "Dismissed.".to_string(),
            };
            {
                let mut st = ctx.st.borrow_mut();
                st.undo = Some(Undo::Nudge(id.clone()));
                st.attention.retain(|a| a.nudge_id.as_deref() != Some(id.as_str()));
            }
            show_people(ctx);
            show_note_action(ctx, &msg, "Undo");
            load_people(ctx);   // also loads the open person again: a question dismissed on their page leaves it
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn undo_nudge(ctx: &Rc<Ctx>, id: String) {
    let Some(api) = api(ctx) else { return };
    run(async move { api.nudge(&id, "clear", None).await }, |ctx, r| match r {
        Ok(_) => {
            show_note(ctx, "It's back.");
            load_people(ctx);
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// Keep in touch every N days (Off / week / 2 weeks / month / 3 months).
fn set_cadence(ctx: &Rc<Ctx>, index: i32) {
    let Some(api) = api(ctx) else { return };
    let key = ctx.main.get_person_key().to_string();
    let days = present::cadence_days(index);
    run(async move { api.set_cadence(&key, days).await }, |ctx, r| match r {
        Ok(()) => load_people(ctx),
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// Ask about the person on screen: answers only from their items, messages and profile.
fn ask_person(ctx: &Rc<Ctx>, q: String) {
    let Some(api) = api(ctx) else { return };
    if q.trim().is_empty() {
        return;
    }
    let key = ctx.main.get_person_key().to_string();
    ctx.main.set_p_ask_busy(true);
    ctx.main.set_p_ask_answer(ss(""));
    let k2 = key.clone();
    run(async move { api.ask_about(&q, &key).await }, move |ctx, r| {
        if ctx.main.get_person_key().as_str() != k2 {
            return;
        }
        ctx.main.set_p_ask_busy(false);
        ctx.main.set_p_ask_answer(ss(match r {
            Ok(a) if !a.answer.is_empty() => a.answer,
            Ok(_) => "I couldn't find anything about that.".to_string(),
            Err(e) => e.to_string(),
        }));
    });
}

/// Removes someone from People (watched or just mentioned). Nothing is deleted; Undo brings them back.
fn remove_person(ctx: &Rc<Ctx>, key: &str) {
    let Some(api) = api(ctx) else { return };
    ctx.main.set_remove_open(false);
    let key = key.to_string();
    run(async move { api.remove_person(&key).await }, |ctx, r| match r {
        Ok(reply) => {
            let label = reply.removed.map(|x| x.label).unwrap_or_else(|| ctx.main.get_p_label().to_string());
            ctx.st.borrow_mut().undo = Some(Undo::Person(label.clone()));
            ctx.main.set_person_key(ss(""));
            load_people(ctx);
            load_removed(ctx);
            load_learning(ctx);
            show_note_action(ctx, &format!("Removed {label}."), "Undo");
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn person_menu(ctx: &Rc<Ctx>, which: &str, x: f32, y: f32) {
    let items = {
        let st = ctx.st.borrow();
        let Some(d) = &st.person else { return };
        match which {
            "remind" => {
                let mut v = vec![menu_item("text0", "Text today", ""), menu_item("text1", "Text tomorrow", "")];
                if !d.person.group {
                    v.extend([menu_item("call0", "Call today", ""), menu_item("call1", "Call tomorrow", "")]);
                }
                v
            }
            "add" => vec![menu_item("todo", "To-do", ""), menu_item("idea", "Gift idea", ""), menu_item("fact", "Something to remember", ""), menu_item("date", "Date", "")],
            "edit" => {
                let mut v = vec![menu_item("relationship", "Relationship…", ""), menu_item("also_called", "Also called…", ""), menu_item("gift_likes", "Likes…", ""), menu_item("facts", "Things to remember…", "")];
                let own = d.dates.iter().filter(|x| x.source != "contacts");
                v.extend(own.map(|x| menu_item(&format!("undate:{}", x.label), format!("Remove {}", present::sentence(&x.label)), "\u{E74D}")));
                v
            }
            _ => {
                let pinned = st.people.iter().any(|p| p.pinned && p.key == d.person.key);
                let full = st.people.iter().filter(|p| p.pinned).count() >= 8;
                let mut v = vec![];
                if pinned || !full {
                    v.push(menu_item("pin", if pinned { "Unpin" } else { "Pin to top" }, if pinned { "\u{E77A}" } else { "\u{E718}" }));
                }
                v.extend([menu_item("rename", "Rename or merge…", "\u{E8AC}"), menu_item("remove", "Remove…", "\u{E74D}")]);
                v
            }
        }
    };
    open_menu(ctx, MenuFor::Person, "", items, x, y);
}

fn person_menu_pick(ctx: &Rc<Ctx>, key: &str) {
    let Some(d) = ctx.st.borrow().person.clone() else { return };
    let (label, k) = (d.person.label.clone(), d.person.key.clone());
    let prof = d.profile.clone().unwrap_or_default();
    match key {
        "text0" | "text1" => remind(ctx, k, label, "text", (key == "text1") as i64),
        "call0" | "call1" => remind(ctx, k, label, "call", (key == "call1") as i64),
        "todo" => prompt(ctx, Prompt::Say(format!("For {label}:")), &format!("To-do for {label}"), "What needs doing?", "", ""),
        "idea" => prompt(ctx, Prompt::Say(format!("Gift idea for {label}:")), &format!("Gift idea for {label}"), "Pottery class", "", ""),
        "fact" => prompt(ctx, Prompt::Say(format!("Remember about {label}:")), &format!("Remember about {label}"), "Allergic to walnuts", "", ""),
        "date" => prompt(ctx, Prompt::Date, &format!("Date for {label}"), "Anniversary", "", "June 14"),
        "relationship" => prompt(ctx, Prompt::Profile("relationship"), "Relationship", "Wife", &prof.relationship.unwrap_or_default(), ""),
        "also_called" => prompt(ctx, Prompt::Profile("also_called"), "Also called", "Separate with commas", &people::joined(&prof.also_called), ""),
        "gift_likes" => prompt(ctx, Prompt::Profile("gift_likes"), "Likes", "Separate with commas", &people::joined(&prof.gift_likes), ""),
        "facts" => prompt(ctx, Prompt::Profile("facts"), "Things to remember", "Separate with semicolons", &prof.facts.join("; "), ""),
        "rename" => prompt(ctx, Prompt::Rename, "Rename or merge", "Name", &label, ""),
        "remove" => ctx.main.set_remove_open(true),
        "pin" => {
            let on = !ctx.st.borrow().people.iter().any(|p| p.pinned && p.key == k);
            let Some(api) = api(ctx) else { return };
            run(async move { api.set_pinned(&k, on).await }, |ctx, r| match r {
                Ok(()) => load_people(ctx),
                Err(e) => show_error(ctx, &e.to_string()),
            });
        }
        _ => {
            if let Some(label) = key.strip_prefix("undate:") {
                let start = format!("{}:", label.to_lowercase());
                let kept: Vec<String> = prof.dates.into_iter().filter(|x| !x.to_lowercase().starts_with(&start)).collect();
                save_profile(ctx, k, "dates", serde_json::json!(kept));
            }
        }
    }
}

fn save_profile(ctx: &Rc<Ctx>, key: String, field: &str, value: serde_json::Value) {
    let Some(api) = api(ctx) else { return };
    let fields = serde_json::json!({ field: value });
    run(async move { api.set_profile(&key, fields).await }, |ctx, r| match r {
        Ok(()) => load_people(ctx),
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// The small typing window. `hint2` adds a second line.
fn prompt(ctx: &Rc<Ctx>, what: Prompt, title: &str, hint: &str, text: &str, hint2: &str) {
    let m = &ctx.main;
    m.set_prompt_title(ss(title));
    m.set_prompt_hint(ss(hint));
    m.set_prompt_text(ss(text));
    m.set_prompt_hint2(ss(hint2));
    m.set_prompt_text2(ss(""));
    m.set_prompt_error(ss(""));
    m.set_prompt_button(ss(if matches!(what, Prompt::Say(_) | Prompt::Date) { "Add" } else { "Save" }));
    ctx.st.borrow_mut().prompt = Some(what);
    m.set_prompt_open(true);
}

fn prompt_submit(ctx: &Rc<Ctx>) {
    let Some(what) = ctx.st.borrow().prompt.clone() else { return };
    let m = &ctx.main;
    let text = m.get_prompt_text().trim().to_string();
    let Some(d) = ctx.st.borrow().person.clone() else { return };
    let key = d.person.key.clone();
    match what {
        Prompt::Say(start) => {
            if text.is_empty() {
                return;
            }
            capture(ctx, format!("{start} {text}"), |ctx, r| match r {
                Ok(_) => {
                    show_note(ctx, "Added. Your brain is filing it.");
                    load_people(ctx);
                }
                Err(e) => show_error(ctx, &e.to_string()),
            });
        }
        Prompt::Date => {
            let Some(line) = people::date_line(&text, &m.get_prompt_text2()) else {
                m.set_prompt_error(ss("Type what it is and a day, like June 14."));
                return;
            };
            let mut all = d.profile.unwrap_or_default().dates;
            all.push(line);
            save_profile(ctx, key, "dates", serde_json::json!(all));
        }
        Prompt::Profile("relationship") => {
            save_profile(ctx, key, "relationship", if text.is_empty() { serde_json::Value::Null } else { text.into() });
        }
        Prompt::Profile("facts") => save_profile(ctx, key, "facts", serde_json::json!(people::words_list(&format!("{text};")))),
        Prompt::Profile(field) => save_profile(ctx, key, field, serde_json::json!(people::words_list(&text))),
        Prompt::Rename => {
            if text.is_empty() || text == d.person.label {
                m.set_prompt_open(false);
                return;
            }
            let there = ctx.st.borrow().people.iter().any(|p| p.key != key && p.label.eq_ignore_ascii_case(&text));
            if there && m.get_prompt_button() != "Merge" {
                m.set_prompt_error(ss(format!("{text} is already in People. Merging puts everything about {} on their page.", d.person.label)));
                m.set_prompt_button(ss("Merge"));
                return;
            }
            let Some(api) = api(ctx) else { return };
            run(async move { api.rename_person(&key, &text).await }, |ctx, r| match r {
                Ok(p) => {
                    let now = p.pointer("/person/key").and_then(|k| k.as_str()).unwrap_or_default();
                    ctx.main.set_person_key(ss(now));
                    load_people(ctx);
                }
                Err(e) => show_error(ctx, &e.to_string()),
            });
        }
    }
    m.set_prompt_open(false);
}

fn person_act(ctx: &Rc<Ctx>, verb: &str, line: &str, x: f32, y: f32) {
    let (kind, id) = line.split_once('|').unwrap_or((line, ""));
    let target = || person_item(&ctx.st.borrow(), id).map(|i| Target::item(&i));
    match (verb, kind) {
        ("title", _) => person_menu(ctx, "edit", x, y),
        ("tick", _) => tick(ctx, line),
        ("move", _) => {
            if let Some(t) = target() {
                open_move(ctx, vec![t], "Move to", x, y);
            }
        }
        ("delete", _) => {
            if let Some(t) = target() {
                delete_target(ctx, t);
            }
        }
        ("open", "f") => {
            ctx.st.borrow_mut().person_open.flip(line);
            show_person(ctx);
        }
        ("open", "earlier") => show_earlier(ctx),
        ("open", "+") => person_menu_pick(ctx, id),
        ("open", "review") => nav(ctx, "review"),
        ("open", "i" | "o") if !id.is_empty() => open_item(ctx, id),
        ("action", "d") => ask_person(ctx, format!("What should I get {} for {}?", ctx.main.get_p_label(), id.to_lowercase())),
        // a question they asked: the nudge the brain knows it by
        ("more", "q") if !id.is_empty() => need_menu(ctx, &format!("reply:{id}"), x, y),
        _ => {}
    }
}

fn fill_flyout(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let f = &ctx.flyout;
    let Some(t) = &st.today else {
        f.set_header_date(ss(Local::now().format("%a, %b %-d").to_string()));
        f.set_has_next(false);
        f.set_note(ss(if st.api.is_none() { "Not connected yet. Open Second Brain → Settings to paste your connection code." } else { "Loading today…" }));
        return;
    };
    let mut date = present::short_date(&t.date);
    let w = weather_line(&st, &t.date);
    if !w.is_empty() {
        date = format!("{date} · {w}");
    }
    f.set_header_date(ss(date));
    let up = present::upcoming(t);
    match &up.next {
        Some((e, when)) => {
            f.set_has_next(true);
            f.set_next_id(ss(e.id.clone()));
            f.set_next_title(ss(e.title.clone()));
            f.set_next_when(ss(when.clone()));
            f.set_next_sub(ss(present::next_sub(e)));
            f.set_next_todo(!e.is_event());
        }
        None => f.set_has_next(false),
    }
    f.set_note(ss(if up.next.is_none() && up.anytime.is_empty() { "The rest of today is yours" } else { "" }));
    f.set_later(model(up.later));
    f.set_anytime_more(up.more as i32);
    f.set_anytime(model(up.anytime));
}

// =====================================================================================================
// notifications
// =====================================================================================================

fn poll_feed(ctx: &Rc<Ctx>) {
    let (api, on, last) = {
        let st = ctx.st.borrow();
        (st.api.clone(), st.settings.notifications, st.settings.last_notification_id)
    };
    let Some(api) = api else { return };
    let after = last.unwrap_or(0);
    run(async move { api.notifications(after).await }, move |ctx, r| {
        let Ok(feed) = r else { return };
        let (show, newest) = feed::select(last, &feed, Utc::now());
        if on {
            for e in &show {
                ctx.platform.toast(&Toast {
                    tag: format!("feed{}", e.id),
                    title: e.title.clone().unwrap_or_else(|| "Second Brain".into()),
                    body: e.body.clone().unwrap_or_default(),
                    entry: None,
                    url: e.url.clone().unwrap_or_else(|| "/".into()),
                });
            }
        }
        let changed = {
            let mut st = ctx.st.borrow_mut();
            let changed = st.settings.last_notification_id != Some(newest);
            st.settings.last_notification_id = Some(newest);
            changed
        };
        if changed {
            store::save(&ctx.st.borrow().settings);
        }
        if !show.is_empty() {
            refresh_all(ctx);
        }
    });
}

fn due_toasts(ctx: &Rc<Ctx>) {
    let due = {
        let st = ctx.st.borrow();
        if !st.settings.notifications {
            return;
        }
        let Some(t) = &st.today else { return };
        feed::due_now(t, Local::now().naive_local(), &st.fired)
    };
    for d in due {
        ctx.st.borrow_mut().fired.insert(d.key.clone());
        ctx.platform.toast(&Toast { tag: d.key.clone(), title: d.title.clone(), body: d.body.clone(), entry: Some(d.entry_id.clone()), url: "/".into() });
    }
}

// =====================================================================================================
// actions
// =====================================================================================================

fn find_entry(st: &State, id: &str) -> Option<TimelineEntry> {
    [st.timeline.as_ref(), st.today.as_ref()]
        .into_iter()
        .flatten()
        .flat_map(|t| t.entries.iter().chain(t.all_day.iter()))
        .chain(st.list_entries.iter())
        .chain(st.everything.iter().flat_map(|a| a.entries.iter()))
        .find(|e| e.id == id)
        .cloned()
}

fn today_date(st: &State) -> NaiveDate {
    present::day(&today_str(st)).unwrap_or_else(|| Local::now().date_naive())
}

/// Opens the pop-up menu at (x, y).
fn open_menu(ctx: &Rc<Ctx>, what: MenuFor, title: &str, items: Vec<MenuItem>, x: f32, y: f32) {
    ctx.st.borrow_mut().menu = Some(what);
    let m = &ctx.main;
    m.set_menu_title(ss(title));
    m.set_menu_items(model(items));
    m.set_menu_x(x);
    m.set_menu_y(y);
    m.set_menu_open(true);
}

fn menu_item(key: &str, label: impl Into<SharedString>, glyph: &str) -> MenuItem {
    MenuItem { key: ss(key), label: label.into(), glyph: ss(glyph), ..Default::default() }
}

/// Move: the brain's presets, then "No date".
fn open_move(ctx: &Rc<Ctx>, targets: Vec<Target>, title: &str, x: f32, y: f32) {
    let Some(api) = api(ctx) else { return };
    let Some(first) = targets.first() else { return };
    let time = first.due_time.clone();
    let title = title.to_string();
    run(async move { api.move_options(time.as_deref()).await }, move |ctx, r| {
        let options = match r {
            Ok(o) if !o.options.is_empty() => o.options,
            _ => present::move_options(Local::now().naive_local()),
        };
        let mut items: Vec<MenuItem> = options.iter().map(|o| MenuItem { sub: ss(o.sub.clone()), ..menu_item(&o.key, o.label.clone(), "") }).collect();
        items.push(menu_item("nodate", "No date", ""));
        ctx.st.borrow_mut().moves = options;
        open_menu(ctx, MenuFor::Move(targets.clone()), &title, items, x, y);
    });
}

fn menu_pick(ctx: &Rc<Ctx>, key: &str) {
    ctx.main.set_menu_open(false);
    let Some(what) = ctx.st.borrow_mut().menu.take() else { return };
    match what {
        MenuFor::Move(targets) => {
            let to = ctx.st.borrow().moves.iter().find(|o| o.key == key).cloned().unwrap_or_default();
            move_all(ctx, targets, to.due, to.due_time);
        }
        MenuFor::List(name) => list_menu_pick(ctx, name, key),
        MenuFor::Shop(id) => shop_menu_pick(ctx, id, key),
        MenuFor::Need(id) => nudge(ctx, id, key.parse().ok()),
        MenuFor::Person => person_menu_pick(ctx, key),
    }
}

async fn move_one(api: &Api, t: &Target, due: Option<&str>, time: Option<&str>) -> Result<()> {
    match (&t.item_id, &t.apple_id) {
        (Some(id), _) => api.reschedule(id, due, time).await.map(|_| ()),
        (None, Some(a)) => api.apple_move(a, due, time).await.map(|_| ()),
        _ => Ok(()),
    }
}

/// Moves each one; one note, and its Undo puts every one back.
fn move_all(ctx: &Rc<Ctx>, targets: Vec<Target>, due: Option<String>, time: Option<String>) {
    let Some(api) = api(ctx) else { return };
    let msg = present::moved_to(due.as_deref(), time.as_deref(), today_date(&ctx.st.borrow()));
    let going = targets.clone();
    run(
        async move {
            let mut moved = vec![];
            for t in going {
                if let Err(e) = move_one(&api, &t, due.as_deref(), time.as_deref()).await {
                    return (moved, Some(e));
                }
                moved.push(t);
            }
            (moved, None)
        },
        move |ctx, (moved, err)| {
            let any = !moved.is_empty();
            if any {
                close_detail(ctx);
                after_change(ctx, None);
            }
            match err {
                Some(e) => show_error(ctx, &e.to_string()),
                None if any => {
                    ctx.st.borrow_mut().undo = Some(Undo::Moved(moved));
                    show_note_action(ctx, &msg, "Undo");
                }
                None => {}
            }
        },
    );
}

fn put_back(ctx: &Rc<Ctx>, back: Vec<Target>) {
    let Some(api) = api(ctx) else { return };
    act(
        ctx,
        async move {
            for t in &back {
                move_one(&api, t, t.due.as_deref(), t.due_time.as_deref()).await?;
            }
            Ok(())
        },
        Some("Put back.".into()),
    );
}

/// Only Second Brain's own can be deleted; Undo brings it back.
fn delete_target(ctx: &Rc<Ctx>, t: Target) {
    let (Some(api), Some(id)) = (api(ctx), t.item_id) else { return };
    let id2 = id.clone();
    run(async move { api.delete(&id2).await }, move |ctx, r| match r {
        Ok(_) => {
            after_change(ctx, None);
            ctx.st.borrow_mut().undo = Some(Undo::Deleted(id.clone()));
            show_note_action(ctx, "Deleted", "Undo");
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// After any change: reload what's on screen and today.
fn after_change(ctx: &Rc<Ctx>, msg: Option<String>) {
    if let Some(m) = msg {
        show_note(ctx, &m);
    }
    refresh_all(ctx);
}

fn act(_ctx: &Rc<Ctx>, fut: impl Future<Output = Result<()>> + Send + 'static, ok_msg: Option<String>) {
    run(fut, move |ctx, r| match r {
        Ok(()) => after_change(ctx, ok_msg),
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn entry_done(ctx: &Rc<Ctx>, entry: &str) {
    let Some(api) = api(ctx) else { return };
    let Some(e) = find_entry(&ctx.st.borrow(), entry) else { return };
    let done = !e.done;
    act(
        ctx,
        async move {
            match (e.item_id, e.apple_id) {
                (Some(id), _) => api.set_done(&id, done).await.map(|_| ()),
                (None, Some(a)) => api.apple_done(&a, done).await.map(|_| ()),
                _ => Ok(()),
            }
        },
        None,
    );
}

fn entry_snooze(ctx: &Rc<Ctx>, entry: &str, choice: &str) {
    let Some(api) = api(ctx) else { return };
    let Some(e) = find_entry(&ctx.st.borrow(), entry) else { return };
    let (day, time) = feed::snooze_target(choice, Local::now().naive_local(), e.due_time.as_deref());
    move_entry(ctx, api, e, day, time);
}

fn move_entry(ctx: &Rc<Ctx>, api: Api, e: TimelineEntry, day: NaiveDate, time: String) {
    let d = day.format("%Y-%m-%d").to_string();
    let label = format!("Moved to {} {}", present::due_label(Some(&d), None, &today_str(&ctx.st.borrow())), present::hhmm_label(&time));
    act(
        ctx,
        async move {
            match (e.item_id, e.apple_id, e.kind.as_str()) {
                (Some(id), _, "event") => api.reschedule_event(&id, &format!("{d}T{time}")).await.map(|_| ()),
                (Some(id), _, _) => api.reschedule(&id, Some(&d), Some(&time)).await.map(|_| ()),
                (None, Some(a), _) => api.apple_move(&a, Some(&d), Some(&time)).await.map(|_| ()),
                _ => Ok(()),
            }
        },
        Some(label),
    );
}

fn nav(ctx: &Rc<Ctx>, page: &str) {
    ctx.main.set_page(ss(page));
    ctx.main.set_detail_open(false);
    match page {
        "people" => load_people(ctx),
        "lists" => load_lists(ctx),
        "review" => {
            load_review(ctx);
            load_learning(ctx);
            if ctx.st.borrow().people.is_empty() {
                load_people_quiet(ctx);
            }
        }
        "settings" => {
            load_removed(ctx);
            load_failed(ctx);
        }
        "today" => {
            load_timeline(ctx);
            refresh_today(ctx);
        }
        _ => {}
    }
}

fn open_entry(ctx: &Rc<Ctx>, id: &str) {
    if id == present::FOLD_EARLIER || id == present::FOLD_DUE {
        {
            let open = &mut ctx.st.borrow_mut().open;
            if id == present::FOLD_DUE { open.due = !open.due } else { open.earlier = !open.earlier }
        }
        show_today(ctx);
        return;
    }
    let Some(e) = find_entry(&ctx.st.borrow(), id) else { return };
    ctx.st.borrow_mut().selected_entry = id.to_string();
    show_today(ctx);
    let detail = Detail {
        item_id: e.item_id.clone(),
        apple_id: e.apple_id.clone(),
        due: e.due.clone(),
        due_time: e.due_time.clone(),
        item: None,
        is_event: e.is_event(),
        event: e.is_event().then(|| e.clone()),
    };
    let m = &ctx.main;
    m.set_d_kind(ss(match (e.item_id.is_some(), e.is_event()) {
        (false, true) => "apple-event",
        (false, false) => "apple",
        (true, true) => "event",
        (true, false) => "reminder",
    }));
    let map = if e.is_event() { present::map_query(e.location.as_deref()) } else { None };
    m.set_d_map(ss(map.unwrap_or_default()));
    m.set_d_title(ss(e.title.clone()));
    m.set_d_person(ss(e.person.as_ref().map(|p| p.label.clone()).unwrap_or_default()));
    let (due, time) = if e.is_event() {
        let s = e.start.as_deref().and_then(present::naive);
        (s.map(|d| d.format("%Y-%m-%d").to_string()).unwrap_or_default(), s.map(|d| d.format("%H:%M").to_string()).unwrap_or_default())
    } else {
        (e.due.clone().unwrap_or_default(), e.due_time.clone().unwrap_or_default())
    };
    m.set_d_due(ss(due));
    m.set_d_time(ss(time));
    m.set_d_repeat(0);
    m.set_d_notes(ss(""));
    m.set_d_steps(model(vec![]));
    m.set_d_from(ss(""));
    let line = present::detail_line(&e, today_date(&ctx.st.borrow()));
    m.set_d_when(ss(line));
    m.set_detail_open(true);
    let item_id = e.item_id.clone();
    ctx.st.borrow_mut().detail = Some(detail);
    if let Some(id) = item_id {
        load_item(ctx, &id);
    }
}

fn open_item(ctx: &Rc<Ctx>, item_id: &str) {
    let detail = Detail { item_id: Some(item_id.to_string()), ..Default::default() };
    ctx.st.borrow_mut().detail = Some(detail);
    let m = &ctx.main;
    m.set_d_kind(ss("reminder"));
    m.set_d_title(ss("…"));
    m.set_d_person(ss(""));
    m.set_d_due(ss(""));
    m.set_d_time(ss(""));
    m.set_d_notes(ss(""));
    m.set_d_steps(model(vec![]));
    m.set_d_from(ss(""));
    m.set_d_when(ss(""));
    m.set_d_map(ss(""));
    m.set_detail_open(true);
    load_item(ctx, item_id);
}

fn load_item(ctx: &Rc<Ctx>, id: &str) {
    let Some(api) = api(ctx) else { return };
    let id = id.to_string();
    ctx.main.set_d_busy(true);
    run(
        {
            let id = id.clone();
            async move { api.item(&id).await }
        },
        move |ctx, r| {
            ctx.main.set_d_busy(false);
            match r {
                Ok(it) => fill_item(ctx, it),
                Err(e) => show_error(ctx, &e.to_string()),
            }
        },
    );
}

fn fill_item(ctx: &Rc<Ctx>, it: Item) {
    let m = &ctx.main;
    {
        let st = ctx.st.borrow();
        let Some(d) = &st.detail else { return };
        if d.item_id.as_deref() != Some(it.id.as_str()) {
            return;
        }
    }
    let is_event = !it.is_reminder();
    m.set_d_kind(ss(if is_event { "event" } else { "reminder" }));
    m.set_d_title(ss(it.title.clone()));
    m.set_d_person(ss(it.person.clone().unwrap_or_default()));
    if is_event {
        let s = it.start.as_deref().and_then(present::naive);
        m.set_d_due(ss(s.map(|d| d.format("%Y-%m-%d").to_string()).unwrap_or_default()));
        m.set_d_time(ss(s.map(|d| d.format("%H:%M").to_string()).unwrap_or_default()));
    } else {
        m.set_d_due(ss(it.due.clone().unwrap_or_default()));
        m.set_d_time(ss(it.due_time.clone().unwrap_or_default()));
    }
    m.set_d_repeat(present::repeat_index(it.repeat_rule.as_ref()));
    m.set_d_notes(ss(it.my_notes.clone().unwrap_or_default()));
    let steps: Vec<Step> = it
        .steps
        .iter()
        .enumerate()
        .map(|(i, s)| Step { text: ss(s.clone()), done: it.steps_done.contains(&(i as i64)) })
        .collect();
    m.set_d_steps(model(steps));
    let from = it
        .origin
        .as_ref()
        .filter(|o| !o.text.is_empty())
        .map(|o| {
            let who = o.sender.clone().unwrap_or_else(|| if o.from_me { "You".into() } else { "Someone".into() });
            let when = o.at.as_deref().and_then(present::naive).map(|d| d.format(" · %a %-I:%M %p").to_string()).unwrap_or_default();
            format!("{who}{when}\n“{}”", o.text.chars().take(400).collect::<String>())
        })
        .unwrap_or_default();
    m.set_d_from(ss(from));
    let event = ctx.st.borrow().detail.as_ref().and_then(|d| d.event.clone());
    let mut when: Vec<String> = event.iter().map(|e| present::detail_line(e, today_date(&ctx.st.borrow()))).collect();
    if event.is_some() {
        // the row already said it all
    } else if let Some(l) = it.list.as_deref().or(it.collection_label.as_deref()) {
        when.push(format!("In {l}"));
    }
    if let Some(r) = &it.repeat_rule {
        when.push(r.label());
    }
    m.set_d_when(ss(when.join(" · ")));
    let mut st = ctx.st.borrow_mut();
    if let Some(d) = &mut st.detail {
        d.is_event = is_event;
        d.due = it.due.clone();
        d.due_time = it.due_time.clone();
        d.item = Some(it);
    }
}

fn detail(ctx: &Rc<Ctx>) -> Option<(Api, Detail)> {
    let st = ctx.st.borrow();
    Some((st.api.clone()?, st.detail.clone()?))
}

fn close_detail(ctx: &Rc<Ctx>) {
    ctx.main.set_detail_open(false);
    let mut st = ctx.st.borrow_mut();
    st.detail = None;
    st.selected_entry.clear();
    drop(st);
    show_today(ctx);
}

fn detail_save(ctx: &Rc<Ctx>) {
    let Some((api, d)) = detail(ctx) else { return };
    let Some(id) = d.item_id.clone() else { return };
    let m = &ctx.main;
    let title = m.get_d_title().to_string();
    let person = m.get_d_person().to_string();
    let notes = m.get_d_notes().to_string();
    let due = m.get_d_due().trim().to_string();
    let time = m.get_d_time().trim().to_string();
    let repeat = m.get_d_repeat();
    let old = d.item.clone().unwrap_or_default();
    if !due.is_empty() && present::day(&due).is_none() {
        show_error(ctx, "Dates look like 2026-12-02.");
        return;
    }
    if !time.is_empty() && chrono::NaiveTime::parse_from_str(&time, "%H:%M").is_err() {
        show_error(ctx, "Times look like 15:30.");
        return;
    }
    let is_event = d.is_event;
    ctx.main.set_d_busy(true);
    run(
        async move {
            let title_ch = (title.trim() != old.title && !title.trim().is_empty()).then(|| title.trim().to_string());
            let old_person = old.person.clone().unwrap_or_default();
            let person_ch = person.trim() != old_person;
            let notes_ch = notes != old.my_notes.clone().unwrap_or_default();
            if title_ch.is_some() || person_ch || notes_ch {
                api.edit_item(
                    &id,
                    title_ch.as_deref(),
                    if person_ch && !person.trim().is_empty() { Some(person.trim()) } else { None },
                    person_ch && person.trim().is_empty(),
                    if notes_ch { Some(notes.as_str()) } else { None },
                )
                .await?;
            }
            if !is_event && repeat != present::repeat_index(old.repeat_rule.as_ref()) {
                api.set_repeat(&id, present::repeat_rule(repeat)).await?;
            }
            if is_event {
                let old_start = old.start.as_deref().and_then(present::naive).map(|d| d.format("%Y-%m-%dT%H:%M").to_string()).unwrap_or_default();
                let new_start = if due.is_empty() { String::new() } else { format!("{due}T{}", if time.is_empty() { "09:00" } else { &time }) };
                if !new_start.is_empty() && new_start != old_start {
                    api.reschedule_event(&id, &new_start).await?;
                }
            } else if due != old.due.clone().unwrap_or_default() || time != old.due_time.clone().unwrap_or_default() {
                api.reschedule(&id, (!due.is_empty()).then_some(due.as_str()), (!time.is_empty()).then_some(time.as_str())).await?;
            }
            Ok::<(), anyhow::Error>(())
        },
        |ctx, r| {
            ctx.main.set_d_busy(false);
            match r {
                Ok(()) => {
                    close_detail(ctx);
                    after_change(ctx, Some("Saved.".into()));
                }
                Err(e) => show_error(ctx, &e.to_string()),
            }
        },
    );
}

fn detail_done(ctx: &Rc<Ctx>) {
    let Some((api, d)) = detail(ctx) else { return };
    close_detail(ctx);
    act(
        ctx,
        async move {
            match (d.item_id, d.apple_id) {
                (Some(id), _) => api.set_done(&id, true).await.map(|_| ()),
                (None, Some(a)) => api.apple_done(&a, true).await.map(|_| ()),
                _ => Ok(()),
            }
        },
        Some("Done.".into()),
    );
}

fn detail_target(d: &Detail) -> Target {
    Target { item_id: d.item_id.clone(), apple_id: d.apple_id.clone(), due: d.due.clone(), due_time: d.due_time.clone() }
}

fn detail_move(ctx: &Rc<Ctx>, x: f32, y: f32) {
    let Some((_, d)) = detail(ctx) else { return };
    open_move(ctx, vec![detail_target(&d)], "", x, y);
}

fn open_map(ctx: &Rc<Ctx>) {
    let place = ctx.main.get_d_map().to_string();
    if let Err(e) = platform::open_web(&format!("https://www.google.com/maps/search/?api=1&query={}", crate::api::seg(&place))) {
        show_error(ctx, &format!("Couldn't open the map: {e}"));
    }
}

fn detail_delete(ctx: &Rc<Ctx>) {
    let Some((_, d)) = detail(ctx) else { return };
    let t = detail_target(&d);
    close_detail(ctx);
    delete_target(ctx, t);
}

fn item_call(ctx: &Rc<Ctx>, f: impl FnOnce(Api, String) -> std::pin::Pin<Box<dyn Future<Output = Result<Item>> + Send>> + 'static) {
    let Some((api, d)) = detail(ctx) else { return };
    let Some(id) = d.item_id else { return };
    ctx.main.set_d_busy(true);
    run(f(api, id), |ctx, r| {
        ctx.main.set_d_busy(false);
        match r {
            Ok(it) => fill_item(ctx, it),
            Err(e) => show_error(ctx, &e.to_string()),
        }
    });
}

fn capture(ctx: &Rc<Ctx>, text: String, then: impl FnOnce(&Rc<Ctx>, Result<String>) + Send + 'static) {
    let Some(api) = api(ctx) else {
        then(ctx, Err(anyhow::anyhow!("Connect to your brain first (Settings).")));
        return;
    };
    run(async move { api.capture(&text).await.map(|r| r.label.unwrap_or_default()) }, move |ctx, r| {
        then(ctx, r);
        // the brain works on it for a moment; look again shortly
        let t = Timer::default();
        t.start(TimerMode::SingleShot, Duration::from_secs(6), || with_ctx(refresh_all));
        ctx.timers.borrow_mut().push(t);
    });
}

fn ask(ctx: &Rc<Ctx>, q: String) {
    let Some(api) = api(ctx) else { return };
    if q.trim().is_empty() {
        return;
    }
    ctx.main.set_ask_busy(true);
    ctx.main.set_ask_answer(ss(""));
    ctx.main.set_ask_sources(model(vec![]));
    run(async move { api.ask(&q).await }, |ctx, r| {
        ctx.main.set_ask_busy(false);
        match r {
            Ok(a) => {
                ctx.main.set_ask_answer(ss(if a.answer.is_empty() { "I couldn't find anything about that.".to_string() } else { a.answer }));
                ctx.main.set_ask_sources(model(
                    a.sources.into_iter().map(|s| Todo { id: ss(s.id), title: ss(s.title), sub: ss(s.subtitle.unwrap_or_default()), done: false, ..Default::default() }).collect(),
                ));
            }
            Err(e) => ctx.main.set_ask_answer(ss(e.to_string())),
        }
    });
}

fn connect(ctx: &Rc<Ctx>, code: &str) {
    let Some(cfg) = conn::parse_code(code) else {
        ctx.main.set_s_error(ss("That isn't a connection code or an address."));
        return;
    };
    ctx.main.set_s_error(ss(""));
    let api = Api::new(cfg.clone());
    let a = api.clone();
    run(async move { a.info().await }, move |ctx, r| match r {
        Ok(_) => {
            {
                let mut st = ctx.st.borrow_mut();
                st.settings.set_server(Some(&cfg));
                st.api = Some(api);
                st.online = true;
                st.fired.clear();
            }
            store::save(&ctx.st.borrow().settings);
            ctx.main.set_s_code(ss(""));
            show_note(ctx, &format!("Connected to {}.", cfg.host()));
            nav(ctx, "today");
            refresh_all(ctx);
        }
        Err(e) => ctx.main.set_s_error(ss(format!("Couldn't connect: {e}"))),
    });
}

fn settings_to_ui(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let m = &ctx.main;
    m.set_s_notifications(st.settings.notifications);
    m.set_s_startup(st.settings.start_with_windows);
    m.set_s_theme(match st.settings.theme.as_str() {
        "light" => 1,
        "dark" => 2,
        _ => 0,
    });
    m.set_s_mica(st.settings.mica);
    m.set_version(ss(env!("CARGO_PKG_VERSION")));
    let hk = if cfg!(windows) { st.hotkey.clone() } else { "Win+Shift+Space".to_string() };
    m.set_hotkey(ss(hk.clone()));
    ctx.flyout.set_hotkey(ss(hk.clone()));
    ctx.palette.set_hotkey(ss(hk));
    let _ = platform::set_autostart(st.settings.start_with_windows);
}

// =====================================================================================================
// wiring
// =====================================================================================================

fn wire_main(ctx: &Rc<Ctx>) {
    let m = &ctx.main;
    m.on_nav(|p| with_ctx(|ctx| nav(ctx, &p)));
    m.on_search(|q| {
        with_ctx(|ctx| {
            ctx.main.set_page(ss("ask"));
            ctx.main.set_ask_question(q.clone());
            ask(ctx, q.to_string());
        })
    });
    m.on_new_capture(|| with_ctx(|ctx| show_palette(ctx, "capture")));
    m.on_refresh(|| with_ctx(refresh_all));
    m.on_dismiss_banner(|| {
        with_ctx(|ctx| {
            ctx.main.set_banner(ss(""));
            ctx.st.borrow_mut().banner_dismissed = true;
        })
    });

    // Today
    m.on_prev_week(|| with_ctx(|ctx| shift_day(ctx, -7)));
    m.on_next_week(|| with_ctx(|ctx| shift_day(ctx, 7)));
    m.on_pick_day(|d| {
        with_ctx(|ctx| {
            let today = ctx.st.borrow().today.as_ref().map(|t| t.today.clone()).unwrap_or_default();
            let day = if d.as_str() == today { None } else { Some(d.to_string()) };
            set_day(ctx, day);
        })
    });
    m.on_plan_today(|| with_ctx(open_plan));
    m.on_plan_close(|| {
        with_ctx(|ctx| {
            ctx.main.set_plan_open(false);
            ctx.main.set_plan_pick_open(false);
            refresh_all(ctx);
        })
    });
    m.on_plan_keep(|id| with_ctx(|ctx| plan_keep(ctx, &id)));
    m.on_plan_leave(|id| with_ctx(|ctx| plan_leave(ctx, &id)));
    m.on_plan_nudge(|id, action, days| {
        with_ctx(|ctx| plan_nudge(ctx, &id, action.as_str(), (action == "snooze").then_some(days.max(1) as u32)))
    });
    m.on_plan_break(|id| with_ctx(|ctx| plan_break(ctx, &id)));
    m.on_plan_pick(|id| with_ctx(|ctx| plan_pick(ctx, &id)));
    m.on_plan_pick_set(|| with_ctx(plan_pick_set));
    m.on_plan_pick_cancel(|| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().plan_picking = None;
            ctx.main.set_plan_pick_open(false);
        })
    });
    m.on_wrap_up(|| with_ctx(open_wrap));
    m.on_wrap_close(|| {
        with_ctx(|ctx| {
            ctx.main.set_wrap_open(false);
            refresh_all(ctx);
        })
    });
    m.on_wrap_act(|id, what| with_ctx(|ctx| wrap_act(ctx, &id, &what)));
    m.on_tip_accept(|id| {
        with_ctx(|ctx| {
            let Some(api) = api(ctx) else { return };
            let id = id.to_string();
            act(ctx, async move { api.weather_suggestion(&id, true).await }, Some("Moved to a drier day.".into()));
        })
    });
    m.on_tip_dismiss(|id| {
        with_ctx(|ctx| {
            let Some(api) = api(ctx) else { return };
            let id = id.to_string();
            act(ctx, async move { api.weather_suggestion(&id, false).await }, None);
        })
    });
    m.on_open_entry(|id| with_ctx(|ctx| open_entry(ctx, &id)));
    m.on_toggle_todo(|id| with_ctx(|ctx| entry_done(ctx, &id)));
    m.on_add_todo(|text| {
        with_ctx(|ctx| {
            capture(ctx, text.to_string(), |ctx, r| match r {
                Ok(_) => show_note(ctx, "Added"),
                Err(e) => show_error(ctx, &e.to_string()),
            })
        })
    });
    // Today's "Needs a look" card: Add as it is (Edit opens the Review card)
    m.on_review_approve(|event, command, title| {
        with_ctx(|ctx| {
            let Some(api) = api(ctx) else { return };
            let (event, command, title) = (event.to_string(), command.to_string(), title.to_string());
            let edits = if title.trim().is_empty() || command.is_empty() {
                vec![]
            } else {
                vec![ReviewEdit { command_id: command, title: Some(title), person: None }]
            };
            act(ctx, async move { api.approve(&event, &edits).await.map(|_| ()) }, Some("Added.".into()));
        })
    });
    m.on_review_skip(|event| with_ctx(|ctx| review_decide(ctx, &event, false)));
    m.on_review_add(|event| with_ctx(|ctx| review_decide(ctx, &event, true)));
    m.on_review_edit_title(|id, title| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().review_edits.entry(id.to_string()).or_default().0 = Some(title.trim().to_string());
            show_review(ctx);
        })
    });
    m.on_review_edit_person(|id, who| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().review_edits.entry(id.to_string()).or_default().1 = Some(who.to_string());
            show_review(ctx);
        })
    });
    m.on_open_review(|| with_ctx(|ctx| nav(ctx, "review")));
    m.on_learned_keep(|id| with_ctx(|ctx| learned_act(ctx, &id, true, None)));
    m.on_learned_ignore(|id| with_ctx(|ctx| learned_act(ctx, &id, false, None)));
    m.on_learned_save(|id, text| {
        let text = text.trim().to_string();
        if !text.is_empty() {
            with_ctx(|ctx| learned_act(ctx, &id, true, Some(text)));
        }
    });
    m.on_remove_person(|key| with_ctx(|ctx| remove_person(ctx, &key)));
    m.on_restore_person(|label| with_ctx(|ctx| restore_person(ctx, &label)));
    m.on_retry_failed(|| with_ctx(retry_failed));
    m.on_banner_act(|| {
        with_ctx(|ctx| {
            ctx.main.set_banner_action(ss(""));
            let undo = ctx.st.borrow_mut().undo.take();
            match undo {
                Some(Undo::Nudge(id)) => undo_nudge(ctx, id),
                Some(Undo::Person(label)) => restore_person(ctx, &label),
                Some(Undo::Moved(back)) => put_back(ctx, back),
                Some(Undo::Deleted(id)) => {
                    let Some(api) = api(ctx) else { return };
                    act(ctx, async move { api.restore(&id).await.map(|_| ()) }, Some("It's back.".into()));
                }
                Some(Undo::Done(id)) => {
                    let Some(api) = api(ctx) else { return };
                    act(ctx, async move { api.set_done(&id, false).await.map(|_| ()) }, Some("It's back.".into()));
                }
                None => {}
            }
        })
    });

    // details
    m.on_detail_close(|| with_ctx(close_detail));
    m.on_detail_save(|| with_ctx(detail_save));
    m.on_detail_done(|| with_ctx(detail_done));
    m.on_detail_move(|x, y| with_ctx(|ctx| detail_move(ctx, x, y)));
    m.on_open_map(|| with_ctx(open_map));
    m.on_menu_pick(|k| with_ctx(|ctx| menu_pick(ctx, &k)));
    m.on_move_entry(|id, x, y| {
        with_ctx(|ctx| {
            let Some(e) = find_entry(&ctx.st.borrow(), &id) else { return };
            open_move(ctx, vec![Target::of(&e)], "", x, y);
        })
    });
    m.on_delete_entry(|id| {
        with_ctx(|ctx| {
            let Some(e) = find_entry(&ctx.st.borrow(), &id) else { return };
            delete_target(ctx, Target::of(&e));
        })
    });
    m.on_detail_delete(|| with_ctx(detail_delete));
    m.on_detail_breakdown(|| {
        with_ctx(|ctx| {
            item_call(ctx, |api, id| {
                Box::pin(async move {
                    api.breakdown(&id).await?;
                    api.item(&id).await
                })
            })
        })
    });
    m.on_step_toggle(|i| with_ctx(|ctx| item_call(ctx, move |api, id| Box::pin(async move { api.step_toggle(&id, i as i64).await }))));
    m.on_step_add(|t| {
        with_ctx(|ctx| {
            let t = t.to_string();
            item_call(ctx, move |api, id| Box::pin(async move { api.step_add(&id, &t).await }))
        })
    });

    // People
    m.on_search_people(|t| with_ctx(|ctx| search_people(ctx, &t)));
    m.on_select_person(|k| with_ctx(|ctx| select_person(ctx, &k)));
    m.on_need_act(|id| with_ctx(|ctx| need_act(ctx, &id)));
    m.on_need_more(|id, x, y| with_ctx(|ctx| need_menu(ctx, &id, x, y)));
    m.on_need_all(|| {
        with_ctx(|ctx| {
            let all = !ctx.st.borrow().needs_all;
            ctx.st.borrow_mut().needs_all = all;
            show_people(ctx);
        })
    });
    m.on_person_remind(|x, y| with_ctx(|ctx| person_menu(ctx, "remind", x, y)));
    m.on_person_add(|x, y| with_ctx(|ctx| person_menu(ctx, "add", x, y)));
    m.on_person_more(|x, y| with_ctx(|ctx| person_menu(ctx, "more", x, y)));
    m.on_person_act(|v, id, x, y| with_ctx(|ctx| person_act(ctx, &v, &id, x, y)));
    m.on_set_cadence(|i| with_ctx(|ctx| set_cadence(ctx, i)));
    m.on_ask_person(|q| with_ctx(|ctx| ask_person(ctx, q.to_string())));
    m.on_open_item(|id| with_ctx(|ctx| open_item(ctx, &id)));
    m.on_prompt_submit(|| with_ctx(prompt_submit));

    // Lists
    m.on_select_list(|k| with_ctx(|ctx| select_list(ctx, &k)));
    m.on_list_menu(|k, x, y| with_ctx(|ctx| list_menu(ctx, &k, x, y)));
    m.on_search_lists(|t| with_ctx(|ctx| search_lists(ctx, &t)));
    m.on_set_list_group(|i| with_ctx(|ctx| set_list_group(ctx, i)));
    m.on_add_to_list(|text| with_ctx(|ctx| add_to_list(ctx, text.trim().to_string(), false)));
    m.on_list_add_edited(|| with_ctx(|ctx| ctx.main.set_list_note(ss(""))));
    m.on_list_add_anyway(|| {
        with_ctx(|ctx| {
            let again = std::mem::take(&mut ctx.st.borrow_mut().list_again);
            let list = current_list(&ctx.st.borrow());
            if let Some(l) = list {
                add_all(ctx, l.name, again, true);
            }
        })
    });
    m.on_list_act(|v, id, x, y| with_ctx(|ctx| list_act(ctx, &v, &id, x, y)));
    m.on_list_empty_act(|| {
        with_ctx(|ctx| {
            let (list, text) = {
                let st = ctx.st.borrow();
                (st.lists.as_ref().and_then(lists::first_shop).map(|l| l.name.clone()), st.list_query.clone())
            };
            if let Some(l) = list {
                select_list(ctx, &format!("mine:{l}"));
                add_all(ctx, l, vec![present::sentence(&text)], false);
            }
        })
    });
    m.on_set_aisle(|a| with_ctx(|ctx| set_aisle(ctx, &a)));

    m.on_ask(|q| with_ctx(|ctx| ask(ctx, q.to_string())));

    // Settings
    m.on_connect(|code| with_ctx(|ctx| connect(ctx, &code)));
    m.on_set_notifications(|v| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().settings.notifications = v;
            store::save(&ctx.st.borrow().settings);
        })
    });
    m.on_set_startup(|v| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().settings.start_with_windows = v;
            store::save(&ctx.st.borrow().settings);
            if let Err(e) = platform::set_autostart(v) {
                show_error(ctx, &format!("Couldn't change Start with Windows: {e}"));
            }
        })
    });
    m.on_set_theme(|i| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().settings.theme = match i {
                1 => "light",
                2 => "dark",
                _ => "system",
            }
            .into();
            store::save(&ctx.st.borrow().settings);
            apply_theme(ctx);
        })
    });
    m.on_set_mica(|v| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().settings.mica = v;
            store::save(&ctx.st.borrow().settings);
        })
    });
}

fn wire_flyout(ctx: &Rc<Ctx>) {
    let f = &ctx.flyout;
    f.on_dismiss(|| with_ctx(|ctx| {
        let _ = ctx.flyout.hide();
    }));
    f.on_next_done(|id| with_ctx(|ctx| entry_done(ctx, &id)));
    f.on_next_move(|id| with_ctx(|ctx| entry_snooze(ctx, &id, "tomorrow")));
    f.on_toggle_todo(|id| with_ctx(|ctx| entry_done(ctx, &id)));
    f.on_capture(|text| {
        with_ctx(|ctx| {
            ctx.flyout.set_note(ss("Sending…"));
            capture(ctx, text.to_string(), |ctx, r| {
                ctx.flyout.set_note(ss(match r {
                    Ok(_) => "Got it — your brain is sorting it out.".to_string(),
                    Err(e) => e.to_string(),
                }))
            })
        })
    });
    f.on_open_app(|| {
        with_ctx(|ctx| {
            let _ = ctx.flyout.hide();
            show_main(ctx);
            nav(ctx, "today");
        })
    });
    f.on_add_to_groceries(|| {
        with_ctx(|ctx| {
            let _ = ctx.flyout.hide();
            show_main(ctx);
            let list = ctx.flyout.get_grocery_list();
            select_list(ctx, &format!("mine:{list}"));
            nav(ctx, "lists");
            ctx.main.set_add_tick(ctx.main.get_add_tick() + 1);
        })
    });
    f.on_ask(|| with_ctx(|ctx| show_palette(ctx, "ask")));
    f.on_open_settings(|| {
        with_ctx(|ctx| {
            let _ = ctx.flyout.hide();
            show_main(ctx);
            nav(ctx, "settings");
        })
    });
}

fn wire_palette(ctx: &Rc<Ctx>) {
    let p = &ctx.palette;
    p.on_dismiss(|| with_ctx(|ctx| {
        let _ = ctx.palette.hide();
    }));
    p.on_open_app(|| with_ctx(show_main));
    p.on_submit(|mode, text| {
        with_ctx(|ctx| {
            ctx.palette.set_busy(true);
            ctx.palette.set_result(ss(""));
            ctx.palette.set_result_error(false);
            ctx.palette.set_sources(model(vec![]));
            if mode.as_str() == "ask" {
                let Some(api) = api(ctx) else {
                    ctx.palette.set_busy(false);
                    ctx.palette.set_result(ss("Connect to your brain first (Settings)."));
                    ctx.palette.set_result_error(true);
                    return;
                };
                let q = text.to_string();
                run(async move { api.ask(&q).await }, |ctx, r| {
                    ctx.palette.set_busy(false);
                    match r {
                        Ok(a) => {
                            ctx.palette.set_result(ss(if a.answer.is_empty() { "I couldn't find anything about that.".to_string() } else { a.answer }));
                            ctx.palette.set_sources(model(
                                a.sources.into_iter().take(4).map(|s| Todo { id: ss(s.id), title: ss(s.title), sub: ss(s.subtitle.unwrap_or_default()), done: false, ..Default::default() }).collect(),
                            ));
                        }
                        Err(e) => {
                            ctx.palette.set_result(ss(e.to_string()));
                            ctx.palette.set_result_error(true);
                        }
                    }
                });
            } else {
                capture(ctx, text.to_string(), |ctx, r| {
                    ctx.palette.set_busy(false);
                    match r {
                        Ok(_) => {
                            ctx.palette.set_text(ss(""));
                            ctx.palette.set_result(ss("Got it."));
                            let t = Timer::default();
                            t.start(TimerMode::SingleShot, Duration::from_millis(1600), || {
                                with_ctx(|ctx| {
                                    if ctx.palette.get_text().is_empty() && !ctx.palette.get_busy() {
                                        let _ = ctx.palette.hide();
                                    }
                                })
                            });
                            ctx.timers.borrow_mut().push(t);
                        }
                        Err(e) => {
                            ctx.palette.set_result(ss(e.to_string()));
                            ctx.palette.set_result_error(true);
                        }
                    }
                });
            }
        })
    });
}

fn set_day(ctx: &Rc<Ctx>, day: Option<String>) {
    let is_today = day.is_none();
    {
        let mut st = ctx.st.borrow_mut();
        st.day = day;
        if is_today {
            st.timeline = st.today.clone();
        }
    }
    show_today(ctx);
    if is_today {
        refresh_today(ctx);
    } else {
        load_timeline(ctx);
    }
}

fn shift_day(ctx: &Rc<Ctx>, days: i64) {
    let (cur, today) = {
        let st = ctx.st.borrow();
        let today = today_str(&st);
        (st.day.clone().unwrap_or_else(|| today.clone()), today)
    };
    let Some(d) = present::day(&cur) else { return };
    let next = (d + chrono::Duration::days(days)).format("%Y-%m-%d").to_string();
    set_day(ctx, if next == today { None } else { Some(next) });
}

// =====================================================================================================
// Plan today and Wrap up: one card at a time, like the iPhone and iPad
// =====================================================================================================

/// Every loose to-do as a card (GET /api/v1/plan), minus the ones you left alone today.
fn open_plan(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    {
        let mut st = ctx.st.borrow_mut();
        st.plan.clear();
        st.plan_handled = 0;
        st.plan_summary.clear();
        st.plan_steps.clear();
        st.plan_picking = None;
        st.plan_busy = false;
        st.plan_breaking = false;
    }
    let m = &ctx.main;
    m.set_plan_pick_open(false);
    m.set_plan_breaking(false);
    m.set_plan_has(false);
    m.set_plan_summary(model(vec![]));
    m.set_plan_next(model(vec![]));
    m.set_plan_loading(true);
    m.set_plan_open(true);
    run(async move { api.plan().await }, |ctx, r| {
        ctx.main.set_plan_loading(false);
        match r {
            Ok(p) => {
                {
                    let mut st = ctx.st.borrow_mut();
                    let today = today_str(&st);
                    let left: Vec<String> = st.settings.left_on(&today).to_vec();
                    st.plan = p.cards.into_iter().filter(|c| !left.contains(&c.entry.id)).collect();
                }
                show_plan(ctx);
            }
            Err(e) => {
                ctx.main.set_plan_open(false);
                show_error(ctx, &e.to_string());
            }
        }
    });
}

fn show_plan(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let m = &ctx.main;
    m.set_plan_has(!st.plan.is_empty());
    if st.plan.first().map(|c| c.entry.id.as_str()) != Some(m.get_plan_top().id.as_str()) {
        m.set_plan_nudge_open(false);   // a new card: its Not now choices start closed
    }
    if let Some(c) = st.plan.first() {
        let e = &c.entry;
        let who = e.person.as_ref().map(|p| p.label.clone());
        let steps = e.item_id.as_ref().and_then(|i| st.plan_steps.get(i)).cloned().unwrap_or_default();
        m.set_plan_top(PlanCardView {
            id: ss(e.id.clone()),
            why: ss(present::sentence(c.why.as_deref().unwrap_or(""))),
            why_red: e.late,
            has_person: who.is_some(),
            face: who.as_deref().map(|w| face_of(&st, w, 28)).unwrap_or_default(),
            title: ss(e.title.clone()),
            chip: ss(if c.suggest_label.is_empty() { "Anytime today".to_string() } else { c.suggest_label.clone() }),
            steps: model(steps.into_iter().map(ss).collect()),
            first_step: ss(c.first_step.clone().unwrap_or_default()),
            can_break: e.item_id.is_some(),
            nudge: ss(c.nudge_id.clone().unwrap_or_default()),
        });
        m.set_plan_position(ss(format!("{} of {}", st.plan_handled + 1, st.plan_handled + st.plan.len())));
    }
    let next = st
        .plan
        .iter()
        .skip(1)
        .take(8)
        .map(|c| PlanNext {
            title: ss(c.entry.title.clone()),
            time: ss(c.suggest_label.split(" · ").next().unwrap_or("").to_string()),
        })
        .collect();
    m.set_plan_next(model(next));
    m.set_plan_summary(model(st.plan_summary.iter().map(|(t, w)| PlanNext { title: ss(t.clone()), time: ss(w.clone()) }).collect()));
}

/// Today → : at the suggested time (no slot left today → today, anytime).
fn plan_keep(ctx: &Rc<Ctx>, id: &str) {
    let Some(c) = ctx.st.borrow().plan.iter().find(|c| c.entry.id == id).cloned() else { return };
    let today = today_str(&ctx.st.borrow());
    let (day, time) = match c.suggest_at.as_deref().and_then(present::naive) {
        Some(d) => (d.format("%Y-%m-%d").to_string(), Some(d.format("%H:%M").to_string())),
        None => (today, None),
    };
    plan_schedule(ctx, c, day, time);
}

/// Not now on a "Call Mom" card: snooze / dismiss the nudge, and the card leaves the deck.
fn plan_nudge(ctx: &Rc<Ctx>, id: &str, action: &str, days: Option<u32>) {
    let Some(c) = ctx.st.borrow().plan.iter().find(|c| c.entry.id == id).cloned() else { return };
    let Some(nid) = c.nudge_id.clone() else { return };
    let Some(api) = api(ctx) else { return };
    let (action, card) = (action.to_string(), id.to_string());
    let a2 = action.clone();
    run(async move { api.nudge(&nid, &a2, days).await }, move |ctx, r| match r {
        Ok(_) => {
            {
                let mut st = ctx.st.borrow_mut();
                st.plan.retain(|c| c.entry.id != card);
                st.plan_handled += 1;
                st.plan_picking = None;
            }
            ctx.main.set_plan_pick_open(false);
            show_plan(ctx);
            show_note(ctx, &if action == "snooze" {
                format!("Snoozed until {}.", present::snooze_until(days.unwrap_or(1), Local::now().date_naive()))
            } else {
                "Okay — it'll come back next cycle.".to_string()
            });
            load_people(ctx);
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

/// ← Leave it: no change, and not offered again today (remembered across restarts).
fn plan_leave(ctx: &Rc<Ctx>, id: &str) {
    {
        let mut st = ctx.st.borrow_mut();
        let today = today_str(&st);
        st.settings.leave(&today, id);
        st.plan.retain(|c| c.entry.id != id);
        st.plan_handled += 1;
        st.plan_picking = None;
        store::save(&st.settings);
    }
    ctx.main.set_plan_pick_open(false);
    show_plan(ctx);
}

/// Puts a card's to-do on `day` (at `time`, or anytime), then moves to the next card.
fn plan_schedule(ctx: &Rc<Ctx>, c: PlanSuggestion, day: String, time: Option<String>) {
    let Some(api) = api(ctx) else { return };
    {
        let mut st = ctx.st.borrow_mut();
        if st.plan_busy {
            return;
        }
        st.plan_busy = true;
    }
    let e = c.entry.clone();
    let checkin = c.checkin_key.clone();
    let (d2, t2) = (day.clone(), time.clone());
    run(
        async move {
            // a keep-in-touch card makes "Call <name>" at that time instead of moving anything
            if let Some(k) = checkin {
                return api.checkin(&k, Some(&d2), t2.as_deref(), "call").await;
            }
            match (&e.item_id, &e.apple_id) {
                (Some(i), _) => api.reschedule(i, Some(&d2), t2.as_deref()).await.map(|_| ()),
                (None, Some(a)) => api.apple_move(a, Some(&d2), t2.as_deref()).await.map(|_| ()),
                _ => Err(anyhow::anyhow!("This one can't be moved from here.")),
            }
        },
        move |ctx, r| {
            ctx.st.borrow_mut().plan_busy = false;
            match r {
                Ok(()) => {
                    {
                        let mut st = ctx.st.borrow_mut();
                        let today = today_str(&st);
                        let when = present::plan_when(&day, time.as_deref(), &today);
                        st.plan_summary.push((c.entry.title.clone(), when));
                        st.plan.retain(|x| x.entry.id != c.entry.id);
                        st.plan_handled += 1;
                        st.plan_picking = None;
                    }
                    ctx.main.set_plan_pick_open(false);
                    show_plan(ctx);
                }
                Err(e) => show_error(ctx, &e.to_string()),
            }
        },
    );
}

/// Break it down: your model's steps, shown on the card (Second Brain's to-dos only).
fn plan_break(ctx: &Rc<Ctx>, id: &str) {
    let Some(api) = api(ctx) else { return };
    let Some(item) = ctx.st.borrow().plan.iter().find(|c| c.entry.id == id).and_then(|c| c.entry.item_id.clone()) else {
        return;
    };
    {
        let mut st = ctx.st.borrow_mut();
        if st.plan_breaking {
            return;
        }
        st.plan_breaking = true;
    }
    ctx.main.set_plan_breaking(true);
    let key = item.clone();
    run(async move { api.breakdown_steps(&item).await }, move |ctx, r| {
        ctx.st.borrow_mut().plan_breaking = false;
        ctx.main.set_plan_breaking(false);
        match r {
            Ok(b) => {
                let mut steps = vec![b.first_step.clone()];
                steps.extend(b.steps.into_iter().filter(|s| *s != b.first_step));
                steps.retain(|s| !s.trim().is_empty());
                ctx.st.borrow_mut().plan_steps.insert(key, steps);
                show_plan(ctx);
            }
            Err(e) => show_error(ctx, &e.to_string()),
        }
    });
}

/// Day & time: the picker, preset to the suggested slot.
fn plan_pick(ctx: &Rc<Ctx>, id: &str) {
    let (d, t) = {
        let st = ctx.st.borrow();
        let Some(c) = st.plan.iter().find(|c| c.entry.id == id) else { return };
        present::pick_start(c.suggest_at.as_deref(), &today_str(&st))
    };
    ctx.st.borrow_mut().plan_picking = Some(id.to_string());
    let m = &ctx.main;
    m.set_plan_pick_day(ss(d));
    m.set_plan_pick_time(ss(t));
    m.set_plan_pick_error(ss(""));
    m.set_plan_pick_open(true);
}

fn plan_pick_set(ctx: &Rc<Ctx>) {
    let Some(id) = ctx.st.borrow().plan_picking.clone() else { return };
    let (d, t) = (ctx.main.get_plan_pick_day().to_string(), ctx.main.get_plan_pick_time().to_string());
    let Some((day, time)) = present::parse_pick(&d, &t) else {
        ctx.main.set_plan_pick_error(ss("Use a day like 2026-12-08 and a time like 2:30 PM."));
        return;
    };
    let Some(c) = ctx.st.borrow().plan.iter().find(|c| c.entry.id == id).cloned() else { return };
    plan_schedule(ctx, c, day, time);
}

/// What's left from today (same filter as the iPhone's Wrap Up).
fn open_wrap(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    {
        let mut st = ctx.st.borrow_mut();
        st.wrap.clear();
        st.wrap_handled = 0;
        st.wrap_busy = false;
    }
    let m = &ctx.main;
    m.set_wrap_has(false);
    m.set_wrap_handled(0);
    m.set_wrap_next(model(vec![]));
    m.set_wrap_loading(true);
    m.set_wrap_open(true);
    run(fetch::<Timeline>(api, Api::timeline_path(None), "timeline-today".into()), |ctx, r| {
        ctx.main.set_wrap_loading(false);
        match r {
            Ok((t, _)) => {
                ctx.st.borrow_mut().wrap = present::wrap_left(&t);
                show_wrap(ctx);
            }
            Err(e) => {
                ctx.main.set_wrap_open(false);
                show_error(ctx, &e.to_string());
            }
        }
    });
}

fn show_wrap(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let m = &ctx.main;
    m.set_wrap_has(!st.wrap.is_empty());
    m.set_wrap_handled(st.wrap_handled as i32);
    if let Some(e) = st.wrap.first() {
        let who = e.person.as_ref().map(|p| p.label.clone());
        m.set_wrap_top(WrapCardView {
            id: ss(e.id.clone()),
            title: ss(e.title.clone()),
            sub: ss(present::wrap_sub(e)),
            sub_red: e.late,
            has_person: who.is_some(),
            face: who.as_deref().map(|w| face_of(&st, w, 28)).unwrap_or_default(),
            is_item: e.item_id.is_some(),
        });
        m.set_wrap_position(ss(format!("{} of {}", st.wrap_handled + 1, st.wrap_handled + st.wrap.len())));
    }
    let next = st
        .wrap
        .iter()
        .skip(1)
        .take(8)
        .map(|e| PlanNext { title: ss(e.title.clone()), time: ss(if e.late { "late" } else { "" }) })
        .collect();
    m.set_wrap_next(model(next));
}

/// Done → / ← Tomorrow (keeps its time, else 9 AM) / Next week / No date / Delete.
fn wrap_act(ctx: &Rc<Ctx>, id: &str, what: &str) {
    let Some(api) = api(ctx) else { return };
    let Some(e) = ctx.st.borrow().wrap.iter().find(|e| e.id == id).cloned() else { return };
    {
        let mut st = ctx.st.borrow_mut();
        if st.wrap_busy {
            return;
        }
        st.wrap_busy = true;
    }
    let today = today_str(&ctx.st.borrow());
    let time = e.due_time.clone().unwrap_or_else(|| "09:00".into());
    let (d1, d7) = (present::day_after(&today, 1), present::day_after(&today, 7));
    let what = what.to_string();
    let e2 = e.clone();
    run(
        async move {
            match (what.as_str(), e2.item_id.as_deref(), e2.apple_id.as_deref()) {
                ("done", Some(i), _) => api.set_done(i, true).await.map(|_| ()),
                ("done", None, Some(a)) => api.apple_done(a, true).await.map(|_| ()),
                ("tomorrow", Some(i), _) => api.reschedule(i, Some(&d1), Some(&time)).await.map(|_| ()),
                ("tomorrow", None, Some(a)) => api.apple_move(a, Some(&d1), Some(&time)).await.map(|_| ()),
                ("nextweek", Some(i), _) => api.reschedule(i, Some(&d7), Some(&time)).await.map(|_| ()),
                ("nextweek", None, Some(a)) => api.apple_move(a, Some(&d7), Some(&time)).await.map(|_| ()),
                ("nodate", Some(i), _) => api.reschedule(i, None, None).await.map(|_| ()),
                ("delete", Some(i), _) => api.delete(i).await.map(|_| ()),
                _ => Err(anyhow::anyhow!("That doesn't work for this one.")),
            }
        },
        move |ctx, r| {
            ctx.st.borrow_mut().wrap_busy = false;
            match r {
                Ok(()) => {
                    {
                        let mut st = ctx.st.borrow_mut();
                        st.wrap.retain(|x| x.id != e.id);
                        st.wrap_handled += 1;
                    }
                    show_wrap(ctx);
                }
                Err(err) => show_error(ctx, &err.to_string()),
            }
        },
    );
}

