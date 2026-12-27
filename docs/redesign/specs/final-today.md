# Today — final redesign spec and mockup brief ("Today, sharper")

**Inputs.** `recommended-today.md` and `critique-today.md` in full; `audit-today.md`, `audit-design-system.md`, `research.md` and the already written `final-lists.md` in the parts that touch Today (shared row, sheets, bar, widgets, Windows). Code checked before accepting or rejecting a finding is named in section 6. Nothing in the repo was edited or built.

**What the current screenshots show** (opened and looked at: `02`, `03`, `24`, `53`, `14`, `14b`, `18b`, `18c`, `19`, `31`, `07`, `60`, `61`, `62`).

| Shot | What is on it |
|---|---|
| `02-today.png`, `53-bar-back-after-scrolling-up.png` (identical) | "Today" with two glass circles (logo, calendar); a grey line "Saturday, December 26 · 16 added"; the week strip with SAT 26 in a black rounded slab; an orange-outlined card reading `Add “Call the plumber about…` over `Sarah: “maybe get the plumber to l…`, both cut; a white weather card whose cloud is invisible (three cyan strokes), three text lines and two buttons; one orange chip "All day · Emma's picture day"; "Coffee with Jen" as a washed-out blue block; the red 2:46 line 62 % of the way down; three whole red lines and one teal line under it; the fourth row dissolving into a pale band above the bar. Nothing with a future time is visible |
| `03-today-scrolled.png` | Bar collapsed to one circle and the +, with a blank band the full width of the screen still behind them; times read "4:00", "5:00", "7:30", "11:00", "11:30" with no AM/PM; Book club's blue capsule hangs about 20 pt below its card; the last row stops about 62 pt above the bar |
| `24-today-dark.png` | The selected day is a white slab, the brightest thing on the screen; the chip is muddy brown; the last row fades to black; the now pill reads 2:54 |
| `31-reminder-actions.png` | A half sheet titled "Return library books": a "Move" list in blue text over blurred red and blue from the page behind; "Two hours from now" under "Later Today"; "Pick a Date & Time…"; no way to mark it done |
| `14`, `14b` (identical) | "To Review": a hint sentence, a card that is two-thirds empty, an empty circle that looks like a tick box, `Confidence 0.55 < 0.75`, a red Skip, and a cut quote under "Coming up" |
| `18b`, `18c` | "Plan Today" and "Wrap Up": different hint sentences, a blue capsule around the suggested time that looks like a button, "1 of 9" on a day with four due rows, a blue left button in one deck and a grey one in the other, lowercase red "late" |
| `19-weekly.png` | A different design: four round buttons with pale captions, an instruction sentence, uppercase kicker |
| `07-capture.png` | Clean. The placeholder ends in "…" |
| `60`, `61` (landscape), `62` (portrait) | iPad: review card cut to `Add “Call the plumber a…`; "Things to reme…" in the sidebar; opening the inspector moves the cards from the right column to above the timeline and pushes the tapped row down; the inspector is grey on grey; portrait has no "Today" heading and the date line touches the tab bar |

No Windows or widget screenshot exists; those sections rest on the code.

**Conventions.** iPhone canvas 402 x 874 pt, default text size, Light unless said. One clock in every mock-up: 2:46 PM, Saturday, December 26. Demo names only. Paths are relative to `/home/user/household-agent`.

---

## 1. Summary

Today stays the screen you know, in the same order: the week strip, the review card, the weather card, then the day running down a line with the red "now" marker. What changes is that nothing is cut off any more (the review card shows the whole to-do and Sarah's whole sentence), the grey date line and the "16 added" count go away, and the things that already happened shrink to one quiet line each, so the red line sits higher and your next appointment is on the first screen. Every time says AM or PM, every title starts on the same edge, and only the word "Overdue" is red instead of the whole line. Tapping any event now opens its details, tapping a to-do opens one sheet with Mark Done and Move always in reach, and ticking something can be undone. The bottom bar no longer has a pale band behind it: your day scrolls underneath the glass and the last row can be pulled clear of it. iPad, Windows and the widgets get the same changes, and the widget that showed "The rest of tod…" can no longer cut that sentence.

---

## 2. What changes, at a glance

| Area | Today | Redesign | Why |
|---|---|---|---|
| Cut-off text | `Add “Call the plumber about…`, `Sarah: “maybe get the plumber to l…` | `Call the plumber about the sink` and Sarah's whole sentence on two lines | You said you don't like cut-off text |
| Under the title | "Saturday, December 26 · 16 added" | Gone on iPhone; SAT 26 is highlighted right below | Gives the day 34 pt back; the date was said twice |
| Selected day | A big black block (white in Dark) | A small filled circle | It was the heaviest thing on the screen |
| Weather card | Three grey lines, an invisible cloud, small buttons | Two lines, a cloud you can see, full-size buttons | Shorter and easier to press |
| Things already behind you | A faded full-size block each | One quiet line each ("11:32 AM · Coffee with Jen") | The red line moves up; what is next gets the room |
| Times | "4:00", "11:30" | "4:00 PM", "11:30 PM"; blocks say "until 5:00 PM · Ms. Lee's" | No guessing morning or night |
| Under the red line | Three whole red lines, one teal | Black titles; only "Overdue" is red and "You promised" teal; "Due now" in the margin | Calmer; the colour still tells you what is urgent |
| Where things line up | Titles start at seven different places | Three guides: page edge, the line, one title edge | Reads as one tidy column |
| Tapping an event | Usually nothing happens | Opens its time, place, calendar, and a link to Maps | Every row answers a tap |
| Tapping a to-do | A "Move" list with no way to mark it done | One sheet: details, with Mark Done and Move always at the bottom | The same sheet on Today, People and Lists |
| Ticking | "Nice — one down", no way back | "Done" with Undo; the row stays put for a moment, then moves above the red line | Mistakes are one tap to fix |
| Bottom bar | A pale band 136 pt tall behind it; 62 pt of nothing at the end | Nothing behind the glass; the last row rests 10 pt above it | What you asked for: content scrolls beneath the bar |
| Review, Plan, Wrap Up, Weekly | Four layouts, hint sentences, `Confidence 0.55 < 0.75` | One layout, no hints, "Not sure this is a to-do" | One product instead of four |
| Widget with nothing left | "The rest of tod…" | The whole sentence, or a shorter whole one when the widget is small | It can no longer be cut |
| iPad | Opening a to-do reshuffles the page | The timeline stays where it is; details open in the side column's place | Nothing jumps under your finger |

---

## 3. Final spec — iPhone

### 3.1 Shared rules

These are the shared design language (`audit-design-system.md` section 8) as `final-lists.md` 3.1 states it. Where Today needs something of its own it is marked **Today only**.

**Guides** (x in points on the 402 pt canvas; gutter, ring and lead slot are `@ScaledMetric`)

| Guide | x | What sits on it | Today (measured) |
|---|---|---|---|
| Page margin | 16 | title, week strip, cards, offline row | 16 / 20 / 12 |
| Time edge | 66 | right edge of every time label, gutter word and the now pill; labels run left to x = 10 (56 pt gutter, `@ScaledMetric(relativeTo: .caption)`) | 54 / 60 |
| The line | 80 | the 2 pt spine, the centre of every ring, capsule and the now dot; also the first letter of every card's text (16 + 16 padding + 36 lead + 12 gap) | 78 / 79 / 73 |
| Block edge | 98 | left edge of event cards, all-day chips and the now rule | 96–102 |
| Title edge | **108** | first letter of every title and meta line on the timeline | 103 (to-dos), 115 (events) |
| Right margin | 386 | cards, event cards, the now rule, wrapped text | 386 / 390 |

Three guides carry text (16, 80, 108); two more positions exist and are stated honestly: meta text behind a 20 pt avatar starts at 133, and chip text at 121. Today has seven.

Text widths: to-do title and meta 278 pt (402), 266 (390), 251 (375), 196 (320). Event card text 266 / 254 / 239 / 184.

**Type** (SwiftUI text styles only, system design, no `.rounded`, no `minimumScaleFactor` anywhere)

| Role | Style | Colour |
|---|---|---|
| Screen title | system `.inlineLarge` navigation title | primary |
| Weekday in strip | `.caption2.weight(.semibold)`, uppercase | secondary |
| Day number | `.body.weight(.medium).monospacedDigit()`; `.semibold` when selected or today | primary; page colour on the disc; red when today and not selected |
| Card title | `.subheadline.weight(.semibold)` | primary |
| Card second line | `.footnote` | secondary |
| Button in a card | `.subheadline.weight(.semibold)` | system; `Keep` is `.bordered` with a **primary** label |
| Time label, ahead of now | `.caption.weight(.medium).monospacedDigit()` | **primary** |
| Time label, behind you; gutter words | `.caption.weight(.medium)` | secondary |
| Now pill | `.caption.weight(.bold).monospacedDigit()` | white on red (Light), black on red (Dark) |
| Event title | `.body.weight(.semibold)` | primary |
| Event detail, "Also on", weather heads-up (text on a colour wash) | `.subheadline` / `.footnote` / `.footnote.weight(.medium)` | **primary** (the title's weight carries the hierarchy) |
| To-do title | `.body` (regular; the shared row) | primary; ticked = secondary + strikethrough |
| To-do meta | `.subheadline` | secondary, with at most one coloured status word |
| Behind-you title | `.subheadline` | **primary** |
| Fold row | `.subheadline.weight(.medium)` | accent |
| Chip | `.footnote.weight(.medium)` | primary on a wash |
| Count on a capsule | `.caption.weight(.bold).monospacedDigit()` | black on orange |

Six sizes on the screen: 34, 17, 15, 13, 12, 11.

**Colour by role** (every coloured state also has a word or a shape)

| Role | Colour | Used for |
|---|---|---|
| Now and late | **one red**, `Tone.red`: #D70015 Light, #FF6961 Dark (the system's own increased-contrast reds) | the now pill, dot and rule; a late ring; the word "Overdue"; today's number when another day is selected. White on it is 5.4 : 1 in Light; black on it is 7.4 : 1 in Dark; it is 4.8 : 1 on the Light page |
| Promise | `Tone.teal`: #006F80 Light, #40C8E0 Dark (5.2 : 1 on the page) | a promise's ring and the words "You promised" |
| Needs you | `Color.orange` | the review card's outline and its count capsule |
| Action | accent (`.tint(.blue)`) | the one prominent button, toolbar glyphs, fold rows, the sparkle |
| Calendar or list | its own colour as a fill; through `Tone.stroke` (clamped to 3 : 1) as a ring | event capsule and wash, all-day dot and wash, an on-time to-do's ring |
| Quiet | `.secondary` | meta lines, card second lines, weekday letters, times behind you |

The selected day is neutral (`Color.primary`), so red is not a second focal point above the now line. Red has one job in two places: "now" and "late". The red "2" on the gear belongs to the shell and is not changed here.

Contrast, said plainly: everything that carries a time, a title or a place is primary text. What stays `.secondary` (to-do meta lines such as "· Yesterday · Household", card second lines, weekday letters, times of things already behind you) is the system's secondary label, 3.3 : 1 on the page and 3.5 : 1 on a card, the same value Lists, People and Apple's own lists use; it rises by itself with Increase Contrast. No information exists only in a secondary line.

Washes are `Tone.wash`: 15 % of the colour in Light, 26 % in Dark.

**Weather glyphs** (`.palette`, from the one table in `Shared/WeatherSymbol.swift`; never `.multicolor`, which draws a white cloud on a white card)

| Symbol | First layer | Second layer |
|---|---|---|
| `cloud.rain.fill` | cloud `.secondary` | rain `Color.cyan` |
| `cloud.snow.fill` | cloud `.secondary` | snow `Color.cyan` |
| `cloud.sun.fill` | cloud `.secondary` | sun `Color.yellow` |
| `thermometer.snowflake` | thermometer `.secondary` | snowflake `Color.cyan` |
| `thermometer.sun.fill` | thermometer `.secondary` | sun `Color.orange` |

**Shapes.** Capsule: buttons, chips, the now pill, the count, the bar. Radius 24 (`Radius.card`): cards. Radius 14 (`Radius.inner`): event cards, row selection. Circles: rings, avatars, the selected day. Liquid Glass only on what floats: the bar, the +, the toolbar buttons, sheets, the toast. Cards, blocks and rows are opaque.

**One card** (review, weather, plan, learned): `Color(.secondarySystemGroupedBackground)`, radius 24, padding 16 horizontal / 12 vertical, 36 pt lead slot, 12 pt gap, text from x = 80. No shadow. Only the review card has an outline.

**One ring** (`CheckRing`, the shared row's): 24 pt, 2 pt stroke, filled with the page colour so the spine never shows through; done = filled in its colour with a white `checkmark`; hit area 44 x 44. Colour: red when late; else teal for a promise; else orange for a waiting-on; else the list's colour; else `.secondary`.

**One sparkle**: SF `sparkle`, `.caption2.weight(.bold)`, accent, joined to the title's last word so it never wraps alone. Shown on to-dos and events that came from a message, mail, screenshot or call (`origin_event_id != nil`), the rule Lists adopted. VoiceOver "From a message".

**Text never ends in "…".**

- Where the height can grow (timeline rows, cards, sheets): text **wraps**. Titles show whole on up to three lines; only past three is the brain's short form used (`short_title`, 21 characters). The 12-character tiny form is never used in the app. Meta and detail lines wrap onto a second line at a " · " and never drop a part.
- Where the height is fixed (all-day chips, the iPad sidebar, widgets): a ladder of whole forms, longest first, and the last form is short enough to fit or is allowed two lines.
- `FitTitle` is **new code**: a custom `Layout` in `ios/SecondBrain/Design/` that measures each candidate at the offered width and picks the first whose height is at most N lines. (`ViewThatFits(in: .vertical)` cannot do this inside a scroll view, where the height offered is unlimited; the widget's `FitLine` is one line and horizontal.) Built once, used by Today, Lists and People.
- A bare `.lineLimit(1)` with no shorter form behind it does not pass review. One UI test asserts that no static text in the content of these screens ends in "…".

**Touch.** Every control is at least 44 pt tall and 44 pt wide in its own row, so hit areas never overlap: rings, card buttons (34 pt drawn, 44 pt row), one-line rows (44 pt), fold rows (44 pt), ✕ buttons.

**Our own strings.** Title Case on iOS for buttons and titles, sentence case for the three gutter words. No helper sentences. No in-content label ends in "…"; the iPad menu bar keeps the platform's.

### 3.2 Today, the main screen

```
┌──────────────────────────────────────────────────────┐
│  2:46                                    ●●●● ◠ ▮▮   │    0  status bar
│  Today                                 ( ◔ )  ( ▦ )  │   62  title row, 44
│   SUN    MON    TUE    WED    THU    FRI    SAT      │  110  week strip, 56
│   20     21     22     23     24     25    (26)      │       (26) = black disc
│                                       ·      ·       │
│ ╭──────────────────────────────────────────────────╮ │  176  review card, 82
│ │ (S)  Call the plumber about the sink     (2)  ›  │ │       orange 1.5 pt outline
│ │      Sarah: “maybe get the plumber to look       │ │
│ │      at the sink”                                │ │
│ ╰──────────────────────────────────────────────────╯ │
│ ╭──────────────────────────────────────────────────╮ │  266  weather card, 108
│ │ [☂]  Move Mow the lawn to tomorrow?              │ │
│ │      Rain 70% Monday · Tomorrow dry, 61°         │ │
│ │ (        Move It        )  (        Keep       ) │ │
│ ╰──────────────────────────────────────────────────╯ │
│  All day    (● Emma's picture day)                   │  386  all-day row, 28
│ 11:32 AM ▮   Coffee with Jen                         │  414  behind you, 44
│  (2:46)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │  458  now line, 30
│  Due now ◯   Return library books                    │  488  to-do row, 56
│          │   Overdue · Yesterday · Household         │       "Overdue" in red
│          ◯   Send Sarah the photos ✦                 │  544
│          │   (S) You promised · Sarah                │       "You promised" in teal
│          ◯   Pack a bag for the kids ✦               │  600
│          │   (S) Earlier today · Sarah               │
│          ◯   Call back Dr. Lee's office ✦            │  656
│          │   (DL) Earlier today · Dr. Lee's office   │
│  4:00 PM █ ╭───────────────────────────────────────╮ │  712  event row, 66
│          █ │ Piano lesson                          │ │
│          █ │ until 5:00 PM · Ms. Lee's             │ │
│          │ ╰───────────────────────────────────────╯ │  778
│ ╔══════════════════════╗          ╔═════╗            │  782  glass bar, 56: the
│ ║ [▤]   ⚇    ▦    ⚙²   ║          ║  +  ║            │       5:00 PM row lies beneath
│ ╚══════════════════════╝          ╚═════╝            │  838  it; nothing is painted
│  7:30 PM █ ╭──── Book club ───▁▁▁▁▁▁▁▁──────────────╮│       and the day runs on to
└──────────────────────────────────────────────────────┘       the edge of the screen
```

Vertical budget (pt from the top of the screen; demo data, default text size, 402 x 874)

| Band | Today (measured) | Final |
|---|---|---|
| Title row | 62–106 | 62–106 |
| Date line | 115–135 | removed (decision D1) |
| Week strip | 144–204 (60) | 110–166 (56) |
| Review card | 220–278, both lines cut | 176–258 (82), nothing cut |
| Weather card | 289–406 (117) | 266–374 (108) |
| All-day | 421–447 | 386–414 |
| Coffee with Jen | 464–544 (80) | 414–458 (44) |
| Now rule | 546 | 473 |
| First to-do | about 592 | 488 |
| Fourth to-do | under the fade | 656–712, clear |
| Piano lesson | below the fold | 712–778; the bar starts at 782 |

What that buys, stated at its true size: **the now line and all four due rows are on the first screen of every current iPhone; the next event is too on a 6.3-inch phone with this data.** On 390 x 844 the bar starts at 752, so Piano lesson's title shows above the glass and its second line lies under it. On 375 x 667 the bar starts at 609 and the now line plus two and a half due rows show. Heights are best cases: the review card is 82 pt with a one-line title and a two-line quote and 102 pt when the title needs two lines (any text size above Large, or a 320 pt screen); the weather card is 108 pt, or 128 pt when either line wraps. With nothing waiting there are no cards and the timeline starts at 178.

#### a. Title row (y 62–106)

| Element | Spec | Behaviour |
|---|---|---|
| Title | `Today`. System `.inlineLarge` navigation title, so `navigationBars["Today"]` still exists. On another day the title is chosen by the page's measured width (the page already measures itself, `TimelineView.swift:200`), never left for the system to cut: `Tomorrow`, `Yesterday`, else `Wed Dec 30`, else `Dec 30` when that does not fit beside the buttons. **Never the year** (`BrainDate.niceDay` adds ", 2027" for another year, `BrainDate.swift:82`; a new `BrainDate.shortDay` is used here); the year is in the Pick a Date sheet and in VoiceOver ("Friday, January 1, 2027") | Scrolled, it becomes the centred inline title over the system's top edge effect, as in `03`. The top edge keeps its automatic effect |
| Ask | unchanged: 44 pt glass circle, `LogoMark(size: 26)`, label "Ask your brain", id `ask-button`. Declared `.topBarTrailing` (it is declared leading today and happens to render trailing) | Opens the Ask sheet |
| Calendar | the same 44 pt glass circle and the same SF `calendar` glyph as now, id `calendar-button`, label "Calendar". It opens a two-item menu: `Pick a Date` (`calendar`) and `Show on Today` (`line.3.horizontal.decrease`, id `sources-button`, the existing sheet). Today the calendar glyph opens a filter, which is not what it shows | Pick a Date is an addition you can decline (decision D4); without it the button opens Show on Today directly, as now |
| Back to today | only on another day: a third 44 pt glass circle, SF `arrow.uturn.backward`, label "Today", id `back-to-today`, left of Ask. The text button "Today" is retired because "Yesterday" plus a worded button does not fit a 375 pt phone | Returns to today. So do tapping today's red number in the strip and tapping the Today icon in the bottom bar |
| Date line | removed on iPhone (D1). "SAT 26" is in the strip, the title carries the date on any other day, each strip cell's VoiceOver label and Large Content Viewer text is the full date. "· 16 added" is removed on every client; Settings → Activity lists what was added | — |

Widths on another day at 402 pt: 16 + title + 8 + three circles (148) + 16; the title has 214 pt (202 on a 390 pt phone, 187 on 375, 132 on 320). `Tomorrow` is about 160 pt, `Yesterday` 168, `Wed Dec 30` 190, `Dec 30` 115.

#### b. Week strip (y 110–166, x 16–386, seven columns of 52.9 pt; scrolls away with the content, as now)

| Element | Spec |
|---|---|
| Column | weekday (13 pt line), 3 pt, a disc slot with the number, 2 pt, a 4 pt dot. The whole 52.9 x 56 column is the button |
| Weekday | `SUN` to `SAT`. By fit, not by text size: `ViewThatFits` of `MON` → `M`, so a word that does not fit never breaks mid-word |
| Selected day (today or any other) | a disc filled `Color.primary`, number in `Color(.systemBackground)`, semibold. 34 pt, `@ScaledMetric` up to 46 pt (7 x 46 still fits 370) |
| Today, not selected | number in `Tone.red`, semibold, no disc |
| Dot | 4 pt, `Color.secondary` at full strength (50 % today), when `week[].count > 0` |
| Behaviour | unchanged: tap a day; drag or flick sideways for the week before or after; selection haptic; VoiceOver `Saturday, December 26, 2 things` with `.isSelected` and the actions `Previous week` / `Next week`; Large Content Viewer shows the full date. The strip stays on screen while a day loads |

The 51 x 60 pt slab (3,060 pt²) becomes a 34 pt disc (908 pt²), black on white at 21 : 1.

#### c. Cards (from y 176; 8 pt apart; on today only, except a weather card for the day being viewed)

**One card per kind, at most three at once, in this order: review, weather, plan or wrap up, learned.** A second weather suggestion waits behind the first, as review items already do; a fourth kind waits until one above it is answered. Worst case 82 + 108 + 60 + gaps: the timeline starts at 454 (about 800 today on the same morning with three weather suggestions).

**Review card** (id `review-banner`)

| Part | Spec |
|---|---|
| Lead | 36 pt `AvatarView` of the sender, centred on the card's height |
| Title | the proposal's title with no `Add “…”?` wrapper: `Call the plumber about the sink`. Wraps to two lines; past two, the proposal's short form. The wrapper cost about 55 pt of a 238 pt line and is why the title is cut today. A gift idea reads `Gift idea for Sarah`. With no proposal: `Check a message` |
| Second line | Sarah's words, kept: `Sarah: “maybe get the plumber to look at the sink”`, wrapping to **two lines at most**. If they would need a third line the card shows `From Sarah` instead, and the whole message is one tap away at the top of the review sheet. No line is ever cut |
| Trailing | when more than one is waiting: `2`, black on solid orange, 22 x 22 minimum (9.5 : 1; white on orange is 2.2 : 1 today); then the shared `Chevron` |
| Outline | `Color.orange.opacity(0.8)`, 1.5 pt (how this card is recognised) |
| Height | 82 pt as drawn; 64 (short quote or "From Sarah") to 102 |
| Tap | `app.openReview()`: the review sheet on iPhone, the Review page on iPad |
| VoiceOver | one button: "To review, 2. Call the plumber about the sink. Sarah: maybe get the plumber to look at the sink." |

**Weather card** (id `weather-suggestion`)

| Part | Spec |
|---|---|
| Lead | the weather symbol by reason, `.title3`, palette as in 3.1, centred in the 36 pt slot |
| Title | `Move Mow the lawn to tomorrow?` — `.subheadline`, the to-do's name in `.subheadline.bold()`; wraps. The sentence is kept word for word |
| Second line | `Rain 70% Monday · Tomorrow dry, 61°` — `.footnote`, secondary; wraps. The brain's two strings joined, **with the day word kept** on the second half (`suggest_reason` "Tomorrow — dry, 61°" with the dash removed), so each half names its own day. Today's kicker and third line become one line |
| Count | when more than one suggestion waits: `1 of 3` at the top right, `.caption.monospacedDigit()`, secondary (the wording Windows already uses; a bare number read as a temperature) |
| Buttons | two equal capsules, 8 pt apart, 34 pt drawn in a 44 pt row: `Move It` (`.borderedProminent`), `Keep` (`.bordered`, primary label) |
| Result | `Move It`: toast `Moved to Tomorrow` with **Undo**. `Keep`: the card leaves and the next suggestion, if any, takes its place |

**Plan card** (id `plan-card`; 60 pt). Kept as a card, with the hours it has now: `Plan Today` from 5 AM to 2 PM until done or dismissed; `Wrap Up Today` from 5 PM when something is left, with `6 things left` under it. Lead `sun.max.fill` / `moon.stars.fill`, `.title3`, accent. Trailing ✕: SF `xmark` in a 28 pt circle of `Color(.tertiarySystemFill)`, 44 pt hit area, label "Not Now". The title changes from "Plan Your Day" to `Plan Today`, the name the sheet and Settings use. Tap opens the deck.

**Learned card** (id `learned-card`; 60 pt). Lead `brain.head.profile`, `.title3`, accent; title `3 learned things to review`; the second line "Keep or ignore each one" is removed; the **✕ stays**, same shape as the plan card's, label "Hide for Now".

#### d. The timeline (12 pt under the last card)

The spine is a 2 pt line in `Color(.separator)` at x = 80, from the centre of the first rail mark to the centre of the last (today it overshoots by 10 pt at each end). Rail marks are opaque, so it never shows through one.

**All-day row** (28 pt for one line of chips)

| Part | Spec |
|---|---|
| Gutter | `All day`, right-aligned to x = 66, once. It replaces "All day · " inside every chip |
| Chips | from x = 98, flowing onto further lines (a custom flow `Layout`, 6 pt gaps); nothing scrolls sideways. Each: 7 pt dot in the calendar colour, title `.footnote.weight(.medium)`, sparkle if from a message; padding 10 x 4; calendar wash; capsule, 26 pt tall. Ladder inside a chip: full title, short form, then a two-line radius-10 tag |
| Tap | opens the event sheet (3.7). Today chips do nothing |
| Past | dot and wash at half strength; the title stays primary |

**Behind you** (today only; decision D2). An event that has **ended** (`past == true`) or a to-do that is **ticked** (`done == true`) and sits before the now line is one line, 44 pt.

| Part | Spec |
|---|---|
| Gutter | its time, `11:32 AM`, secondary |
| Rail mark | ended event: a 10 x 22 pt capsule in the calendar colour mixed 45 % into the page colour, opaque. Ticked to-do: a 20 pt filled ring in its colour with a white `checkmark`; tapping it un-ticks |
| Title | `.subheadline`, primary; ticked to-dos struck through; wraps |
| Tap | ended event: the event sheet, with its time range and place. Ticked to-do: the to-do sheet |
| Six or more | one fold row first, `Show Earlier` with `chevron.down` (44 pt, VoiceOver "Show earlier, 4 more"), then the most recent three. Tap opens them all in place and the row reads `Show Less`. Opened, it stays open until midnight |

**Happening now.** An event that has started and not ended (`past == false`, start before now) is **not** behind you. It keeps its full block at full strength, directly above the now line, with its start in the gutter in primary text and `until 5:00 PM · Ms. Lee's` under the title. The code already places it there (`TimelineView.swift:243` puts the now line before the first entry at or after now that is not an ended event; `timeline.py:118` sets `past` only once it has ended).

```
│ 11:32 AM ▮   Coffee with Jen                         │
│  4:00 PM █ ╭───────────────────────────────────────╮ │
│          █ │ Piano lesson                          │ │   4:30 PM: the lesson is
│          █ │ until 5:00 PM · Ms. Lee's             │ │   in progress, full size
│          │ ╰───────────────────────────────────────╯ │
│  (4:30)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  Due now ◯   Return library books                    │
```

**Now line** (30 pt; today only; the concept is untouched)

| Part | Spec |
|---|---|
| Pill | `2:46`, capsule, padding 7 x 3, right edge x = 66, `.fixedSize()`, fill `Tone.red`. No AM/PM: it is now |
| Dot | 12 pt `Tone.red` on x = 80 with a 4 pt halo at 20 % |
| Rule | 2 pt `Tone.red`, x = 98 to 386 |
| VoiceOver | "Now, 2:46 PM" |
| Motion | none |

**Due now** (directly under the now line; today only). These are the rows the brain marks `carried`: open to-dos due on an earlier day, at an earlier time today, or today with no time (`timeline.py:80`).

| Part | Spec |
|---|---|
| Label | the gutter word `Due now`, right-aligned to x = 66 on the first row's title line, the same kind of label as `All day` and `Anytime`. It takes no height and belongs to whichever row is first, so it never pops in or out as rows are ticked. No header line, no count, no button. VoiceOver reads a heading "Due now, 4 to-dos" before the first row |
| Rows | ordinary to-do rows, no time in the gutter |
| Order | as the brain sends it (oldest due first) |
| A long list (decision D3) | rows the brain marks `faded` (overdue three days or more and tied to someone else; the rule the widgets already use, `timeline.py:210-229`) wait behind one fold row at the end of the group, and so does everything after the eighth row when more than ten remain. The fold is only drawn when it hides three or more rows. It reads `5 More` with `chevron.down` (44 pt, VoiceOver "Show 5 more due now"); opened it reads `Show Less` and stays open until midnight |

With four due rows (the demo) nothing folds. After a week away, 22 due of which 5 are older ones from other people: eight rows and `14 More`, 492 pt, against about 1,190 pt today.

**To-do row** (56 pt with a meta line, 44 pt without; each extra title line adds 22 pt, each extra meta line 20 pt)

| Part | Spec |
|---|---|
| Gutter | a timed to-do's time, `5:00 PM`; once per group of same-time entries (existing rule) |
| Ring | `CheckRing` on x = 80, level with the title's first line, id `tick-<title>` |
| Title | `.body`; whole on up to three lines, then the short form; sparkle after the last word |
| Meta | `.subheadline`, secondary, a 20 pt avatar in front when a person is attached; wraps at " · ", never drops a part. Only the status word is coloured |
| Tap ring | ticks it (3.3) |
| Tap text | the to-do sheet (3.6) on iPhone, the inspector on iPad. The text area is a `Button`, id `row-<title>`, hint "Shows details" |
| Swipe (iOS 27 only, `swipeActionsContainer()`) | the shared row's: right, full swipe, **Done** (`checkmark`, green); left, **Later** (`clock`, opens Move) and, for Second Brain's own items, **Delete** (`trash`, red) |
| Touch and hold (iOS 26 and 27; the documented equal of the swipe) | Mark Done · Move · Focus on This · Break It Down · Show Message · Edit · Delete (those that apply) |
| VoiceOver | one element: "Return library books. Overdue, yesterday. Household. Button." Actions: Mark done · Move to tomorrow · Move later by an hour · Move earlier by an hour · Delete (the two hour-moves exist today, `TimelineView.swift:918-919`, and are kept) |
| Avatar | no longer its own 18 pt tap target; the person is a row in the sheet |

Meta strings, exactly:

| Case | Meta |
|---|---|
| Due on an earlier day | **Overdue** `· Yesterday · Household` (then `· Thursday`, `· Dec 12`) |
| Promise | (S) **You promised** `· Sarah` |
| Late promise | (S) **Overdue** `· Yesterday · You promised · Sarah` (red ring; only "Overdue" is coloured) |
| Earlier time today | (S) `Earlier today · Sarah` — red ring, grey words |
| Waiting on someone | (S) `Waiting on Sarah` |
| On time, from a person | (S) `Sarah` |
| On time, your own list | `Work` |
| Nothing to say | no meta line; the row is 44 pt |

**Event row**

| Part | Spec |
|---|---|
| Gutter | start time `4:00 PM`, level with the title |
| Capsule | 24 pt wide (the ring's width), calendar colour, centred on x = 80, exactly as tall as the card (in `03` Book club's capsule hangs 20 pt below its card) |
| Card | calendar wash, radius 14, x = 98 to 386, inner padding 10 left / 12 right / 8 vertical, so the title starts at x = 108. 3 pt of clear space above and below |
| Title | `.body.weight(.semibold)`, whole on up to three lines, then the short form; sparkle if from a message |
| Detail | `.subheadline`, primary: `until 5:00 PM · Ms. Lee's`. The start is in the gutter, so it is not said twice, and the wording is the widgets'. With no place: `until 5:00 PM · Family` (the calendar's name, as today, `TimelineView.swift:848`). Wraps; nothing is dropped |
| "Also on" | `Also on Family`, `.footnote`, primary, with `calendar.badge.checkmark` in secondary |
| Weather heads-up | `cloud.rain` in secondary + `70% rain at 11 PM`, `.footnote.weight(.medium)`, primary (orange on an orange wash is 1.8 : 1 today) |
| Height | 60 pt up to an hour, 8 pt more per extra half hour, capped at 100 pt; the text can always push it taller. 60–140 today |
| Tap | **always** opens the event sheet (3.7). Today most events do nothing |
| Touch and hold | the sheet's rows as a menu |
| VoiceOver | one button: "Piano lesson, 4:00 PM to 5:00 PM, Ms. Lee's" |

Rows in the demo: `4:00 PM █ Piano lesson / until 5:00 PM · Ms. Lee's` · `5:00 PM ◯ Pay the water bill ✦ / (S) Sarah` · `7:30 PM █ Book club / until 9:00 PM · Library` · `11:00 PM █ Soccer practice ✦ / until 11:45 PM · Riverside Park / 70% rain at 11 PM` · `11:30 PM ◯ Submit expense report / Work`.

**End of the day.** When nothing is left ahead, one line at the title edge, 16 pt under the now line or the last row: `The rest of today is yours` (`.subheadline`, secondary). On another day with nothing: `Nothing planned`. One sentence, shared with the widget, replaces the eleven the audit counted.

### 3.3 Ticking, exactly

Checked in the code: every tick calls `app.changed()` and reloads the page (`AppModel.swift:240-247`); after the reload the brain puts a ticked Second Brain item at its completion time, just above the now line (`timeline.py:120-131`), drops a ticked Apple reminder that was due on an earlier day (`:82-83` through `:171`), and sends an untimed Apple reminder due today to 11:59 PM (`:84-85`). So the row has to be held still on purpose.

1. Tap the ring: it fills, the title is struck through, a success haptic plays, and a toast says `Done` with **Undo** (6 seconds; the toast and its Undo already exist, `AppModel.swift:229-236`). The row **stays where it is**.
2. While the toast is up or a finger is down, the page draws its own small record of what was ticked on this visit over the brain's answer and holds any reload, yours or your spouse's. This is the mechanism Lists specifies (`final-lists.md` 3.1, step 6), built once.
3. When the toast goes, the change is applied in one animated step: the to-do leaves its place and appears as a one-line row just above the now line, with the time it was ticked in the gutter (`2:47 PM`). A to-do ticked ahead of its time (Pay the water bill, 5:00 PM) stays at its time, struck through.
4. Tapping a filled ring, in place or above the now line, puts the to-do back.
5. A repeating to-do does not go above the line: toast `Next: Mon, Jan 4` with Undo, and the row moves to its next date, as in Lists.
6. Apple's own reminders behave the same once the brain records when one was ticked (the record Lists already needs, `final-lists.md` critique 9; here it also feeds `_place_reminder`). Until that ships, a ticked Apple reminder that was overdue leaves Today when the toast goes and the toast is its undo.
7. VoiceOver or Switch Control on: ticked rows do not move until the page is left or refreshed. Reduce Motion: a cross-fade in place instead of a move.

### 3.4 Scrolled to the end, bar collapsed

```
┌──────────────────────────────────────────────────────┐
│  2:46             Today                ( ◔ )  ( ▦ )  │  inline title over the
│ ─────────────────────────────────────────────────────│  system's top edge effect
│ 11:32 AM ▮   Coffee with Jen                         │  136
│  (2:46)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │  180
│  Due now ◯   Return library books                    │  210
│          │   Overdue · Yesterday · Household         │
│          ◯   Send Sarah the photos ✦                 │  266
│          │   (S) You promised · Sarah                │
│          ◯   Pack a bag for the kids ✦               │  322
│          │   (S) Earlier today · Sarah               │
│          ◯   Call back Dr. Lee's office ✦            │  378
│          │   (DL) Earlier today · Dr. Lee's office   │
│  4:00 PM █ ╭───────────────────────────────────────╮ │  434
│          █ │ Piano lesson                          │ │
│          █ │ until 5:00 PM · Ms. Lee's             │ │
│          │ ╰───────────────────────────────────────╯ │
│  5:00 PM ◯   Pay the water bill ✦                    │  500
│          │   (S) Sarah                               │
│  7:30 PM █ ╭───────────────────────────────────────╮ │  556
│          █ │ Book club                             │ │  90 minutes: capsule and
│          █ │ until 9:00 PM · Library               │ │  card are one height (68)
│          │ ╰───────────────────────────────────────╯ │
│ 11:00 PM █ ╭───────────────────────────────────────╮ │  630
│          █ │ Soccer practice ✦                     │ │
│          █ │ until 11:45 PM · Riverside Park       │ │
│          █ │ ☂ 70% rain at 11 PM                   │ │
│          │ ╰───────────────────────────────────────╯ │
│ 11:30 PM ◯   Submit expense report                   │  716  ends at 772, 10 pt
│              Work                                    │       above the glass
│ ╔═════╗                                      ╔═════╗ │  782  collapsed: one circle
│ ║ [▤] ║                                      ║  +  ║ │       and the +; the 250 pt
│ ╚═════╝                                      ╚═════╝ │       between them is page
│                       ▁▁▁▁▁▁▁▁                       │
└──────────────────────────────────────────────────────┘
```

From the now line to the last row is 592 pt, so the rest of the day is one screen. In `03-today-scrolled.png` the same rows fill the screen and leave about 62 pt of nothing above the bar.

### 3.5 Another day

```
┌──────────────────────────────────────────────────────┐
│  Tomorrow                       ( ↩ )  ( ◔ )  ( ▦ )  │
│   SUN    MON    TUE    WED    THU    FRI    SAT      │
│  (27)    28     29     30     31      1      2       │  (27) = black disc
│    ·      ·                                          │
│ ╭──────────────────────────────────────────────────╮ │  a weather card for a
│ │ [☂]  (a suggestion about this day's to-do)       │ │  to-do on this day,
│ │ (        Move It        )  (        Keep       ) │ │  if there is one
│ ╰──────────────────────────────────────────────────╯ │
│  9:00 AM █ ╭───────────────────────────────────────╮ │  every event full size,
│          █ │ (the day's events and timed to-dos)   │ │  past or future
│          │ ╰───────────────────────────────────────╯ │
│  Anytime ◯   (to-dos for the day with no time)       │  last, where the brain
└──────────────────────────────────────────────────────┘  puts them
```

No now line, no "Due now", no one-line rows, no review, plan or learned card. Your own reminders with no time sit at the **end** of the day under the gutter word `Anytime`, shown once; that is the brain's order (`timeline.py:84-85` places them at 11:59 PM; fixture `timeline_weather.json`, "Mail the card") and it is not changed. Empty: `Nothing planned` at the title edge. A day in another year shows `Fri Jan 1` in the title.

### 3.6 To-do sheet (replaces what `31-reminder-actions.png` shows)

One sheet for a to-do on every tab: the existing `ItemDetailSheet` (`Design/Rows.swift`), which Lists and People already open on a row tap, with two changes that make it work from Today. Today's separate actions list (`ReminderActionsSheet`, `TimelineView.swift:1063-1113`) is retired.

```
┌──────────────────────────────────────────────────────┐  sheet top, y 416 (.medium,
│                       ▔▔▔▔▔▔                         │  as measured in `31`)
│  Edit                                         ( ✕ )  │  428  top bar, 44
│  ◯  Send Sarah the photos ✦                          │  480  header, 52
│     (S) You promised · Sarah                         │
│ ╭──────────────────────────────────────────────────╮ │  544
│ │ Due                                        Today │ │
│ │ (S) Sarah                                     ›  │ │
│ ╰──────────────────────────────────────────────────╯ │  632
│ ╭──────────────────────────────────────────────────╮ │  648
│ │ ◎  Focus on This                                 │ │
│ │ ✦  Break It Down                                 │ │
│ ╰──────────────────────────────────────────────────╯ │  736
│  Where It Came From            (scrolls on beneath)  │  756
│ (      ✓  Mark Done      )  (        Move        )   │  800  pinned, 50
└──────────────────────────────────────────────────────┘  866  sheet bottom
```

| Part | Spec |
|---|---|
| Container | `NavigationStack` + inset-grouped list, detents `.medium, .large`, grabber. Groups are opaque `Color(.secondarySystemGroupedBackground)` on the sheet's own background, so no page colour runs under the words (in `31` red and blue blurs sit behind blue text) |
| Top bar | leading `Edit` (Second Brain's own items; id `detail-edit`, existing); trailing a 44 pt glass `xmark`, label "Close". The existing trailing "Done" goes: on this sheet "Done" must mean only one thing |
| Header | `CheckRing` 28 pt (ticks it); title `.title3.weight(.semibold)`, wraps without limit; the row's meta line under it, whole |
| Details group | `Due` (value `Today`, `Yesterday` in `Tone.red` when late, `No Date`); `List` when it has one; the person as a row with a 28 pt avatar and a chevron (pushes the person's page); `Repeats` when it does. 44 pt rows; label `.body` primary, value `.body` secondary |
| Actions group (own items) | `Focus on This` (`scope`), `Break It Down` (`wand.and.stars`). Glyph accent in a 28 pt slot, label `.body` **primary** (blue today). The note under Break It Down is removed |
| Further down (a scroll or a pull to `.large`) | `Where It Came From`: the whole message in quotes and `Show Message` (`message`, chevron); the steps when broken down; `Notes`; `History`; `Delete` (red, last; toast `Deleted` with **Undo**) |
| Pinned bar | two equal capsules, 50 pt, 12 pt apart, 16 pt margins, on the sheet's opaque background, visible at every detent: `Mark Done` (`.borderedProminent`, `checkmark`) and `Move` (`.bordered`, primary label). Ticked: the first reads `Not Done`. It is the bar the iPad inspector already has |
| At `.medium`, arithmetic | the half sheet in `31` is 450 pt tall (y 416–866), inset 8 pt from the screen edges. Inside it: top bar to 56, header to 116, details 128–216, actions 232–320, pinned bar from 376. So the header, the details and both actions are visible with 56 pt to spare, and Mark Done and Move never leave the screen. Everything else is below, by design |
| One of your own Apple reminders | header, `Due`, `List`, and the pinned bar; nothing else, because the Mac agent cannot rename or delete one. The sheet is fitted to its content (about 300 pt) instead of half empty |
| Identifiers | `detail-edit` kept; `sheet-done`, `sheet-move` new; `action-<Title>` kept on the Move rows |

**Move** (pushed inside the same sheet when `Move` is tapped; shown on its own, as a `.medium` sheet, when a row is swiped to **Later**)

```
│  ‹                      Move                  ( ✕ )  │
│ ╭──────────────────────────────────────────────────╮ │
│ │ ↻  Later Today                           5:30 PM │ │
│ │ ☾  This Evening                          7:00 PM │ │
│ │ ☼  Tomorrow                         Sun, 7:30 AM │ │
│ │ ▦  Next Week                         Mon, Dec 28 │ │
│ │ ▤  No Date                                       │ │
│ │ ▦  Pick a Date                                   │ │
│ ╰──────────────────────────────────────────────────╯ │
```

| Part | Spec |
|---|---|
| Rows | six, 44 pt each (264 pt): symbol accent, label `.body` primary, landing value trailing in `.subheadline` secondary with monospaced digits. Symbols kept: `clock.arrow.circlepath`, `moon`, `sunrise`, `calendar`, `tray`, `calendar.badge.clock` |
| Where the values come from | **one rule for the whole app: the brain's presets** (`brain/app/quick.py:34-54`). Later Today is three hours on, rounded down to the half hour, and is not offered once that passes 10 PM; This Evening is 7:00 PM and is offered until 5:30 PM; Tomorrow and Next Week (the coming Monday) land at the to-do's own time if it has one, otherwise the morning time. The values in the drawing are that rule at 2:46 PM on Saturday, December 26 for a to-do with no time. Today the app has three rules that disagree: `TimelineView.swift:991-1028` (two hours from the next quarter hour; tomorrow at the current minute), `AppModel.swift:343-363`, and the brain's. The first two are deleted |
| `No Date` | sends it to Someday; works for Apple reminders once `due` is nullable on the move call (the brain change Lists already lists) |
| `Pick a Date` | opens the existing `DatePickSheet` |
| After any move | toast `Moved to Tomorrow` with **Undo** |
| Removed | "Two hours from now"; the trailing "…" on "Pick a Date & Time…" and "Edit…" |

### 3.7 Event sheet (new; the one new sheet)

```
┌──────────────────────────────────────────────────────┐
│                       ▔▔▔▔▔▔                         │
│  █  Soccer practice ✦                         ( ✕ )  │
│     Today · 11:00 PM – 11:45 PM                      │
│ ╭──────────────────────────────────────────────────╮ │
│ │ ◉  Riverside Park                             ›  │ │  opens Maps
│ │ ●  Family                                        │ │  calendar, colour dot
│ │ ☂  70% rain at 11 PM                             │ │
│ ╰──────────────────────────────────────────────────╯ │
│ ╭──────────────────────────────────────────────────╮ │
│ │ ✉  Show Message                               ›  │ │  only if from a message
│ │ ✎  Edit                                          │ │  only if Second Brain's
│ │ ▦  Open Calendar                                 │ │
│ ╰──────────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────────┘
```

| Part | Spec |
|---|---|
| Detent | fitted to its rows, up to `.medium`; grabber |
| Header | a 6 x 40 pt bar in the calendar colour; title `.title3.weight(.semibold)`, wraps without limit; sparkle if from a message; second line `.subheadline` secondary: `Today · 11:00 PM – 11:45 PM` or `Today · All day`. Close: 44 pt glass `xmark` |
| Place row | `mappin.and.ellipse` + the place, wrapping. It has a chevron and opens Maps with the place as the search **only when the place is a place**: not when it is a known virtual word (FaceTime, Zoom, Teams, Meet, Webex, Phone) or a link. The fixture has `"location": "FaceTime"` on "Call with Dad"; that row is plain text |
| Other rows | `calendar` with a dot in the calendar's colour (the calendar's name); `cloud.rain` (heads-up); `calendar.badge.checkmark` (`Also on Family`, only when present); `message` (`Show Message`); `pencil` (`Edit`); `calendar` (`Open Calendar`: opens the phone's Calendar app at that time through `calshow:`. It is worded as opening the app, not the event, because that is what it does, and the spouse's phone may not carry the same calendars) |
| Data | only what is already on the timeline entry (`timeline.py:65-69`): `title`, `start`, `end`, `all_day`, `location`, `calendar`, `color`, `weather`, `also_on`, `origin_event_id`, `item_id`, `ours` |
| A plain event with no place | header, calendar row, `Open Calendar`. Still an answer to the tap |

People's "Coming Up" rows open this same sheet.

### 3.8 Review, Plan Today, Wrap Up Today, Weekly Reset, What I Learned

One layout for all five (`SwipeDeck` has five users; the fifth is the Learned deck, `SwipeDeck.swift:10-18`). In `14`, `18b` and `18c` the cards are fixed at 360, 380 and 300 pt and mostly empty, the left button is red, grey and blue in turn, and each deck opens with a different instruction sentence.

```
┌──────────────────────────────────────────────────────┐
│                     To Review                 ( ✕ )  │
│                                               1 of 2 │
│ ╭──────────────────────────────────────────────────╮ │
│ │ (S)  Sarah                             ( Edit )  │ │
│ │      Today, 2:12 PM                              │ │
│ │                                                  │ │
│ │ “maybe get the plumber to look at the sink”      │ │
│ │                                                  │ │
│ │ [☑]  Call the plumber about the sink             │ │
│ │      Household                                   │ │
│ │                                                  │ │
│ │ Not sure this is a to-do                         │ │
│ ╰──────────────────────────────────────────────────╯ │
│ (   ✕  Skip             )  (   +  Add              ) │
│                                                      │
│  Up Next                                             │
│ ╭──────────────────────────────────────────────────╮ │
│ │ (S)  Kindle Paperwhite                           │ │
│ │      Sarah                                       │ │
│ ╰──────────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────────┘
```

Rules for every deck:

| Part | Spec |
|---|---|
| Hint sentence | removed. The two buttons say what the two directions do; the card still follows the finger and stamps the word |
| Counter | `1 of 2`, `.footnote`, secondary, right-aligned at x = 386 |
| Card height | the **top card's own content**, at least 180 pt, at most what the sheet can give after the counter, the buttons and one row of Up Next. When the content is taller than that, it scrolls **inside the card** (the swipe is horizontal and already ignores mostly-vertical drags, `SwipeDeck.swift:121-124`), so the buttons never fall off the bottom, which is why the deck was fixed-height in the first place (`SwipeDeck.swift:66-68`). Only the top card is measured; when the next card is a different height the buttons move with a 0.2 s animation |
| Card | radius 24, padding 16, the deck's existing soft shadow (the one card that physically moves) |
| Card title | `.title3.weight(.semibold)`, wraps without limit |
| Buttons | two equal capsules, 50 pt, 12 pt apart. Left `.bordered`, neutral, in every deck; right `.borderedProminent`, green. Ids `deck-no` / `deck-yes` |
| Small actions | `.bordered` capsules inside the card, 34 pt drawn, 44 pt row |
| List under the deck | header `Up Next` (today "Coming up"), `.title3.weight(.semibold)`; rows wrap |
| Gestures | unchanged: drag right or left; ← / → on iPad |

Per deck:

| Deck | What changes |
|---|---|
| **To Review** | Avatar 36 pt. Quote `.body`, secondary, whole (three lines at most today). Proposal lead is an icon, not an empty circle that looks like a tick box: `checklist`, `calendar`, `gift.fill`, `bookmark.fill`. Reason in plain words from the brain, `Not sure this is a to-do`, `.footnote` secondary, in place of `Confidence 0.55 < 0.75`. `Edit` capsule (id `review-edit`). Buttons `Skip` / `Add`. Up Next rows: avatar 28 pt, title, then the sender's name instead of a cut quote |
| **Plan Today** | Reason line built like a timeline meta: (S) **You promised** `· Sarah · due today`. Suggested time as plain text with SF `clock`, `3:00 PM · before Piano lesson`, `.subheadline.weight(.semibold)`, primary; no capsule, so it stops looking like the buttons under it. Card buttons `Break It Down`, `Day & Time`, and `Not Now` on keep-in-touch cards. Buttons `Leave It` / `Today`. Up Next rows: the shared ring, title, time. The deck still holds every loose to-do the brain picks (`timeline.py:358-395`; "1 of 9" in `18b`), which is why its button is not hung on the four due rows |
| **Wrap Up Today** | Sheet title `Wrap Up Today`, the same words as the card and the Settings row. Reason line **Overdue** `· Yesterday · Household` ("Due Yesterday" in solid red today). Card buttons `Next Week`, and `No Date`, `Delete` for own items. Buttons `Tomorrow` / `Done`. Up Next rows carry `Overdue` in `Tone.red` instead of lowercase "late" |
| **Weekly Reset** | Moves onto the same deck: title `Weekly Reset`; kicker `No date · Added 12 days ago` in sentence case, `.footnote.weight(.semibold)`, secondary; `Clean the gutters`; `From Sarah`; the quote box kept (`Color(.tertiarySystemFill)`, radius 14, wraps). Buttons `Drop` / `Keep`; `Schedule` and `Done` as capsules in the card. The four round buttons with pale captions, the rounded title and the instruction sentence go; the thin progress bar stays. Entry stays in Settings → Routines |
| **What I Learned** | Same deck rules: no hint, left `Ignore` neutral (red today), right `Keep` green. No other change |

The Settings strings the UI tests press ("Plan Today", "Wrap Up Today", "Start the Weekly Reset") are untouched.

### 3.9 The smaller sheets

- **Show on Today** (sources): unchanged apart from the shared ring for its check circles. Reached from the calendar button's menu and, as now, from Settings.
- **Pick a Date** (if D4 is yes): `.medium` sheet, graphical `DatePicker` (it shows the month and year), the glass `xmark` at the top right. Picking a day closes the sheet and shows that day. `GET /timeline?day=` already builds any day's week (`api_v1.py:552-558`).
- **Capture** (`07-capture.png`): already clean. One edit: the placeholder becomes `Pick up the dry cleaning Friday`. Today it ends in "…", which reads as cut-off text.
- **Focus**: no layout change. The step list uses the shared ring; `Not now` becomes `Not Now`.

### 3.10 States

**Nothing today, nothing waiting**

```
│  Today                                 ( ◔ )  ( ▦ )  │
│   SUN    MON    TUE    WED    THU    FRI    SAT      │
│   20     21     22     23     24     25    (26)      │
│                                                      │
│  (2:46)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │  y = 178
│              The rest of today is yours              │
```

**Everything is behind you** (9 PM): the one-line rows (folded behind `Show Earlier` from six), the now line under them, then `The rest of today is yours`. The day no longer ends in a red rule and a blank.

**First run**: the same empty state. No onboarding card and no paragraph.

**Loading**: the title, toolbar and week strip are drawn at once with the tapped day already selected (from the last known week; on first launch the seven local dates without dots). Below, three placeholder rows on the spine (`.redacted(reason: .placeholder)`, 56 pt each). The strip never disappears under the finger. Prefetching stays as it is, the first day of the week on either side (`TimelineView.swift:123-132`); the other days of the shown week are **not** prefetched, because every `/timeline` call builds seven days and the cache is cleared on every change.

**Error, nothing saved**: header and strip stay. At the title edge: SF `wifi.exclamationmark` (`.title2`, secondary), `Can't reach your brain` (`.headline`), a `.borderedProminent` capsule `Try Again`. No raw system error text.

**Offline with a saved copy**: one 44 pt row at the top of the scroll content, above the cards, at x = 16: SF `wifi.slash` + `Offline · 5 min ago` (`.footnote.weight(.medium)`, secondary; wraps) and a trailing `Retry` text button. It scrolls with the page, so it cannot fight the title the way the inset strip did. Pull-to-refresh still works.

**One item**: an upcoming event: now line, then the event. One ended event: one-line row, now line, `The rest of today is yours`. One due to-do: now line, the row with `Due now` in the gutter.

**Fifty items** (6 behind you, 22 due now of which 5 are older ones from other people, 22 ahead)

```
│  All day    (● Emma's picture day)                   │
│          ⌄   Show Earlier                            │
│ 11:32 AM ▮   Coffee with Jen                         │
│ 12:30 PM ✓   Pick up eggs                            │
│  1:15 PM ▮   Lunch with Nick                         │
│  (2:46)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  Due now ◯   Return library books                    │
│          │   Overdue · Yesterday · Household         │
│          ◯   (seven more rows)                       │
│          ⌄   14 More                                 │
│  4:00 PM █ ╭───────────────────────────────────────╮ │
```

From the top of the timeline to the next appointment: 28 + 44 + 132 + 30 + 448 + 44 = 726 pt, whatever the counts. Today the same day is roughly 6 x 80 + 22 x 54 = 1,668 pt. Rows are in a `LazyVStack`; the 22 ahead are full size and scroll normally. Two events at the same start share one time label, as now.

**A 60-character title** — "Ask Dr. Lee's office to send Emma's school vaccination forms"

| Where | Width | What shows at the default size | At the largest standard size (xxxLarge) |
|---|---|---|---|
| To-do row | 278 pt | two lines, whole; the row is 78 pt | three lines, whole; 100 pt |
| Event card | 266 pt | two lines, whole | three lines, whole |
| One-line row behind you | 278 pt at 15 pt | two lines, whole | three lines, whole |
| Review card title | 238 pt | two lines, whole | three would be needed, so the short form `Send Emma's forms`; with no short form it wraps |
| All-day chip | up to 288 pt | the short form on one line, else a two-line tag | a two-line tag |
| Sheet headers | full width | wraps, no limit | wraps |

**Why nothing can end in "…"**

| Text | Rule | Last resort |
|---|---|---|
| Event, to-do and behind-you titles | whole on up to 3 lines | the short form; with none, it keeps wrapping |
| Event detail, to-do meta, "Also on", weather heads-up | wraps at " · " | wraps again; nothing dropped |
| Time label, now pill, gutter word | one line, `.fixedSize()` | the gutter is a scaled metric tied to the caption style and grows with it (56 pt at the default size for "11:30 PM" at about 52 pt; 84 pt at xxxLarge for about 78 pt) |
| Navigation title | `Tomorrow` / `Yesterday` / `Wed Dec 30` / `Dec 30`, picked by measured width | `Dec 30` fits a 320 pt phone beside three buttons |
| Review card title | whole on 2 lines | the short form; with none, it wraps |
| Review card quote | whole on up to 2 lines | `From Sarah` |
| Weather lines, plan and learned titles | wrap | wrap |
| All-day chip | full, short | a two-line tag |
| Fold rows, offline row | wrap | wrap |
| Deck card texts | wrap | the card's content scrolls inside the card |
| Week strip weekday | `MON` | `M` |

**Dark Mode** (compare `24-today-dark.png`): the selected day is a 34 pt white disc with a black number (a 51 x 60 white slab today); washes are 26 %, so the all-day chip and event cards hold their hue instead of turning muddy brown; what is behind you is primary text beside a quiet capsule instead of 45 % opacity; the now pill, dot and rule, late rings and "Overdue" are all #FF6961 with the pill's time in black; "You promised" is #40C8E0; the count keeps black on orange; nothing is painted behind the bar, so the black wash over the last row is gone.

**Largest text sizes** (from `.accessibility1`): the time gutter is dropped and each row restacks; nothing shrinks.

```
│  Today                           ( ◔ )  ( ▦ )  │
│   S     M     T     W     T     F     S        │
│   20    21    22    23    24    25   (26)      │
│ ╭────────────────────────────────────────────╮ │
│ │ (S)  Call the plumber                      │ │
│ │      about the sink         (2)  ›         │ │
│ │      From Sarah                            │ │
│ ╰────────────────────────────────────────────╯ │
│ (2:46 PM)━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │
│  │   Due now                                   │
│  ◯   Return library                            │
│  │   books                                     │
│  │   Overdue ·                                 │
│  │   Yesterday ·                               │
│  │   Household                                 │
│  █ ╭─────────────────────────────────────────╮ │
│  █ │ 4:00 – 5:00 PM                          │ │
│  █ │ Piano lesson                            │ │
│  █ │ Ms. Lee's                               │ │
│  │ ╰─────────────────────────────────────────╯ │
```

- Spine at x = 34, text from x = 62. The time moves above the title as its own line (`4:00 – 5:00 PM`, `.footnote.weight(.semibold)`, primary); the now pill reads `2:46 PM` and starts the rule; gutter words become a small line above their first row.
- Week strip: weekdays fall to one letter where three do not fit; numbers capped at `.accessibility1` and the disc scales with them; the full date is each cell's Large Content Viewer text.
- Ring, avatar and lead slot are `@ScaledMetric`, capped at 1.5x.
- Card buttons stack (`Move It` above `Keep`) when their labels no longer fit side by side.
- Between the default size and `.accessibility1` the gutter simply grows, so times get bigger with the titles. At xxxLarge on a 402 pt phone the title column is about 250 pt; meta and detail lines wrap rather than lose "Household" or "Riverside Park".

**Other settings.** Increase Contrast: the system darkens secondary; the spine uses `Color(.opaqueSeparator)`. Reduce Motion: the bar collapse cross-fades and a ticked row cross-fades. Reduce Transparency and the iOS 27 glass slider: the bar and toolbar buttons go opaque or clear on their own; nothing is added behind them and no content depends on glass.

### 3.11 Bottom bar and scrolling (iPhone)

The mechanics are shared with People and Lists and are made once, in `PhoneBar` and `underPhoneBar()` (`App/SecondBrainApp.swift`).

| Rule | Spec |
|---|---|
| Behind the bar | **nothing.** The gradient and the solid page-colour block (`SecondBrainApp.swift:303-314`) are deleted and nothing replaces them: no colour, no fade, no material. Today they cover 136 pt of every screen whether the bar is collapsed or not |
| System fade | `.scrollEdgeEffectHidden(true, for: .bottom)` on the tab pages, so the system adds none either. The top edge keeps its automatic effect, because the top has a title and buttons |
| If that modifier misbehaves | the room for the bar is given with `.contentMargins(.bottom, 68, for: .scrollContent)` instead of `safeAreaInset`, so there is no bar-like inset for the system to soften. There is **no** fallback that lets a fade back in: this bar has been rebuilt four times over exactly that (`f3793d0`, `78aaa3a`, `ce3ed2b`, `f23bbcb`) |
| Glass | the capsule and the + stay `.regular` glass (never `.clear`), which is the only legibility treatment |
| End padding | one number, **68 pt** above the bottom safe area: 56 (glass) + 2 (lift) + 10 (air). Today's own 110 pt spacer (`TimelineView.swift:193`) is deleted on iPhone. Scrolled to the end, "Submit expense report / Work" rests 10 pt above the glass |
| At rest | Today is longer than the screen, so there is always a row beneath the glass: in the first mock-up "5:00 PM Pay the water bill" lies under the bar and the top of Book club shows below it. That is the request, drawn as it will look |
| Collapsed | the same 68 pt, so nothing jumps. Only the Today circle and the + remain; the 250 pt between them, and everything below, is content |
| Taps | the gap between the two shapes passes touches to the rows. A row lying under the glass can be seen; the end padding guarantees it can always be scrolled clear |
| Collapse logic | unchanged: after 28 pt of downward scroll; back on 28 pt up, at the top, or on a tap. Tapping the Today icon when Today is at its root scrolls to the top and returns to today's date |
| Icons | each of the four has its accessibility label and, new, Large Content Viewer text ("Today", "People", "Lists", "Settings"), since they carry no visible words |
| Toast | 8 pt above the bar, on glass |
| If icons fight a busy row | the fix goes inside the glass (a low-opacity `.tint` on `.glassEffect`), never a backdrop |
| Release gate | four CI shots on each tab, mid-scroll, Light and Dark, bar expanded and collapsed. The release does not go out without them looked at |

### 3.12 Every string

| Where | iPhone / iPad | Windows |
|---|---|---|
| Title | Today · Tomorrow · Yesterday · Wed Dec 30 · Dec 30 | Today |
| Calendar menu | Pick a Date · Show on Today | (header date, ‹ › arrows) |
| Review card | Call the plumber about the sink · Sarah: “maybe get the plumber to look at the sink” · From Sarah · Gift idea for Sarah · Check a message | Needs a look · 2 · Add · Edit · Skip |
| Weather card | Move Mow the lawn to tomorrow? · Rain 70% Monday · Tomorrow dry, 61° · 1 of 3 · Move It · Keep | same sentence · 1 of 3 · Move it · Keep |
| Plan card | Plan Today · Wrap Up Today · 6 things left · Not Now | Plan today · Wrap up (header buttons, kept) |
| Learned card | 3 learned things to review · Hide for Now | (Review → Learned tab) |
| Gutter | All day · Anytime · Due now · 4:00 PM | All day · Anytime · Due now · 4:00 PM |
| Folds | Show Earlier · 5 More · Show Less | Show earlier · 5 more · Show less |
| Meta | Overdue · Yesterday · Household · You promised · Sarah · Earlier today · Sarah · Waiting on Sarah | same |
| Event | until 5:00 PM · Ms. Lee's · Also on Family · 70% rain at 11 PM | same |
| End of day | The rest of today is yours · Nothing planned | same |
| To-do sheet | Edit · Close · Due · List · Repeats · Focus on This · Break It Down · Where It Came From · Show Message · Notes · History · Delete · Mark Done · Not Done · Move | Done · Move · Edit · Delete (details pane, sentence case) |
| Move | Move · Later Today · This Evening · Tomorrow · Next Week · No Date · Pick a Date | same six in a flyout, sentence case |
| Event sheet | Today · 11:00 PM – 11:45 PM · All day · Also on Family · Show Message · Edit · Open Calendar · Close | Open in Maps · Show message |
| Toasts | Done · Undo · Moved to Tomorrow · Deleted · Next: Mon, Jan 4 | same |
| Decks | To Review · Plan Today · Wrap Up Today · Weekly Reset · What I Learned · 1 of 2 · Up Next · Skip · Add · Leave It · Today · Tomorrow · Done · Drop · Keep · Ignore · Schedule · Break It Down · Day & Time · Not Now · Next Week · No Date · Not sure this is a to-do | Skip · Add · Leave it · Today · Tomorrow · Done · Up next |
| Loading, error, offline | Can't reach your brain · Try Again · Offline · 5 min ago · Retry | Can't reach your brain · Try again · Offline |

Retired: "· 16 added", Add “…”?, Plan Your Day, Wrap Up (as a sheet title), Weekly reset, Coming up, Break it down, Day & time, Leave it, Due Yesterday, late, Was due Thu, Keep or ignore each one, Nothing else today. Enjoy the quiet., Nothing on today's timeline yet., Nothing on this day., Nice — one down, Two hours from now, Pick a Date & Time…, Edit…, and every deck hint sentence.

New words on the first screen: one (`Due now`). "All day" moves from inside the chip to the margin.

### 3.13 What is removed, merged or moved

| Thing today | What happens | Where it lives now |
|---|---|---|
| Date line "Saturday, December 26" | removed on iPhone (D1) | the strip, the title on other days, VoiceOver; iPad keeps it |
| "· 16 added" | removed | Settings → Activity |
| `calendar` button opening a filter | opens a two-item menu | `Show on Today` is its second item; still in Settings |
| Text button "Today" on another day | a glass `arrow.uturn.backward` circle | plus today's number in the strip and the Today tab icon |
| Black selected-day slab | a 34 pt disc | — |
| `Add “…”?` around the review title | removed | the title stands alone; Sarah's words stay under it, whole |
| Weather card's kicker and third line | one second line | `Rain 70% Monday · Tomorrow dry, 61°` |
| Second and later weather suggestions | wait behind the first, `1 of 3` | appear as each is answered |
| Plan Your Day / Wrap Up Today card | kept, renamed `Plan Today`, 44 pt ✕ | — |
| Learned card's second line | removed; the ✕ stays | — |
| All-day chip scroller and "All day · " prefix | a row of the timeline; the gutter says it once | chips wrap; tap opens the event sheet |
| Ended events as faded full blocks; ticked to-dos as full rows (D2) | one-line rows | range and place in the event sheet |
| Unlimited stack of due rows (D3) | older ones behind `5 More` | one tap |
| Whole meta line in red or teal | only "Overdue" and "You promised" are coloured | — |
| Start time repeated in the event detail | `until 5:00 PM · Ms. Lee's` | full range in the sheet and in VoiceOver |
| 45 % opacity on past events | primary text, opaque quiet capsule | — |
| Orange weather heads-up text | primary text, secondary glyph | — |
| Calendar-coloured sparkle; sparkle on everything Second Brain holds | accent; only on things that came from a message | — |
| 18 pt avatar as a tap target | not tappable | a person row in the sheet |
| The actions list (`31`) | the shared to-do sheet with a pinned Mark Done / Move bar | Focus and Break It Down are rows in it |
| "Nice — one down" | `Done` with Undo | — |
| Delete with no way back | `Deleted` with Undo | — |
| Three different Move rules | the brain's | landing time on each row |
| Deck hints; "Confidence 0.55 < 0.75"; blue capsule on the suggested time; red Skip, blue Tomorrow | removed; `Not sure this is a to-do`; plain text; neutral left, green right | — |
| Weekly Reset's four round buttons | the shared deck | `Drop` / `Keep`, `Schedule`, `Done` |
| The offline strip under the navigation bar | a row in the scroll content | — |
| The lone spinner when changing day | header and strip stay; placeholder rows | — |
| The gradient and block behind the bar; the 110 pt spacer | deleted | 68 pt of clear room |
| iPad "ANYTIME TODAY" card; Windows "Anytime today" card | removed | those to-dos are the due-now rows on the timeline, one rule on every client |

Nothing a person can do today is lost. Two things take one more tap: the calendar filter, and Focus on This / Break It Down (now inside the to-do sheet, under the details). Five are added: Mark Done in the sheet, Undo, event details, jump to a date (D4), swipe on the rail (iOS 27).

### 3.14 Agreed with Lists and People

One row and one sheet serve all three tabs, so these are settled once. `final-lists.md` is already written and is followed where it had chosen; the two places it has to take something from here are marked.

| Thing | One value | Note |
|---|---|---|
| To-do row | the shared `BrainRow`: 24 pt ring in a 44 pt target, title whole on up to 3 lines then the short form, meta wraps and never drops a part | as Lists 3.1. Today never uses the tiny form; Lists' "then the tiny form" should go |
| Tapping a to-do | the details sheet (3.6) | Lists and People already open it; **they take the pinned Mark Done / Move bar and the ✕ in place of "Done"** |
| Swipe | right **Done**; left **Later**, **Delete** | the modifier already in `Design/ItemActions.swift:44-56`; the critique's vote for "Move" as the swipe word is not taken because Lists and People had settled on the existing word. The sheet it opens is titled `Move` |
| Move | one list of six rows, values from the brain's presets (`quick.py:34-54`) | Lists' drawing (11:41 AM, 6:00 PM, 7:00 AM) is illustrative; **the rule here is the one to draw** |
| "Done · Undo" toast | only where the row leaves its place (Today, People, search) | as Lists |
| Red | `Tone.red` #D70015 / #FF6961 for late and now | — |
| Teal | `Tone.teal` #006F80 / #40C8E0 for text and rings | #008299 fails on the grey page (about 4.0 : 1) |
| Rings in a list's colour | through `Tone.stroke` (3 : 1) | as Lists |
| Wash | `Tone.wash` 15 % / 26 % | People's 12 % / 15 % changes |
| Sparkle | only on things that came from a message | Lists' rule, adopted here |
| "…" | none in content; the iPad menu bar keeps the platform's | as Lists; this closes the recommended spec's D6 |
| Bar | 68 pt, nothing behind the glass | identical |
| Event sheet | 3.7 | People's "Coming Up" rows open it |

---

## 4. Final spec — iPad, Windows, Widgets

### 4.1 iPad (regular width; 1210 x 834 pt landscape, 834 x 1210 portrait)

What `60`–`62` show today: the review card reads `Add “Call the plumber a…`, the sidebar reads "Things to reme…", opening the inspector throws the review and weather cards from the right column to above the timeline and pushes the tapped row down, the inspector is grey groups on a grey panel, and portrait has no "Today" heading.

**Rule: the timeline column never moves and never changes width when you tap something.**

```
┌───────────┬──────────────────────────────────────────────────────────────┐
│ Second    │  Today                                         ( ◔ ) ( ▦ )  │
│ Brain     │  Saturday, December 26                                       │
│ ▣ Today   │   SUN   MON   TUE   WED   THU   FRI   SAT  ╭───────────────╮ │
│   People  │   20    21    22    23    24    25   (26)  │(S) Call the   │ │
│   Lists   │                                            │    plumber    │ │
│   Review 2│  All day   (● Emma's picture day)          │    about the  │ │
│   Settings│ 11:32 AM ▮  Coffee with Jen                │    sink (2) › │ │
│           │  (2:46)━━●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  │    (her words)│ │
│ SAVED     │  Due now ◯  Return library books           ╰───────────────╯ │
│ LISTS     │          │  Overdue · Yesterday · Household╭───────────────╮ │
│ Things to │          ◯  Send Sarah the photos ✦        │[☂] Move Mow   │ │
│  remember │          │  (S) You promised · Sarah       │    the lawn to│ │
│ Places to │          ◯  Pack a bag for the kids ✦      │    tomorrow?  │ │
│  try      │          │  (S) Earlier today · Sarah      │ (Move It)(Keep)│ │
│           │          ◯  Call back Dr. Lee's office ✦   ╰───────────────╯ │
│ PEOPLE    │          │  (DL) Earlier today · Dr. Lee's  This Week        │
│ (S) Sarah │  4:00 PM █ ╭───────────────────────────╮   ╭───────────────╮ │
│ Ask   ⌘K  │          █ │ Piano lesson              │   │Sat Sun Mon Tue│ │
│ (+Capture)│          █ │ until 5:00 PM · Ms. Lee's │   │58° 61° 54° 63°│ │
└───────────┴──────────────────────────────────────────────────────────────┘
```

| Part | Spec |
|---|---|
| Two columns (content at least 760 pt wide) | margins 24, gap 24. Side column **340 pt**. Timeline column takes the rest, up to **600 pt**, leading-aligned; the pair is never centred. Landscape with the 280 pt sidebar: timeline x 304–822 (518 pt), side column x 846–1186. Portrait: timeline x 24–446 (422 pt), side column x 470–810. Event cards stop at the column edge instead of running across the page |
| Timeline column | the iPhone timeline on the same guides, offset by the column's left edge: time edge +50, the line +64, block edge +82, title edge +92. The week strip is the width of this column |
| Side column | the same cards with the same anatomy and the same one-per-kind queue, then "This Week". The review title has 214 pt here and wraps to two lines; nothing is cut. Header `This Week` in `.title3.weight(.semibold)` (uppercase footnote today). Weather cells use the palette glyphs so clouds show on white, and the rain percentage is primary text on the orange wash |
| "ANYTIME TODAY" card | removed. Those to-dos are the due-now rows on the timeline, as on iPhone; on other days they sit under `Anytime` |
| Inspector | opens in the side column's place at a fixed width: `inspectorColumnWidth(min: 388, ideal: 388, max: 388)` = 24 + 340 + 24 (today 340–460 and resizable, `TimelineView.swift:90`). The timeline column keeps its position and its width |
| While the inspector is open | the cards are not shown. So that a waiting review is never invisible (in portrait there is no sidebar, and the Settings badge is 0 on iPad, `SecondBrainApp.swift:179-191`), a third glass toolbar button appears for as long as the cards are hidden: SF `tray` with the orange count, label "To Review, 2", opening Review. The cards return on Close |
| Inspector look | panel `Color(.systemGroupedBackground)`, groups `Color(.secondarySystemGroupedBackground)`, the same pair as the page, so it stops looking disabled. Its content is the to-do sheet's (3.6): kicker in sentence form (`Reminder`, `Promise`, `Waiting On`, `Event`), `.footnote.weight(.semibold)`, secondary; the shared ring at 28 pt and the title in `.title2.weight(.bold)`, wrapping; Close is `xmark` in a 44 pt glass circle (label "Close" kept for the UI test). The pinned bar stays: `Mark Done` · `Move` (a menu with the six choices of 3.6) |
| Tapping an event or an all-day chip | opens the inspector with the event sheet's rows. Today it does nothing on iPad either |
| Tapping the learned card | opens the Learned panel in the side column's place, as now; that is the card opening itself, and it returns if the panel is closed unfinished |
| Selected row | `Tone.wash` of the accent behind the row from the block edge to the column's right edge, radius 14 |
| Title and date | iPad has the width, so it keeps the date. Landscape: `Saturday, December 26` in `.subheadline` secondary as the first line of the timeline column (where it is now, without "· 16 added"). Portrait, where the top tab bar takes the navigation bar's place: the page draws its own header first, `Today` in `.largeTitle.weight(.bold)` leading with the date trailing on the same baseline |
| Below 760 pt (Split View, Slide Over, a resized window) | the iPhone layout: cards above the timeline |
| Bottom | no custom bar. Portrait: a 96 pt end spacer clears the floating + (56 + 24 + 16). Landscape: 24 pt. The 110 pt spacer goes |
| Menu bar and keys (`BrainCommands`, `App/IPadShell.swift`) | everything existing stays (⌘[ ⌘] ⌘T, ⌘⇧P, ⌘⇧W, the Item menu; "Wrap Up" becomes `Wrap Up Today`). Added only if D4 is yes: **Go → Pick a Date…** (⌘D). The Item menu's Later Today, Tomorrow and the rest use the brain's presets, like the sheet. ⌘↩ and ⌘E act on a selected event where they apply |
| Pointer | rows and blocks show the wash on hover; a week cell shows the full date |
| Sidebar | "Things to remember" wraps onto two lines (the shell's rule from Lists) |

### 4.2 Windows (Slint; window 1280 x 800 px)

No screenshot was available; this follows `windows/ui/app.slint`, `parts.slint`, `theme.slint` and `windows/src/present.rs`. Windows keeps its own layout and Fluent's idiom (sentence case, 14 / 12 px type, 8 px cards, 4–6 px controls): header with three buttons, week strip with arrows, weather tip, timeline card on the left, a 340 px column on the right.

```
┌────────────────────────────────────────────────────────────────────────────┐
│ Today                                   [✦ Plan today] [✓ Wrap up] [+ New] │
│ Saturday, December 26 · 58° rain                                           │
│ ‹  Sun 20   Mon 21 ☂  Tue 22   Wed 23   Thu 24   Fri 25 ·  (Sat 26) ·  ›   │
│ ┌────────────────────────────────────────────────────────────────────────┐ │
│ │ ☂ Move "Mow the lawn" to tomorrow?            [Move it] [Keep]  1 of 3 │ │
│ │   Rain 70% Monday · Tomorrow dry, 61°                                  │ │
│ └────────────────────────────────────────────────────────────────────────┘ │
│ ┌───────────────────────────────────────────┐ ┌──────────────────────────┐ │
│ │  All day   ● Emma's picture day           │ │ Needs a look · 2         │ │
│ │ 11:32 AM ▪ Coffee with Jen                │ │ (S) Call the plumber     │ │
│ │  2:46 PM ●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ │ │     about the sink       │ │
│ │  Due now ○ Return library books           │ │     Sarah: “maybe get the│ │
│ │            Overdue · Yesterday · Household│ │     plumber to look at   │ │
│ │          ○ Send Sarah the photos ✦        │ │     the sink”            │ │
│ │            You promised · Sarah           │ │     [Add] [Edit] [Skip]  │ │
│ │          ○ Pack a bag for the kids ✦      │ └──────────────────────────┘ │
│ │            Earlier today · Sarah          │ ┌──────────────────────────┐ │
│ │          ○ Call back Dr. Lee's office ✦   │ │ Add a to-do              │ │
│ │            Earlier today · Dr. Lee's      │ └──────────────────────────┘ │
│ │            office                         │                              │
│ │  4:00 PM ▌ Piano lesson                   │                              │
│ │          ▌ until 5:00 PM · Ms. Lee's      │                              │
│ └───────────────────────────────────────────┘                              │
└────────────────────────────────────────────────────────────────────────────┘
```

| Part | Change | Where |
|---|---|---|
| No cut-off text | titles and sub lines `wrap: word-wrap` **with no line limit**; rows already grow (`min-height: 50px` in a layout, `parts.slint:194`). Every `overflow: elide` on Today goes. `fit_title` picks by character count against a fixed number and Slint gives Rust no line count (`present.rs:170-178`), so it is not used for rows; it stays for the tray and toasts | `parts.slint:259, 273, 280`; `app.slint` tip text |
| All-day chips | Slint has no flow layout and the chips are one `HorizontalLayout` (`app.slint:1064-1068`). They become **one chip per line** in a `VerticalLayout`, each wrapping, beside a single `All day` in the time column; the "All day · " prefix goes | `app.slint`; `present::today` |
| Event colour | `Entry` gains `color`; the 3 px bar and the block wash use the calendar's colour (every event is green today) | `parts.slint`; `present.rs` |
| To-dos on the timeline | an 18 px round ring on the row, tickable in place (the timeline cannot tick today). Red when late, teal for a promise, else the list's colour. The `routine` row kind (`present.rs:111`) keeps its own kind and gets the same ring in `Theme.sub` | `TimelineRow` |
| Status words | the sub line is a `HorizontalLayout`: the coloured word (`Overdue`, `You promised`) as its own fixed `Text`, the rest in a second `Text` that wraps beside it. `category` is never read today | `present.rs:56-87`; `parts.slint` |
| "Due now" | the now row comes first, then every row the brain marks `carried`, timed or not, with `Due now` in the time column on the first one. Today carried timed rows sit **above** the now row (`present.rs:100-105`) and untimed ones are in the "Anytime today" card (`is_anytime`, `:89-91`); both move, and the card goes. On other days untimed to-dos are the last rows under `Anytime`. `5 more` past the same thresholds as iPhone, if D3 is yes | `present::today`, `is_anytime`; `app.slint` right column |
| "Add a to-do" | the field lived inside the Anytime card. It stays, as its own small card in the right column | `app.slint` right column |
| Behind you | 28 px one-line rows: time, a 6 px mark in the calendar colour, title in `Theme.text`; an event in progress keeps its full row; `Show earlier` from six | new row kind |
| Weather tip | wraps to two lines instead of one elided line; the same two texts as the phone, `Rain 70% Monday · Tomorrow dry, 61°`; `Move it` / `Keep`; `1 of 3` when more wait (only the first is reachable today) | `app.slint` tip; `present::weather_tip` |
| Event sub line | `until 5:00 PM · Ms. Lee's` (was `1 hr · Ms. Lee's`); the weather line becomes a second line instead of replacing the place | `present.rs` `entry_sub` |
| Week strip | selected = accent fill (Windows idiom, kept); today's number in `Theme.red` when another day is selected (an accent border today); add the count dot; rain glyph kept | `DayCell`, `app.slint:259-283` |
| Colour | `Theme.red` gets a dark value (#FF6961; #C42B1C on #202020 is about 2.9 : 1); `Theme.teal` stays (#0E8C96 / #4CC2C4) | `theme.slint:25-26` |
| Review reason | from the brain's `reasons_text`; the local `review_why` (`present.rs:338`) is deleted with its tests | `present.rs` |
| Clicking a to-do | the details pane, with `Done` and `Move` (a flyout with the six choices of 3.6, from the brain's presets). "Snooze 1 hr" goes | `app.rs` |
| Clicking an event | the details pane already opens; add the calendar's name, "Also on", and `Open in Maps` (browser) for real places | `app.rs` |
| Empty and error text | `The rest of today is yours` / `Nothing planned` / `Can't reach your brain` (three different strings today) | `present.rs` |
| Tray flyout | `LATER TODAY` / `ANYTIME` become `Later today` / `Due now`; its note reads `The rest of today is yours`; rows wrap | flyout in `app.slint` |
| Tests | `present.rs` asserts Today's row order, the now-row position and `weather_tip` (`:1137-1192`) and `review_why` (`:1057-1074`); they change with this, reading the shared `timeline.json` | `present.rs` |

Still missing on Windows after this: Focus and Weekly Reset (already under Gaps in `docs/PARITY.md`), swipe (no such idiom), Undo on a tick (a `Not done` click on the row is the undo), and Pick a Date if D4 is yes (the ‹ › arrows stay the way to move; one new Gaps row).

### 4.3 Widgets

No widget family changes shape. These five changes keep the widgets in step; the first is your bug.

1. **"The rest of tod…"** (`TodayWidget.swift:496-501`). The empty branch of `NextCard` trusts `lineLimit(2)` and has no shorter form; in the small Today widget (about 126 x 126 pt of content) the card gets one line and cuts it. It becomes a ladder of four whole views picked with `ViewThatFits(in: .vertical)`, each `.fixedSize(horizontal: false, vertical: true)` so it is measured whole. This works here because `NextCard` sits in a height-bounded stack (`:629-637`), the same reason the non-empty branch's ladder works (`:485-493`).

   | Rung | What shows | Where it is expected to land |
   |---|---|---|
   | 1 | green `NOTHING ELSE` caption over `The rest of today is yours` on two lines (today's look) | Today medium and extra large; Up Next small and medium |
   | 2 | `The rest of today is yours` on two lines, no caption | Today small |
   | 3 | `Today is yours` on one line | Today small at a larger text size; Up Next on the Lock Screen |
   | 4 | `All clear` (9 characters, about 80 pt) | any family at any text size |

   No rung has a line limit, so no rung can end in "…". Which rung each family lands on has to be confirmed with a widget snapshot at the smallest phone and one larger text size; there is no widget screenshot in CI, and adding one belongs in this batch. The Today widget's own Lock Screen rectangle does not use this card: it already prints `All clear` (`:613-626`) and keeps it.
2. **One sentence for "nothing left"**: `Nothing else scheduled today` (extra large, `:718`, `:764`) becomes `Nothing scheduled`; Siri's "Nothing else today. Enjoy it." becomes "The rest of today is yours."; `All clear` stays for the To-Dos widget.
3. **Same words and colours as the app**: schedule rows already say `until 5:00 PM · Riverside Park`, and the app now matches them. A late to-do keeps its red ring, in `Tone.red`; a promise's is `Tone.teal`; no line is coloured. The `1 overdue` chip stays.
4. **Weather glyph**: the palette of 3.1 instead of `.multicolor` on the white widget (`:300`, `:686`, `:1188`).
5. **Every remaining one-line text gets a ladder whose last form fits, or wraps** (the table in `audit-design-system.md` 5.3). `FitLine`'s last candidate still truncates (`:970`), so each ladder is given a last form short enough for its column, and where none exists the text takes two lines: the schedule subtitle (`in 42 min · until 4:15 PM · Riverside Park` → without the place → `in 42 min`), the weather line (`70% rain at 11 PM` → `70% rain`), extra-large all-day chips and Week titles (`titleForms`, then two lines), section titles with two-digit counts, the offline message (`Can't reach your brain` → `Offline`) and the setup message (`Paste your code in Edit Widget` → `Paste your code`).

Sizes covered: iPhone small, medium, large, the iOS 27 tall size, iPad extra large, Lock Screen rectangular, inline and circular. Controls are unaffected. `docs/PARITY.md`'s "Short titles … every row on every size" becomes true only after item 5.

### 4.4 Every client, one line each

| Change | iPhone | iPad | Widgets | Windows |
|---|---|---|---|---|
| Nothing cut off | wrap; short form past 3 lines | same; sidebar wraps | ladders with a fitting last form | wrap, no limit |
| Date line | removed (D1) | kept, without "16 added" | — | kept |
| Selected day | 34 pt neutral disc | same | — | accent fill (kept) |
| Cards | one per kind, three at most | same, in the side column | review chip (kept) | tip with `1 of 3`; "Needs a look" |
| Behind you, one line (D2) | yes | yes | — (widgets show what is next) | 28 px rows |
| In progress stays full | yes | yes | "NOW · until 5:00 PM" (exists) | yes |
| AM/PM, `until 5:00 PM · place` | yes | yes | already | already AM/PM; the `until` wording is new |
| "Due now" in the margin, fold (D3) | yes | yes; Anytime card removed | "+N more" (exists) | yes; Anytime card removed |
| One red, one teal, status word only | yes | yes | ring colours | `Theme.red` dark value, split sub line |
| Event details on tap | sheet | inspector | — | details pane (more rows) |
| To-do sheet with Mark Done / Move | sheet | inspector, pinned bar | tick in place (exists) | details pane, Move flyout |
| Done / Delete / Move with Undo | toast | toast | — | click again |
| Pick a Date (D4) | menu → sheet | + ⌘D | Week widget opens a day (exists) | deferred, Gaps row |
| Bar: nothing behind it, 68 pt | yes | — (system) | — | — |
| One deck design | yes | yes (Review page) | — | dialogs keep their look; strings and reason line change |
| "The rest of today is yours" | end-of-day line | same | ladder | timeline and tray |

---

## 5. Option B

Omitted. The one alternative that survived the proposals was Tighten's "tray": the review and weather cards merged into one card with two rows, 60 pt shorter. It does not survive as a real fork now. You named those two cards as part of what you love; the tray removes the orange outline and the weather sentence, and its weather row needs two different shapes depending on the title's length. And the 60 pt is no longer needed for the goal it served: with the date line gone and what is behind you at one line each, the now line and every due row are already on the first screen of every phone, and the next event is on a 6.3-inch one. The choices that are still open are smaller than a second design and are in section 9.

---

## 6. Critique log

Every finding in `critique-today.md`, in its order. "Checked" names what was read in the repo before deciding. 38 accepted, 3 accepted in part (8, 28, 33), none rejected outright.

### Blockers

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 1 | An event in progress would be drawn as a grey one-line row | **Accepted** | Checked `TimelineView.swift:243` and `timeline.py:118, 159`: an event that has started sits before the now line with `past == false`. One-line rows are now only for `past == true` events and `done == true` to-dos; an event in progress keeps its full block above the now line (3.2 "Happening now", with a drawing; Windows 4.2; a mock-up frame in 7.2) |
| 2 | The weather line said Monday is both rainy and dry | **Accepted** | Checked `timeline_weather.json` and `WeatherViews.swift:43-50`. The line is `Rain 70% Monday · Tomorrow dry, 61°`, with the day word kept, on iPhone, iPad and Windows |
| 3 | The to-do sheet did not fit "actions at medium, details at large" | **Accepted** | The sheet is redrawn as the shared details sheet with a pinned `Mark Done` / `Move` bar; `Move` pushes the six choices inside the sheet (the critique's option a). The arithmetic at the 437 pt detent is in 3.6, and both the own-item and the Apple-reminder sheet are in the mock-up brief at real height |

### Feasibility

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 4 | `FitTitle` / `FitPhrase` do not exist and `ViewThatFits(in: .vertical)` does not work in a scroll view | **Accepted** | Checked `TodayWidget.swift:957-979, 485-493, 636`. 3.1 says `FitTitle` is new code, a custom `Layout`, costed M in section 8. `FitPhrase` is used only in the widget, where the container is bounded |
| 5 | The ladder swapped long titles for 21- and 12-character rewrites | **Accepted** | Rows, cards and sheets wrap; three lines before any short form; the tiny form is never used in the app (3.1, 3.10) |
| 6 | What happens to a ticked to-do was "not confirmed" and not designed | **Accepted** | Checked `AppModel.swift:240-247`, `timeline.py:82-85, 120-131, 171`. 3.3 specifies the lifecycle: strike in place while the Undo toast is up, reloads held, then one move above the now line; Apple reminders follow once the brain records the tick (shared with Lists). The header that popped in and out is gone: "Due now" is a margin word on the first row |
| 7 | "Plan Today" hung on "Due Now · 4" promised a different set, and changed when the prompt appears | **Accepted** | Checked `timeline.py:358-395` and `TimelineView.swift:277-285`. Plan / Wrap Up stays a card with today's hours and a 44 pt ✕; the group button is removed; the recommended spec's D5 is closed |
| 8 | Move rows' landing times were not what the code does | **Accepted in part** | The times are now computed by real code, but not by the function the critique names. Checked: there are three rules (`TimelineView.swift:991-1028`, `AppModel.swift:343-363`, `quick.py:34-54`) and they disagree; "Tomorrow at 2:46 PM" is an accident of the first. One rule, the brain's, is kept for every client and the drawing uses its values at 2:46 PM (3.6) |
| 9 | The fallback for the bottom edge effect would bring the haze back | **Accepted** | No "omit" fallback; `.contentMargins(.bottom, 68, for: .scrollContent)` if the modifier misbehaves; the four shots per tab are a release gate (3.11) |
| 10 | Deck cards: "maximum 380 pt" and "the card grows" cannot both hold | **Accepted** | Checked `SwipeDeck.swift:66-68, 121-124`. Height = the top card's content, capped by the sheet; taller content scrolls inside the card; only the top card is measured (3.8) |
| 11 | Swipe on the rail is iOS 27 only | **Accepted** | Touch-and-hold is the documented equal on both versions; the swipe is an iOS 27 extra (3.2) |
| 12 | `Open in Maps` and `Open in Calendar` assumed too much | **Accepted** | Checked `timeline.json` ("FaceTime"). Maps only for real places; the last row is `Open Calendar` (3.7) |
| 13 | "Cloud secondary, rain cyan" fits one symbol | **Accepted** | A pair per symbol, in one table (3.1) |
| 14 | Prefetching the week triples the requests | **Accepted** | The extra prefetch is dropped; today's two-week prefetch stays (3.10 Loading) |

### Fit and overflow

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 15 | "Piano lesson is readable before scrolling" was true on one phone | **Accepted** | The claim is restated per phone size (3.2), and the brief adds 390 x 844 and 375 x 667 frames (7.2) |
| 16 | Ladders dropped the place, list and person where wrapping would keep them | **Accepted** | Meta and detail lines wrap and never drop a part; drop-first ladders are kept only for fixed-height places (3.1) |
| 17 | The title on another day would be cut by the system | **Accepted** | Checked `BrainDate.swift:82`. Titles are `Tomorrow`, `Yesterday`, `Wed Dec 30` or `Dec 30`, picked by measured width, never with the year; the worded "Today" button becomes a glass circle; "another day, next year" is a CI shot (3.2a, section 8) |
| 18 | The gutter must scale with caption, not body | **Accepted** | `@ScaledMetric(relativeTo: .caption)` (3.1) |
| 19 | Week strip at the edges | **Accepted** | The disc is a scaled metric; weekdays fall to one letter by fit (3.2b) |
| 20 | Fixed heights in the budget were best cases | **Accepted** | Ranges are given (3.2), and one frame draws both cards wrapped at the largest standard size (7.2) |
| 21 | "Three left edges" is five | **Accepted** | Worded as three guides plus two stated positions (3.1) |

### Regressions

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 22 | Sarah's words left the review card | **Accepted, by keeping them** | The quote stays, whole, on up to two lines; `From Sarah` only when it would need a third. The card is 82 pt in the demo. Not made a decision because nothing you have is taken away |
| 23 | The learned card's ✕ became a long-press | **Accepted** | The ✕ stays, 44 pt hit area (3.2c) |
| 24 | Folds hid real rows to save little, and their state was undefined | **Accepted** | Checked `timeline.py:210-229`. The fold hides only `faded` rows, plus everything after the eighth when more than ten remain, and only when it hides three or more; "Show Earlier" from six; an opened fold stays open until midnight (3.2d). Still your call (D3) |
| 25 | Two VoiceOver actions were dropped | **Accepted** | Both kept, with Mark done and Move to tomorrow added (3.2 to-do row) |
| 26 | Smaller things left unsaid | **Accepted** | Calendar name when there is no place (3.2); `Check a message` kept (3.2c); the other-day drawing puts `Anytime` last, matching the brain (3.5); Windows "Add a to-do" is its own card (4.2); the Learned deck is the fifth deck (3.8); the UI tests that tap `staticTexts[title]` move to `row-<title>` (section 8) |

### Taste

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 27 | The red disc was a second red focal point | **Accepted** | The selected day is a neutral disc on every day; today's number is red only when another day is selected (3.2b) |
| 28 | The three specs still disagreed | **Accepted in part** | All five points are settled in 3.14. Four go the critique's way (one sheet, landing times, one teal, "…" answered once). The swipe word stays `Later`, not "Move", because `final-lists.md` had already settled on the modifier that exists (`ItemActions.swift:44-56`); what matters is that all three tabs say the same word |
| 29 | New features were let in under the test that kept others out | **Accepted** | The `⋯` menu is gone; the calendar button keeps its place and glyph. Pick a Date is presented as an addition you can decline (D4). Plan Today gains no new entry point. The event sheet stays as the one new sheet, and is named as new |
| 30 | A bare grey "3" on the weather card | **Accepted** | `1 of 3` on every client |
| 31 | Seven new labels on the timeline | **Accepted** | The group header, its count and its button are gone. On the first screen there is one new word, `Due now`; fold rows appear only on long days |

### Accessibility

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 32 | White on `Color.red` fails for small text | **Accepted** | The disc is neutral; one text-safe red for the pill, dot, rule, rings and "Overdue", with white on it in Light (5.4 : 1) and black on it in Dark (7.4 : 1) (3.1) |
| 33 | The contrast work stopped at two words | **Accepted in part** | Taken: text on a wash is primary; behind-you titles are primary; times ahead of now are primary. Not taken: replacing every `.secondary`. Meta lines and card second lines stay the system's secondary label, as in Lists, People and Apple's lists, and 3.1 says so openly, with the numbers |
| 34 | 44 pt targets by overlap | **Accepted** | One-line rows and fold rows are 44 pt tall; the group button no longer exists (3.1 Touch) |
| 35 | Remaining gaps | **Accepted** | Fold rows have full VoiceOver labels; bar icons get Large Content Viewer text (3.11); a ticked row cross-fades under Reduce Motion (3.3); the promise ring uses the text teal |

### Parity

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 36 | Windows "two lines, then `fit_title`" was not buildable | **Accepted** | Checked `present.rs:170-178`, `parts.slint:194`. Titles and sub lines wrap without limit; `fit_title` stays for the tray and toasts (4.2) |
| 37 | Windows all-day chips cannot flow | **Accepted** | Checked `app.slint:1064-1068`. One chip per line (4.2) |
| 38 | Windows, smaller points | **Accepted** | Checked `present.rs:89-111`. The status word is its own fixed `Text`; the reorder is stated in full (carried timed rows move below the now row, untimed ones leave the card); `routine` keeps its kind (4.2) |
| 39 | iPad details | **Accepted** | Checked `SecondBrainApp.swift:179-191`, `TimelineView.swift:90`. A `tray` toolbar button with the count while the cards are hidden; the learned card's behaviour stated; the inspector's width fixed at 388 (4.1) |
| 40 | Widgets | **Accepted** | Rung 3 names Up Next's Lock Screen view; the Today widget's own keeps `All clear`; every ladder gets a last form that fits, or wraps (4.3) |

### Clutter

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 41 | Tighter and better aligned, not calmer by count | **Accepted** | Both cheap fixes are taken (no group button, neutral selected day) and the claim is worded as it is. Recount below |

Recount of the first screen (402 x 874, Light, demo data), like for like with the critique's table:

| Measure | Now | Final |
|---|---|---|
| Hues | 5: blue, red, orange, teal, cyan | 5: the same |
| Characters of coloured text under the now line | about 105 | 19 ("Overdue", "You promised") |
| Solid red areas | now pill, dot, rule, gear badge | the same; no disc |
| Point sizes | 6 | 6 |
| Container shapes | 15, plus the fade | about the same (the slab becomes a disc; the fade goes; the small rail capsule arrives) |
| Blocks of content | 11 | 11 (the date line goes, the next event arrives) |
| Strings | about 26 | about 26 |
| Guides for text | 7 | 3, plus 2 stated positions |
| Cut-off strings | 2 | 0 |
| Painted over content | 136 pt | 0 |
| Of the day visible before scrolling | one past event, three due rows, a fourth under the fade | the past event, four due rows, the next event |

The honest claim: nothing cut, nothing painted over, one grid, far less red text, the now line 73 pt higher and the last 40 pt of the screen no longer washed out. It is the same amount of interface, better used; it is not emptier.

Kept untouched because the critique called them right: Polish as the base and the same order of elements; nothing behind the bar and one 68 pt inset; the widget ladder; the review title without `Add “…”?`; AM/PM in the gutter and `until 5:00 PM · place`; capsule and card at one height; one coloured status word; one card per kind; the event sheet from fields already on the entry; Undo on Done and Delete; the iPad column that does not move; one deck with plain words.

---

## 7. Mockup brief

For a designer drawing static mock-ups without reading anything above. Six boards. Draw exactly what is listed, top to bottom; if something is not listed, it is not on the screen.

### 7.0 Shared kit (applies to every board)

**Type.** SF Pro, at these sizes: 34 bold (page title), 20 semibold (sheet titles, deck titles), 17 regular / semibold (row and event titles, body), 15 regular / semibold (meta lines, card titles, card buttons), 13 regular / medium (card second lines, chips), 12 medium / bold (times, the now pill, counts), 11 semibold (weekday letters, the sparkle). Digits in times and counts are monospaced (tabular). No rounded typeface anywhere.

**Colours** (role first; hex is a suggestion — use the system swatch of the same name from the iOS 26/27 UI kit if you have one)

| Role | Light | Dark |
|---|---|---|
| Page | #F2F2F7 | #000000 |
| Card, sheet group | #FFFFFF | #1C1C1E |
| Primary text | #000000 | #FFFFFF |
| Secondary text | #85858B on the page, #8A8A8E on a card | #8D8D93 on the page, #98989E on a card |
| Chevron (tertiary) | #C5C5C7 | #5A5A5E |
| The line (spine) | #C6C6C8 | #38383A |
| Accent blue (buttons, glyphs, sparkle, fold rows) | #007AFF | #0A84FF |
| Red: now and late (`Tone.red`) | #D70015 | #FF6961 |
| Text on the now pill | #FFFFFF | #000000 |
| Teal: promise (`Tone.teal`) | #006F80 | #40C8E0 |
| Orange: review outline at 80 %, count capsule | #FF9500 | #FF9F0A |
| Text on the orange count | #000000 | #000000 |
| Orange calendar (Emma's picture day, Piano lesson, Soccer practice) | fill #FF9500, wash #F4E4D2 | fill #FF9F0A, wash #422903 |
| Blue calendar (Coffee with Jen, Book club) | fill #007AFF, wash #CEE0F8 | fill #0A84FF, wash #032242 |
| Quiet capsule of an ended blue event | #85BCFB | #053B73 |
| Rain in the weather glyph | #32ADE6 | #64D2FF |
| Grey button fill (`Keep`, deck left button) | #E9E9EB, label #000000 | #3A3A3C, label #FFFFFF |
| Green (deck right button, Done swipe) | #34C759 | #30D158 |
| Selected day disc / its number | #000000 / #FFFFFF | #FFFFFF / #000000 |
| Selected tab's pill inside the bar | black at 10 % | white at 14 % |
| Gear badge (unchanged, belongs to the shell) | #FF3B30, white "2" | #FF453A, white "2" |

**Glass** (the bottom bar, the +, toolbar circles, sheets, toasts — nothing else): Light, white at about 65 % over a 20 pt background blur, a 0.5 pt white edge at 60 %, a soft shadow (y 4, blur 16, black 10 %). Dark, #2C2C2E at about 60 % over the same blur, a 0.5 pt white edge at 15 %. Whatever lies behind glass shows through it, blurred. Cards, event blocks and rows are flat and opaque: no blur, no shadow.

**Icons** (SF Symbols, by name): `calendar`, `arrow.uturn.backward`, `chevron.right`, `chevron.down`, `chevron.up`, `xmark`, `plus`, `checkmark`, `sparkle`, `cloud.rain.fill`, `cloud.rain`, `sun.max.fill`, `moon.stars.fill`, `brain.head.profile`, `wifi.slash`, `tray`; bottom bar `calendar.day.timeline.left`, `person.2.fill`, `square.grid.2x2.fill`, `gearshape.fill`; sheets `scope`, `wand.and.stars`, `message`, `pencil`, `trash`, `clock.arrow.circlepath`, `moon`, `sunrise`, `calendar.badge.clock`, `mappin.and.ellipse`, `calendar.badge.checkmark`. The Ask button shows the app's logo mark (a blue open ring with a blue dot, as in the current screenshots), 26 pt.

**People.** Sarah: a 36 pt or 20 pt circle with the peach silhouette avatar used in the current screenshots. Dr. Lee's office: a grey circle (#8E8E93) with white "DL". Demo names only: Sarah, Emma, Nick, Jen, Dr. Lee, Ms. Lee.

**The ring** (a to-do's tick circle): 24 pt circle, 2 pt stroke, filled with the page colour so the grey line never shows through it. Red for a late to-do, teal for a promise, the list's colour or grey otherwise.

**The sparkle**: `sparkle`, 11 pt bold, accent blue, 6 pt after the last word of a title.

**Must not appear on any board:** a string ending in "…"; any fade, gradient, tint or solid band behind or under the bottom bar; "· 16 added"; the black rounded slab around the selected day; whole lines of red or teal text; hint sentences ("Swipe right to …"); `Confidence 0.55 < 0.75`; a time without AM or PM (except inside the red now pill); drop shadows on cards; emoji; real addresses or phone numbers.

### 7.1 Board 1 — iPhone Today (light)

Canvas 402 x 874 pt, Light. Status bar time `2:46`. Page colour to every edge.

| # | Element | x, y, w, h (pt) | Content and style |
|---|---|---|---|
| 1 | Status bar | 0, 0, 402, 54 | `2:46` left; signal, Wi-Fi, battery right (system) |
| 2 | Title | x 16, y 62–106 | `Today`, 34 bold, primary |
| 3 | Ask button | 290, 62, 44, 44 | glass circle; logo mark 26 pt |
| 4 | Calendar button | 342, 62, 44, 44 | glass circle; `calendar` 20 pt, accent |
| 5 | Week strip | 16, 110, 370, 56 | seven columns of 52.9 pt. Per column, centred: weekday 11 semibold secondary (y 110–123); number 17 medium primary in a 34 pt slot (y 126–160); a 4 pt dot (y 162–166). `SUN 20` · `MON 21` · `TUE 22` · `WED 23` · `THU 24` · `FRI 25` · `SAT 26`. **SAT 26 is selected:** a 34 pt black disc centred at (359.6, 143) with `26` in white semibold. Dots (secondary grey) under FRI and SAT only |
| 6 | Review card | 16, 176, 370, 82 | white, radius 24, orange 1.5 pt outline at 80 %. Sarah's avatar 36 pt at (32, 199). Title at x 80, y 188–208: `Call the plumber about the sink`, 15 semibold. Under it, y 210–246, 13 regular secondary, two lines: `Sarah: “maybe get the plumber to look` / `at the sink”`. Trailing: a 22 pt orange circle with `2` in black 12 bold at (326, 206); `chevron.right` 13 semibold tertiary at x 358, centred on y 217 |
| 7 | Weather card | 16, 266, 370, 108 | white, radius 24, no outline. `cloud.rain.fill` 20 pt in the slot (32, 278, 36, 36): cloud in secondary grey, rain in cyan. Title at x 80, y 278–298, 15: `Move ` regular, `Mow the lawn` bold, ` to tomorrow?` regular. Second line y 300–318, 13 secondary: `Rain 70% Monday · Tomorrow dry, 61°`. Two capsule buttons, y 328–362: `Move It` (32–197, accent fill, white 15 semibold) and `Keep` (205–370, grey fill, black 15 semibold) |
| 8 | All-day row | y 386–414 | `All day`, 12 medium secondary, right edge at x 66. One capsule chip at (98, 387), about 157 x 26: orange wash; a 7 pt orange dot; `Emma's picture day`, 13 medium primary |
| 9 | The line | x 79–81, from y 436 to the bottom edge | 2 pt, spine colour. It runs behind every ring and capsule and continues under the bar |
| 10 | Behind-you row | y 414–458 | `11:32 AM`, 12 medium secondary, right edge 66. A 10 x 22 capsule at (75, 425), quiet blue #85BCFB. `Coffee with Jen`, 15 regular **primary**, at x 108, centred on y 436 |
| 11 | Now line | y 458–488, centred on 473 | red capsule pill (19, 462, 47, 22) with `2:46` in white 12 bold; a 12 pt red dot centred at (80, 473) with a 20 pt halo of the same red at 20 %; a 2 pt red rule from x 98 to 386. All one red, #D70015 |
| 12 | To-do row 1 | y 488–544 | `Due now`, 12 medium secondary, right edge 66, level with the title. Ring centred at (80, 505), red. Title at x 108, y 494–516: `Return library books`, 17 regular. Meta y 518–538, 15: `Overdue` in red, then ` · Yesterday · Household` in secondary |
| 13 | To-do row 2 | y 544–600 | ring teal. `Send Sarah the photos` + sparkle. Meta: Sarah's 20 pt avatar at x 108, then at x 133 `You promised` in teal and ` · Sarah` in secondary |
| 14 | To-do row 3 | y 600–656 | ring red. `Pack a bag for the kids` + sparkle. Meta: Sarah's avatar, `Earlier today · Sarah`, all secondary |
| 15 | To-do row 4 | y 656–712 | ring red. `Call back Dr. Lee's office` + sparkle. Meta: the grey "DL" circle, `Earlier today · Dr. Lee's office`, all secondary |
| 16 | Event row | y 712–778 | `4:00 PM`, 12 medium **primary**, right edge 66, y 724–740. Orange capsule (68, 715, 24, 60). Card (98, 715, 288, 60), orange wash, radius 14. `Piano lesson`, 17 semibold, at x 108, y 723–745. `until 5:00 PM · Ms. Lee's`, 15 regular **primary**, y 747–767 |
| 17 | The next row, beneath the bar | y 778–834 | `5:00 PM` · blue ring · `Pay the water bill` + sparkle · Sarah's avatar and `Sarah`. Draw it in place, then put the bar over it: it is seen through the glass, blurred, and plainly in the gaps beside the glass |
| 18 | Bottom bar | capsule (20, 782, 250, 56); + circle (326, 782, 56, 56) | glass. Four 21 pt icons centred at x 55, 115, 175, 235: `calendar.day.timeline.left` in accent on a 58 x 44 pill of black 10 %; `person.2.fill`, `square.grid.2x2.fill`, `gearshape.fill` in primary; a red badge `2` on the gear's top right. The + circle holds `plus`, 22 pt semibold, accent. **Between the capsule and the circle (x 270–326) and around them there is only the page and the row beneath** |
| 19 | Below the bar | y 838–874 | the top of the next event runs to the bottom edge, plainly: `7:30 PM` in the gutter, the top of a blue capsule and blue-wash card from y 837, `Book club` 17 semibold at x 108, y 845–867. Home indicator over it at y 861 |

**Must not appear:** the date line; a header or button on the "Due now" rows; a red disc; any band behind the bar; a count on the weather card (there is one suggestion); a plan or learned card (it is 2:46 PM).

**Before (the 5 most visible differences from `02-today.png`):** (1) the review card shows both texts whole instead of two lines ending in "…"; (2) the grey date line is gone and the selected day is a small black disc, not a block; (3) "Coffee with Jen" is one line instead of a faded 80 pt block, so the red line is at y 473 instead of 546; (4) under the red line the titles are black with only "Overdue" red and "You promised" teal, and Piano lesson at 4:00 PM is on the screen; (5) there is no pale band behind the bar — the day continues under the glass.

### 7.2 Board 2 — iPhone Today scrolled, and the secondary screens

Seven frames, each 402 x 874 pt, Light, unless a size is given. A to D are the ones to draw first.

**2A. Scrolled to the end, bar collapsed.** The navigation bar is in its small state: `Today` 17 semibold centred at y 76–98, the same two glass circles at the right; content above about y 116 is softly blurred by the system's top edge effect (the top only). Then, same styles and x-positions as Board 1:

| y | Row |
|---|---|
| 136–180 | `11:32 AM` · quiet capsule · `Coffee with Jen` |
| 180–210 | now line, `2:46` |
| 210–434 | the four due rows, `Due now` beside the first |
| 434–500 | `4:00 PM` · Piano lesson card · `until 5:00 PM · Ms. Lee's` |
| 500–556 | `5:00 PM` · blue ring · `Pay the water bill` + sparkle · Sarah's avatar, `Sarah` |
| 556–630 | `7:30 PM` · blue capsule and card, 68 pt tall, **the same height** · `Book club` · `until 9:00 PM · Library` |
| 630–716 | `11:00 PM` · orange capsule and card, 80 pt tall · `Soccer practice` + sparkle · `until 11:45 PM · Riverside Park` · third line: `cloud.rain` in secondary + `70% rain at 11 PM`, 13 medium primary |
| 716–772 | `11:30 PM` · grey ring · `Submit expense report` · `Work` |
| 772–782 | empty page: the last row rests 10 pt above the glass |
| 782–838 | one glass circle (20, 782, 56, 56) with the Today icon in accent, and the + circle (326, 782, 56, 56). Between them, 250 pt of plain page |

The line ends at the centre of the last ring. Must not appear: the other three tab icons; anything painted between or behind the two circles; a gap of more than 10 pt above them. Before (vs `03-today-scrolled.png`): times carry AM/PM; Book club's capsule no longer hangs below its card; the weather heads-up is black, not orange; the blank band behind the circles is gone; the last row sits 10 pt above the bar, not 62.

**2B. To-do sheet, one of Second Brain's own.** Board 1 behind, dimmed with black at 20 %. A glass half sheet inset 8 pt from the edges: (8, 416, 386, 450), radius 44.

| y | Element |
|---|---|
| 421–426 | grabber, 36 x 5, tertiary |
| 428–472 | `Edit`, 17 regular accent, at x 28. A 44 pt glass circle with `xmark` at x 338 |
| 480–532 | a 28 pt teal ring at x 28; `Send Sarah the photos` + sparkle, 20 semibold, at x 68; under it Sarah's 20 pt avatar and `You promised` (teal) ` · Sarah` (secondary), 15 |
| 544–632 | white group (24, 544, 354, 88), radius 24, two 44 pt rows with a hairline between: `Due` — `Today` (secondary, right-aligned); Sarah's 28 pt avatar + `Sarah` — `chevron.right` |
| 648–736 | white group, two rows: `scope` + `Focus on This`; `wand.and.stars` + `Break It Down`. Glyphs accent, labels 17 primary |
| 756–780 | section header `Where It Came From`, in the style of "Move" in `31` (semibold, secondary); the rest scrolls beneath the bar below |
| 800–850 | pinned on the sheet's own opaque background: `Mark Done` with `checkmark` (24, 800, 171, 50; accent fill, white 17 semibold) and `Move` (207, 800, 171, 50; grey fill, black 17 semibold) |

**2C. Move** (the same sheet after tapping `Move`): top bar with a glass back circle (`chevron.left`) at x 20, `Move` 17 semibold centred, the glass `xmark` at x 338. One white group (24, 484, 354, 264), six 44 pt rows; glyph accent, label 17 primary, value 15 secondary right-aligned:

`clock.arrow.circlepath` `Later Today` — `5:30 PM` · `moon` `This Evening` — `7:00 PM` · `sunrise` `Tomorrow` — `Sun, 7:30 AM` · `calendar` `Next Week` — `Mon, Dec 28` · `tray` `No Date` · `calendar.badge.clock` `Pick a Date`

Beside it, small: the Apple-reminder version of 2B for `Return library books` — header (red ring, title, `Overdue` red ` · Yesterday · Household`), one group (`Due` — `Yesterday` in red; `List` — `Household`), the pinned `Mark Done` / `Move`, and nothing else; the sheet is only about 300 pt tall. Must not appear on 2B/2C: blue label text; coloured blur behind rows; "Two hours from now"; a "Done" button in the top bar. Before (vs `31-reminder-actions.png`): Mark Done exists; labels are black on white groups; each move shows where it lands; no "…".

**2D. Event sheet.** Board 2A behind, dimmed. Glass sheet fitted to its content, about (8, 446, 386, 420).

| Element | Content |
|---|---|
| Header | a 6 x 40 orange bar at x 28; `Soccer practice` + sparkle, 20 semibold; under it `Today · 11:00 PM – 11:45 PM`, 15 secondary; glass `xmark` circle at the right |
| Group 1, three 44 pt rows | `mappin.and.ellipse` `Riverside Park` — `chevron.right` · `calendar` with an orange dot, `Family` · `cloud.rain` `70% rain at 11 PM` |
| Group 2, three rows | `message` `Show Message` — `chevron.right` · `pencil` `Edit` · `calendar` `Open Calendar` |

**2E. 4:30 PM, during Piano lesson** (a crop is enough, y 386–600): all-day row; `11:32 AM` Coffee with Jen one-line row; then **Piano lesson as a full orange block** (`4:00 PM` in primary, `until 5:00 PM · Ms. Lee's`); then the now line with `4:30`; then `Due now` and the first two due rows. The lesson must not be grey or one line.

**2F. Two smaller phones**, Board 1's content unchanged, to show what the first screen holds: 390 x 844 (the bar's top is at y 752; Piano lesson's title shows above the glass, its second line lies under it) and 375 x 667 (no home indicator; status bar 20 pt, so everything sits 34 pt higher; the bar's top is at y 609; the now line and two and a half due rows show).

**2G. Largest standard text size** (xxxLarge: 17 → 23, 15 → 21, 13 → 19, 12 → 18), 402 x 874, with one long title. Review card 102 pt: title on two lines, `From Sarah` under it. Weather card 128 pt with its second line wrapped. The time gutter is 84 pt wide, so titles start at x 136. First due row: `Ask Dr. Lee's office to send Emma's school vaccination forms` on three lines, whole, and its meta wrapped onto two lines (`Overdue · Yesterday ·` / `Household`). Nothing shrinks and nothing ends in "…".

### 7.3 Board 3 — iPhone Today (dark)

Canvas 402 x 874 pt, Dark. Geometry, strings and icons are **identical to Board 1**; only colours change, from the Dark column of 7.0.

| Element | Dark treatment |
|---|---|
| Page | pure black to every edge |
| Selected day | a 34 pt **white** disc with `26` in black; dots #8D8D93 |
| Review card | #1C1C1E, orange outline #FF9F0A at 80 %; title white; quote #98989E; count: black `2` on #FF9F0A |
| Weather card | #1C1C1E; cloud #98989E, rain #64D2FF; `Move It` #0A84FF with white label; `Keep` #3A3A3C with white label |
| All-day chip | wash #422903, dot #FF9F0A, white text |
| Behind-you row | capsule #053B73; `Coffee with Jen` white; `11:32 AM` #8D8D93 |
| Now line | pill, dot and rule #FF6961; the pill's `2:46` in **black** |
| Due rows | titles white; rings #FF6961 or #40C8E0, filled black; `Overdue` #FF6961; `You promised` #40C8E0; the rest #8D8D93 |
| Piano lesson | capsule #FF9F0A; card #422903; both text lines white; `4:00 PM` white |
| The line | #38383A |
| Bar | dark glass; icons white, the Today icon #0A84FF on a white-14 % pill; `plus` #0A84FF; the row beneath shows through |

**Must not appear:** a white slab around the day; a black fade over the last row; muddy brown event cards; any band behind the bar; pure-white glass.

**Before (vs `24-today-dark.png`):** (1) the white 51 x 60 slab is a 34 pt disc; (2) both review lines are whole; (3) the chip and Piano lesson keep an orange hue instead of brown; (4) the row above the bar is fully lit instead of fading to black; (5) three red lines become one red word, and the now pill's time is black on a lighter red.

### 7.4 Board 4 — iPad Today

Main frame 1210 x 834 pt (landscape), Light. Two smaller frames beside it.

**4A. Landscape, two columns.**

| # | Element | x, y, w, h | Content |
|---|---|---|---|
| 1 | Sidebar | 0, 0, 280, 834 | the system sidebar as in `60-ipad-today.png`, unchanged except one thing: `Second Brain` header; `Today` (selected, accent capsule), `People`, `Lists`, `Review` with `2` at the right, `Settings`; `SAVED LISTS`: **`Things to remember` on two lines** (`Things to` / `remember`) with `1`, `Places to try` with `1`; `PEOPLE`: Sarah; at the bottom `Ask your brain` with `⌘K`, and the blue `+ Capture` button |
| 2 | Toolbar | glass circles at (1110, 32) and (1162, 32), 44 pt | logo mark; `calendar` |
| 3 | Title | x 304, y 36–76 | `Today`, 34 bold |
| 4 | Date | x 304, y 84–104 | `Saturday, December 26`, 15 secondary |
| 5 | Week strip | 304, 116, 518, 56 | seven columns of 74 pt; `SAT 26` in the black disc; dots under FRI and SAT |
| 6 | Timeline column | x 304–822 | Board 1's timeline with every x moved right by 288: time edge 354, the line 368, block edge 386, title edge 396, right edge 822. Rows: all-day y 188–216; Coffee with Jen 216–260; now line 260–290 (`2:46`); four due rows from 290, 346, 402, 458 (`Due now` beside the first); Piano lesson 514–580; Pay the water bill 580–636; Book club 636–710; Soccer practice 710–796; Submit expense report from 796, running off the bottom edge |
| 7 | Review card | 846, 116, 340, 102 | same anatomy as Board 1; the title wraps: `Call the plumber about the` / `sink`; the quote on two lines; `2` and the chevron at the right |
| 8 | Weather card | 846, 226, 340, 108 | as Board 1; buttons 150 pt each |
| 9 | Header | x 846, y 358–383 | `This Week`, 20 semibold, primary |
| 10 | Forecast card | 846, 391, 340, 120 | white, radius 24; five equal cells: `Sat` rain glyph `58°` `70%` · `Sun` sun glyph `61°` `49°` · `Mon` rain glyph `54°` `70%` · `Tue` sun `63°` `51°` · `Wed` sun `66°` `54°`. Sat and Mon sit on an orange wash; their `70%` is primary text. Rain clouds are grey with cyan drops (visible on white) |

Must not appear: an "ANYTIME TODAY" card; event cards wider than the timeline column; "· 16 added"; "Things to reme…"; a floating + (the sidebar has Capture).

**4B. Inspector open** (same size; draw the right 430 pt and enough of the timeline to show it has not moved). The timeline column is at exactly the same x and width as in 4A, with `Return library books` highlighted by an accent wash (#007AFF at 15 %, radius 14, from x 386 to 822). The side column is replaced by a panel (822, 0, 388, 834), page colour: kicker `Reminder`, 13 semibold secondary; a 28 pt red ring and `Return library books`, 22 bold; a glass `xmark` circle top right; one white group: `Due` — `Yesterday` (red), `List` — `Household`; pinned at the bottom two capsules, `Mark Done` (accent) and `Move` (grey). In the toolbar a third glass circle appears left of Ask: `tray` with an orange `2`. Must not appear: the review or weather card anywhere; a grey-on-grey panel.

**4C. Portrait**, 834 x 1210 (can be half scale). The system's top tab bar (`Today` selected · `People` · `Lists` · `Settings`) with the two glass circles at the right. Below it the page's own header: `Today`, 34 bold, at x 24, with `Saturday, December 26`, 15 secondary, right-aligned to x 446 on the same baseline. Timeline column x 24–446, side column x 470–810 with the same cards and `This Week`. A glass + circle, 56 pt, bottom right at (754, 1130).

**Before (vs `60`–`62`):** (1) `Add “Call the plum…` and "Things to reme…" are whole; (2) opening a to-do no longer moves the cards above the timeline or shifts the row you tapped; (3) portrait has a "Today" heading; (4) the "ANYTIME TODAY" card is gone and those to-dos are on the timeline; (5) the same one-line past rows, AM/PM times and single red word as the phone.

### 7.5 Board 5 — Windows Today

Canvas 1280 x 800 px, Windows 11 light (Fluent). Segoe UI Variable: 28 semibold (page title), 14 regular / semibold (row titles, buttons), 12 (sub lines, times, labels). Sentence case everywhere. Colours: window #EFF3F7, card #FFFFFF with a 1 px #E5E5E5 border and 8 px radius, text #1A1A1A, sub text #5D5D5D, accent #005FB8 (white text on it), red #C42B1C, teal #0E8C96, tip background #FFF4CE with border #F3D98A.

| # | Element | x, y, w, h (px) | Content |
|---|---|---|---|
| 1 | Navigation rail | 0, 0, 240, 800 | the app's existing left navigation, `Today` selected; unchanged |
| 2 | Title | 272, 24 | `Today`, 28 semibold |
| 3 | Sub line | 272, 62 | `Saturday, December 26 · 58° rain`, 12, sub colour |
| 4 | Header buttons | right-aligned to x 1248, y 30, 32 px tall, 8 px apart | `Plan today` (accent fill, sparkle glyph), `Wrap up`, `New` (standard buttons) |
| 5 | Week strip | 272, 100, 976, 52 | `‹` and `›` buttons (32 px) at the ends; seven cells with 6 px gaps: `Sun 20` · `Mon 21` with a small rain glyph · `Tue 22` · `Wed 23` · `Thu 24` · `Fri 25` with a dot · `Sat 26` with a dot. **Sat 26 selected: accent fill, white text** |
| 6 | Weather tip | 272, 168, 976, 66 | tip background, 8 px radius. A rain glyph; line 1, 14: `Move "Mow the lawn" to tomorrow?`; line 2, 12, sub colour: `Rain 70% Monday · Tomorrow dry, 61°`. At the right: `1 of 3` (12, sub colour), then `Move it` (accent) and `Keep` |
| 7 | Timeline card | 272, 250, 620, 526 | time column 78 px wide, right-aligned, 12 px text; rows below |
| 7a | All day | first row | `All day` in the time column; one chip on its own line: orange dot + `Emma's picture day`, 12 |
| 7b | Behind you | 28 px row | `11:32 AM` (sub colour) · a 6 px blue square mark · `Coffee with Jen`, 14 regular |
| 7c | Now row | 16 px | `2:46 PM` in red 11 px, an 8 px red dot, a 2 px red rule to the card's right edge |
| 7d | Four due rows | 50 px each, taller when text wraps | `Due now` in the time column beside the first. Each: an 18 px round ring (red, teal, red, red), title 14 semibold, sub line 12: `Overdue` (red) ` · Yesterday · Household`; `You promised` (teal) ` · Sarah`; `Earlier today · Sarah`; `Earlier today · Dr. Lee's office`. Sparkle after the last three titles |
| 7e | Event row | 50 px | `4:00 PM` · a 3 px orange bar and a pale orange block · `Piano lesson` 14 semibold · `until 5:00 PM · Ms. Lee's` 12 |
| 7f | Further rows | as space allows | `5:00 PM` ring `Pay the water bill` / `Sarah` · `7:30 PM` blue bar `Book club` / `until 9:00 PM · Library` |
| 8 | "Needs a look" card | 908, 250, 340, about 190 | heading `Needs a look · 2`, 14 semibold. Sarah's avatar; `Call the plumber about the sink`, 14 semibold, wrapping; `Sarah: “maybe get the plumber to look at the sink”`, 13, sub colour, wrapping whole; buttons `Add` (accent), `Edit`, `Skip`, 28 px tall |
| 9 | Add card | 908, about 452, 340, 56 | a text field with the placeholder `Add a to-do` |

**Must not appear:** an "Anytime today" card; green event blocks (events use their calendar's colour); square checkboxes on the timeline; text ending in "…"; `1 hr · Ms. Lee's`; "Was due Thu"; Title Case.

**Before** (no screenshot exists; from the code): (1) the "Anytime today" card is gone and its to-dos sit under the now row with `Due now` in the time column; (2) to-dos on the timeline have a round ring you can tick; (3) events take their calendar's colour instead of all being green; (4) titles, sub lines and the weather tip wrap instead of ending in "…", and the tip says `1 of 3`; (5) what is behind you is a 28 px line, and the sub line says `until 5:00 PM · Ms. Lee's`.

### 7.6 Board 6 — Widgets (small, medium, large, Lock Screen), with the nothing-left-today state

Draw on a neutral wallpaper. Widget background white (Light), radius about 22, 16 pt margins. The widgets' layouts are not being redesigned: where this table and the shipped widget differ on a size or position, the shipped widget wins; what must match this table is the wording, the colours and the nothing-left state. Sizes are the smallest current iPhone's, where the cut-off happens: small 158 x 158, medium 338 x 158, large 338 x 354, Lock Screen rectangular about 160 x 72. Widget type: 11 bold (weekday), 24 semibold rounded for the day number (the widget's existing numeral, unchanged), 17 semibold (headline), 12 (captions), 11 semibold (chips).

| Frame | Size | Content, top to bottom |
|---|---|---|
| 6A. Today small, **nothing left** (the fix) | 158 x 158 | `SATURDAY`, 11 bold, red. `26`, 24 semibold. Then **`The rest of today` / `is yours`** on two lines, 17 semibold, primary, whole. Bottom: one chip, `circle` glyph + `0`, accent on a 14 % accent capsule. No green caption |
| 6B. The same, two fallbacks (smaller, side by side) | 158 x 158 each | identical but the sentence is `Today is yours` on one line (labelled "larger text size"), and `All clear` (labelled "largest") |
| 6C. Today small, a normal afternoon | 158 x 158 | `SATURDAY` / `26`. Orange caption, 12 bold: `IN 1 hr, 14 min` (the system's relative time, as the widget prints it now). `Piano lesson`, 17 semibold. `until 5:00 PM · Ms. Lee's`, 12 secondary. Chips: `circle` + `6` (accent), `exclamationmark` + `3` (red) |
| 6D. Today medium, nothing left | 338 x 158 | Left half: `SATURDAY` / `26`; green caption `NOTHING ELSE`, 12 bold; `The rest of today is` / `yours`, 17 semibold. Right half: `checklist` glyph + `TO-DOS` + `0`, 11 bold secondary; `Nothing waiting`, 15 secondary |
| 6E. Today large, a normal afternoon | 338 x 354 | Header line: `SAT, DEC 26` (12 bold red), a grey cloud with cyan rain + `58°` (12 secondary), chips at the right: `3 overdue` (red), `2 to review` (orange). `SCHEDULE 3`. Rows (time, a 4 pt colour bar, title 15 semibold, sub line 11 secondary): `4:00` orange `Piano lesson` / `in 1 hr, 14 min · until 5:00 PM · Ms. Lee's` · `7:30` blue `Book club` / `until 9:00 PM · Library` · `11:00` orange `Soccer practice` / `70% rain at 11 PM`. Divider. `TO-DOS 6`. Six rows with tick circles: `Return library books` (red ring), `Send Sarah the photos` (teal), `Pack a bag for the kids` (red), `Call back Dr. Lee's office` (red), `5:00 Pay the water bill` (blue), `11:30 Submit expense report` (grey) |
| 6F. Today large, nothing left | 338 x 354 | the same header without chips; `SCHEDULE 0` and `Nothing scheduled`, 15 secondary; divider; `TO-DOS 0` and `Nothing waiting` |
| 6G. Lock Screen rectangular, Up Next, nothing left | 160 x 72, white on wallpaper | `Today is yours`, 17 semibold, one line |
| 6H. Lock Screen rectangular, Today, nothing left | 160 x 72 | `All clear`, 17 semibold (as now) |

**Must not appear:** "The rest of tod…" or any "…"; a white cloud on the white widget; `Nothing else scheduled today`; a paragraph of help text.

**Before** (no widget screenshot exists; the owner reported the first, the rest are from the code): (1) the small widget shows the whole sentence on two lines instead of "The rest of tod…"; (2) at larger text sizes it steps to `Today is yours`, then `All clear`, never a cut line; (3) the weather cloud is visible on white; (4) long detail lines drop the place instead of being cut; (5) `Nothing else scheduled today` is `Nothing scheduled`.

---

## 8. Build notes

Nothing is built until the mock-ups are signed off. One release for every client (`build-ipa.yml`), per `CLAUDE.md`.

### 8.1 Files, by client

| Client | Size | Files and what changes |
|---|---|---|
| **Brain** | **S–M** | `brain/app/api_v1.py`: `short_title` on `banner.entry.proposals[]` and `/review` proposals (through `shorts.annotate`); `reasons_text` on review entries (the wording moves here from Windows' `review_why`); `GET /api/v1/move-options` returning the presets of `quick.snooze_options()` without an item, for Apple-only reminders. `brain/app/timeline.py`: `_place_reminder` puts a ticked Apple reminder at the time it was ticked. That last one needs the completion record and the nullable `due` on `apple/{id}/move` that the Lists batch already adds (`final-lists.md` critique 6 and 9); they are costed there, once |
| **SecondBrainKit** | **S** | `Models.swift`: `Proposal.shortTitle`, `ReviewEntry.reasonsText`, `MoveOptions`. `BrainAPI.swift`: `moveOptions()`. `BrainDate.swift`: `shortDay` ("Wed Dec 30", "Dec 30", never a year) |
| **Shared design (iPhone + iPad), built once for all three tabs** | **M** | new `Design/Tokens.swift` (`Tone.red`, `Tone.teal`, `Tone.wash`, `Tone.stroke`); new `Design/FitTitle.swift` (the custom `Layout`); new `Design/FlowLayout.swift` (chips); `Design/Components.swift` (`CheckRing`, `Chevron`); `Design/Rows.swift` (`ItemDetailSheet`: pinned bar, glass close, Move pushed); `Design/ItemActions.swift` (the Move list replaces the confirmation dialog); `Shared/WeatherSymbol.swift` (palette pairs); `App/SecondBrainApp.swift` (`PhoneBar` background deleted, `UnderPhoneBar` 68 pt, bottom edge effect hidden, Large Content Viewer on the icons); `App/AppModel.swift` (`moveQuick` uses the presets; held reloads while a tick's toast is up) |
| **iPhone** | **L** | `Screens/TimelineView.swift`: guides, `TimeLabel` with AM/PM, `WeekStrip` disc, `ReviewBannerCard`, the card queue, the all-day flow row, one-line rows and the in-progress rule, `NowLine`, the `Due now` gutter word and fold, `ReminderLine` on the shared row, `EventBlock`, the calendar menu, the other-day title and back button, loading / error / offline states, the restacked large-text row; `ReminderActionsSheet` and the local move arithmetic (`:991-1028`, `:1059-1113`) deleted. New `Screens/EventSheet.swift`. `WeatherViews.swift`, `LearningViews.swift`, `PlanViews.swift` (card anatomy; decks). `Design/SwipeDeck.swift` and `DayViews.swift` (one deck, content-height cards, Weekly Reset on it) |
| **iPad** | **M** | `Screens/TimelineView.swift` (fixed columns, 600 pt cap, inspector width 388, the `tray` toolbar button, portrait header); `Screens/IPadToday.swift` (`SideColumn` without the Anytime card, `This Week` header, `WeatherDayCell` palette, `EntryInspector` on the sheet's content, events in the inspector); `App/IPadShell.swift` (`Wrap Up Today`; Go → Pick a Date… if D4) |
| **Widgets** | **S** | `ios/SecondBrainWidgets/TodayWidget.swift`: `FitPhrase` and the four-rung empty state (`:496-501`), the ladders of 4.3 item 5, `Nothing scheduled`, palette glyphs, `Tone` colours for rings. `Shared/CaptureIntents.swift` only if the Siri sentence lives there |
| **Windows** | **M–L** | `windows/src/present.rs` (`today()` row order and kinds, `entry_sub`, `weather_tip`, `Entry.color`, `review_why` removed, strings); `windows/src/models.rs` (the two new fields, move options); `windows/src/app.rs` (ticking on the timeline, Move flyout from the presets, event details rows); `windows/ui/parts.slint` (`TimelineRow`: ring, wrapping, split sub line, one-line kind); `windows/ui/app.slint` (chips as a `VerticalLayout`, right column without the Anytime card, tip with `1 of 3`, `DayCell` dot and today colour, tray flyout strings); `windows/ui/theme.slint` (`red` dark value) |
| **Docs** | **S** | `docs/PARITY.md`: the Today row, the bottom-bar row, the short-titles row; Gaps: Pick a Date on Windows (if D4), Undo toast on Windows |

### 8.2 API fields

| Field | Where | Kind | If the client is older |
|---|---|---|---|
| `short_title` on review proposals | `GET /timeline` (`banner`), `GET /review` | new, optional | ignored; a newer client without it just wraps |
| `reasons_text` on review entries | `GET /review`, `banner.entry` | new, optional | ignored; falls back to the existing `reasons` list |
| `GET /api/v1/move-options` | new read-only endpoint | new | not called |
| Ticked Apple reminder placed at its tick time | `GET /timeline` entries (`at`, `done`) | behaviour change inside existing fields | older apps simply show the row where the brain puts it |

No field is renamed or removed. `carried`, `late`, `past`, `done`, `faded`, `category`, `short_title`, `location`, `calendar`, `color`, `weather`, `also_on`, `origin_event_id`, `week[].count`, `weather_suggestions[]` and `banner` are all on the wire today (`timeline.py:65-69, 254-266`). `added_today` stays in the payload and is no longer shown.

### 8.3 Tests and screenshots

| Where | Change |
|---|---|
| `brain/tests/test_api_v1.py`, `test_timeline.py`, `test_quick.py` | the two new fields; move options without an item; a ticked Apple reminder's place. Then `WRITE_FIXTURES=1` so `timeline.json`, `review.json` and a new `move_options.json` stay current |
| `ios/SecondBrainKit/Tests/SecondBrainKitTests/DecodingTests.swift` | decoding for the two fields and `MoveOptions`; a `BrainDate.shortDay` test including a date in another year |
| `ios/SecondBrainUITests/ScreenshotTests.swift` | `sources-button` is now inside the `calendar-button` menu (one more tap, `:52`). `navigationBars.buttons["Today"]` still resolves by label, but is now the glass circle (`:82`). The three taps on `app.staticTexts[title]` (`:90`, `:98`, `:297`) become `app.buttons["row-<title>"]`, because the row's text is now a button. `app.buttons["Edit…"]` (`:93`) becomes the sheet's `detail-edit`. `review-banner`, `ask-button`, `plan-card`, `learned-card`, `weather-suggestion`, `tick-<title>`, `deck-yes`, `deck-no`, `review-edit` are unchanged |
| Existing shots that change | `02`, `03`, `53`, `24` (Today), `30-tomorrow`, `31-reminder-actions` (now the to-do sheet), `14`, `14b`, `18b`, `18c`, `19`, `37-learned-cards` (decks), `07` (placeholder), `60`, `61`, `62` (iPad) |
| New shots | under the bar on each tab, mid-scroll, Light and Dark, expanded and collapsed (the release gate); the Move page; the event sheet; an Apple reminder's sheet; 4:30 PM with an event in progress; a day in another year; a 60-character title; the largest standard text size; six behind and twenty-two due, folded and open; iPad inspector open with a review waiting; a widget snapshot of the empty state at the smallest phone and one larger text size (there is no widget screenshot in CI today) |
| One assertion | no static text in Today's content ends in "…" |
| `windows/src/present.rs` unit tests | Today's row order and now-row position, `weather_tip`, and the `review_why` tests (`:1057-1074`, `:1137-1192`) are rewritten against the shared `timeline.json`; `cargo test` on Linux covers them |

### 8.4 Order inside the batch

1. The two things you reported: the bar (nothing behind it, 68 pt) and the widget ladder.
2. Tokens, the ring, card anatomy, guides, colours and strings, with nothing moving.
3. Structure: the card queue, the all-day row, one-line rows, `Due now`, the calendar menu.
4. The to-do sheet and Move (shared with Lists and People), the event sheet, the decks.
5. iPad columns and inspector; Windows.
6. Brain fields and fixtures.

### 8.5 Riskiest parts

1. **`FitTitle` is new layout code** and can only be checked in CI (no Xcode here). If it slips, the fallback is plain wrapping with no line limit, which still never cuts.
2. **The gutter with AM/PM.** "11:30 PM" is about 52 of the 56 pt gutter at the default size, measured from the screenshots, ± 5 %. If CI shows it tight, widen the gutter by 6 pt; never a scale factor.
3. **Content under bare glass.** It is what was asked; icon legibility over busy rows then rests on the glass alone. Hence the release gate.
4. **Held reloads after a tick** touch the app's reload model (`AppModel.swift:185-247`) and are shared with Lists; one implementation, tested with two devices ticking at once.
5. **`.scrollEdgeEffectHidden`, the fixed inspector width and `swipeActionsContainer()`** (iOS 27) could not be compiled here. Each has a stated fallback that does not change what you see: content margins, re-anchoring the scroll on the tapped row, and touch-and-hold.
6. **Windows row order** changes and unit tests pin the old one.

---

## 9. Decisions for the owner

Four choices change what gets built. Each can be answered from the mock-ups.

| # | Decision | Recommendation | The alternative |
|---|---|---|---|
| D1 | **The grey date line under "Today"** ("Saturday, December 26") | **Remove it on iPhone.** SAT 26 is highlighted right below, the title shows the date on any other day, and it gives 34 pt back to your day. iPad keeps it, because it has the room | Keep it as one line without "16 added": everything below moves down 22 pt |
| D2 | **Things already behind you** | **One line each** ("11:32 AM · Coffee with Jen"), opening to the full details on a tap. Something happening right now stays full size | Keep ended events as blocks in quiet colours, the look you have now: 66 pt each, and by late afternoon the red line is off the first screen |
| D3 | **A very long "Due now" list** | **Tuck the oldest away.** Old items tied to other people (the ones your widgets already leave out) and anything past the eighth row when there are more than ten wait behind "5 More". An ordinary day shows everything | Always show every row: nothing is ever one tap away, and after a week off your next appointment is two screens down |
| D4 | **Pick a Date** (new) | **Add it.** The calendar button opens a two-line menu: "Pick a Date" to jump to any day, and "Show on Today", which is what the button does now | Leave the button as it is: it opens "Show on Today" directly, and other weeks are reached by swiping the strip |

Defaults chosen in the spec, easy to flip at mock-up review: the selected day is a black disc (not red); "Earlier today" keeps a red ring with grey words; to-do titles are regular weight, as in Lists and People; times ahead of now are black and times behind are grey; the sparkle marks only things that came from a message; a to-do opens one sheet with Mark Done and Move pinned at the bottom, on every tab; swiping a to-do left says "Later".

One thing that is not Today's alone: the red "2" on the gear repeats the review card's count. It belongs to the bottom bar, which all three tabs share, and is not changed here.
