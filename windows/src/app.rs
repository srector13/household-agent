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
use crate::models::*;
use crate::platform::{self, Platform, Signal, Toast};
use crate::present;
use crate::store::{self, Settings};
use crate::{
    CapturePalette, Chip, LearnedCard, LearnedRow, ListRow, MainWindow, PersonRow, PlanCardView, PlanNext, RemovedRow, ReviewCard,
    ReviewNext, ReviewProp, SnoozeOpt, Step, Todo, TrayFlyout, WrapCardView,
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
    entry_id: String,
    item_id: Option<String>,
    apple_id: Option<String>,
    due_time: Option<String>,
    item: Option<Item>,
    is_event: bool,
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
    /// The banner's Undo restores this person.
    undo_label: Option<String>,
    people: Vec<Person>,
    person: Option<PersonDetail>,
    todos: Option<ItemsPage>,
    collections: Option<ItemsPage>,
    list_key: String,
    /// item id → done, for the check boxes on People and Lists.
    item_done: HashMap<String, bool>,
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
        ctx.main.set_banner(ss("Connect to your brain: paste the connection code from your iPhone (Settings → Notifications & Connection)."));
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
    let tip = match (msgs, learned) {
        (0, 0) => "Second Brain".to_string(),
        (m, 0) => format!("Second Brain — {m} to review"),
        (0, l) => format!("Second Brain — {l} learned to look at"),
        (m, l) => format!("Second Brain — {m} to review, {l} learned"),
    };
    ctx.platform.set_tooltip(&tip);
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
                ctx.st.borrow_mut().online = false;
                let saved = store::cache_get("timeline-today").map(|(_, at)| at);
                ctx.st.borrow_mut().offline_since = saved;
                let when = saved
                    .map(|t| chrono::DateTime::<Local>::from(t).format(" from %-I:%M %p").to_string())
                    .unwrap_or_default();
                show_error(ctx, &format!("{e} Showing your saved copy{when}."));
            }
        }
        update_status(ctx);
    });
    refresh_today(ctx);
    load_timeline(ctx);
    load_review(ctx);
    load_learning(ctx);
    load_weather(ctx);
    let page = ctx.main.get_page().to_string();
    match page.as_str() {
        "people" => load_people(ctx),
        "lists" => load_lists(ctx),
        _ => {}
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
                initial: ss(present::initial(&who)),
                tint: present::tint(&who),
                night: ss(present::learned_night(&p.at)),
                text: ss(p.text.clone()),
                detail: ss(p.detail.clone().unwrap_or_default()),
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

/// Keep (used from the next message on) or ignore (never suggested again) one learned thing.
fn learned_act(ctx: &Rc<Ctx>, id: &str, keep: bool) {
    let Some(api) = api(ctx) else { return };
    // Take it off the card right away; the brain's answer is the new list.
    ctx.st.borrow_mut().learned.retain(|p| p.id != id);
    show_learned(ctx);
    let id = id.to_string();
    run(async move { api.learned_action(&id, keep).await }, move |ctx, r| match r {
        Ok(l) => {
            ctx.st.borrow_mut().learned = l.pending;
            show_learned(ctx);
            show_note(ctx, if keep { "Kept — your brain uses it from now on." } else { "Ignored — it won't come up again." });
        }
        Err(e) => {
            show_error(ctx, &e.to_string());
            load_learning(ctx);
        }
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

/// Removes someone from People (watched or just mentioned). Nothing is deleted; Undo brings them back.
fn remove_person(ctx: &Rc<Ctx>, key: &str) {
    let Some(api) = api(ctx) else { return };
    ctx.main.set_remove_open(false);
    let key = key.to_string();
    run(async move { api.remove_person(&key).await }, |ctx, r| match r {
        Ok(reply) => {
            let label = reply.removed.map(|x| x.label).unwrap_or_else(|| ctx.main.get_p_label().to_string());
            ctx.st.borrow_mut().undo_label = Some(label.clone());
            ctx.main.set_person_key(ss(""));
            load_people(ctx);
            load_removed(ctx);
            load_learning(ctx);
            show_note_action(ctx, &format!("Removed {label}. Their to-dos stay, just not tied to anyone."), "Undo");
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn restore_person(ctx: &Rc<Ctx>, label: &str) {
    let Some(api) = api(ctx) else { return };
    let label = label.to_string();
    let l2 = label.clone();
    run(async move { api.restore_person(&l2).await }, move |ctx, r| match r {
        Ok(()) => {
            ctx.st.borrow_mut().undo_label = None;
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
            ctx.st.borrow_mut().people = list.people;
            show_people(ctx);
            let key = ctx.main.get_person_key().to_string();
            let first = ctx.st.borrow().people.first().map(|p| p.key.clone());
            if key.is_empty() {
                if let Some(k) = first {
                    select_person(ctx, &k);
                }
            } else {
                select_person(ctx, &key);
            }
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn load_lists(ctx: &Rc<Ctx>) {
    let Some(api) = api(ctx) else { return };
    let a = api.clone();
    run(
        async move {
            let todos = fetch::<ItemsPage>(a.clone(), Api::items_path("todos"), "lists-todos".into()).await;
            let cols = fetch::<ItemsPage>(a, Api::items_path("collections"), "lists-collections".into()).await;
            (todos, cols)
        },
        |ctx, (todos, cols)| {
            match (todos, cols) {
                (Ok((t, _)), Ok((c, _))) => {
                    let mut st = ctx.st.borrow_mut();
                    st.todos = Some(t);
                    st.collections = Some(c);
                    if st.list_key.is_empty() {
                        st.list_key = "all".into();
                    }
                }
                (Err(e), _) | (_, Err(e)) => show_error(ctx, &e.to_string()),
            }
            show_lists(ctx);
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
        initial: ss(present::initial(&who)),
        tint: present::tint(&who),
        quote: ss(e.event.text.chars().take(280).collect::<String>()),
        title: ss(title),
        more: ss(more.join("\n")),
        when: ss(when),
    }
}

fn show_today(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let Some(t) = &st.timeline else {
        ctx.main.set_empty_text(ss(if st.api.is_none() { "Connect to your brain in Settings." } else { "Loading…" }));
        return;
    };
    let (rows, anytime, chips) = present::today(t, &st.selected_entry);
    ctx.main.set_header_date(ss(present::long_date(&t.date)));
    ctx.main.set_header_weather(ss(weather_line(&st, &t.date)));
    ctx.main.set_week(model(present::week(t, &rainy_days(&st))));
    ctx.main.set_rows(model(rows));
    ctx.main.set_anytime(model(anytime));
    ctx.main.set_all_day(model(chips));
    ctx.main.set_empty_text(ss(if t.is_today() { "Nothing on today's timeline yet." } else { "Nothing on this day." }));
    match t.weather_suggestions.first() {
        Some(s) => {
            let day = present::day(&s.suggest_due).map(|d| d.format("%A").to_string()).unwrap_or_else(|| "then".into());
            ctx.main.set_tip_id(ss(s.id.clone()));
            ctx.main.set_tip_text(ss(format!("{}. Move “{}”? {}.", s.reason, s.title, s.suggest_reason.trim_end_matches('.'))));
            ctx.main.set_tip_button(ss(format!("Move to {day}")));
        }
        None => ctx.main.set_tip_id(ss("")),
    }
    let top = st.review.first().cloned().or_else(|| t.banner.as_ref().and_then(|b| b.entry.clone()));
    ctx.main.set_has_review(top.is_some());
    if let Some(e) = top {
        ctx.main.set_review_top(review_card(&e));
    }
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
        m.set_review_why(ss(present::review_why(e)));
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

fn show_people(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let rows = st
        .people
        .iter()
        .filter(|p| !p.group)
        .map(|p| PersonRow {
            key: ss(p.key.clone()),
            label: ss(p.label.clone()),
            sub: ss(present::person_sub(p, None)),
            initial: ss(present::initial(&p.label)),
            tint: present::tint(&p.label),
        })
        .collect();
    ctx.main.set_people(model(rows));
}

fn todo_of(it: &Item, today: &str) -> Todo {
    let mut parts = vec![];
    let due = present::due_label(it.due.as_deref(), it.due_time.as_deref(), today);
    if !due.is_empty() {
        parts.push(due);
    }
    Todo { id: ss(it.id.clone()), title: ss(it.title.clone()), sub: ss(parts.join(" · ")), done: it.is_done() }
}

fn today_str(st: &State) -> String {
    st.today.as_ref().map(|t| t.today.clone()).unwrap_or_else(|| Local::now().format("%Y-%m-%d").to_string())
}

fn select_person(ctx: &Rc<Ctx>, key: &str) {
    ctx.main.set_person_key(ss(key));
    let Some(api) = api(ctx) else { return };
    let k = key.to_string();
    let cache = format!("person-{k}");
    run(fetch::<PersonDetail>(api, format!("/api/v1/people/{}", crate::api::seg(&k)), cache), move |ctx, r| match r {
        Ok((d, _)) => {
            if ctx.main.get_person_key().as_str() != k {
                return;
            }
            let today = today_str(&ctx.st.borrow());
            let prof = d.profile.clone().unwrap_or_default();
            let mut sub = vec![];
            if let Some(r) = prof.relationship.as_deref().filter(|r| !r.is_empty()) {
                sub.push(r.to_string());
            }
            if !prof.also_called.is_empty() {
                sub.push(format!("also called {}", prof.also_called.iter().map(|a| format!("“{a}”")).collect::<Vec<_>>().join(", ")));
            }
            if sub.is_empty()
                && let Some(c) = d.person.contact_name.as_deref().filter(|c| *c != d.person.label) {
                    sub.push(c.to_string());
                }
            let open: Vec<Item> = d.todos.iter().chain(d.promises.iter()).chain(d.waiting.iter()).filter(|i| i.is_open()).cloned().collect();
            {
                let mut st = ctx.st.borrow_mut();
                for i in open.iter().chain(d.gifts.iter()) {
                    st.item_done.insert(i.id.clone(), i.is_done());
                }
            }
            let m = &ctx.main;
            m.set_p_watched(d.person.handle.is_some() && !d.person.mentioned);
            m.set_p_label(ss(d.person.label.clone()));
            m.set_p_sub(ss(sub.join(" · ")));
            m.set_p_initial(ss(present::initial(&d.person.label)));
            m.set_p_tint(present::tint(&d.person.label));
            m.set_p_summary(ss(prof.summary.clone().unwrap_or_default()));
            m.set_p_likes(model(prof.gift_likes.iter().take(8).map(|g| Chip { text: ss(g.clone()) }).collect()));
            m.set_p_facts(ss(prof.facts.join(" · ")));
            m.set_p_learned(ss(prof
                .updated_at
                .as_deref()
                .and_then(present::day)
                .map(|d| format!("Learned from your messages · updated {}", d.format("%b %-d")))
                .unwrap_or_default()));
            m.set_p_open(model(open.iter().map(|i| todo_of(i, &today)).collect()));
            m.set_p_gifts(model(
                d.gifts
                    .iter()
                    .map(|i| Todo {
                        id: ss(i.id.clone()),
                        title: ss(i.title.clone()),
                        sub: ss(i.origin.as_ref().and_then(|o| o.sender.clone()).map(|s| format!("from {s}")).unwrap_or_default()),
                        done: false,
                    })
                    .collect(),
            ));
            m.set_p_recent(model(
                d.messages
                    .iter()
                    .take(5)
                    .map(|msg| Todo {
                        id: ss(msg.event_id.clone()),
                        title: ss(format!("“{}”", msg.text.chars().take(120).collect::<String>())),
                        sub: ss(present::naive(&msg.at).map(|d| d.format("%a").to_string()).unwrap_or_default()),
                        done: false,
                    })
                    .collect(),
            ));
            ctx.st.borrow_mut().person = Some(d);
        }
        Err(e) => show_error(ctx, &e.to_string()),
    });
}

fn show_lists(ctx: &Rc<Ctx>) {
    let st = ctx.st.borrow();
    let today = today_str(&st);
    let open: Vec<&Item> = st.todos.as_ref().map(|p| p.items.iter().filter(|i| i.status != "proposed" && i.is_open()).collect()).unwrap_or_default();
    let mut lists = vec![
        ListRow { key: ss("scheduled"), label: ss("Scheduled"), count: open.iter().filter(|i| i.due.is_some() || i.start.is_some()).count() as i32 },
        ListRow { key: ss("all"), label: ss("All to-dos"), count: open.len() as i32 },
        ListRow { key: ss("waiting"), label: ss("Waiting on"), count: open.iter().filter(|i| i.category.as_deref() == Some("waiting")).count() as i32 },
    ];
    if let Some(c) = &st.collections {
        for g in &c.groups {
            let n: usize = g.people.iter().map(|p| p.items.len()).sum();
            lists.push(ListRow { key: ss(format!("col:{}", g.key)), label: ss(g.label.clone().unwrap_or_else(|| g.key.clone())), count: n as i32 });
        }
    }
    let key = st.list_key.clone();
    let (title, items): (String, Vec<Todo>) = match key.as_str() {
        "scheduled" => ("Scheduled".into(), open.iter().filter(|i| i.due.is_some() || i.start.is_some()).map(|i| todo_of(i, &today)).collect()),
        "waiting" => ("Waiting on".into(), open.iter().filter(|i| i.category.as_deref() == Some("waiting")).map(|i| todo_of(i, &today)).collect()),
        k if k.starts_with("col:") => {
            let gk = &k[4..];
            let g = st.collections.as_ref().and_then(|c| c.groups.iter().find(|g| g.key == gk));
            let label = g.and_then(|g| g.label.clone()).unwrap_or_else(|| gk.to_string());
            let items = g
                .map(|g| {
                    g.people
                        .iter()
                        .flat_map(|p| p.items.iter().map(move |i| (p.person.clone(), i)))
                        .map(|(who, i)| Todo { id: ss(i.id.clone()), title: ss(i.title.clone()), sub: ss(who), done: i.is_done() })
                        .collect()
                })
                .unwrap_or_default();
            (label, items)
        }
        _ => ("All to-dos".into(), open.iter().map(|i| todo_of(i, &today)).collect()),
    };
    let sub = format!("{} {}", items.len(), if items.len() == 1 { "thing" } else { "things" });
    drop(st);
    {
        let mut st = ctx.st.borrow_mut();
        for t in &items {
            st.item_done.insert(t.id.to_string(), t.done);
        }
    }
    ctx.main.set_lists(model(lists));
    ctx.main.set_list_key(ss(key));
    ctx.main.set_list_title(ss(title));
    ctx.main.set_list_sub(ss(sub));
    ctx.main.set_list_items(model(items));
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
        }
        None => f.set_has_next(false),
    }
    f.set_note(ss(if up.next.is_none() && up.anytime.is_empty() { "Nothing else today." } else { "" }));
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
        .find(|e| e.id == id)
        .cloned()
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
                (None, Some(a), _) => api.apple_move(&a, &d, Some(&time)).await.map(|_| ()),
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
        "settings" => load_removed(ctx),
        "today" => {
            load_timeline(ctx);
            refresh_today(ctx);
        }
        _ => {}
    }
}

fn open_entry(ctx: &Rc<Ctx>, id: &str) {
    let Some(e) = find_entry(&ctx.st.borrow(), id) else { return };
    ctx.st.borrow_mut().selected_entry = id.to_string();
    show_today(ctx);
    let detail = Detail {
        entry_id: e.id.clone(),
        item_id: e.item_id.clone(),
        apple_id: e.apple_id.clone(),
        due_time: e.due_time.clone(),
        item: None,
        is_event: e.is_event(),
    };
    let m = &ctx.main;
    m.set_d_kind(ss(if e.item_id.is_none() { "apple" } else if e.is_event() { "event" } else { "reminder" }));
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
    m.set_d_when(ss(e.calendar.clone().map(|c| format!("In {c}")).unwrap_or_default()));
    m.set_snooze_open(false);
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
    m.set_snooze_open(false);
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
    let mut when = vec![];
    if let Some(l) = it.list.as_deref().or(it.collection_label.as_deref()) {
        when.push(format!("In {l}"));
    }
    if let Some(r) = &it.repeat_rule {
        when.push(r.label());
    }
    m.set_d_when(ss(when.join(" · ")));
    let mut st = ctx.st.borrow_mut();
    if let Some(d) = &mut st.detail {
        d.is_event = is_event;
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
    ctx.main.set_snooze_open(false);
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

fn detail_snooze_menu(ctx: &Rc<Ctx>) {
    let Some((api, d)) = detail(ctx) else { return };
    let local = vec![
        SnoozeOpt { key: ss("local:1h"), label: ss("In 1 hour"), sub: ss("") },
        SnoozeOpt { key: ss("local:tonight"), label: ss("This evening"), sub: ss("7:00 PM") },
        SnoozeOpt { key: ss("local:tomorrow"), label: ss("Tomorrow"), sub: ss("") },
    ];
    match d.item_id {
        Some(id) if !d.is_event => run(async move { api.snooze_options(&id).await }, move |ctx, r| {
            let opts: Vec<SnoozeOpt> = match r {
                Ok(o) if !o.options.is_empty() => {
                    let mut v = vec![SnoozeOpt { key: ss("local:1h"), label: ss("In 1 hour"), sub: ss("") }];
                    v.extend(o.options.into_iter().map(|o| SnoozeOpt { key: ss(o.key), label: ss(o.label), sub: ss(o.sub) }));
                    v
                }
                _ => local,
            };
            ctx.main.set_snooze_options(model(opts));
            ctx.main.set_snooze_open(true);
        }),
        _ => {
            ctx.main.set_snooze_options(model(local));
            ctx.main.set_snooze_open(true);
        }
    }
}

fn detail_snooze(ctx: &Rc<Ctx>, key: &str) {
    let Some((api, d)) = detail(ctx) else { return };
    close_detail(ctx);
    if let Some(choice) = key.strip_prefix("local:") {
        let (day, time) = feed::snooze_target(choice, Local::now().naive_local(), d.due_time.as_deref());
        let e = TimelineEntry {
            id: d.entry_id.clone(),
            kind: if d.is_event { "event".into() } else { "reminder".into() },
            item_id: d.item_id.clone(),
            apple_id: d.apple_id.clone(),
            ..Default::default()
        };
        move_entry(ctx, api, e, day, time);
    } else if let Some(id) = d.item_id {
        let key = key.to_string();
        act(ctx, async move { api.snooze(&id, &key).await.map(|_| ()) }, Some("Snoozed.".into()));
    }
}

fn detail_tomorrow(ctx: &Rc<Ctx>) {
    let Some((api, d)) = detail(ctx) else { return };
    close_detail(ctx);
    let (day, time) = feed::snooze_target("tomorrow", Local::now().naive_local(), d.due_time.as_deref());
    let e = TimelineEntry {
        id: d.entry_id.clone(),
        kind: if d.is_event { "event".into() } else { "reminder".into() },
        item_id: d.item_id.clone(),
        apple_id: d.apple_id.clone(),
        ..Default::default()
    };
    move_entry(ctx, api, e, day, time);
}

fn detail_delete(ctx: &Rc<Ctx>) {
    let Some((api, d)) = detail(ctx) else { return };
    let Some(id) = d.item_id else { return };
    close_detail(ctx);
    act(ctx, async move { api.delete(&id).await.map(|_| ()) }, Some("Deleted.".into()));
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

fn toggle_item(ctx: &Rc<Ctx>, id: &str) {
    let Some(api) = api(ctx) else { return };
    let done = !ctx.st.borrow().item_done.get(id).copied().unwrap_or(false);
    ctx.st.borrow_mut().item_done.insert(id.to_string(), done);
    let id2 = id.to_string();
    let page = ctx.main.get_page().to_string();
    run(async move { api.set_done(&id2, done).await }, move |ctx, r| match r {
        Ok(_) => {
            if page == "people" {
                let k = ctx.main.get_person_key().to_string();
                select_person(ctx, &k);
            } else {
                load_lists(ctx);
            }
            refresh_today(ctx);
        }
        Err(e) => show_error(ctx, &e.to_string()),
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
                    a.sources.into_iter().map(|s| Todo { id: ss(s.id), title: ss(s.title), sub: ss(s.subtitle.unwrap_or_default()), done: false }).collect(),
                ));
            }
            Err(e) => ctx.main.set_ask_answer(ss(e.to_string())),
        }
    });
}

fn connect(ctx: &Rc<Ctx>, code: &str) {
    let Some(cfg) = conn::parse_code(code) else {
        ctx.main.set_s_error(ss("That doesn't look like a connection code (sb1:…) or an address like brain:8080."));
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
                Ok(_) => show_note(ctx, "Added — your brain is putting it on today."),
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
    m.on_learned_keep(|id| with_ctx(|ctx| learned_act(ctx, &id, true)));
    m.on_learned_ignore(|id| with_ctx(|ctx| learned_act(ctx, &id, false)));
    m.on_remove_person(|key| with_ctx(|ctx| remove_person(ctx, &key)));
    m.on_restore_person(|label| with_ctx(|ctx| restore_person(ctx, &label)));
    m.on_banner_act(|| {
        with_ctx(|ctx| {
            ctx.main.set_banner_action(ss(""));
            let label = ctx.st.borrow_mut().undo_label.take();
            if let Some(l) = label {
                restore_person(ctx, &l);
            }
        })
    });

    // details
    m.on_detail_close(|| with_ctx(close_detail));
    m.on_detail_save(|| with_ctx(detail_save));
    m.on_detail_done(|| with_ctx(detail_done));
    m.on_detail_snooze_menu(|| with_ctx(detail_snooze_menu));
    m.on_detail_snooze(|k| with_ctx(|ctx| detail_snooze(ctx, &k)));
    m.on_detail_tomorrow(|| with_ctx(detail_tomorrow));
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

    // People, Lists, Ask
    m.on_select_person(|k| with_ctx(|ctx| select_person(ctx, &k)));
    m.on_toggle_item(|id| with_ctx(|ctx| toggle_item(ctx, &id)));
    m.on_open_item(|id| with_ctx(|ctx| open_item(ctx, &id)));
    m.on_select_list(|k| {
        with_ctx(|ctx| {
            ctx.st.borrow_mut().list_key = k.to_string();
            show_lists(ctx);
        })
    });
    m.on_add_to_list(|text| {
        with_ctx(|ctx| {
            let title = ctx.main.get_list_title().to_string();
            let key = ctx.st.borrow().list_key.clone();
            let msg = if key.starts_with("col:") { format!("Save to {title}: {text}") } else { text.to_string() };
            capture(ctx, msg, |ctx, r| match r {
                Ok(_) => {
                    show_note(ctx, "Added — your brain is filing it.");
                    load_lists(ctx);
                }
                Err(e) => show_error(ctx, &e.to_string()),
            })
        })
    });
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
    f.on_next_snooze(|id| with_ctx(|ctx| entry_snooze(ctx, &id, "1h")));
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
                                a.sources.into_iter().take(4).map(|s| Todo { id: ss(s.id), title: ss(s.title), sub: ss(s.subtitle.unwrap_or_default()), done: false }).collect(),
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
                            ctx.palette.set_result(ss("Got it. Your brain is turning it into a reminder, event or list item — it'll show on Today."));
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
    if let Some(c) = st.plan.first() {
        let e = &c.entry;
        let who = e.person.as_ref().map(|p| p.label.clone());
        let steps = e.item_id.as_ref().and_then(|i| st.plan_steps.get(i)).cloned().unwrap_or_default();
        m.set_plan_top(PlanCardView {
            id: ss(e.id.clone()),
            why: ss(present::sentence(c.why.as_deref().unwrap_or(""))),
            why_red: e.late,
            has_person: who.is_some(),
            initial: ss(who.as_deref().map(present::initial).unwrap_or_default()),
            tint: who.as_deref().map(present::tint).unwrap_or_default(),
            title: ss(e.title.clone()),
            chip: ss(if c.suggest_label.is_empty() { "Anytime today".to_string() } else { c.suggest_label.clone() }),
            steps: model(steps.into_iter().map(ss).collect()),
            first_step: ss(c.first_step.clone().unwrap_or_default()),
            can_break: e.item_id.is_some(),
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
    let (d2, t2) = (day.clone(), time.clone());
    run(
        async move {
            match (&e.item_id, &e.apple_id) {
                (Some(i), _) => api.reschedule(i, Some(&d2), t2.as_deref()).await.map(|_| ()),
                (None, Some(a)) => api.apple_move(a, &d2, t2.as_deref()).await.map(|_| ()),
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
        ctx.main.set_plan_pick_error(ss("Use a day like 2026-12-08 and a time like 2:30 PM (or leave the time empty)."));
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
            initial: ss(who.as_deref().map(present::initial).unwrap_or_default()),
            tint: who.as_deref().map(present::tint).unwrap_or_default(),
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
                ("tomorrow", None, Some(a)) => api.apple_move(a, &d1, Some(&time)).await.map(|_| ()),
                ("nextweek", Some(i), _) => api.reschedule(i, Some(&d7), Some(&time)).await.map(|_| ()),
                ("nextweek", None, Some(a)) => api.apple_move(a, &d7, Some(&time)).await.map(|_| ()),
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

