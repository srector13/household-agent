# Audit — the current Today section

Scope: the Today tab and everything opened from it (review sheet, plan / wrap-up / weekly decks, reminder actions, capture, focus), on iPhone, iPad, widgets and Windows.
Method: read the code listed in the brief, opened all 14 screenshots. Where a statement comes from a screenshot it names the file; where it comes from code it gives `file:line`. Paths are relative to `/home/user/household-agent`.

Conventions used below
- iPhone screenshots are 1206 × 2622 px @3x = **402 × 874 pt**. All "pt" positions were measured off the PNGs and converted.
- Contrast ratios are **computed from the system colour values** (e.g. systemRed `#FF3B30` on systemGroupedBackground `#F2F2F7`), not sampled from pixels. Treat them as ±0.2.
- Caveat on the demo data: the status bar says 9:41 but the now-pill says 2:46 / 2:54 / 3:15 (the CI brain's real clock). That is a CI artefact, not a product bug. Mock-ups should show one consistent time.
- `14-review-sheet.png` and `14b-review-cards.png` show the identical frame: the first is the review sheet opened from Today's card, the second the same sheet opened from Settings → Waiting for You. They are treated as one.
- No widget screenshot was in the set I was given, so everything about widgets is from code only.

---

## 1. Inventory

### 1.1 iPhone — Today (`ios/SecondBrain/Screens/TimelineView.swift`), top to bottom

Seen in `02-today.png`, `03-today-scrolled.png`, `24-today-dark.png`, `53-bar-back-after-scrolling-up.png`.

| # | Element | What I see | Driven by | Tap / swipe / long-press |
|---|---|---|---|---|
| 1 | Navigation title | "Today", large, left, in the bar (`.inlineLarge`). Scrolled, it becomes a centred inline "Today" over a blurred scroll edge (`03`). On another day: "Tomorrow", "Yesterday", "Tue Nov 24". | `app.timelineDay` → `BrainDate.niceDay` (`TimelineView.swift:94-97`) | none |
| 2 | Ask button | 44 pt glass circle, top right, showing the logo mark (a blue open ring with a dot). Declared `.topBarLeading` (`:69-74`) but renders to the right of the title, left of #3. | static | Tap → `AskView` sheet (`app.showAsk`) |
| 3 | Sources button | 44 pt glass circle, SF `calendar`. | static | Tap → `SourcesSheet` "Show on Today" (calendars, Hide Duplicates, reminder lists), `.large` detent |
| 3b | "Today" text button | Only when another day is shown. | `day != nil` (`:61-64`) | Tap → back to today |
| 4 | Subtitle | "Saturday, December 26 · 16 added", `.subheadline`, secondary, inset 20 pt. | `Timeline.date` + `Timeline.addedToday` (`:287-292`) | none (not tappable) |
| 5 | Week strip | 7 cells Sun–Sat: weekday `SUN` (caption2 semibold, uppercase), day number (body), a 5 pt dot when `count > 0`. Selected day is a solid black rounded rect with white text (white rect in Dark Mode). Today's number is red when it is not the selected cell. Cell ≈ 60 pt tall. | `Timeline.week[] {date, count}`, `Timeline.date`, `Timeline.today` (`:298-363`) | Tap a day → that day. Horizontal drag/flick → previous / next week (lands on that week's first day, or today). Haptic on change. VoiceOver custom actions "Previous week" / "Next week". |
| 6 | Review card | White card with a 1.5 pt orange outline: 36 pt avatar, bold line **Add "Call the plumber about…** (cut off), grey line **Sarah: "maybe get the plumber to l…** (cut off), orange count capsule "2", grey chevron. Only on today. | `Timeline.banner {count, entry{event{sender, photo, text}, proposals[0]{title, person, isGiftIdea}}}` (`:367-402`) | Tap → `ReviewSheet` (`.large`) on iPhone; on iPad switches to the Review sidebar page (`AppModel.openReview`) |
| 7 | Weather suggestion card(s) | White card: weather symbol (in Light Mode only three cyan rain strokes are visible — see problem 16), "Rain 70% Monday" (footnote semibold, grey), "Move **Mow the lawn** to tomorrow?" (subheadline), "Dry, 61°" (caption, grey), then two equal capsule buttons **Move It** (blue) / **Keep** (grey). One card per suggestion, no limit. | `Timeline.weatherSuggestions[] {id, title, reason, suggestReason}` (`WeatherViews.swift:6-75`) | Move It → `POST /weather/suggestions/{id}` accept, toast "Moved to Tomorrow — dry, 61°". Keep → dismiss. |
| 8 | Learned card (not in the screenshots) | brain icon, "3 learned things to review", "Keep or ignore each one", round ✕. Today only. | `Info.learned {count, at}` + `UserDefaults "learned.dismissed"` (`LearningViews.swift:112-138`) | Tap → `LearnedSheet`; ✕ hides until the next batch |
| 9 | Plan card (not in the screenshots) | 5 AM–2 PM: sun icon + "Plan Your Day". From 5 PM if anything is open: moon icon + "Wrap Up Today" / "6 things left". Round ✕. | device clock + `UserDefaults "planned.plan/.wrapup"` + entries (`TimelineView.swift:277-285`, `PlanViews.swift:423-456`) | Tap → `PlanTodaySheet` / `WrapUpSheet`; ✕ marks it handled for today |
| 10 | All-day chips | Horizontal scroller of tinted chips: coloured 7 pt dot + "All day · Emma's picture day" (footnote medium) + sparkle if ours. | `Timeline.allDay[] {title, color, ours, past}` (`:229-239`, `:732-747`) | Horizontal scroll only. Not tappable. |
| 11 | Timeline spine | 2 pt vertical line in separator grey, 77 pt from the left edge, behind all rows. | static (`:260-263`) | — |
| 12 | Time label | Right-aligned in a 54 pt column: "11:32", "4:00", "7:30", "11:00" — **no AM/PM**. Shown once per group of entries sharing a time; never on carried items. | `TimelineEntry.start` / `at` + `dueTime` via `shortTime()` (`:775-785`, `:1221-1236`) | — |
| 13 | Event block | 26 pt-wide capsule in the calendar colour on the spine + a 16 %-tinted rounded card (radius 14): title (body semibold, 2 lines max), "4:00 PM–5:00 PM · Ms. Lee's" (subheadline grey, 1 line), optional "Also on Family" label, optional orange weather heads-up "70% rain at 11 PM" with a cloud symbol. Height grows with duration (60–140 pt). Ended events are drawn at 45 % opacity. | `TimelineEntry {title, start, end, location ?? calendar, color, ours, past, weather, alsoOn, originEventId, itemId}` (`:787-851`) | Tap → pushes the source message (`Route.event`) **only if** `originEventId` exists; otherwise nothing. Long-press → context menu with "Edit…" (ours only) and "Show Message" (if any); empty for plain calendar events. |
| 14 | Now line | Red pill "2:46" (caption bold, white), 12 pt red dot with a halo on the spine, 2 pt red rule to the right edge. Sits before the first entry that is still ahead. Today only. | `Timeline.now` (`:709-730`, `:243-259`) | — (VoiceOver: "Now, 2:46 PM") |
| 15 | Reminder line | 24 pt ring (2 pt stroke) on the spine; title (body medium, 2 lines max) + blue sparkle if ours; meta line (subheadline, 1 line) with an optional 18 pt avatar: "Overdue · Yesterday · Household", "You promised · Sarah", "Earlier today · Sarah", "Sarah", "Work", "Anytime". Ring colour: teal = promise, red = late, else the list's colour, else grey. Meta colour: red if late, teal if promise, else grey. Done: ring filled + white check, title struck through and grey. Min height 54 pt. | `TimelineEntry {title, done, late, carried, due, dueTime, allDay, category, person{key,label,photo}, calendar, color, ours, itemId, appleId, originEventId}` (`:853-1055`) | Ring tap → done / not done (optimistic; toast "Nice — one down" for ours, "Done" for Apple reminders; success haptic). Title/meta tap → `ReminderActionsSheet` (iPhone) or the inspector (iPad). Avatar tap (18 pt) → pushes the person. No swipe actions, no context menu. VoiceOver custom actions "Move later by an hour" / "Move earlier by an hour". |
| 16 | Empty state | Now line (today only) then centred grey "Nothing else today. Enjoy the quiet." / on another day "Nothing planned." | `Timeline.entries.isEmpty` (`:244-251`) | — |
| 17 | Bottom spacer | 110 pt of clear space after the last row (`:193`) plus the 60 pt bar inset. | static | — |
| 18 | Bottom bar | Glass capsule with four 21 pt icons (Today selected: blue icon on a 10 % grey capsule; People, Lists, Settings with a red "2" badge) and a separate 56 pt glass ＋. Scrolled down 28 pt it collapses to one 56 pt glass circle showing the Today icon (`03`); scrolling up 28 pt, reaching the top, or tapping it restores it (`53`). | `app.tab`, `app.barCollapsed`, `Info.reviewCount + Info.learned.count` (`App/SecondBrainApp.swift:245-350`, `App/AppModel.swift:81-111`) | Tab tap → switch; tapping the current tab pops to its root. ＋ tap → Capture sheet; ＋ long-press 0.4 s → Capture with dictation. |
| 19 | Loading / error / offline | Loading: one centred `ProgressView`, nothing else. Error: `ContentUnavailableView` "Couldn't load" + the raw error text + "Try Again". Offline with a saved copy: a bar under the nav bar "Offline · showing 5 minutes ago" + "Retry". | `TimelineHome.cache/error/offlineSince` (`:24-46`), `OfflineBar` (`Design/Components.swift:378-395`) | Pull to refresh on the scroll view |

### 1.2 iPhone — screens opened from Today

**Review sheet** (`14-review-sheet.png`; `TimelineView.swift:406-705`, `Design/SwipeDeck.swift`)
- Inline title "To Review", glass ✕.
- Hint row "Swipe right to add, left to skip" · "1 of 2" (footnote grey).
- Card (360 pt): 32 pt avatar, "Sarah", "Today, 2:12 PM", capsule **Edit** button; quote in grey `"maybe get the plumber to look at the sink"` (3 lines max); per proposal an icon (`circle` / `calendar` green / `gift.fill` / `bookmark.fill` orange) + title (title3 semibold, 2 lines) + "Household" / date / "for Sarah"; at the bottom a `questionmark.circle` line with the raw reason **"Confidence 0.55 < 0.75"**.
- Buttons **✕ Skip** (red-tinted) / **＋ Add** (green filled).
- "Coming up" list of the remaining messages (26 pt avatar, title, one-line quote, cut off: "I'd love a kindle for my birthday! Also my ring size…").
- Data: `GET /review` → `ReviewEntry {event, proposals[], reasons[]}`; people from `GET /people`.
- Gestures: drag the card right = approve, left = reject (stamps "ADD" / "SKIP"); ← / → keys; Edit → `ReviewEditSheet` "Before Adding" (rename a title, "For" picker for saved things).

**Plan Today sheet** (`18b-plan-today.png`; `PlanViews.swift:20-256`)
- Inline title "Plan Today", glass **Done**. Hint "Right: today at that time. Left: leave it." · "1 of 9".
- Card (380 pt): 26 pt avatar + reason in teal/red/grey "You promised Sarah, due today"; title (title2 bold); a blue tinted capsule "🕒 3:00 PM · before Piano lesson" (not a button); optional steps; buttons **Break it down**, **Day & time**, and **Not now** (keep-in-touch cards only).
- Buttons **↩ Leave it** (grey) / **☀ Today** (green).
- "Coming up" rows: `circle` or red `exclamationmark.circle`, title, suggested time at right.
- Data: `GET /plan` → `PlanSuggestion {entry, why, firstStep, suggestAt, suggestLabel, checkinKey, nudgeId}`.
- End state: sun icon, "Your day: 3 things", a time/title table, **Done**.

**Wrap Up sheet** (`18c-wrap-up.png`; `PlanViews.swift:294-421`)
- Inline title "Wrap Up", glass **Done**. Hint "Right: done. Left: tomorrow." · "1 of 6".
- Card (300 pt): "Due Yesterday · Household" in red; title; buttons **Next week**, plus **No date** and **Delete** for Second Brain's own items.
- Buttons **Tomorrow** (blue-tinted) / **✓ Done** (green).
- "Coming up" rows: title, red lowercase "late".
- Data: `GET /timeline` filtered client-side to open reminders that are carried / late / due today.

**Weekly reset** (`19-weekly.png`; `DayViews.swift`) — pushed from Settings → Routines, shown with the bottom bar (Settings selected).
- Inline title "Weekly reset"; sentence "1 thing gone stale. Swipe right to keep, left to drop."; thin progress bar.
- Card with shadow: "NO DATE · ADDED 12 DAYS AGO" (caption bold caps), "Clean the gutters" (28 pt rounded bold), "From Sarah", quote box `Sarah: "The gutters are overflowing again"`.
- Four 58 pt round buttons with captions: Drop (red trash), Schedule (orange clock), Done (green filled check), Keep (blue bookmark).
- Data: `GET /weekly` → `WeeklyCard {itemId, title, why, rank, category, person, quote, fromMe}`.

**Reminder actions sheet** (`31-reminder-actions.png`; `TimelineView.swift:1063-1113`)
- Medium detent, translucent; the Today screen shows through as coloured blurs. Inline title = the reminder's title ("Return library books").
- For Second Brain's items: "Focus on This", "Break It Down" (+ note "Your model splits it into a tiny first step and a few more"), "Show Message".
- Section "Move": "Later Today" (+ "Two hours from now"), "This Evening" (before 6 PM), "Tomorrow", "Next Week", "Pick a Date & Time…".
- For Second Brain's items: "Edit…", "Delete".
- In the screenshot the reminder is an Apple reminder, so only "Move" appears. All row text renders in tint blue.
- There is no "Mark Done" row.

**Capture sheet** (`07-capture.png`; `Design/Components.swift:139-274`)
- Glass **Cancel** / **Add**, title "Capture", grey text box with placeholder "Pick up the dry cleaning Friday, call Mom about Sunday…", an 84 pt solid blue mic circle (red + pulsing ring while listening), "Listening…".

**Focus** (`FocusView.swift`, not in my screenshot set) — full-screen cover: kicker, 34 pt rounded title, "START HERE" first-step card, step list, 160 pt timer ring with 5/10/25 min, green **Done**, "Not now"; then a confetti "Done!" screen.

### 1.3 iPad — what differs

Seen in `60-ipad-today.png` (landscape), `61-ipad-inspector.png`, `62-ipad-portrait.png`.

- **Shell**: landscape has a sidebar (logo + "Second Brain", Today / People / Lists / Review "2" / Settings, "SAVED LISTS", "PEOPLE", "Ask your brain ⌘K", blue **＋ Capture**). Portrait has a top tab bar (Today, People, Lists, Settings) and a floating 56 pt glass ＋ bottom-right. No custom bottom bar, no collapse. (`App/SecondBrainApp.swift:161-204`, `App/IPadShell.swift`)
- **Two columns** when the content is ≥ 760 pt wide and the inspector is closed (`TimelineView.swift:144`, `:167-182`): left = all-day chips + timeline (timed things only); right (≤ 360 pt) = review card, weather card(s), learned / plan cards, then `SideColumn` (`IPadToday.swift:187-220`):
  - "ANYTIME TODAY" card — untimed, not-late, not-carried to-dos for the day as plain rows (SF `circle`, title, person). Tap → inspector.
  - "THIS WEEK" — five weather cells (weekday, multicolour symbol, high, low or rain %, orange tint when rain ≥ 50 %). Data: `GET /weather` `days[]`. Not tappable.
- **Inspector** (`EntryInspector`, `IPadToday.swift:8-182`), 340–460 pt, opens when a reminder is tapped; the page falls back to one column with the cards on top. Contents: "REMINDER" / "PROMISE" / "WAITING ON" / "REMINDER · ADDED BY YOUR BRAIN", ✕, tick + title (title2 bold), "Lock Screen: "…"" capsule when a short title exists, "Also on Family — that copy is hidden", rows Person / Due / Repeat / List, the steps checklist, Notes, "Where It Came From" + "Open Sarah's message"; pinned bottom bar **✓ Done** · **→ Move** (menu) · **⋯** (Edit…, Focus on This, Delete).
  - The selected timeline row gets a 12 % accent background.
  - Data: the `TimelineEntry` plus `GET /items/{id}`.
- **Menu bar / shortcuts** (`BrainCommands`): ⌘1–4, ⌘, ; ⌘[ ⌘] previous/next day, ⌘T today; ⌘⇧P Plan Today, ⌘⇧W Wrap Up; Item menu: ⌘↩ done, ⌘E edit, ⌘⇧L later today, ⌘→ tomorrow, ⌘B break it down, ⌘⇧F focus, ⌘O show message, ⌘⌫ delete.
- Review is a sidebar page, not a sheet. Learned cards open in the inspector.
- Drag text onto the window → captured.

### 1.4 Windows (`windows/ui/app.slint:952-1207`, `windows/ui/parts.slint:189-336`, `windows/src/present.rs:38-140`, `windows/src/app.rs:951-969`)

No screenshot was provided; this is read from the Slint source.

- **Header**: "Today" 28 px semibold; subtitle = long date + a weather line built as high + summary + rain chance when ≥ 40 % (e.g. "58° rain · 70% rain") from `/weather` (`windows/src/app.rs:905-922`). Right: **Plan today** (accent, sparkle glyph), **Wrap up**, **New**.
- **Week strip**: ‹ and › buttons either side of seven 52 px `DayCell`s (label 12 px, number 18 px). Selected = accent fill; today = accent border; **a rain glyph on rainy days**. No count dot.
- **Weather tip**: one 48 px orange bar, a single elided line "Rain 70% Monday. Move "Mow the lawn" to tomorrow? Dry, 61°." + **Move to tomorrow** / **Keep**. Only the first suggestion.
- **Left card — timeline**: all-day chips ("All day · …", always orange, 24 px); rows with a 78 px right-aligned time column **with AM/PM** ("4:00 PM"); each row is a rounded block with a 3 px left bar — events always green-tinted, reminders white with an accent bar; title 14 px semibold (elided); sub 12 px ("1 hr · Ms. Lee's", "Was due Thu · Sarah", "Also on Family"); the weather line *replaces* the sub line. Now row: red 11 px time, 8 px dot, 2 px rule. No tick control, no avatar, no sparkle, no calendar colours, no promise styling. Click → item details pane on the right.
- **Right column (340 px)**: "Needs a look · 2" card with the first review inline — avatar, title, quote, **Add** / **Edit** / **Skip** buttons. "Anytime today · N" card with square checkboxes and an "Add a to-do" field. On Windows *every* reminder without a time is in Anytime, including overdue ones; the iPhone puts overdue ones on the timeline under the now line.
- **Empty**: "Nothing on today's timeline yet." / "Nothing on this day." / "Loading…" / "Connect to your brain in Settings."
- **Tray flyout**: "Today", date, a next-up card with **Done** / **Snooze 1 hr** / **Tomorrow**, "LATER TODAY", "ANYTIME", note "Nothing else today.", "Open Second Brain", "Ask".
- Plan today / Wrap up are dialogs with the same one-card flow; Review is its own page with tabs Messages / Learned. Focus and Weekly reset do not exist on Windows (listed in `docs/PARITY.md` gaps).

### 1.5 Widgets (`ios/SecondBrainWidgets/TodayWidget.swift`, `QuickWidgets.swift`)

All from `GET /widget` (`WidgetData {now, date, next, schedule[], todos[], faded[], allDay[], counts{schedule, todos, overdue, doneToday, faded}, review, weather}`), except Week (`GET /widget/week`). Refresh every 15 min or at the next start/end.

| Widget | Sizes | Shows | Taps |
|---|---|---|---|
| **Today** | small, medium, large, iPad extra large, iOS 27 tall, Lock Screen rectangular / inline / circular | *Small*: red weekday + day number, the "next" card, chips (open count, overdue count). *Medium*: the same on the left plus one later event; "TO-DOS n" list on the right (up to 4) with "n more ›" and a "n to review" chip. *Large / tall*: one-line header "SAT, DEC 26 ☀ 31°" + chips (holiday, "1 overdue", "2 to review"), "SCHEDULE n" rows (time, 4 pt colour bar, title, "in 42 min · until 5:00 PM · Riverside Park" or the weather heads-up), divider, "TO-DOS n" rows. *Extra large*: three columns (next + weather + chips / schedule / to-dos). | Whole widget → app. Circles tick the reminder in place (`TickIntent`). "n more ›" → Lists. Review chip → review. |
| **To-Dos** | small, medium (2 columns), large, XL (3 columns), tall, Lock Screen rectangular | "To-Dos" + big count, rows with tick circles, "n more ›", "All clear" | as above |
| **Up Next** | small, medium, Lock Screen rectangular | date, the "next" card (countdown "IN 42 MIN" / "NOW · until 2:40 PM" / "AT 4:00 PM", title, place); medium adds "LATER" with 3 rows | → app |
| **Week** | medium (3 days), large (7 rows), XL (7 columns) | per day: weekday, number, weather, entries, "Free", "+n more" | a day → `secondbrain:///day/<date>` |
| Quick actions / Ask / controls | small, Lock Screen, Control Center | capture and ask shortcuts | → capture / ask |

When nothing is next, the "next" card shows a green caption **NOTHING ELSE** and the headline **"The rest of today is yours"** (`TodayWidget.swift:496-501`).

---

## 2. Measured facts

### 2.1 Vertical budget of the iPhone screen (`02-today.png`, 402 × 874 pt)

| Band | From → to (pt) | Height |
|---|---|---|
| Status bar | 0 → 54 | 54 |
| Title + toolbar buttons | 62 → 106 | 44 |
| Subtitle | ≈ 115 → 135 | 20 |
| Week strip | 144 → 204 | 60 |
| Review card | 220 → 278 | 58 |
| Weather card | 289 → 406 | 117 |
| All-day chip | 421 → 447 | 27 |
| **First timeline row starts** | **464** | — |
| Now line | 546 | — |
| First reminder after the now line | ≈ 592 | — |
| Fade begins / bar top | ≈ 740 / 781 | — |
| Bottom bar | 781 → 837 | 56 |

- The timeline — the thing the owner loves — starts **53 % of the way down** the screen and gets 317 pt (36 % of the screen), of which the last ≈ 40 pt is under the fade.
- Header (title, subtitle, strip) = 150 pt. Cards = 186 pt for two cards.
- Before any scrolling the user sees: one past event, the now line, and four carried to-dos (three overdue, one promise; the fourth is washed out by the fade). The first thing actually still ahead with a time (Piano lesson, 4:00) is below the fold.
- Scrolled to the end (`03`), the last row ends ≈ 62 pt above the bar's top edge.

### 2.2 Tokens that exist

`Design/Components.swift:402-409`
```swift
enum Radius {
    static let card: CGFloat = 24   // cards on a grouped background
    static let inner: CGFloat = 14  // timeline events, text boxes
    static let chip: CGFloat = 10   // small tags, stamps and tiles
}
```
There are no spacing, type or colour tokens; every padding and font below is written inline. App tint: `.tint(.blue)` (`App/SecondBrainApp.swift:41`). Page background everywhere: `Color(.systemGroupedBackground)`; cards: `Color(.secondarySystemGroupedBackground)`.

### 2.3 Today screen, as coded

| Element | Code (quoted) | Location |
|---|---|---|
| Subtitle | `.font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 20).padding(.bottom, 10)` | `TimelineView.swift:149-152` |
| Week strip container | `HStack(spacing: 2)` … `.padding(.horizontal, 12)` | `:307`, `:165` |
| Weekday | `.font(.caption2.weight(.semibold))`, uppercase | `:313-315` |
| Day number | `.font(.body.weight(on \|\| w.date == today ? .bold : .medium))`; colour `on ? Color(.systemBackground) : w.date == today ? Color.red : .primary` | `:316-318` |
| Count dot | `Circle()…frame(width: 5, height: 5)`, fill `Color.secondary.opacity(0.5)` | `:319-321` |
| Selected cell | `.padding(.vertical, 7).background(on ? Color.primary : .clear, in: .rect(cornerRadius: Radius.inner…))` | `:324-325` |
| Cards column | `VStack(alignment: .leading, spacing: 10) { cards }.padding(.horizontal, 16).padding(.top, 4)` | `:184-186` |
| Review card | avatar `size: 36`; headline `.font(.subheadline.weight(.semibold))…lineLimit(1)`; quote `.font(.footnote)…lineLimit(1)`; badge `.font(.footnote.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2).background(.orange, in: .capsule)`; chevron `.foregroundStyle(.tertiary)`; `.padding(.horizontal, 14).padding(.vertical, 12)`; outline `strokeBorder(Color.orange.opacity(0.8), lineWidth: 1.5)` | `:374-390` |
| Weather card | icon `.font(.title3).symbolRenderingMode(.multicolor).frame(width: 30, height: 30)`; reason `.font(.footnote.weight(.semibold))`; prompt `.font(.subheadline)`; detail `.font(.caption)`; buttons `.font(.subheadline.weight(.semibold))`, `.buttonBorderShape(.capsule).controlSize(.small)`; `.padding(14)` | `WeatherViews.swift:12-40` |
| Plan / Learned card | icon `.font(.title3)…frame(width: 34, height: 34)`; title `.font(.subheadline.weight(.semibold))`; ✕ `.frame(width: 28, height: 28).background(Color(.tertiarySystemFill), in: .circle)`; `.padding(.horizontal, 14).padding(.vertical, 12)` | `PlanViews.swift:429-448`, `LearningViews.swift:117-131` |
| All-day chip | `.font(.footnote.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 6).background(c.opacity(0.16), in: .rect(cornerRadius: Radius.chip…))`; dot 7 pt; `.opacity(e.past ? 0.5 : 1)` | `TimelineView.swift:737-745` |
| Spine | `Rectangle().fill(Color(.separator)).frame(width: 2).padding(.leading, 77).padding(.vertical, 10)` | `:262` |
| Time label | `.font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).frame(width: 54, alignment: .trailing).padding(.trailing, 6)` | `:779-783` |
| Event capsule | `Capsule().fill(c).frame(width: 26).frame(maxHeight: .infinity).frame(width: 36)` | `:797` |
| Event card | title `.font(.body.weight(.semibold)).lineLimit(2)`; detail `.font(.subheadline).foregroundStyle(.secondary).lineLimit(1)`; weather `.font(.footnote.weight(.semibold)).foregroundStyle(.orange)`; `.padding(.horizontal, 12).padding(.vertical, 10).background(c.opacity(0.16), in: .rect(cornerRadius: Radius.inner…)).padding(.leading, 6)`; row `.padding(.vertical, 4).opacity(e.past ? 0.45 : 1)` | `:798-821` |
| Event height | `min(max(CGFloat(en.timeIntervalSince(s) / 60) * 0.9, 60), 140)` | `:838-841` |
| Now line | pill `.font(.caption.weight(.bold)).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 3).background(Color.red, in: .rect(cornerRadius: Radius.chip…)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 58, alignment: .trailing)`; dot 12 pt + `stroke(Color.red.opacity(0.2), lineWidth: 4)`; rule `frame(height: 2)`; `.padding(.vertical, 8)` | `:714-726` |
| Reminder ring | `Circle().strokeBorder(ring, lineWidth: 2)` in `.frame(width: 24, height: 24).frame(width: 36, height: 44)` | `:875-881` |
| Reminder text | title `.font(.body.weight(isDone ? .regular : .medium)).lineLimit(2)`; meta `.font(.subheadline)…lineLimit(1)`; avatar `size: 18`; `.padding(.leading, 6)`; row `.frame(minHeight: 54)` | `:887-902`, `:933-941` |
| Ring colour | `if e.category == "promise" { return .teal }; if e.late { return .red }; return Color(hex: e.color) ?? Color.secondary.opacity(0.7)` | `:944-948` |
| Sparkle | `Image(systemName: "sparkle").font(.caption2.weight(.bold)).foregroundStyle(color)` — accent on reminders, calendar colour on events | `:750-757`, `:801`, `:891` |
| End spacer | `Color.clear.frame(height: 110)   // room to scroll the last thing above the floating +` | `:193` |
| Max width | `.frame(maxWidth: twoColumns ? .infinity : 760)` | `:195` |

### 2.4 Bottom bar, as coded (`App/SecondBrainApp.swift`)

```swift
static let height: CGFloat = 60                                   // :263
Image(systemName: t.symbol).font(.system(size: 21, weight: .medium))
    .frame(width: collapsed ? 44 : 58, height: 44)                // :272-275
    .background(selected == t.tab && !collapsed ? Color.primary.opacity(0.1) : Color.clear, in: .capsule)
…  .padding(6).glassEffect(.regular, in: .capsule)               // :296-297
…  .padding(.horizontal, 20).padding(.bottom, 2)                 // :301-302
// What scrolls under the bar fades into the page's own background … and the bar itself sits on that solid colour
.background(alignment: .top) {
    VStack(spacing: 0) {
        LinearGradient(colors: [Self.page.opacity(0), Self.page], startPoint: .top, endPoint: .bottom)
            .frame(height: 36)
        Self.page
    }
    .padding(.top, -44).ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
}                                                                 // :303-314
```
```swift
// UnderPhoneBar
.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: inset) }   // :394
```
- Capture button: `.font(.title2.weight(.semibold)).frame(width: 56, height: 56).glassEffect(.regular.interactive(), in: .circle)` (`:338-342`).
- Collapse threshold: `let turn: CGFloat = 28` (`App/AppModel.swift:89`); animation `.snappy(duration: 0.3)`.
- So today the content *does* physically scroll under the bar area, but a 36 pt gradient plus a solid page-coloured block is painted over it, starting 44 pt above the bar. That block is exactly what the owner asked to remove.
- Reserved space under the last row on Today = 110 pt spacer + 60 pt inset = 170 pt (plus the home-indicator area).

### 2.5 The same kind of thing styled two (or more) ways

| Thing | Variants found |
|---|---|
| **To-do check control** | (a) Timeline: custom 24 pt ring, 2 pt stroke, calendar-coloured, filled + check when done (`TimelineView.swift:875-879`). (b) iPad Anytime row: SF `circle` / `checkmark.circle.fill`, `.title3`, grey / accent (`IPadToday.swift:229-230`). (c) Inspector: same symbols at `.title2` (`IPadToday.swift:32-33`). (d) Lists' `ReminderRow`: SF `circle` / **`largecircle.fill.circle`** (`Design/Rows.swift:55`). (e) Steps: `checkmark.circle.fill` (`Rows.swift:237`). (f) Focus steps: `CheckCircle` 24 pt, green (`Components.swift:438-452`). (g) Plan deck rows: `circle` / `exclamationmark.circle`. (h) Widget: SF `circle` body-medium. (i) Windows: 18 px **square** `CheckSquare`. Three different "done" glyphs on iOS alone. |
| **What tapping a to-do does** | Timeline → custom `ReminderActionsSheet` (no Done, no swipe, no context menu). Lists row → `ItemDetailSheet` + swipe Done / Later / Delete + context menu (`Design/ItemActions.swift`). iPad timeline → inspector. |
| **"Later" choices** | Timeline: fixed client list — Later Today (+2 h), This Evening (7 PM), Tomorrow, Next Week (9 AM), Pick… (`TimelineView.swift:991-1002`). Lists / Weekly: server `snoozeOptions` in a confirmation dialog (`ItemActions.swift:72-78`). |
| **Delete** | Timeline sheet: immediate, toast "Deleted", **no undo, no confirm** (`TimelineView.swift:1004`). Lists: toast with Undo. Inspector: confirm dialog + Undo. |
| **Done toast** | "Nice — one down" (timeline, ours), "Done" (Apple reminders and Lists). No Undo on the timeline; Undo in Lists. |
| **Cards on Today** | Review: outlined orange, 36 pt avatar. Weather: no outline, 30 pt icon box, `padding(14)`. Plan / Learned: 34 pt icon box, `padding(.horizontal, 14).padding(.vertical, 12)`, ✕ button. Text columns start at 79 pt (review) vs 73 pt (weather) from the screen edge in `02-today.png`. |
| **Section headers** | iPad side column: `.footnote.weight(.semibold)` uppercase grey ("ANYTIME TODAY"). Decks: the system list header, sentence case, large grey ("Coming up"). Actions sheet: system header "Move". Widgets: caption2 bold uppercase with an icon. |
| **Decision decks** | `SwipeDeck` (Review 360 pt, Plan 380 pt, Wrap Up 300 pt cards; "no" button red / grey / blue) vs a separate `WeeklyDeck` (shadowed card, four round buttons, progress bar, 28 pt rounded type). Three phrasings of the hint: "Swipe right to add, left to skip" / "Right: today at that time. Left: leave it." / "1 thing gone stale. Swipe right to keep, left to drop." |
| **Time of day** | Timeline column "4:00" (no AM/PM); event detail "4:00 PM–5:00 PM"; now pill "2:46"; weather "at 11 PM"; widgets "until 5:00 PM" + column "4:00"; Windows column "4:00 PM" + duration "1 hr". |
| **Overdue wording** | iPhone "Overdue · Yesterday" / "Earlier today"; Wrap Up "Due Yesterday"; deck row "late"; Windows "Was due Thu"; widget chip "1 overdue". |
| **Typeface design** | System default everywhere on Today; `.rounded` only in Weekly (28 / 30 pt), Focus (34 / 40 pt) and widget date numerals. |
| **Capitalisation** | "Plan Your Day" (card) / "Plan Today" (sheet, menu) / "Plan today" (Windows) / "Plan my day" (docs, PARITY); "Wrap Up Today" / "Wrap Up" / "Wrap up"; "Weekly reset" (title) vs "Start the Weekly Reset" (Settings row); "Break it down" (plan card) vs "Break It Down" (sheet, steps); "Focus on This" vs "Focus on this" (`Rows.swift:160`); "Coming up". |
| **Empty wording** | "Nothing else today. Enjoy the quiet." (iPhone) · "Nothing planned." (other day) · "Nothing else today. Enjoy it." (Siri, `Shortcuts.swift:99`) · "NOTHING ELSE / The rest of today is yours" (widget next card) · "Nothing else scheduled today" · "Nothing waiting" · "Nothing else" · "All clear" (widgets) · "Nothing on today's timeline yet." / "Nothing on this day." / "Nothing else today." (Windows). Eleven strings for one idea. |

---

## 3. What works — keep

1. **The spine + now line.** One vertical line, a red dot and rule, and "everything above is behind you". It is the screen's identity, it is legible at a glance in both `02` and `24`, and it is cheap. Keep the geometry (line through the centre of rings and event capsules).
2. **Carrying overdue things to the now line** (`brain/app/timeline.py:73-86`). "What is still on my plate right now" sits exactly at now, instead of being lost at 9 AM. Keep the rule; improve how a long carried list is shown (problem 17).
3. **Events and to-dos look different.** A block has duration and nothing to tick; a ring is tickable. The distinction is instantly readable and matches the data (`isEvent`).
4. **Duration-proportional event height** within sane limits (60–140 pt). Keep, but make the block and its capsule the same height (problem 9).
5. **The week strip as the only date navigation**: tap a day, flick for a week, haptic on change, "Today" button to come back, weeks prefetched (`TimelineView.swift:123-132`). Keep the concept and gestures.
6. **Cards above the timeline are transient and actionable** — each is a question with an answer, each disappears when handled. Keep the idea; cap their footprint (problem 4).
7. **The review card showing the person's face and their actual words.** It tells a non-technical user *why* the app is asking. Keep the content; stop cutting it off.
8. **The weather prompt's sentence shape** — "Move **Mow the lawn** to tomorrow?" with two buttons. It is a complete thought and never truncates because it wraps (`62-ipad-portrait.png` shows it on two lines).
9. **Faces in the meta line** and the "You promised · Sarah" wording. Promises reading differently from chores is a real product idea.
10. **Time label shown once per group** of same-time entries (`showTime`, `:268-274`) — reduces noise.
11. **One-tap tick with optimistic state and a success haptic** (`:1043-1054`, `:904`).
12. **The glass bar with a detached ＋ and the collapse-on-scroll behaviour** (`03`, `53`). Thresholds feel deliberate (28 pt turn, reset at top). Keep; only remove what is painted behind it.
13. **`.inlineLarge` title** — a big "Today" that does not jump when scrolling (comment at `:57`). Keep.
14. **Offline copy with an honest label** ("Offline · showing 5 minutes ago").
15. **iPad inspector** — details beside the day without leaving it, plus the Item menu and shortcuts. Keep the model.
16. **Widgets' "longest form that fits" (`FitLine`, `TodayWidget.swift:957-979`)** and counting overflow as "n more ›" instead of cutting lists. This is the right anti-truncation mechanism; the app itself does not use it yet.
17. **Corner-radius tokens** (`Radius.card/inner/chip`) and the two system background colours used consistently.
18. **Accessibility groundwork**: labels on the now line, week cells with counts and selected trait, week actions, "Added by Second Brain" on the sparkle, move-by-an-hour custom actions.

---

## 4. Problems

Severity: **high** = breaks a stated taste rule or loses function; **medium** = visibly rough or inconsistent; **low** = polish.

### A. Truncation ("I don't like cut off text")

**1. The first card on the screen is cut off twice.** *High.*
Evidence: `02-today.png` and `24-today-dark.png` — `Add "Call the plumber about…` and `Sarah: "maybe get the plumber to l…`. iPad is worse: `60-ipad-today.png` `Add "Call the plumber a…` / `Sarah: "maybe get the plum…`; `62-ipad-portrait.png` `Add "Call the plum…` / `Sarah: "maybe get the…`. Code: both lines are `.lineLimit(1)` (`TimelineView.swift:377-379`), and the prefix `Add "…"?` plus the count badge and chevron eat ≈ 130 pt of a 370 pt card.
Consequence: the most prominent card on Today violates the owner's rule every time there is something to review, and the closing `"?` is never seen.

**2. The Home Screen widget's "nothing left" headline is cut to "The rest of tod…".** *High (owner-reported).*
Evidence: `TodayWidget.swift:496-501` — `Text("The rest of today is yours").font(.headline).lineLimit(2)` with no shorter fallback and no `fixedSize`. In the small Today widget the stack is date header (≈ 40 pt) + 6 + "NOTHING ELSE" caption (16) + 3 + two headline lines (44) + 6 + chip row (≈ 20) ≈ 135 pt, against ≈ 126 pt of usable height on a 158 pt widget. SwiftUI drops the second line, and one headline line in ≈ 126 pt of width is "The rest of tod…". (Estimated from font metrics; not confirmed against a widget screenshot.) The same card is reused in medium (with a later-event row competing for height), Up Next small/medium and the Lock Screen rectangular widget, so each can hit it.
Consequence: the calmest state of the product — nothing left to do — shows broken text.

**3. Titles and meta lines truncate instead of adapting.** *Medium.*
Evidence: event/reminder titles `.lineLimit(2)` (`:800`, `:889`); event detail `.lineLimit(1)` (`:803`); meta `.lineLimit(1)` (`:940`); "Also on …" `.lineLimit(1)` (`:806`). "Earlier today · Dr. Lee's office" already uses ≈ 75 % of the line at default text size in `02-today.png`; "Overdue · Yesterday · Household" ≈ 78 %. A longer list name, a location with an address, or one text-size step up cuts them. The brain already sends `short_title` / `tiny_title` (`Models.swift:1389-1392`) but the timeline never uses them.
Consequence: "…" appears on ordinary data, not just edge cases.

**4. More truncation in the secondary screens.** *Medium.*
- Review deck "Coming up" row: `I'd love a kindle for my birthday! Also my ring size…` (`14-review-sheet.png`; `TimelineView.swift:433-435`, both lines `.lineLimit(1)`).
- Review card quote `.lineLimit(3)`, proposal title `.lineLimit(2)`, reason `.lineLimit(3)` (`:514`, `:523`, `:535`).
- Plan card reason `.lineLimit(1)`, title `.lineLimit(3)`, plan summary row `.lineLimit(1)` (`PlanViews.swift:209`, `:213`, `:99`).
- iPad sidebar: `Things to reme…` (`60-ipad-today.png`; `IPadShell.swift:39`).
- Windows: every timeline title, sub line and the weather tip use `overflow: elide` (`parts.slint:259`, `:273`, `:280`; `app.slint:1036`).
- Widgets: the XL all-day chip uses the full title with `.lineLimit(1)` (`TodayWidget.swift:700`, `:465`); the weather line `.lineLimit(1)` (`:386`).

### B. The bar and the bottom of the page

**5. A fade and a solid block are painted behind the bottom bar.** *High (owner-reported).*
Evidence: `02-today.png` / `53…png` — the fourth overdue row ("Call back Dr. Lee's office", "Earlier today · Dr. Lee's office") is washed to ≈ 40 % from y ≈ 745 pt; in `24-today-dark.png` it fades to black. Code: the gradient and solid `Self.page` behind the bar (`App/SecondBrainApp.swift:303-314`).
Consequence: roughly 80 pt at the bottom of every screen never shows readable content, so collapsing the bar reveals nothing — the opposite of why it collapses.

**6. Too much empty space after the last row.** *Medium.*
Evidence: `03-today-scrolled.png` — scrolled to the end, the last row ("Submit expense report / Work") stops ≈ 62 pt above the bar. Code: 110 pt spacer (`TimelineView.swift:193`) on top of the 60 pt inset.
Consequence: the end of the day looks unfinished; the owner asked for "just enough" padding (the bar is 56 pt tall, so ≈ 12–16 pt of clearance above it is enough).

### C. Hierarchy and vertical space

**7. The timeline starts more than halfway down.** *High.*
Evidence: table in 2.1 — first row at 464 pt of 874. Header 150 pt + two cards 186 pt + chip 43 pt.
Worst case from code: cards are unbounded (`ForEach(t.weatherSuggestions)` at `:215`; review + learned + plan can all show). Review 58 + three weather cards 3 × 127 + learned ≈ 68 + plan ≈ 68 pushes the first timeline row to ≈ 800 pt — under the bar.
Consequence: on a busy morning the screen called Today shows no part of the day without scrolling.

**8. The date is stated three times and the header is tall.** *Low.*
Evidence: `02-today.png` — "Today" (title), "Saturday, December 26" (subtitle), "SAT 26" (selected cell), all within 150 pt.
Consequence: 20 pt of subtitle carries one new fact ("16 added"), which is itself unclear (problem 15).

**9. The selected day is the heaviest object on the screen.** *Medium.*
Evidence: `02-today.png` — a solid black 51 × 60 pt block (`Color.primary`, `:325`); in `24-today-dark.png` a solid white block. Nothing else on the screen is black-filled; the red now line, the supposed hero, is a 2 pt rule.
Consequence: the eye lands on "SAT 26", not on now.

**10. Overdue items stack without limit between "now" and the next event.** *Medium.*
Evidence: `02-today.png` — four carried rows × 54 pt = 216 pt between the now line and Piano lesson, none with a time label. Code places every carried reminder there (`:243-259`), unsorted beyond due order, ungrouped.
Consequence: with 15 overdue items (real after a week away) there are ≈ 810 pt of red rows before the next appointment. The timeline stops reading as a timeline, and the next event is two screens down.

**11. No state for "everything is behind you".** *Medium.*
Evidence: `:258` — when all entries are past, the now line is appended after the last row and nothing follows; the friendly empty text only appears when `entries.isEmpty` (`:244`).
Consequence: at 9 PM the screen ends in a red line and a blank; the app never says the day is done.

### D. Alignment and row anatomy

**12. Left edges do not line up.** *Medium.*
Evidence (`02-today.png`, pt from the left edge): title "Today" 16; subtitle 20; week strip 12 (its selected cell also overhangs the cards' right edge by 4 pt: 390 vs 386); cards 16; review text 79, weather text 73; reminder titles 103; event titles 115.
Code: `.padding(.horizontal, 20)` (`:151`), `.padding(.horizontal, 12)` (`:165`), `.padding(.horizontal, 16)` (`:185`); event text gets `.padding(.leading, 6)` + `.padding(.horizontal, 12)` (`:815-817`) vs reminders `.padding(.leading, 6)` (`:895`).
Consequence: scanning titles down the timeline, the eye zig-zags 12 pt between events and to-dos; the page has five different left margins.

**13. Long events: the colour capsule is taller than the card.** *Medium.*
Evidence: `03-today-scrolled.png` — Book club (90 min): the blue capsule runs ≈ 81 pt, the tinted card ≈ 60 pt, leaving the capsule hanging 21 pt below with nothing beside it. Code: the row gets `frame(minHeight: height)` and the capsule `maxHeight: .infinity`, but the card is only as tall as its text (`:797-819`).
Consequence: looks like a rendering glitch on any event over ≈ 67 minutes.

**14. The spine shows through past events.** *Low.*
Evidence: `02-today.png` — a grey line is visible down the middle of the faded "Coffee with Jen" capsule (row at 45 % opacity over the 2 pt spine).

**15. "16 added" is unexplained and not tappable.** *Low.*
Evidence: subtitle in `02-today.png`; code `:290`. It counts items created today in any status, including proposals.
Consequence: a number with no noun and no destination; reads as debug output.

**16. The weather card is the tallest thing above the timeline and its icon is broken in Light Mode.** *Medium.*
Evidence: `02-today.png` — 117 pt tall; the `cloud.rain.fill` multicolour symbol's cloud is white on a white card, so only three cyan strokes show (the cloud is visible in `24-today-dark.png`). Three text styles in three greys for one sentence (footnote semibold / subheadline / caption). Buttons measure ≈ 28 pt tall (`.controlSize(.small)`, `WeatherViews.swift:35`).
Consequence: a weather card whose weather symbol is invisible, with sub-44 pt buttons, using a third of the space above the timeline.

**17. Five to-do anatomies and three "done" glyphs.** *Medium.*
Evidence: table 2.5, rows 1–5. In this section alone: the timeline ring, the iPad Anytime row, the inspector header, the deck rows, the steps list — and Lists' `ReminderRow` uses yet another.
Consequence: the same to-do looks and behaves differently depending on where it is met; "uniform with iOS 27 standards" is not met.

**18. Deleting from the timeline cannot be undone; ticking cannot be undone from the toast.** *Medium.*
Evidence: `TimelineView.swift:1004` `await app.run("Deleted") { try await $0.delete(id) }` — no `undo:`; `:1047` likewise for done. Lists pass an undo closure (`ItemActions.swift:88-90`, `:106-108`).
Consequence: an accidental Delete on Today is permanent while the same action in Lists offers Undo.

**19. Tapping a calendar event does nothing.** *High.*
Evidence: `:823` — `onTapGesture { if let ev = e.originEventId { … } }`; context menu only has items when `itemId` or `originEventId` exist (`:826-833`). Piano lesson and Book club in `03-today-scrolled.png` are Apple-calendar events: no tap result, an empty long-press.
Consequence: the largest, most button-like objects on the screen are dead for most events (no detail, no map for the location, no "open in Calendar"), and the ones that do respond jump to a *message*, which is not what a tap on an event suggests.

### E. Colour

**20. Too many hues carry too many meanings.** *Medium.*
Evidence, `02-today.png` + `03`: black (selected day); **red** = now line, overdue rings, overdue text, today's date numeral, the gear badge; **orange** = review outline and badge, the Family calendar's events and chip, weather heads-ups; **teal** = promises; **blue** = buttons, tint, the sparkle, the Household list's ring, the Personal calendar's block; plus grey rings. Directly under the red now line sit three red rings and three red text lines.
Consequence: red cannot mean "now" when it also means "late" six times in the same 250 pt; orange cannot mean "needs you" when it is also just a calendar's colour.

**21. Whole meta lines are coloured, and the colours fail contrast.** *Medium.*
Evidence: `metaColor` colours the entire line including the person and list (`:950-954`). On the `#F2F2F7` page: systemRed 15 pt text ≈ **3.2 : 1**; systemTeal ≈ **2.3 : 1** (≈ 1.9 : 1 with the brighter iOS 26 teal) — "You promised · Sarah" is visibly pale in `02-today.png`; the orange heads-up on its orange tint ≈ **1.8 : 1**; white on the orange count badge ≈ **2.2 : 1**. WCAG AA for this size is 4.5 : 1.
Consequence: the two statuses the product most wants noticed (overdue, promised) are its least readable text.

**22. Past events are nearly unreadable.** *Medium.*
Evidence: `02-today.png` — "11:32 AM–12:17 PM · Blue Door Cafe" is pale grey on pale blue; computed ≈ **1.6 : 1**, title ≈ 3.3 : 1, the "11:32" time label ≈ 1.6 : 1. `24-today-dark.png`: detail ≈ 2.1 : 1. Code: `.opacity(e.past ? 0.45 : 1)` on the whole row (`:821`).
Consequence: "where was that this morning?" cannot be answered without squinting.

**23. The sparkle is unexplained, inconsistent and everywhere.** *Medium.*
Evidence: `03-today-scrolled.png` — on 5 of the day's 10 rows; blue on reminders, orange on Soccer practice (calendar colour). No legend anywhere on the phone (only a VoiceOver label).
Consequence: a mark on half the rows that most users cannot decode is noise; the more the brain adds, the less the mark distinguishes.

### F. Icons, affordances, copy

**24. Toolbar icons do not say what they do.** *Medium.*
Evidence: `02-today.png` — the logo mark looks like a brand badge or a progress spinner but opens Ask; SF `calendar` suggests "pick a date / month view" but opens the calendars-and-lists filter.
Consequence: Ask — a headline feature — is hidden behind a logo; users looking for a date picker get a filter.

**25. Things that look tappable but are not / the reverse.** *Medium.*
- Look tappable, are not: plain calendar events (problem 19); all-day chips (pill-shaped, tinted like buttons); "16 added"; the blue "3:00 PM · before Piano lesson" capsule on the plan card, styled exactly like the real buttons under it (`18b-plan-today.png`; `PlanViews.swift:214-217`); the empty circle beside a review proposal, which looks like a tick box (`14-review-sheet.png`); iPad "THIS WEEK" weather cells.
- Are tappable, give no hint: reminder titles (open the actions sheet; no chevron, no menu glyph); the 18 pt avatar inside the meta line (opens the person; sits inside the row's own tap area); long-press on ＋ (dictation); horizontal flick on the week strip (Windows has ‹ › buttons, iPhone nothing).

**26. The reminder actions sheet is hard to read and missing the main action.** *Medium.*
Evidence: `31-reminder-actions.png` — translucent sheet over Today with red and blue blurs bleeding through behind the rows; every label is tint blue, the note under "Later Today" pale blue; there is no "Mark Done"; for Apple reminders the sheet is only a "Move" list. Code note at `:1075`: "Your model splits it into a tiny first step and a few more" — explanatory text of the kind the owner had removed.
Consequence: the one sheet a user opens most from Today is the least polished surface in the section.

**27. The review card shows a raw debug string.** *Medium.*
Evidence: `14-review-sheet.png` — `Confidence 0.55 < 0.75`. Code: `reasons` only capitalises the brain's text (`TimelineView.swift:554-561`). Windows already rewrites it to "it was only 55% sure" (`windows/src/present.rs:361-365`).
Consequence: jargon in front of non-technical users; the two clients disagree.

**28. Decks: big empty cards, instructional hints, inconsistent buttons.** *Medium.*
Evidence: `14`, `18b`, `18c` — each card is 55–65 % empty white (fixed `cardHeight` 360 / 380 / 300); a hint sentence sits on top of every deck ("Swipe right to add, left to skip", "Right: today at that time. Left: leave it.", "Right: done. Left: tomorrow."); the left button is red in Review, grey in Plan, blue in Wrap Up. `19-weekly.png` is a different design altogether: shadowed card, four round buttons with pale caption labels, uppercase kicker, rounded 28 pt title, a sentence of instructions, and the tab bar still showing. Code adds emoji to titles there (`"🤝 "`, `"⏳ "`, `DayViews.swift:79`).
Consequence: four sibling flows read as two different apps; the hints are the "explainy" text the owner dislikes.

**29. Capitalisation and naming drift.** *Low.* See table 2.5 ("Plan Your Day / Plan Today / Plan today / Plan my day", "Weekly reset", "Coming up", "Break it down / Break It Down", "Due Yesterday", "late").

**30. The same "2" appears twice in two colours.** *Low.*
Evidence: `02-today.png` — orange "2" on the review card and a red "2" on the Settings gear (review + learned, `App/SecondBrainApp.swift:265`).
Consequence: two badges for one thing; the gear badge sends people to Settings for something that is already in front of them.

**31. Ambiguous clock times.** *Medium.*
Evidence: `03-today-scrolled.png` — the column reads 11:32 at the top of the day and 11:00, 11:30 at the bottom; the first is AM, the others PM. Each event then repeats its start with AM/PM in the detail line ("11:00 PM–11:45 PM"). Reminders have no detail line, so "11:30 Submit expense report" has no AM/PM anywhere. Code comment: "7:30 PM is too wide for [the column]" (`:1232-1236`).
Consequence: an evening to-do can be misread as a morning one; events state their start twice.

**32. All-day chips repeat "All day · " and hide overflow.** *Low.*
Evidence: `:739`, horizontal `ScrollView` with hidden indicators (`:231`). Three all-day items put the third off-screen with no hint.

### G. States

**33. Changing day replaces the whole screen with a spinner.** *Medium.*
Evidence: `TimelineView.swift:26-45` — if the day is not cached, the body is a lone `ProgressView`; the week strip you just tapped disappears. Prefetch only loads one day in each neighbouring week (`:123-132`), so every other day in the current week is a cold load.
Consequence: tap Monday → title, strip and cards vanish, then reappear; the control under the finger moves.

**34. Error text is raw; first-run loading is bare.** *Low.*
Evidence: `:36-42` shows `error.localizedDescription` (e.g. "The request timed out."); `:44` shows only a spinner with no title context.

**35. The offline bar is a solid strip that changes the layout.** *Low.*
Evidence: `.background(.bar)` (`Components.swift:392`), added through `safeAreaInset` only when offline (`TimelineView.swift:29-31`); the code comment records it previously fought the title collapse.

**36. 0 / 1 / 50 items.**
- 0: fine on iPhone ("Nothing else today. Enjoy the quiet."), but the cards can still fill the screen above it.
- 1 past event only: now line then blank (problem 11).
- 50: plain `VStack`, no grouping; carried rows unbounded (problem 10); same-time events are listed one after another with no sign they overlap.

### H. Dynamic Type and accessibility

**37. The timeline's structure does not scale with text size.** *Medium.*
Evidence: fixed 54 pt time column with `.minimumScaleFactor(0.8)` (`:781-782`) and a 58 pt now pill with `.minimumScaleFactor(0.7)` (`:718-719`) — at large sizes the times shrink instead of growing; spine fixed at 77 pt; ring 24 pt and avatar 18 pt fixed; the week strip puts seven `.body` numerals in ≈ 54 pt columns with no scale factor or alternative layout (`:316`); weather buttons `.controlSize(.small)`.
Consequence: at Accessibility sizes titles grow while times, the now pill and the week strip get smaller or clip — the exact users who raise text size lose the time information.

**38. Touch targets under 44 pt.** *Medium.*
- Tick button frame `36 × 44` (`:880`).
- Avatar-to-person tap 18 × 18 (`:935-936`).
- Weather **Move It** / **Keep** ≈ 28 pt tall (`02-today.png`).
- Plan / Learned card ✕ 28 × 28 (`PlanViews.swift:441-442`).
- Review **Edit** capsule (`.controlSize(.small)`, `TimelineView.swift:510`).
- iPad inspector ✕: a bare `.body` glyph with no frame (`IPadToday.swift:24-26`).

**39. VoiceOver does not announce what rows do.** *Medium.*
Evidence: the reminder's title area is a bare `onTapGesture` with no button trait or hint (`:896-898`); the event block is combined into one element with a hint only when it has a message, and no button trait (`:823-825`). Card ✕ buttons sit inside elements that are `.accessibilityElement(children: .combine)` (`PlanViews.swift:451`, `LearningViews.swift:135`), so "Not now" / "Hide for now" is merged into the card; whether it stays reachable as a custom action needs a VoiceOver check on a device.
Consequence: a VoiceOver user hears a title and a status but not that the row opens actions, and may not be able to dismiss a card.

**40. Small low-contrast signals.** *Low.* Week-strip count dot: 5 pt at ≈ 1.7 : 1; card chevron `.tertiary` ≈ 1.7 : 1; "today" is marked only by a red numeral.

### I. iPad

**41. Portrait: the page has no title and the date is jammed under the tab bar.** *Medium.*
Evidence: `62-ipad-portrait.png` — no "Today" heading anywhere; "Saturday, December 26 · 16 added" touches the bottom edge of the top bar area; the lower quarter of the screen is empty.

**42. Landscape: event blocks stretch ≈ 600 pt with text in the first third.** *Medium.*
Evidence: `60-ipad-today.png` — Piano lesson, Book club and Soccer practice are full-width tinted slabs, mostly empty; the last row is cut by the screen edge with no bottom margin.

**43. Opening the inspector reshuffles the page.** *Medium.*
Evidence: `60` → `61` — the review and weather cards jump from the right column to above the timeline, pushing the tapped row down ≈ 300 pt; the "This Week" forecast disappears. Code: `twoColumns` requires `app.inspect == nil` (`TimelineView.swift:144`).
Consequence: the row you tapped moves away from your finger.

**44. Inspector looks disabled.** *Low.* Evidence: `61-ipad-inspector.png` — grey section cards on a slightly lighter grey panel, a large empty area, and only Done / Move for an Apple reminder.

### J. Dark Mode

**45.** *Low–medium.* `24-today-dark.png`: the selected day flips to a solid white block — the brightest thing on a black screen; the fade becomes a black wash over the last row; the past event's detail is ≈ 2.1 : 1; the all-day chip turns muddy brown (16 % orange on black). Otherwise the layout holds.

---

## 5. Data available but unused, and data a redesign would wish for

### 5.1 Already returned, not used on the Today screen

| Data | Where it is | Today uses it? | What it would buy |
|---|---|---|---|
| `short_title` (≤ 21), `tiny_title` (≤ 12) on every entry | `/timeline`, `Models.swift:1389-1392`, `TitleForms.swift` | No (widgets only; iPad inspector shows it as a label) | A no-"…" fallback for titles in narrow places (review card, iPad side column, week cells) |
| `week[].count` as a number | `/timeline` | Only as a dot (> 0) | Density per day (e.g. 1–3 dots, or a number) |
| `banner.entry.proposals[0].due / list / person`, `banner.entry.reasons` | `/timeline` | Only title + quote | "Tomorrow · Household" on the card; a plain-words reason |
| `faded` | `/timeline` entries | No | Quieting old overdue items tied to other people, as the widget already does |
| `source_at` | entries | Deliberately not (comment `:964`) | — |
| `GET /weather` → `days[] {high, low, rain_pct, code, summary}` | iPad side column, Windows header + week strip | **iPhone: no** | Temperature in the header; rain marks on week cells (Windows already does this) |
| `GET /widget` → `next`, `counts {todos, overdue, done_today}`, `weather {temp, high, low, code}` | widgets only | No | A one-line day summary ("3 done · 5 left"), a "next up" emphasis, current temperature |
| `GET /home` → `greeting`, `next {in, ongoing, where}`, `done_today`, `picks`, `problems`, `weekly_count` | client has `home()` (`BrainAPI.swift:175`); no screen calls it | No | A countdown to the next thing; a Weekly-reset prompt when it is due; health problems |
| `GET /today` → `summary`, `picks`, `done` | client has `today()` (`:176`); unused | No | The morning summary line; a "done today" list |
| `Info.agent_online`, `Info.llm_ok` | `/info` | Not on Today | An honest "Mac is offline — this may be stale" line instead of silently old data |
| `PlanSuggestion.first_step` / `why` | `/plan` | Deck only | A first-step hint on the timeline row |
| `Item.steps`, `steps_done`, `first_step`, `repeat`, `notes`, `url` | `/items/{id}` | Inspector / detail only | Step progress and a repeat mark on the row |
| `Proposal.summary` | `/review` | No | — |

### 5.2 Cheap to add in the brain

| Wish | Why | Cost |
|---|---|---|
| `weather` block on `/timeline` (same shape as the widget's `_today_weather`) and `week[].rain_pct` / `week[].code` | iPhone header temperature and rain marks on the week strip without a second request; Windows could drop its extra call | Trivial — `Timeline._today_weather` exists (`brain/app/timeline.py:322-336`); the forecast is already loaded for suggestions |
| `counts {open, overdue, done_today}` and `next` on `/timeline` | Replace "16 added" with something meaningful; emphasise the next item | Trivial — computed in `widget()` (`:308-320`) |
| `week[].events` / `week[].todos` / `week[].overdue` split | Honest density marks per day | Small — `build()` already loads each day (`:249-255`) |
| Human-readable review reason (`reasons_text`: "Not sure this is a to-do") | Removes "Confidence 0.55 < 0.75"; one wording for all clients | Small — Windows' `sure()` logic moved server-side |
| `short_title` on review proposals | No-"…" review card | Small — `shorts.annotate` already exists |
| `steps_total`, `steps_done`, `first_step`, `repeats: bool` on timeline entries | Progress and a repeat mark on rows | Small — the item state is already loaded in `_ours` (`:96-102`) |
| `overlaps: [id]` or a `lane` index for events | Show clashes instead of a silent stack | Small — sort + interval check; `plan_cards` already builds a `busy` list (`:396-405`) |
| `gaps` (free slots) on `/timeline` | "Free until 4:00" on the now line / empty state | Small — `_free_slots` exists (`:410-434`) |
| `notes`, `url`, `attendees` for calendar events; a detail endpoint for Apple events | Makes tapping a calendar event do something | Medium — needs the Mac agent's snapshot to carry them |
| One canonical empty-state phrase supplied or documented | Eleven strings → one | None (a decision, not code) |
| `carried_from` label ("Yesterday", "Mon") | Consistent overdue wording across iPhone / Windows / widgets | Trivial |

---

## 6. Cross-client gaps

| Capability | iPhone | iPad | Widgets | Windows |
|---|---|---|---|---|
| Calendar colours on events | yes | yes | yes (4 pt bar) | **no** — every event is green (`parts.slint:239`, `:246`) |
| Tick a to-do on the timeline | ring | ring | circle | **no** on timeline rows; only in "Anytime today" |
| Promise / waiting styling | teal + "You promised" | same | teal ring | **no** (`present.rs:56-87` never reads `category`) |
| Faces on rows | 18 pt avatar | same | no | **no** |
| "Added by Second Brain" mark | sparkle | sparkle | sparkle | **no** |
| AM/PM in the time column | **no** | **no** | **no** | yes |
| Weather in the header | **no** | forecast card (landscape/2-col only) | yes (☀ 31°) | yes |
| Rain on the week strip | **no** | **no** | Week widget | yes |
| Count mark on week days | dot | dot | counts | **no** |
| Previous / next week control | swipe only | swipe + ⌘[ ⌘] (days) | — | ‹ › buttons |
| Review from Today | card → sheet | card → sidebar page | chip | inline **Add / Edit / Skip** on the card |
| Plain-words review reason | **no** ("Confidence 0.55 < 0.75") | **no** | — | yes ("it was only 55% sure") |
| Where overdue untimed to-dos go | timeline, under now | same | to-do list, first | "Anytime today" card |
| Overdue wording | "Overdue · Yesterday" | same | "1 overdue" chip | "Was due Thu" |
| Weather suggestion | card per suggestion | same | none | one elided line, first suggestion only |
| Event weather heads-up + place | both lines | both | weather **replaces** place | weather **replaces** sub line |
| Plan / Wrap Up entry | time-boxed card (5 AM–2 PM / after 5 PM), Settings | same + ⌘⇧P / ⌘⇧W | none | always-visible header buttons |
| Add a to-do in place | ＋ → Capture | ＋ / sidebar | controls | inline "Add a to-do" field **and** New |
| Event tap | message only, else nothing | same | opens app | details pane |
| Learned-things card on Today | yes | yes (inspector) | no | no (Review → Learned tab) |
| Focus timer, Weekly reset | yes | yes | no | **no** (PARITY gap) |
| Empty wording | "Nothing else today. Enjoy the quiet." | same | "The rest of today is yours", "Nothing waiting", "All clear"… | "Nothing on today's timeline yet." |
| Check control shape | circle | circle | circle | square |

Other lags
- **iPad portrait** loses the page title (`62`); **iPad** has no bottom-bar collapse (not needed) but its floating ＋ sits over the last timeline rows with no bottom margin.
- **iPad** two-column layout is all-or-nothing: with the inspector open the forecast and the side-by-side cards are gone.
- **Widgets** never show weather suggestions, the plan / wrap-up prompt, or the now-line idea (no "now" marker between past and future in the schedule list; past events are simply dropped).
- **Widgets** use caption2-bold uppercase section labels and rounded numerals; the app uses neither — the widget and the app do not look like the same product.

---

## 7. Constraints a redesign must respect

### 7.1 Navigation structure
- iPhone: a hidden-bar `TabView` with four tabs (`AppTab.home/.people/.lists/.more`), each its own `NavigationStack(path: app.path(tab))` with `.withRoutes()` (`App/SecondBrainApp.swift:117-159`). Today's root is `TimelineHome`.
- `Route` cases (`App/AppModel.swift:15-26`): `.event(id)`, `.person(key)`, `.today` (Plan & Wrap Up hub), `.weekly`, `.activity(status:)`, `.status`, `.settings`, `.server`, `.list(key)`, `.hub(name)`. Today pushes `.event` and `.person` onto `app.paths[.home]`.
- Sheets owned by `MainTabs` (`:214-234`): Ask, Learned, Plan / Wrap Up (`app.planSheet`), Review (`.large`), Capture (`.medium, .large`), Focus (full-screen cover). A redesign should trigger these through the same `AppModel` flags, because deep links and notifications use them.
- Deep links (`AppModel.open(link:)`, `:385-432`): `/`, `/review`, `/plan`, `/wrapup`, `/today`, `/learned`, `/capture[?dictate=1]`, `/ask`, `/day/<date>`, `/events/<id>`, `/people/<key>`, `/items`, `/weekly`, `?focus=<id>`. Widgets link to `secondbrain:///`, `///items`, `///review`, `///day/<date>`.
- The shown day lives in `app.timelineDay` so the iPad menu bar can move it (`TimelineView.swift:18-20`); `app.inspect` / `app.learnedInline` drive the inspector and the Item menu (`BrainCommands`). Keep those as the single source of truth.
- iPad: `TabView(.sidebarAdaptable)` with a sidebar-only Review tab; Today is still `TimelineHome` in a `NavigationStack` (`:162-204`). Regular width sets `app.wide`.

### 7.2 The bottom bar contract
- `PhoneBar.height = 60` feeds `\.phoneBarInset`; every routed page gets `.underPhoneBar()` via `withRoutes`, and pages pushed by plain `NavigationLink` call it themselves (`SettingsView.swift`).
- `UnderPhoneBar` also reports scroll position (`onScrollGeometryChange` → `app.barScrolled(to:)`) and resets the bar on appear. Removing the fade is local to `PhoneBar.background` (`:303-314`); changing the bottom padding touches `UnderPhoneBar` (all screens) and Today's own 110 pt spacer (`TimelineView.swift:193`). People, Lists and Settings share this modifier, so any change must be checked on all four tabs.
- The bar hides while the keyboard is up (`:128-133`).

### 7.3 Shared components other screens depend on
| Component | Also used by |
|---|---|
| `SwipeDeck` (`Design/SwipeDeck.swift`) | Review, Plan Today, Wrap Up **and** the Learned deck (`LearningViews.swift`) |
| `TimePickSheet` (`PlanViews.swift:258`) | timeline actions, inspector, plan deck |
| `SourcesSheet` | Today toolbar **and** Settings |
| `ReviewSheet(inTab:)` | iPhone sheet **and** the iPad Review page |
| `ItemEditSheet`, `ItemDetailSheet`, `StepsChecklist`, `DatePickSheet`, `.itemActions` (`Design/Rows.swift`, `ItemActions.swift`, `Editing.swift`) | Lists, People, inspector |
| `AvatarView`, `Radius`, `Pill`, `IconTile`, `CheckCircle`, `Loader`, `OfflineBar`, `ToastView`, `NudgeMenu` (`Design/Components.swift`) | the whole app |
| `WeatherDayCell`, `WeatherSymbol` | iPad side column; Settings → Weather uses the same data |
| `TimelineEntry` + `titleForms`, `BrainDate` helpers (SecondBrainKit) | app, widgets, and mirrored in Windows `present.rs` |
| `LogoMark` | toolbar, sidebar header, sidebar Ask button |

Local to `TimelineView.swift` and free to restructure: `TimelineScroll`, `WeekStrip`, `ReviewBannerCard`, `NowLine`, `AllDayChip`, `Sparkle` (also used in `SourcesSheet`), `TimelineRow`, `TimeLabel`, `EventBlock`, `ReminderLine`, `ReminderActionsSheet`, `shortTime()`.

### 7.4 Screenshot / UI tests (`ios/SecondBrainUITests/ScreenshotTests.swift`)
These must keep working, or the tests must change in the same commit:
- `app.navigationBars["Today"]` must exist after connect (`:30`) — the title has to stay a navigation-bar title reading "Today".
- `app.scrollViews["timeline"]` (`:31`, `:289`) — the main scroll view's identifier.
- Week-strip days are found as buttons **inside** the timeline scroll view whose label contains a comma, and the test reads `.isSelected` (`:75-77`); "tomorrow" is `todayIndex + 1`.
- `app.navigationBars.buttons["Today"]` returns from another day (`:82`).
- Reminders are found by identifier prefix `tick-<title>`; the test then taps `staticTexts[title]` and expects the actions UI with buttons labelled exactly **"Edit…"** and **"Focus on This"** (`:87-110`); on iPad the same tap must open the inspector with a **"Close"** button (`:294-300`).
- Identifiers the tests reference in this section: `review-banner`, `sources-button`, `sources-done`, `ask-button`, `ask-field`, `capture-button`, `capture-text`, `tab-<Title>`, `tab-bar-collapsed`, `timeline`, `tick-<title>`, `learned-card`, `focus-title`, `focus-start`, `focus-done`, and from Settings `settings-review`, `settings-learned`.
- Buttons the tests find by visible label: "Close", "Cancel", "Done", "Edit…", "Focus on This", "Take a break", "Back to my day", and — inside Settings → Routines — **"Plan Today"**, **"Wrap Up Today"**, "Start the Weekly Reset" (`:209-234`). Renaming any of these changes which screenshots get taken.
- Identifiers that exist in the app but no test uses yet (free to rename, useful to keep): `back-to-today`, `weather-suggestion`, `plan-card`, `review-edit`, `deck-yes`, `deck-no`, `plan-breakdown`, `plan-pick-time`, `plan-nudge`, `weekly-card`, `capture-add`, `capture-mic`, `toast`, `action-<Title>`, `hide-duplicates`, `proposal-person`.
- Shot `03-today-scrolled` documents the collapsed bar after one `swipeUp()`; `53-…` documents it returning after `swipeDown()`.
- The helper `reach()` already treats a row whose bottom is below `capture-button`'s top as *not* tappable (`:387-396`), so content scrolling under the bar will not break taps in tests.
- Launch arguments: `-SecondBrainScreenshots`, `-SecondBrainDark`, `-SecondBrainReset`, `-SecondBrainServer`.

### 7.5 API contracts
- `GET /api/v1/timeline?day=` (`brain/app/api_v1.py:551-563`, shape in `docs/API.md` "Today timeline"): `{date, today, now, week[{date,count}], added_today, all_day[], entries[], weather_suggestions[], banner{count, entry}}`. Entry fields are listed in `timeline.py:65-69`. Placement rules (carried, late, all_day, sort order) are server-side and shared by every client — a redesign that regroups rows should do it by reading these flags, not by re-deriving them.
- Decoding is lenient (`c.lenient(...)` in `Models.swift`), so **adding** fields is safe for old apps; removing or renaming is not. Old widgets also depend on timed reminders staying in `schedule` (`timeline.py:293-295`).
- Mutations used from Today (client methods in `BrainAPI.swift`): `setDone`, `reschedule`, `delete`, `restore` (`POST /api/items/{id}/done|reschedule|delete|restore`), `appleDone` / `appleMove` (`POST /api/v1/apple/{id}/done|move`), `weatherSuggestion` (`POST /api/v1/weather/suggestions/{id}` with `accept` / `dismiss`), `approve` (`POST /api/v1/review/approve`), `eventAction` (`POST /actions/approve|reject/{event}`), `steps`, `breakdown`, `focus` / `startTimer` / `stopTimer`, `snooze`, `weeklyKeep` / `weeklyFinish`. None of these needs to change for a visual redesign.
- Fixtures: brain tests regenerate `ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures/*.json` with `WRITE_FIXTURES=1`; Windows unit tests read the **same** `timeline.json` and `review.json` (`windows/src/present.rs:1030-1052`), and assert Today's row order and the now-line position (`:1137-1192`). Any contract change needs brain test + fixture + Kit decoding test + Windows model in one change (CLAUDE.md steps 1–6).
- Windows models mirror SecondBrainKit; `present.rs` is pure and unit-tested (`weather_tip`, `today`, `fit_title`, `review_why`). Copy changes on Windows usually mean updating those tests.

### 7.6 Project rules
- Every user-facing change ships on iPhone, iPad, widgets and Windows together, or records a row under "Gaps" in `docs/PARITY.md`; the feature table there must be updated.
- New screens need boards for iPhone, iPad and Windows on the "Second Brain redesign mockups" canvas before they are built.
- `Design/Rows.swift:4-6` states the current house rule: "Liquid Glass stays in the navigation layer (tab bar, toolbars) — never on rows or cards." A redesign that wants glass on content must change that rule deliberately.
- `Components.swift:15`: "no purple anywhere in this app".
- iOS cannot be built locally; verification is by the GitHub Actions screenshot run.
- Settings is out of scope. Weekly reset is entered from Settings → Routines; restyling the deck is in scope, moving its entry is a Settings change.
