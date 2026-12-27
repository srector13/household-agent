# One design language for Today, People and Lists

**Inputs read:** `final-today.md`, `final-people.md`, `final-lists.md` (all three exist), `audit-design-system.md`, `research.md`. Code checked only where a number was in dispute (`windows/ui/theme.slint`, `parts.slint`, `app.slint` column widths, `ios/SecondBrainWidgets/TodayWidget.swift` empty states). Nothing in the repo was edited or built.

**Screenshots opened and looked at:** `02-today`, `03-today-scrolled`, `08-people`, `09-person`, `11-lists`, `13b-groceries`. What they show that matters here:

- The three tabs do not share a header. "Today" sits in the same row as its two glass circles (title top about y 70); "People" and "Lists" sit a full row lower (about y 127), and Lists has an empty band above its title where People has one lone circle.
- The two glass circles on Today are 12 pt apart (x 286–330 and 342–386, measured).
- A to-do is drawn three ways on these six screens: coloured 24 pt rings on a line with whole red or teal meta lines (Today); grey rings with wide-dotted grey meta `Today  ·  Promised Sarah` (Sarah's page); orange rings each in its own white pill under its own bold header (Groceries).
- "Ask" is the blue logo ring on Today and a magnifying glass with a sparkle on Sarah's page.
- Every screen ends in a pale band: Nick's caption, "Babysitter answer" and the word "Saved" dissolve above the bar. In `03` the bar has collapsed to one circle and the band is still there, with about 62 pt of nothing above it.
- The status bar says 9:41 on every shot while the red now pill says 2:46.

**Not verified:** no Windows or widget screenshot exists; widget heights are arithmetic. SwiftUI names for iOS 26/27 have not been compiled. Hex values are for drawing; in code every colour is a system colour or a `Tone` function and the system value wins.

**Tiebreak used throughout.** All three specs say they follow `audit-design-system.md` section 8. Where two specs disagree and section 8 names the value, section 8 wins. Where it is silent, the value already measured in the running app wins; after that, the one that costs the owner's stated taste least (no cut-off text, no explainy text, tighter Today, uniform look).

---

## 1. Conflicts and resolutions

"—" means the spec does not mention it. R-numbers are used again in section 6.

### Layout and spacing

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R1 | Title band (y 62–106) to first content | 4 pt: week strip at y 110 | 12 pt on the tab (faces at 118); 8 pt on a person's page (header at 114) | 12 pt on the home (tiles at 118); 10 pt on a pushed page (name at 116) | **12 pt everywhere: first content starts at y 118** on every root and pushed screen, so nothing moves when you change tabs |
| R2 | Gap between sibling surfaces (card to card, tile to tile, strip to card) | 8 between cards, 10 strip to cards, 12 card to timeline | 12 (the one case it has) | 10 between tiles, 16 between cards | **12** (`Space.m`; audit 8.1 "between cards") |
| R3 | Gap between glass circles in the title row | 8 (three circles = 148) | 12 (x 286–330, 342–386) | one circle only | **12**, as measured in `02`. Three circles = 156; Today's other-day title has 206 pt at 402 wide |
| R4 | Where text starts inside a card | x 80 (16 + 16 + 36 lead + 12) | x 80, 36 pt lead slot | x 80 on to-do rows, but **x 74** on home list rows (30 pt tile + 12) with separators x 74–370 | **x 80 always.** The lead slot is 36 pt whatever sits in it; a 30 pt tile is centred in it. Separators x 80–370 |
| R5 | Today's rail guides | time edge 66, line 80, block edge 98, title edge 108 (a 10 pt gap; the time ends 2 pt from the ring) | — | — | The rail is the same row with a gutter in front: lead slot x 62–98 centred on the line at 80. **Time edge 62** (6 pt clear of the ring), **title edge 110** (12 pt gap; event card inner padding 12/12) |
| R6 | Row heights | 44 one line, 56 two lines | 44 one line (even with a 36 pt avatar), 56 two lines | 44 / 56 to-dos; **52** list rows; **48** grocery rows | **44** one line with a ring or no lead · **52** one line with an avatar or tile · **56** two lines. +22 per extra title line, +20 per extra meta line. Grocery rows are 44 (the whole 370 pt row is already the target) |
| R7 | Smart tile | — | — | 180 x 80, padding 14 / 12, 10 apart | **179 x 80, padding 12, 12 apart** (on the scale; 4 pt more room inside on iPad's 154 pt tiles) |
| R8 | How leads grow with text size | `@ScaledMetric`, capped 1.5x | not stated | ring 24→34, tile 30→44, photo 20→28 | Scale with `.body`, **capped at 1.5x**: ring 36, tile 45, inline avatar 30, lead slot 54 |
| R9 | Widest reading column on iPad | 600, leading-aligned | 640, centred | 640, centred | **640.** Centred when it is the only column in a pane; Today's timeline stays leading-aligned because a side column sits beside it |
| R10 | Hairline thickness | 2 pt spine only | 0.33 pt | 0.5 pt | **One device pixel** (`1 / displayScale`), `Color(.separator)`. The spine stays 2 pt |

### Type

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R11 | Second line of a row | `.subheadline` on rows; `.footnote` on the four cards | `.subheadline` | `.subheadline` | Rows: `.subheadline`. `.footnote` second lines exist **only** inside Today's banner cards (review, weather, plan, learned), which are their own component (3.3) |
| R12 | A group name inside a card | gutter words only | day names `.subheadline.weight(.semibold)` **secondary**; "Likes" `.subheadline` secondary | label row: 36 pt, `.subheadline.weight(.semibold)` **primary**, hairline above | **Lists' label row** for every in-card group name: History's days, "Likes", aisles, days, "Loved" |
| R13 | "Show more" row | `5 More` / `Show Earlier` / `Show Less`, `.subheadline.weight(.medium)`, accent, `chevron.down` in the rail | `Show All 5` / `Show Earlier`, `.body`, link ink, no chevron, at x 32 | none (uses the finished group) | **One fold row** (3.2): 44 pt, `chevron.down` in the lead slot, label at the text edge, `.subheadline.weight(.medium)`, link ink. Words: `Show All 22` (the total), `Show Earlier`, `Show Less` |
| R14 | Text button beside a header | — | "Edit" `.subheadline.weight(.medium)`, link ink | "Edit" `.subheadline`, accent | People's |
| R15 | Title of the thing a sheet is about | `.title3.weight(.semibold)` on iPhone, `.title2.weight(.bold)` in the iPad inspector | inline bar title | `.title3.weight(.semibold)`; Move sheet has the to-do's name in `.headline` plus a "Move" header | **`.title3.weight(.semibold)` everywhere.** 22 pt is not in the ramp. A sheet has an item title in its content **or** an inline bar title, never both |
| R16 | Count on a capsule | `.caption.weight(.bold)`, 22 pt min | `.caption2.weight(.bold)`, 20 pt min | 11 pt bold, 18 pt (gear) | `.caption2.weight(.bold).monospacedDigit()`, **20 x 20 min** (audit 8.2 "Badge") |
| R17 | Rounded type | "no `.rounded` anywhere" | initials `.rounded` | widget count rounded | No `.rounded` in the app, initials included. Widget numerals keep their existing rounded face (widget layouts are not being redesigned) |
| R18 | Page name on a pushed page | nav title | person: `.title.bold()` 28 beside a 64 pt photo (34 on iPad) | first content row, `.largeTitle.bold()`, wraps | Lists' rule for list pages. A person's header is the stated variant: 28 pt beside the photo on iPhone, 34 on iPad |

### Colour

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R19 | Accent blue, as drawn | #007AFF / #0A84FF | #0088FF / #0091FF | #0088FF / #0091FF | `.tint(.blue)` in code; draw **#0088FF / #0091FF**, the system blue as iOS 26 draws it |
| R20 | Blue words | accent | link ink #0066CC / #4DA3FF | accent | **Link ink** for any accent-coloured word under 18 pt (#0088FF is 3.5 : 1 on a card, 3.2 on the page; link ink is 5.6 and 5.0). Accent itself is for fills and glyphs |
| R21 | Red | one red, #D70015 / #FF6961, text and rings | the same, as "red ink" | text #D70015, **rings #FF3B30 / #FF453A** | **One red**, `Tone.red` #D70015 / #FF6961, for the now line, late rings, the word "Overdue" and the tab badge |
| R22 | Teal | #006F80 | #007A87 | #008299 | **#006F80 / #40C8E0.** On the grey page, where Today's rows sit: 5.25 : 1; #007A87 is 4.55; #008299 is 4.04 and fails |
| R23 | Orange as a ring | through `Tone.stroke` | #D97800 | #D97800 | #D97800 is 3.16 on a card but **2.84 on the page**. `Tone.stroke` clamps against the page: **#C96D00 / #FF9F0A** (3.3 page, 3.7 card). Orange is never text |
| R24 | Green | deck's right button, Done swipe, widget "NOTHING ELSE" | "done only": a green tick in History | "the Done swipe only" | **The Done swipe only.** Deck right button becomes accent; the widget caption goes (5.2); a finished row is a filled ring in its own colour (R31) |
| R25 | Pink | — | dates and gifts: pink **ring** on gift ideas, pink **wash** tile | a filled heart; saved rings are accent | Pink = a date or gift **tile** (solid) and the Loved heart. A gift idea is a saved thing, so its ring is **accent**, as in Lists |
| R26 | Wash strength | 15 % / 26 % | 15 / 26, but selection 12 / 15 | 15 / 26 | `Tone.wash` **15 % Light, 26 % Dark** for everything, selection included |
| R27 | Greys as drawn | secondary #85858B / #8A8A8E, fill #E9E9EB | #8A8A8E, fill #EFEFF0 | #8A8A8E, field #E3E3E9 | All the same system roles on different backgrounds. One table in 2.4 |
| R28 | Monogram | grey #8E8E93 "DL" | one flat disc #6C6C70 / #636366, white initials | "monogram if none" | People's disc on every tab and client (white on #8E8E93 is 3.3 : 1; on #6C6C70, 5.2) |
| R29 | The Ask glyph | the logo mark | `sparkle.magnifyingglass` | — | **The logo mark wherever Ask is a button.** `sparkle.magnifyingglass` is retired, which also keeps the sparkle to one meaning |
| R30 | Icon tile | bare glyph in the lead slot of its cards | neutral tile (grey fill, dark glyph); pink **wash** tile | **solid** colour, white glyph, "no washed tiles" | Two fills only: **solid** (a list, collection, calendar, date) and **neutral** (a kind of history row). No washed tiles. Today's four cards keep a bare `.title3` glyph, the one stated exception (3.1) |
| R31 | An event outside Today | calendar colour | "events are neutral" (grey `calendar` tile) | — | Solid tile in the **calendar's colour**, white `calendar`: Soccer practice is orange on Today and on Sarah's page. Neutral tile if the brain sends no colour |

### The row

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R32 | Ring, open and done | filled with the page colour; done = filled + white `checkmark` | "no fill" | SF `circle` / `checkmark.circle.fill` | One drawn `CheckRing`: interior is the colour of whatever it sits on (so the spine never shows); done = filled in its own colour with a white `checkmark` |
| R33 | Ring size in a sheet | 28 pt | 24 | 24 | **24 everywhere** |
| R34 | Ring colour | red late, teal promise, orange waiting, list colour, secondary | adds: call-back always red; gift pink | adds: saved accent | One order: red late · teal promise · orange waiting · accent saved · list colour · secondary. A call-back is red because it is late, not because it is a call |
| R35 | A finished to-do's text | secondary + strike-through | meta colour, green tick tile | strike while it waits, then primary with no strike | **Always primary.** Strike-through only while a ticked row still sits among open ones; none where its place already says done (finished group, above the now line, Completed, History) |
| R36 | Long titles | whole on 3 lines, then the short form; never the tiny form | wraps freely; short form after 2 lines beside a button | 3 lines, short, then tiny | Whole on **3 lines** (2 when a button shares the row), then the short form, then keep wrapping. The tiny form is for widgets and the Windows tray only |
| R37 | Meta order | `Overdue · Yesterday · Household`; `You promised · Sarah` | `Today · You promised`; `Expected Mon, Dec 28 · Waiting` | `when · list · who`: `You promised · Household · (S) Sarah` | **status · when · list · who** (3.1). Sarah's page reads `You promised · Today` and `Waiting · Monday` |
| R38 | The word for late | `Overdue` | `2 days late` | `2 late` on the tile; a red date | **"Overdue"** everywhere: `Overdue · Thursday · You promised`; the tile says `2 overdue` (the widget chip already does). Only that word is red; a date is never red |
| R39 | "Earlier today" | grey words, red ring | red words | — | Today's: the ring is red, the words stay grey. "Overdue" means a day has passed |
| R40 | The photo in a meta line | leads the line; text behind it starts at x 133 | none | sits just before the name | **Before the name** (`You promised · (S) Sarah`). Meta text then always starts on the title's edge, and Today's extra x 133 position goes |
| R41 | Dates in words | `Wed Dec 30`; `Mon, Jan 4` | `Mon, Dec 28 · 3:30 PM`; `Today · 11:00 PM` | `Thu, Dec 24`; `Tomorrow, 3:00 PM`; weekday name within six days | Lists': Today / Tomorrow / Yesterday, the weekday within six days, else `Thu, Dec 24`; a time follows a comma. One part, one " · " less: `Today, 11:00 PM`, `Monday, 3:30 PM`, `Wed, Dec 30` |
| R42 | Sparkle | 6 pt after the title; only on things from a message | after a learned fact; before "Added" in History; inside the Ask glyph | 4 pt after; only on things from a message | **4 pt**, accent, one meaning: Second Brain made this from a message. Allowed after a title, after a learned fact, and before "Added …" in History. Nowhere else |
| R43 | Tapping an event | the event sheet (3.7) | "the event's Details sheet" | "its details" from search | Today's event sheet, from every tab |

### Sheets and actions

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R44 | Closing a sheet | glass `xmark`; "Done" must mean one thing | Gifts: `xmark`; forms: Cancel / Save | saved sheet "Edit … Done"; Edit Lists "Done" | A sheet that saves as you go closes with a **44 pt glass `xmark`** ("Close"). Only a form with unsaved input has Cancel / Save. No "Done" text button in the three sections |
| R45 | To-do sheet | pinned `Mark Done` / `Move` bar on every to-do | opens "the item's Details sheet" | existing sheet, unchanged; Apple-only sheet has two 50 pt buttons | Today 3.6 is the sheet for all three tabs; the saved sheet's `Done` / `Loved` pair uses the same pinned bar |
| R46 | Move | bar title "Move"; six rows; the brain's presets: 5:30 PM, 7:00 PM, Sun 7:30 AM, Mon Dec 28 | — | to-do's name + "Move" header; 11:41 AM, 6:00 PM, 7:00 AM, Mon Jan 4; the phone computes for Apple reminders | Today's sheet and Today's values. "Move All" titles it `2 Overdue` |
| R47 | Touch-and-hold menu | Mark Done · Move · Focus on This · Break It Down · Show Message · Edit · Delete | "the same" | Done · Move · Focus on This · Break It Down · Edit · Show Message · Delete | Today's order and "Mark Done" |
| R48 | When a ticked row moves | when the 6 s toast goes | — | 2 s after the last touch; no toast on a list page | **2 s after the last touch, everywhere.** The toast `Done · Undo` (6 s) shows only where the row leaves its place (Today, People, search) and Undo still works after the row has moved |
| R49 | "…" | none in content; iPad menu bar keeps it | kept on menu commands and on `Removing…` | none in content; iPad menu bar keeps it | Allowed **only inside menus** (touch-and-hold, "⋯", menu bar) on a command that opens a dialog. Never on a row, button, placeholder, title or toast: a working button shows a spinner and keeps its word |
| R50 | Prominent buttons | Move It, Mark Done, deck right (green) | "one blue button per page" | Open Link | **One accent-filled control per screen or sheet.** Everything else is neutral |

### Header, search, states

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R51 | Search field | no search | the system field takes the title row's place | our own grey capsule **under** the title, with Cancel | Lists': one `SearchField` (3.7), the same capsule as the add field. The title stays put |
| R52 | Bar title after scrolling a pushed page | — | photo + name, else the photo alone | the whole name, else nothing | The whole name or no name; a person's 20 pt photo stays either way |
| R53 | Empty | a quiet line at the title edge | `person.2`, "No One Yet", prominent capsule | glyph 28 pt tertiary + `.title3.weight(.semibold)`, no button | One state block (3.8). Today's end-of-day sentence is the "quiet line" variant because it is a row of the timeline |
| R54 | Cannot load | `wifi.exclamationmark`, `Can't reach your brain` (`.headline`), prominent `Try Again`, left-aligned | `wifi.exclamationmark`, `Can’t Load People`, `Try Again` | a card: orange `exclamationmark.triangle`, `Couldn't Load`, bordered `Try Again` | The state block: `wifi.exclamationmark`, **`Can’t Reach Your Brain`**, `Try Again`. One string on every tab, in widgets and on Windows |
| R55 | Offline with a saved copy | 44 pt row in the scroll content: `Offline · 5 min ago` + Retry | "the existing strip": `Offline · Saved 2:41 PM` + Retry | 28 pt strip: `Offline · 9:12 AM`, no Retry | One offline row (3.8): scrolls with the page, 44 pt, **`Offline · 2:41 PM`** + `Retry`; `Offline · 2 changes waiting` when something is queued |
| R56 | Capital letters in states | `The rest of today is yours`, `Nothing planned`, widget `All clear` | `No One Yet`; widget `All caught up` | `All Clear`, `Nothing to Get` | Titles, buttons, labels and state names: Title Case on iOS and widgets, sentence case on Windows. A full sentence is sentence case with no full stop. So `Nothing Planned`, `All Clear`, `The rest of today is yours` |
| R57 | Apostrophes and quotes | straight | typographic | straight | Typographic (’ “ ”) in every string the app writes, on every client |
| R58 | Count beside a section header | — | `Needs Attention 2`, `To-Dos 7` | none on the home; counts live on rows | A header count appears only on sections whose rows are things to do. Never on a list of places to go (`Your Lists`, `Saved`, `Everyone Else`) |

### Bottom bar

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R59 | If hiding the edge effect misbehaves | switch to `.contentMargins(.bottom, 68, for: .scrollContent)` | — | — | Keep `safeAreaInset` (it also lifts screens that do not scroll); if `scrollEdgeEffectHidden` will not compile, leave it out and check the screenshot gate. No fallback paints anything behind the bar |
| R60 | Selected-tab pill in Dark | white 14 % | primary 10 % | primary 10 % | 10 % Light, **14 % Dark** |
| R61 | Reduce Transparency, Increase Contrast | "on their own" | "turns opaque" | opaque in the card colour; a 1 pt separator stroke | Lists' wording, for all tabs |
| R62 | The gear's badge | unchanged, #FF3B30 | unchanged | 18 pt capsule | The shared count badge in its red tone (20 pt, `Tone.red`). One red, one badge shape |
| R63 | 320 pt wide screens | — | drawn at 320 | "bar needs 358 pt; the shared spec must fix it" | Under 360 pt wide the four slots are 48 x 44 (capsule 210 wide), so capsule, 14 pt gap and + fit 320 |

### iPad, Windows, widgets, mock-ups

| # | Topic | Today says | People says | Lists says | Resolution |
|---|---|---|---|---|---|
| R64 | iPad sidebar groups | draws SAVED LISTS and PEOPLE on Today | "PEOPLE keeps its name and place; it does not appear and disappear as you change tabs" | "a group is hidden while its own tab is open" (and says People agrees) | **Groups stay put on every tab.** Names wrap, so "Things to remember" is whole without hiding anything |
| R65 | Tapping a to-do on iPad | the inspector, in the side column's place | a form sheet | a form sheet | Same content and same pinned bar. It opens in a pane when the tab has a spare one (Today), otherwise as a form sheet |
| R66 | ⌘F and ⌥⌘N | — | Find Person; Add Someone… | Search Lists; Add to This List | One menu item each, named for the tab in front |
| R67 | Windows column widths | — | navigation 240, list column 300 | navigation 228, list column 280 | Navigation **240** (what `app.slint:834` has); list column **300** on both tabs |
| R68 | Windows teal | keep #0E8C96 / #4CC2C4 | #007A87 | "teal for a promise" | Light **#006F80** (#0E8C96 is 4.0 : 1 on white at 12 px); Dark stays #4CC2C4 (6.4 : 1) |
| R69 | Windows right-click | — | Snooze and Dismiss also on right-click | "no right-click menus exist in this app" | The "⋯" button is the one menu on Windows in this batch |
| R70 | Windows undo | none; click the row again | — | the same toasts as iOS | The in-window banner (it already carries an "Undo" button, `app.slint:468`) for Move and Delete; a tick is undone on its ring |
| R71 | Windows tick box | 18 px round | round | round (audit said keep the square) | **Round, 18 px** |
| R72 | "No to-dos" in a widget | `All clear`; `Nothing waiting` in the medium widget | `All caught up` → `All clear` | `Nothing Due Today` → `All Clear` | One ladder: `Nothing Due Today` → `All Clear` (5.2) |
| R73 | Widget sizes on boards | 158 / 338 x 158 / 338 x 354 | — | 170 / 364 x 170 | The smaller set: that is where text gets cut |
| R74 | Clock on boards | 2:46 PM, Saturday, December 26 | 9:41, with texts "today at 2:27 PM" | 9:41 ("Later Today 11:41 AM") | **2:46 PM on every board.** Sarah then reads `Talked 19 min ago` |
| R75 | How glass is drawn | spelled out | "Liquid Glass, regular" | "translucent, thin bright edge" | Today's 7.0 recipe, once, on the language sheet |

---

## 2. Tokens

### 2.1 Spacing

| Token | pt | Used for |
|---|---|---|
| `Space.hair` | 2 | title to meta |
| `Space.xs` | 4 | sparkle after a title, photo to name, dot to chip text, glyph to label |
| `Space.s` | 8 | between buttons, between chips, header to its card, count after a header, text to trailing |
| `Space.m` | 12 | lead to text, between sibling cards and tiles, title band to first content, last card to the timeline |
| `Space.l` | 16 | page margin, card padding left and right |
| `Space.xl` | 24 | above a section header; iPad margins and gutters |

Nothing in the three sections uses another number, with three stated exceptions: the bar's own geometry (20 pt side margin, 6 pt inset, 2 pt between slots, 2 pt lift), the 10 pt of air above the bar, and the 6 pt above and below a two-line row that falls out of its 56 pt height.

**Guides on a 402 pt phone**

| x | What sits on it |
|---|---|
| 16 | title, strip, tiles, card edges, search and add fields, offline row |
| 32 | section headers, label rows, plain rows, the left edge of every lead slot in a card |
| 80 | first letter of every title and meta line in a card; the line of Today's rail |
| 110 | first letter of every title and meta line on Today's rail |
| 370 | right edge of text, counts and chevrons in a card |
| 386 | card edges, glass circles, event cards, the now rule |

### 2.2 Radii and shapes

| Token | Value | Used for |
|---|---|---|
| `Radius.card` | 24, continuous | cards, tiles, deck cards |
| `Radius.inner` | 14 | event cards on the rail, selection on the bare page, quote boxes |
| `Radius.chip` | 10 | icon tiles, 56 pt pictures, a chip that has had to wrap to two lines |
| Capsule | half the height | every button, chip, field, the now pill, count badges, the bar |
| Circle | — | rings, photos, the selected day, glass toolbar buttons, action circles, the + |

No literal radius anywhere else. Sheets and widgets take the system's shape.

### 2.3 Type ramp

SwiftUI text styles only, SF Pro, no `.rounded`, no `minimumScaleFactor`, no `font(.system(size:))` except to size a symbol. Eight sizes.

| Role | Style | pt / leading |
|---|---|---|
| Page title | system `.inlineLarge` title; `.largeTitle.bold()` when drawn in content | 34 / 41 |
| Person's name (iPhone); tile count | `.title.bold()`; count adds `.monospacedDigit()` | 28 / 34 |
| Section header; item title in a sheet; deck card title; state title | `.title3.weight(.semibold)` | 20 / 25 |
| Row title | `.body` | 17 / 22 |
| Event title; 50 pt button label | `.body.weight(.semibold)` | 17 / 22 |
| Bar title after scrolling; sheet bar title | `.headline` | 17 / 22 |
| Meta, captions, values | `.subheadline`, secondary | 15 / 20 |
| Trailing count | `.subheadline.monospacedDigit()`, secondary | 15 / 20 |
| Label row; banner-card title; capsule button label; tile name | `.subheadline.weight(.semibold)` | 15 / 20 |
| Fold row; text button beside a header | `.subheadline.weight(.medium)`, link ink | 15 / 20 |
| Banner-card second line; action-circle label | `.footnote` | 13 / 18 |
| Chip; name under a face; offline row | `.footnote.weight(.medium)` | 13 / 18 |
| Time in the gutter; gutter word | `.caption.weight(.medium).monospacedDigit()` | 12 / 16 |
| Now pill | `.caption.weight(.bold).monospacedDigit()` | 12 / 16 |
| Weekday in the strip | `.caption2.weight(.semibold)`, uppercase | 11 / 13 |
| Count badge; sparkle | `.caption2.weight(.bold)` | 11 / 13 |

### 2.4 Colour roles

| Role | Code | Light | Dark | Used for |
|---|---|---|---|---|
| Page | `Color(.systemGroupedBackground)` | #F2F2F7 | #000000 | every screen, to every edge |
| Surface | `Color(.secondarySystemGroupedBackground)` | #FFFFFF | #1C1C1E | cards, tiles, sheet groups |
| Fill | `Color(.tertiarySystemFill)` | #EFEFF0 on a card, #E3E3E9 on the page | #323236 on a card, #1C1C1F on the page | neutral buttons, neutral tiles, fields, quote boxes |
| Hairline, spine | `Color(.separator)` | #C6C6C8 | #38383A | separators, the rail |
| Primary text | `.primary` | #000000 | #FFFFFF | titles, labels, anything that carries a time or a place |
| Secondary text | `.secondary` | #8A8A8E on a card, #85858B on the page | #98989F, #8D8D93 | meta lines, counts, captions (3.4 : 1 and 3.1 : 1 in Light, the system's value; no information lives only here) |
| Tertiary | `.tertiary` | #C4C4C7 | #5A5A5E | chevrons, state glyphs |
| Accent | `.tint(.blue)` | #0088FF | #0091FF | the one prominent button, toolbar glyphs, selected tab, sparkle, saved rings and tiles |
| Link ink | `Tone.ink(.accentColor)` | #0066CC | #4DA3FF | blue words: fold rows, `Edit`, `Retry`, `Cancel`, add rows |
| Now and late | `Tone.red` | #D70015 | #FF6961 | now pill, dot, rule; late ring; "Overdue"; today's number; tab badge |
| Promise | `Tone.teal` | #006F80 | #40C8E0 | "You promised"; a promise's ring |
| Needs you | `Tone.orange` | fill #FF9500, stroke #C96D00 | #FF9F0A | review outline (80 %), review count, Waiting On tile, waiting ring |
| Dates, gifts, loved | `Tone.pink` | #FF2D55 | #FF375F | date and gift tiles, the filled heart |
| Done | `Tone.green` | #1E7B34 | #1E7B34 | the Done swipe, nothing else |
| Neutral solid | slate; system grey; monogram | #333D52; #8E8E93; #6C6C70 | #6B7690; #8E8E93; #636366 | Upcoming circle; Someday, Completed; initials disc |
| A calendar's or list's own colour | `Color(hex:)` | as sent | as sent | as a **fill** raw; as a **ring or glyph** through `Tone.stroke`; as a **background** through `Tone.wash` |
| Selection | `Tone.wash(.accentColor)` | #D9EDFF on a card, #CEE2F8 on the page | #153858, #002342 | the open row on iPad |

Text on colour: white on accent, on `Tone.red` in Light (5.4 : 1), on green, pink and the monogram; **black** on orange (9.5 : 1) and on `Tone.red` in Dark (7.4 : 1).

Three functions decide everything else:

- `Tone.wash(c)`: `c` at 15 % in Light, 26 % in Dark.
- `Tone.stroke(c)`: `c` darkened (Light) or lightened (Dark) until it is at least 3 : 1 **against the page colour**, so one value works on a card and on Today's bare rail.
- `Tone.ink(c)`: the same to 4.5 : 1, for words.

Rules: every colour sits beside a word or a shape; no line of text is coloured whole; red appears in exactly two jobs (now, late).

### 2.5 Materials and glass

| Layer | Treatment |
|---|---|
| Floats over scrolling content: the bar capsule, the +, title-row circles, the toast, sheets, the iPad floating + | Liquid Glass, `.regular` (never `.clear`); `.interactive()` on single round buttons; the bar's two shapes in one `GlassEffectContainer` |
| Behind glass | **Nothing.** No colour, gradient, material or scroll edge effect at the bottom. The top edge keeps the system's automatic effect |
| Content: cards, tiles, rows, chips, event cards, fields | Opaque. Never glass, never a material |
| Buttons in content | `.bordered` (neutral fill, primary label) or `.borderedProminent` (accent), capsule. Never `.glass` |
| Shadows | Only the deck card, the one surface that moves |
| Outlines | Only the review card (orange 80 %, 1.5 pt) |
| The `.bar` material | Gone with the old offline strip |
| Widgets | The system's container; washes and solid tiles; no glass of our own |

### 2.6 Icons

SF Symbols only; the logo mark is the one custom glyph and means Ask.

| Where | Size and weight | Colour |
|---|---|---|
| Bottom bar tabs | 21 pt medium | primary; selected = accent |
| The + | 22 pt semibold | accent |
| Title-row glass circles | 17 pt semibold; logo mark 26 pt | primary (logo: accent) |
| Icon tile | 15 pt semibold, `.fill` variant | white on solid; primary on neutral |
| Banner-card lead | `.title3` (20 pt) | weather: palette pairs from `Shared/WeatherSymbol.swift`; plan, learned: accent |
| Action circle (person page) | 20 pt semibold in a 48 pt circle | white on accent (Message); primary on fill (the rest) |
| Row glyph in a sheet | 17 pt regular, centred in the 36 pt slot | accent |
| Chevron | `chevron.right`, `.footnote.weight(.semibold)` | tertiary |
| Fold and finished-group chevrons | `chevron.down` / `chevron.up`, `.footnote.weight(.semibold)` | link ink / tertiary |
| Inline in a meta line | 13 pt regular | secondary |
| State glyph | 28 pt regular | tertiary |
| Sparkle | `sparkle`, `.caption2.weight(.bold)` | accent |

### 2.7 Touch

- Every control has a hit area of at least **44 x 44 pt**, and hit areas never overlap: the 24 pt ring, 34 pt capsule buttons, the 28 pt ✕ on a card, `Edit` beside a header, fold rows.
- A row is at least 44 pt tall.
- Windows: controls 32 px tall, rows at least 36 px, the 18 px ring inside a 32 px target.
- From `.accessibility1` every row restacks (time above title, button under text, tiles one per row); nothing shrinks.

---

## 3. Components

### 3.1 The row (`BrainRow`)

One view draws every row on all three tabs.

```
card edge                                                              card edge
 16 |<- lead slot 36 ->| 12 | Title                        | 8 | trailing | 16
    |  ring 24         |    | .body, primary, wraps        |   | one of:  |
    |  tile 30         |    | Meta                         |   | count ›  |
    |  photo 36        |    | .subheadline, secondary      |   | button   |
    |  glyph .title3   |    |                              |   | ♥        |
 x: 16  32          68   80                                              370  386
 height 44 (one line, ring or no lead) · 52 (one line, photo or tile) · 56 (two lines)
 title to meta 2 · lead centred on the title's first line · separator x 80–370, one pixel
```

| Part | Rule |
|---|---|
| Lead | Exactly one: `CheckRing` 24 (in a 44 x 44 button) · icon tile 30 · photo 36 · bare glyph (Today's banner cards only) · nothing (plain rows) |
| Title | `.body`, primary. Whole on up to 3 lines (2 beside a button), then the brain's short form, then keep wrapping. Sparkle 4 pt after the last word, joined so it never wraps alone |
| Meta | `.subheadline`, secondary, parts joined by " · " in the order **status · when · list · who**. Wraps at a " · "; never drops a part, never cuts a word. Each part starts with a capital |
| Status | `Overdue` (red) · `You promised` (teal) · `Waiting on Sarah` (plain; the ring is orange). At most one coloured word per line |
| When | `Today`, `Tomorrow`, `Yesterday`, the weekday within six days, else `Thu, Dec 24`; a time after a comma; `Earlier today` for an earlier time today (grey, red ring) |
| Who | a 20 pt photo, 4 pt, the name, always last |
| Left out by rule | the date under a day label; the list on its own page; the person on their own page; "Overdue" under an Overdue label |
| Trailing | At most one: count phrase + chevron (`1 open ›`, `12 ›`) · a capsule button · a heart. To-do rows have none |
| Tap | The ring ticks. The rest of the row opens something: a sheet (no chevron) or a page (chevron). No dead rows |

Variants, drawn inside a card:

```
to-do      |  ( ○ )  | Send Sarah the photos ✦               |            | 56
           |         | You promised · Household · (S) Sarah  |            |

event      |  [▦]    | Soccer practice ✦                     |            | 56
           | orange  | Today, 11:00 PM                       |            |

person     |  (ph)   | Dr. Lee’s office                      |  1 open  › | 56
           |         | Provider                              |            |

list       |  [cart] | Groceries                             |       3  › | 52

fact       |  (N)    | Loves fly fishing ✦                   |            | 56
           |         | Nick                                  |            |
           (on Nick's own page the photo and name are left out: a plain row at x 32, 44 pt)
```

The same row on Today's rail, with a gutter in front and no card:

```
 x: 10        62  68  80  92  98  110                                    374  386
    |  4:00 PM |    █████    | ╭ Piano lesson                              ╮ |   event: capsule 24 wide,
    |          |    █████    | │ until 5:00 PM · Ms. Lee's                 │ |   wash card radius 14,
    |          |      │      | ╰                                           ╯ |   text inset 12
    |  5:00 PM |    ( ○ )    |   Pay the water bill ✦                        |   to-do: no card
    |          |      │      |   (S) Sarah                                   |
    gutter 52, right-aligned  lead slot 62–98   title edge 110   text width 276 (to-do), 264 (event)
```

`CheckRing`: 24 pt, 2 pt stroke, interior the colour of the surface behind it. Colour: red late · teal promise · orange waiting · accent saved · the list's colour · secondary, each through `Tone.stroke`. Done: filled in that colour, white `checkmark`. Ticked rows stay in place, struck through, until 2 s after the last touch, then move.

### 3.2 Section header, label row, fold row, finished group

```
section header (on the page)                      24 above · 8 below
 32 | Needs Attention  2                                        Edit | 32
    | .title3 semibold  .subheadline secondary     .subheadline medium, link ink

label row (inside a card)                         36 high · hairline x 32–370 above, except the first
 32 | Monday  Dec 28                                                 |
    | .subheadline semibold primary · second part regular secondary, 8 pt apart

fold row                                          44 high
 32 |   ⌄    | Show All 7                                            |
    | lead   | .subheadline medium, link ink · opened: "Show Less"

finished group (last label row of a card)         44 high · the whole row is a button
 32 | Completed  2                                                 ⌄ | 370
```

- Section headers: Title Case; a count only on sections of things to do (R58); at most one trailing text button; if title, count and button do not fit, the count wraps under the title. "Overdue" is the only coloured header or label, and only the word is red.
- Fold rows open in place. Strings: `Show All 22`, `Show Earlier`, `Show Less`.
- Finished groups: `Completed 2`, `In Cart 3`, `Bought Earlier 12`, `Done 3`, `Removed 4`. Rows inside: filled ring, primary title, no strike-through.

### 3.3 Cards

```
list card: rows edge to edge, no padding of its own        banner card (Today only)
╭──────────────────────────────────────────────╮           ╭──────────────────────────────────────────────╮
│ row                                          │           │16 | lead 36 |12| Title .subheadline semibold │ 12 above
│ ──────────────────────────────────────────── │           │   |         |  | Second line .footnote, 2nd  │ 12 below
│ row                                          │           │   ( Move It ) 8 ( Keep )   34 high, 44 row   │
╰──────────────────────────────────────────────╯           ╰──────────────────────────────────────────────╯
x 16–386 · surface · radius 24 · no stroke, no shadow, no glass · 12 between sibling cards
```

- Four banner cards exist: review (the only outlined card), weather, plan, learned. One per kind, three at most.
- A card never holds a single row under its own header when the header only repeats a property of the row; the group name becomes a label row or the row's meta.
- Deck cards: the same surface, padding 16, the deck's soft shadow.

### 3.4 Chip and count badge

```
chip                                   count badge
( ● Emma’s picture day )   26 high     ( 2 )   20 x 20 min, 6 pt side padding
  7 pt dot · 4 · .footnote medium        .caption2 bold, monospaced digits
  padding 10 x 4 · Tone.wash · capsule   capsule
```

- Chips: primary text on the wash of their colour; flow onto further lines 8 pt apart; never scroll sideways. Ladder: full title, short form, then a two-line radius-10 tag. Used for all-day events only.
- Badge tones: **orange** fill, black digits (to review) · **neutral**: primary fill, page-colour digits (open with a person; 2 pt page-colour ring on a photo, offset 4 right, 2 up) · **red**: `Tone.red` (the gear).
- A plain number in a row is never a badge: `.subheadline`, secondary, monospaced.

### 3.5 Tiles

```
smart tile 179 x 80                         icon tile 30 x 30, radius 10
╭───────────────────────────╮               solid: colour fill, white glyph 15 semibold
│12 (●30)                 6 │ 34            neutral: Fill, primary glyph
│   Today         2 overdue │ 20, 2 below   centred in the 36 pt lead slot
╰───────────────────────────╯
surface · radius 24 · padding 12 · 12 apart · count .title bold · name and status .subheadline semibold
```

- Name primary, status red. If name and status do not fit one line the status drops under the name and both tiles in that grid row grow together.
- Zero: a tertiary `checkmark` in place of the number.

### 3.6 Buttons

| Kind | Size | Look |
|---|---|---|
| Capsule, in a row or card | 34 high, 60 wide at least, 44 x 44 hit area | Fill, primary label `.subheadline.weight(.semibold)`, one word |
| Capsule, prominent | the same | accent fill, white label |
| Large pair (sheet bar, deck) | 50 high, 12 apart, 16 margins | left neutral, right prominent |
| Action circle (person page) | 48 circle, `.footnote` word 4 pt under | Message accent; the rest Fill |
| ✕ on a card | 28 circle of Fill, `xmark`, 44 x 44 hit area | — |
| Title-row button | 44 glass circle, 12 apart, right edge x 386 | system |
| Text button | 44 x 44 hit area | link ink, `.subheadline.weight(.medium)` |

### 3.7 Screen header and search field

```
root screen                                                pushed page
 y 62 | Today                         ( ◔ )  ( ▦ ) | 106    | ( ‹ )                                  ( … ) |
      | 34 bold, x 16       44 circles, 12 apart   |        |                                              |
 y 118| first content                              |        | Household      ← first content row, y 118,   |
                                                            |                  34 bold, wraps              |
scrolled: the title becomes a centred 17 pt semibold inline title over the system's top edge effect

searching (People, Lists)
 y 62  | Lists                                      |
 y 118 | [ ⌕  Search                    ⓧ ]  Cancel | 162   field x 16–312, 44 high, Fill capsule
 y 174 | results card                               |       Cancel .body, link ink; bar hidden with the keyboard
```

- Every root title uses `.toolbarTitleDisplayMode(.inlineLarge)`. No screen has a subtitle on iPhone.
- Trailing circles: Today has Ask and Calendar (plus a back-to-today circle on another day); People has Search and Add Someone; Lists has Search. Never more than three.
- A person's page replaces the name row with photo 64 + name 28 bold + caption, starting at y 118.
- The add field on a list page is the same capsule: leading `plus` in the list's stroke colour, placeholder `Add to Groceries`.
- Windows and iPad keep a search box and ⌘F / Ctrl+F.

### 3.8 States

```
state block (centred in the free space under the header)        quiet line (inside a running layout)
            ⌔   glyph 28, tertiary                              The rest of today is yours
        All Clear                                               .subheadline, secondary, at the text edge
   .title3 semibold, primary · 8 below the glyph
        ( Try Again )   only when there is something to do · 12 below · 44 high capsule

offline row (first row of the scroll content, scrolls away with it)        44 high
 16 | ⌁ Offline · 2:41 PM                                        Retry | 16
    | wifi.slash + .footnote medium, secondary                link ink
```

| State | Glyph | Title | Button |
|---|---|---|---|
| Today, nothing left | — (quiet line) | `The rest of today is yours` | — |
| Today, another day, empty | — (quiet line) | `Nothing Planned` | — |
| People, nobody yet | `person.2` | `No One Yet` | `Add Someone` (prominent) |
| A list, empty | `checkmark.circle` | `All Clear` | — |
| Shopping list, empty | `cart` | `Nothing to Get` | — |
| Saved, empty | the collection's glyph | `Nothing Saved Yet` | — |
| Completed, empty | `checkmark.circle` | `Nothing Completed Yet` | — |
| Search, nothing | `magnifyingglass` | `No Results` | People: `Ask Your Brain` · Lists: `Add to Groceries` |
| Cannot load, nothing saved | `wifi.exclamationmark` | `Can’t Reach Your Brain` | `Try Again` (prominent) |
| Offline, saved copy | offline row | `Offline · 2:41 PM` / `Offline · 2 changes waiting` | `Retry` |
| Loading | the real layout in `.redacted(reason: .placeholder)`; header drawn at once | — | — |

No state has a second sentence. No raw system error is ever shown.

### 3.9 Bottom bar and scrolling beneath it (iPhone)

```
expanded                                                collapsed (after 28 pt of downward scroll)
 y 782 ╔════════════════════════╗        ╔════╗         ╔════╗                          ╔════╗
       ║ [▤]   ⚇    ▦    ⚙²     ║        ║ +  ║         ║ ▤  ║     your list shows      ║ +  ║
 y 838 ╚════════════════════════╝        ╚════╝         ╚════╝                          ╚════╝
       x 20 ............... 270         326 – 382       20 – 76                         326 – 382
       capsule 250 x 56: four 58 x 44 slots, 2 apart, 6 inset · circles 56 · 2 pt above the safe area

end of any list
       last row .......................................  ends y 772
       10 pt of page
 y 782 bar
```

| Rule | Value |
|---|---|
| Behind the bar | **Nothing.** The gradient and block at `SecondBrainApp.swift:303-314` are deleted and not replaced |
| System fade | `.scrollEdgeEffectHidden(true, for: .bottom)` on every tab page; the top keeps its automatic effect |
| End padding | **68 pt** above the bottom safe area (56 glass + 2 lift + 10 air), by `safeAreaInset`, on every screen, expanded or collapsed. No screen adds a spacer of its own |
| At rest | Rows are drawn to the bottom of the screen and show through the capsule, through the + and plainly in the gap |
| Collapsed | Only the selected tab's icon in a 56 pt circle and the +. No selection pill. The 250 pt between them is content |
| Back | 28 pt of upward scroll, reaching the top, or a tap on the circle. Tapping the selected tab's icon at a tab's root scrolls to the top |
| Glass | `.regular`, both shapes in one `GlassEffectContainer`. If icons fight a busy row the fix is a low-opacity `.tint` inside the glass, never a backdrop |
| Selected tab | accent glyph on a capsule of primary at 10 % (14 % in Dark) |
| Taps | The gap passes touches to the rows. A row under the glass is visible; the end padding guarantees it can be scrolled clear |
| Toast | glass capsule, 8 pt above the bar |
| Keyboard | bar hidden |
| Labels | each icon has an accessibility label and Large Content Viewer text |
| Reduce Transparency | both shapes opaque in the surface colour; still nothing behind them. Increase Contrast adds a 1 pt separator stroke. Reduce Motion: the collapse cross-fades |
| Narrow | under 360 pt wide the slots are 48 x 44 |
| Release gate | each tab mid-scroll, Light and Dark, expanded and collapsed, looked at before a release goes out |

### 3.10 Swipe actions

| Row | Swipe right (full swipe) | Swipe left |
|---|---|---|
| To-do | **Done** `checkmark` | **Later** `clock` (opens Move) · **Delete** `trash` |
| A reminder that lives only in Apple Reminders | Done | Later |
| Grocery | Done | **Aisle** `arrow.up.arrow.down` · Delete |
| Saved thing | Done | **Open** `safari` (with a link) · Delete |
| Needs Attention | — | **Snooze** `moon.zzz` · **Dismiss** |
| Removed (on Completed) | **Restore** | — |
| Person, list, tile, event, Completed rows | none | none |

Fills: Done #1E7B34, Delete #D70015, everything else #6C6C70, in both modes, so the white label is always at least 5 : 1. Every swipe is also in the touch-and-hold menu. On Today's rail swipes need iOS 27 (`swipeActionsContainer()`); on iOS 26 the menu is the way.

### 3.11 Touch-and-hold menus

| On | Items, in order |
|---|---|
| To-do | Mark Done · Move · Focus on This · Break It Down · Show Message · Edit · — · Delete |
| Grocery | Mark Done · Move to Aisle · Details · Edit · — · Delete |
| Event | Show Message · Edit · Open Calendar |
| Person | Pin to Top (or Unpin) · Message · Call · Ask About Sarah · Rename or Merge… · — · Remove… |
| List | Add Item · Shopping List ✓ · Hide List |
| Needs Attention | Snooze ▸ Tomorrow / In 3 Days / Next Week · Dismiss |

Only items that apply are shown. Destructive items last, after a divider. Title Case. "…" only here, and only on a command that opens a dialog. On iPad the same menu opens on a secondary click.

### 3.12 Sheets

- `.medium` and `.large` detents, grabber, system background and shape.
- Top bar: an optional leading `Edit`; trailing 44 pt glass `xmark` labelled "Close". Forms use `Cancel` / `Save` instead.
- Content: the same rows and list cards as a page. Label–value rows are plain rows: label `.body` primary, value `.body` secondary; the value moves under the label when both do not fit.
- A sheet about a to-do pins two 50 pt capsules at its foot at every detent: `Mark Done` (prominent) and `Move`.
- Toasts after an action: `Done`, `Moved to Tomorrow`, `Deleted`, `Next: Mon, Jan 4`, each with `Undo`.

---

## 4. Windows mapping

Windows keeps Fluent's idiom (sentence case, 14 / 12 px type, 8 and 4 px corners, a bordered card on Mica) and shares structure, order, colour roles and words. `theme.slint` today is 24 colours and nothing else; the tokens below are added to `Theme` and the literals in `parts.slint` and `app.slint` replaced.

### 4.1 Tokens → `theme.slint`

| iOS token | `Theme` property | Value (light / dark) | Note |
|---|---|---|---|
| Page | `mica` | #EFF3F7 / #202020 | exists |
| Surface | `card` + 1 px `border` | #FFFFFF / #2D2D2D | exists |
| Fill | `ctl`, `hover`, `sel` | exists | — |
| Hairline | `line` | exists | — |
| Primary / secondary / tertiary text | `text` / `sub` / `faint` | exists | `faint` never under 12 px |
| Accent and link ink | `accent` | #005FB8 / #60CDFF | already passes as text; one token serves both |
| `Tone.red` | `red` | #C42B1C / **#FF6961** | add the dark value (2.9 : 1 on #202020 today) |
| `Tone.teal` | `teal` | **#006F80** / #4CC2C4 | light value changes |
| `Tone.orange` | `orange`, `orange-border` | exists | review outline, waiting ring |
| `Tone.pink` | **`pink`** (new) | #D30F45 / #FF6482 | dates, gifts, loved |
| Monogram | **`avatar`** (new) | #6C6C70 / #636366 | replaces the eight tints in `present.rs` |
| `Tone.wash(c)` | **`wash-alpha`** (new) | 0.15 / 0.26, used as `c.with-alpha(Theme.wash-alpha)` | replaces `green-bg`, `orange-bg`; events take their calendar's colour through `Entry.color` |
| Selection | `sel` + 3 px `accent` bar | exists | the Windows idiom, kept |
| `Space` | **`s1`…`s5`** (new) | 4, 8, 12, 16, 24 px | replaces 6, 10, 14 |
| `Radius` | **`r-card` 8, `r-block` 6, `r-ctl` 4** (new) | px | strays 2, 5, 9, 10, 12, 13 go; pills are `height / 2` |
| Type ramp | **`f-title` 28, `f-subtitle` 20, `f-body` 14, `f-caption` 12** (new) | px; semibold 600 for emphasis | 11, 13, 15 and 18 px go |
| Scrim, shadow, error wash | **`scrim`, `shadow`, `error-bg`** (new) | #00000030; existing drop-shadow colour; #FDE7E9 / #44272A | the literals at `app.slint:914` and the five scrims |

### 4.2 Components → `parts.slint` and `app.slint`

| iOS component | Windows | Change |
|---|---|---|
| `BrainRow`, to-do | `ItemLine` (`app.slint:298`), `TodoRow` (`parts.slint:291`) | min 40 px; round ring; title `f-body`, `wrap: word-wrap`, no `overflow: elide`; meta `f-caption` **under** the title in the same order (status · when · list · who), status word as its own coloured `Text`; 20 px photo; sparkle after the title |
| `CheckRing` | `CheckSquare` (`parts.slint:141`) → `CheckRing` | 18 px circle, 2 px border, same colour order; done = filled; title at 60 % while it waits (Slint has no strike-through) |
| The rail | `TimelineRow` (`parts.slint:190`) | to-dos are ring rows, not bordered cards; events a 3 px bar and wash in `Entry.color`; one-line 28 px kind for what is behind you; `Due now`, `All day`, `Anytime` in the time column |
| Person and list rows | the rows in the People and Lists columns | 36 px one line, 52 px two lines; selected = `sel` + 3 px accent bar; names wrap |
| Photo | `Avatar` (`parts.slint:163`) | neutral default `Theme.avatar`; loads the same picture as iOS |
| Section header | `SectionTitle` (`app.slint:223`) | `f-body` semibold + `Caption` count; sentence case; no uppercase 12 px headers |
| Label row | new `GroupLabel` | 28 px, `f-caption` semibold in `text`, `line` above |
| Fold row, finished group | an expander row | `Show all 22`, `Show earlier`, `In cart 3` |
| Card | `Card` (`parts.slint:82`) | unchanged: `r-card`, 1 px border |
| Chip | new `ChipTag` from the `Chip` struct | 24 px pill, wash, 12 px text; all-day chips one per line (Slint has no flow layout) |
| Count badge | new `Badge` | 18 px pill, 11 → **12 px** semibold |
| Smart tile | a row in the left column | glyph, name, `2 overdue` in `red`, count; no tile |
| Icon tile | `Icon` (`parts.slint:70`), 16 px | a different glyph per row, tinted through the stroke rule |
| Capsule button | `FButton` (`parts.slint:96`) | 32 px, `r-ctl`; one accent button per page |
| Title-row glass circles | header `FButton`s | — |
| Screen header | `PageTitle` (`app.slint:242`) | `f-title` semibold; a subtitle only on Today |
| Search and add field | `Field` (`parts.slint:339`) | 32 px, `r-ctl`, placeholder `Search` / `Add to Groceries`; Ctrl+F |
| State block | centred `Icon` 28 px in `faint`, `f-body` semibold title, one `FButton` | the same strings in sentence case |
| Offline row | a `Caption` row at the top of the pane | `Offline · 2:41 PM` |
| Sheets | the details pane and flyouts | to-do pane: `Mark done`, `Move` (a flyout with the six choices); event pane rows |
| Swipes | hover and focus buttons; the row's "⋯" | `Move`, `Delete`, `Aisle`, `Open`; no right-click menus |
| Toast and Undo | the in-window banner (`app.slint:468`) | `Moved to tomorrow · Undo`, `Deleted · Undo`; a tick is undone on its ring |
| Bottom bar | `NavItem` (`app.slint:159`) in the 240 px pane | not applicable |
| Columns | — | navigation 240, list column 300, the pane takes the rest; two columns inside a pane from 700 px |
| Tray | `TrayFlyout` (`app.slint:3493`) | rows wrap; `Later today`, `Due now`; `The rest of today is yours`; `Add to Groceries` |

---

## 5. Widget rules

Widget layouts are not being redesigned. These rules cover words, colours and fit.

### 5.1 No text is ever cut

1. **No bare `lineLimit`.** Every text in the widget target is one of: a title through `titleForms` (full, short, tiny); one of our own phrases through `FitPhrase` (a ladder of whole forms, longest first, picked with `ViewThatFits(in: .vertical)`, each `.fixedSize(horizontal: false, vertical: true)`); or a detail line through a ladder that drops whole parts.
2. **The last form of every ladder fits one line at 116 pt** (the content width of the smallest small widget, 148 pt) at `.headline`, or is allowed two lines. `FitLine`'s last candidate stops truncating: it wraps.
3. **Detail lines drop parts, never letters**: `in 42 min · until 4:15 PM · Riverside Park` → without the place → `in 42 min`. `70% rain at 11 PM` → `70% rain`.
4. **No `minimumScaleFactor`**; nothing under 11 pt.
5. **A count of zero draws no chip.** A chip reading `0` says nothing and costs the 25 pt the sentence needs.
6. **Fixed-width columns size themselves**: the time column is `.fixedSize()`, not 38 pt.
7. **Same words and colours as the app**: `until 5:00 PM · Ms. Lee's`; rings in `Tone.red` / `Tone.teal` / the list colour through `Tone.stroke`; no coloured lines of text; weather glyphs in the palette pairs, never `.multicolor`; Title Case for labels, sentence case for sentences.
8. **Meaning never rests on colour alone** (tinted and clear appearances remove it): the accent group is marked with `widgetAccentable`.
9. **A widget snapshot test** is added to CI: every family at the smallest phone, default text size and one accessibility size, in the nothing-left state. A snapshot that shows "…" fails.

### 5.2 Nothing left today: the exact strings

The green `NOTHING ELSE` caption is removed on every family. It says what the sentence under it says, it is the only green outside the Done swipe, and without it the whole sentence fits the small widget: 40 (date) + 6 + 44 (two lines) + 6 + 19 (chips, when any) = 115 of 126 pt.

Three ladders, used everywhere:

- **S** (nothing else is on today): `The rest of today is yours` → `Today is yours` → `All Clear`
- **D** (no to-dos due): `Nothing Due Today` → `All Clear`
- **T** (an empty schedule column beside a card that already carries S): `Nothing Scheduled` → `All Clear`

| Widget | Family | What it shows when nothing is left | Expected at the default size |
|---|---|---|---|
| Today | Small | date; **S** in `.headline`; chips only for counts above zero | `The rest of` / `today is yours` |
| Today | Medium | left: date; **S**. Right: `TO-DOS` and **D** in `.subheadline` secondary | `The rest of today` / `is yours` · `Nothing Due Today` |
| Today | Large and iOS 27 tall | header; `SCHEDULE` and **S**; `TO-DOS` and **D**, both `.subheadline` secondary | whole, one line each |
| Today | Extra large (iPad) | next card: **S**. Schedule column: **T**. To-Dos column: **D** | `The rest of today is yours` · `Nothing Scheduled` · `Nothing Due Today` |
| Today | Lock Screen rectangular | `All Clear`, `.headline` | `All Clear` |
| Today | Lock Screen inline | `All Clear` (today: "0 to-dos left") | `All Clear` |
| Today | Lock Screen circular | the full gauge with `checkmark`, no "0" | — |
| Up Next | Small | date; **S** in `.headline` (not `.title3`) | `The rest of` / `today is yours` |
| Up Next | Medium | **S** alone; the `LATER` column is not drawn. With a next event and nothing after it, `LATER` shows `Nothing Else` | `The rest of today` / `is yours` |
| Up Next | Lock Screen rectangular | **S**, `.headline` | `The rest of today` / `is yours`; `Today is yours` at larger text |
| To-Dos | every Home Screen size | **D**; also when only faded older items remain, with the existing `+N more` | `Nothing Due Today` |
| To-Dos | Lock Screen rectangular | `All Clear` | `All Clear` |
| Week | all | an empty day draws nothing | — |
| List (new) | all | `Nothing to Get` → `All Clear` | `Nothing to Get` |
| People (later batch) | all | the next date; else `All Caught Up` → `All Clear` | — |

Elsewhere the same sentence: Today's end-of-day line, the Windows timeline and tray note, and Siri ("The rest of today is yours.").

Other fixed strings: offline `Can’t Reach Your Brain` → `Offline`; setup `Paste your code in Edit Widget` → `Paste your code` (an instruction is a sentence); in progress `NOW · until 11:45 PM` → `NOW`.

Which rung each family lands on is arithmetic until the snapshot test exists.

---

## 6. Amendments

Edits each final spec needs. Geometry edits move things by 2 to 14 pt; none changes what a screen contains.

### 6.1 `final-today.md`

- **R1, R2 (3.2, 7.1):** week strip y 118–174; cards from 186, 12 apart; review 186–268; weather 280–388; all-day row 400–428; Coffee with Jen 428–472; now line 472–502; due rows from 502; Piano lesson 726–792; no-cards timeline starts at 186. Everything is 14 pt lower than written. Restate the claim honestly: at 402 x 874 the now line and all four due rows are clear and Piano lesson's two text lines end at 779, 3 pt above the glass, with the card's lower edge under it; at 390 x 844 its title lies at the bar's top edge.
- **R3 (3.2a):** three circles are 156 pt, not 148; the other-day title has 206 / 194 / 179 / 124 pt. `Wed, Dec 30` fits only at 402; narrower phones show `Dec 30`.
- **R5 (3.1 guides):** time edge 62, title edge 110; event card padding 12 / 12; text widths 276 (to-do) and 264 (event); "three guides carry text (16, 80, 110)". Delete the two "honest" extra positions: chip text is at 119 and the x 133 meta position goes with R40.
- **R40, R37 (3.2d meta table):** the photo moves in front of the name: `You promised · (S) Sarah`, `Earlier today · (S) Sarah`, `Waiting on (S) Sarah`, `Overdue · Yesterday · You promised · (S) Sarah`.
- **R41:** `Wed Dec 30` → `Wed, Dec 30` in 3.2a, 3.5 and 3.12.
- **R42:** sparkle gap 6 → 4 (7.0).
- **R16:** review count `.caption2.weight(.bold)`, 20 x 20 min (3.1, 3.2c).
- **R19, R20 (3.1, 7.0):** accent #0088FF / #0091FF; fold rows, `Retry` and `Edit` in link ink #0066CC / #4DA3FF.
- **R28 (7.0):** Dr. Lee's office is white "DL" on #6C6C70.
- **R24, R50 (3.8, 7.0):** deck right button is accent `.borderedProminent`, not green. Delete "Green (deck right button…)" from the colour table.
- **R13 (3.2d, 3.10, 3.12):** `5 More` → `Show All 22` (the group's total); chevron in the lead slot, label at x 110.
- **R35 (3.1 type table, 3.2d, 3.3):** a ticked title stays primary; struck through only while it sits among open rows (just ticked, or ticked ahead of its time). Rows above the now line are not struck.
- **R48 (3.3):** the row moves 2 s after the last touch, not when the toast goes; the toast keeps its 6 s.
- **R33, R15 (3.6, 4.1):** ring 24 pt in the sheet header and the inspector; inspector title `.title3.weight(.semibold)`.
- **Avatar sizes (3.6, 3.8):** the person row in the sheet and the Up Next rows use the 36 pt photo in a 52 pt row; no 28 pt photo.
- **R53–R56 (3.10, 3.12, 4.2, 4.3):** `Nothing planned` → `Nothing Planned`; error is the centred state block with `Can’t Reach Your Brain`; offline row reads `Offline · 2:41 PM`.
- **R59 (3.11):** replace the `.contentMargins` fallback with "leave the modifier out and check the gate".
- **R60–R63 (3.11):** add the Reduce Transparency and Increase Contrast lines, the 48 pt slots under 360 pt, and the gear badge in the shared badge's red tone (the spec says it is unchanged).
- **R9 (4.1):** timeline column cap 640, not 600.
- **R68, R70 (4.2):** `Theme.teal` light becomes #006F80; Move and Delete use the banner's Undo, so only the tick is "click again".
- **R72, 5.2 (4.3, 7.6):** remove the `NOTHING ELSE` rung; the ladder is three rungs; `Nothing waiting` → `Nothing Due Today`; `Nothing scheduled` → `Nothing Scheduled`; `All clear` → `All Clear`; no `0` chip; frame 6A reads `The rest of` / `today is yours`; frame 6G shows the whole sentence on two lines; frame 6D has no green caption; inline reads `All Clear`.
- **R57:** typographic apostrophes in every drawn string (`Emma’s picture day`, `Ms. Lee’s`, `Dr. Lee’s office`).
- **3.14:** replace with a pointer to this document.

### 6.2 `final-people.md`

- **R1 (3.3, 7.3):** the person header starts at y 118, not 114; everything below moves 4 pt.
- **R6 (3.0, 3.1):** a person row with no caption is 52 pt, not 44.
- **R22 (3.0, 3.10, 7.0, 4.2):** teal ink #006F80 (Windows too). **R23:** orange stroke #C96D00.
- **R37, R38, R39 (3.1 table, 3.3, 4.3):** `2 days late · You promised` → `Overdue · Thursday · You promised`; `2 days late · Waiting on Sarah` → `Overdue · Thursday · Waiting on Sarah`; `Today · You promised` → `You promised · Today`; `Expected Mon, Dec 28 · Waiting` → `Waiting · Monday`; "Earlier today" is grey with a red ring, not red ink. Widget second lines: `Overdue · You promised` → `Overdue`.
- **R41 (3.0 "A date", 3.3):** `Today · 11:00 PM` → `Today, 11:00 PM`; `Mon, Dec 28 · 3:30 PM` → `Monday, 3:30 PM`. `Jan 4 · In 9 days` stays (two parts).
- **R34 (3.3):** the call-back ring follows the shared order (red because it is late); the gift-idea ring is accent, not pink.
- **R30, R31 (3.3, 3.5, 7.0):** the gift and date tile is solid pink with a white glyph; delete "Pink wash"; event rows in Coming Up use a solid tile in the calendar's colour (needs `color` on `coming_up[]`; neutral tile until then).
- **R35, R24 (3.3 History):** a Done row leads with a filled ring and a primary title; delete green ink from the role table.
- **R12 (3.3):** History's day names and "Likes" are label rows (primary, semibold, hairline above).
- **R13 (3.1, 3.3):** `Show All 5` and `Show Earlier` use the fold row: `.subheadline.weight(.medium)`, chevron in the lead slot, label at x 80.
- **R29 (3.3, 3.5):** the Ask circle and the Gifts sheet's Ask row show the logo mark; `sparkle.magnifyingglass` goes.
- **R17 (3.0):** initials are SF Pro semibold, not `.rounded`.
- **R26 (4.1):** the selected row's wash is 15 % / 26 %.
- **R43 (3.3):** Coming Up events open Today's event sheet.
- **R45 (3.3):** to-do rows open the shared sheet with the pinned `Mark Done` / `Move` bar.
- **R51 (3.2):** search uses the shared field under the title (y 118–162) with `Cancel`; the title row does not change; delete the `.searchable` build note and its fallback.
- **R49 (3.9):** `Removing…` becomes a spinner on the `Remove` button.
- **R54, R55 (3.8):** `Can’t Load People` and `Can’t Load Sarah` → `Can’t Reach Your Brain`; the offline strip becomes the offline row, `Offline · 2:41 PM`.
- **R56 (4.3):** `All caught up` → `All Caught Up`; `All clear` → `All Clear`.
- **R66, R67, R69 (4.1, 4.2):** ⌘F and ⌥⌘N are the tab's Find and Add; Windows has no right-click menus in this batch; the 300 px column is confirmed for Lists as well.
- **R74 (7.0 and every board):** the status bar reads 2:46; Sarah's caption reads `Talked 19 min ago`.
- **Face name gap:** photo to name 8 pt, not 6.

### 6.3 `final-lists.md`

- **R2, R7 (3.1, 3.2, board 1):** tiles 179 x 80, padding 12, 12 apart (rows y 118–198 and 210–290); cards 12 apart. Home geometry: Your Lists header 314–339, card 347–503; Saved header 527–552, card 560–664; Completed 676–728; 54 pt to spare above the bar.
- **R4 (3.2, board 1):** on list, saved and Completed rows the tile is centred in the 36 pt slot (x 35–65), the name starts at x 80, separators run x 80–370.
- **R1 (3.1 page header, 3.5–3.9):** the page name is at y 118–159; add field 171–215; card from 227.
- **R6 (3.7):** grocery rows are 44 pt (25 items in 10 aisles: 1,460 pt).
- **R8 (3.11):** ring 24 → 36, tile 30 → 45, photo 20 → 30.
- **R21, R22, R23 (colour table):** delete "Late — ring #FF3B30 / #FF453A" (one red, #D70015 / #FF6961); teal #006F80; orange ring #C96D00.
- **R38 (3.1, 3.2, 3.5, 3.6, 3.14, 4.2):** `2 late` → `2 overdue` on the tile and on Windows; under an "Overdue" label the date is grey, the label and ring are red; a late row outside that label reads `Overdue · Thu, Dec 24 · Household`.
- **R36 (3.1, 3.12):** delete "then the tiny form" for rows.
- **R32 (3.1):** `CheckRing` is drawn, not `circle` / `checkmark.circle.fill`.
- **R14, R20 (3.2, 3.3, 3.4):** `Edit`, `Cancel`, `Hide`, `Show` in link ink; `Edit` is `.subheadline.weight(.medium)`.
- **R44, R45 (3.4, 3.10):** Edit Lists and the saved sheet close with the glass `xmark`, not "Done"; the saved sheet's `Done` / `Loved` pair is the pinned bar; the Apple-only sheet is Today 3.6's.
- **R46 (3.10):** the Move sheet is Today's: bar title `Move`, the brain's presets for both kinds of to-do, values `5:30 PM`, `7:00 PM`, `Sun, 7:30 AM`, `Mon, Dec 28`. Delete "On Today it keeps its other rows".
- **R47 (3.1, 3.7):** menu order Mark Done · Move · Focus on This · Break It Down · Show Message · Edit · Delete; "Done" → "Mark Done" in menus.
- **R54, R55 (3.7, 3.11):** the error card becomes the state block with `Can’t Reach Your Brain`; the 28 pt strip becomes the 44 pt offline row with `Retry`; `Offline · 9:12 AM` → `Offline · 2:41 PM`.
- **R51 (3.3):** the search field sits at y 118–162.
- **R64 (4.1, board 5):** delete "a sidebar group is hidden while its own tab is open"; SAVED LISTS and PEOPLE stay on every tab, names wrapping.
- **R67 (4.2, board 6):** navigation 240 px, list column 300 px, pane from x 540.
- **R70 (4.2):** Windows shows `Undo` in the banner for Move and Delete only.
- **R73 (4.3):** draw the List widget at 158 x 158 and 338 x 158.
- **R25 (3.8):** note that a gift idea's ring is accent on a person's page too.
- **R74 (every board):** status bar 2:46; `Offline · 2:41 PM`; "5 today" stays illustrative.
- **R57:** typographic apostrophes (`Dr. Lee’s office`, `Emma’s records`, `Open Sarah’s Message`).

### 6.4 Shared, built once

- `Design/Tokens.swift` (`Space`, `Radius`, `Size`, `Tone` with `wash`, `stroke`, `ink`), `BrainRow`, `CheckRing`, `FitTitle`, `LabelRow`, `FoldRow`, `StateBlock`, `OfflineRow`, `SearchField`, `CountBadge`, `IconTile` (solid, neutral), the to-do sheet, the Move sheet, the event sheet, `PhoneBar`.
- `docs/PARITY.md`: update "Bottom bar" and "Short titles"; add one row, "One row, header, card and state on every client".
- `audit-design-system.md` 8.6: the chip token becomes `.footnote.weight(.medium)`, 10 x 4, primary text (Today's measured chip); `CountBadge` minimum 20 pt.

---

## 7. Board list

In the order the owner should look at them. iPhone frames are 402 x 874 pt, iPad 1210 x 834 (portrait 834 x 1210), Windows 1280 x 800 px. Every frame: 2:46 PM, Saturday, December 26; demo names only; no string ends in "…"; nothing behind the bar.

| # | Board | Frames and sizes | What it is for | Source |
|---|---|---|---|---|
| 1 | **The three tabs, side by side** | Today, People, Lists at 402 x 874, Light, in one row; under them the three current screenshots (`02`, `08`, `11`) at half size | The same title row, the same first line of content, the same bar on all three | new, shared |
| 2 | **Bottom bar** | four frames 402 x 874: Lists › Household mid-scroll, bar expanded · the same, collapsed · scrolled to the end, last row 10 pt above the bar · the same in Dark. One crop of `03` as "before" | Content beneath the glass, no fade, the end padding | new, shared |
| 3 | **Today — iPhone** | 402 x 874, Light | The main screen | Today 7.1, as amended |
| 4 | **Today — scrolled and the sheets** | seven frames: scrolled to the end, bar collapsed · to-do sheet · Move · event sheet · 4:30 PM during Piano lesson (crop 402 x 220) · 390 x 844 and 375 x 667 · largest standard text | The rest of the day; what a tap opens | Today 7.2 (2A–2G) |
| 5 | **Today — Dark** | 402 x 874 | Colours hold in Dark | Today 7.3 |
| 6 | **People — iPhone** | 402 x 874, Light; second frame "a fuller household" | The tab | People 7.1 and 2b |
| 7 | **People — Option B** | 402 x 874, Light: the sections kept (Family, Providers…) | People decision 1 says both must be shown; no board exists for B | new, from People section 5 |
| 8 | **People — Sarah's page** | 402 x 874, Light: top of the page; second frame: the Gifts sheet | What is open with one person | People 7.3; sheet from 3.5 |
| 9 | **People — Sarah's page scrolled** | 402 x 874, Light, bar collapsed; second frame: the People tab in Dark | History; content beneath the bar | People 7.2; Dark is new |
| 10 | **Lists — iPhone** | 402 x 874, Light; second frame in Dark | The home | Lists board 1; Dark is new |
| 11 | **Lists — Upcoming and Search** | two frames 402 x 874 | One card with day labels; search | Lists board 2 (2A, 2B) |
| 12 | **Lists — Household** | 402 x 874 at rest, Light; scrolled with the bar collapsed, Dark | A to-do list | Lists board 3 (3A, 3B) |
| 13 | **Lists — Groceries** | 402 x 874 at rest; mid-shop, scrolled, bar collapsed | The shopping list | Lists board 4 (4A, 4B) |
| 14 | **Lists — Saved things** | three frames 402 x 874: Places to try · Watch & read with Loved and Done · the saved sheet | Lists decision 3 cannot be answered without it; no board exists | new, from Lists 3.8 and 3.10 |
| 15 | **One to-do, everywhere** | "Send Sarah the photos" as three crops 402 x 120 (Today's rail, Lists › Today, Sarah's page), then the to-do sheet and Move at 402 x 874 | One row and one sheet on every tab | new, shared |
| 16 | **States** | six crops 402 x 437: Today with nothing left · a list, All Clear · People, No One Yet · cannot load · offline row · loading | One empty, error, offline and loading design | new, shared |
| 17 | **iPad — Today** | 1210 x 834 landscape · inspector open (the right 430 pt) · 834 x 1210 portrait at half scale | The timeline never moves | Today 7.4 (4A–4C) |
| 18 | **iPad — People** | 1210 x 834; second frame: the detail pane at 746 pt in two columns | Someone always selected; white cards | People 7.4 |
| 19 | **iPad — Lists** | 1210 x 834, Household selected; optional second frame: Groceries as aisle cards | A list open on arrival | Lists board 5 |
| 20 | **Windows — Today** | 1280 x 800 | The same day, the same words | Today 7.5 |
| 21 | **Windows — People** | 1280 x 800 | Photos, search, buttons | People 7.5 |
| 22 | **Windows — Lists** | 1280 x 800, columns 240 / 300 / 740 | Round ticks, wrapping text | Lists board 6 |
| 23 | **Widgets — nothing left today** | Today small 158 x 158 (plus its two fallbacks) · Today medium 338 x 158 · Today large 338 x 354 · Up Next small 158 x 158 · To-Dos small 158 x 158 · Lock Screen rectangular 160 x 72 for Today and Up Next · inline 234 x 26 · one normal afternoon (Today small and large) for comparison | "The rest of tod…" can no longer happen | Today 7.6, as amended by 5.2 |
| 24 | **Widgets — Groceries and Add to List** | List small 158 x 158 · medium 338 x 158 · a long list name, small · the Control Center button | Lists decision 4 | Lists 4.3 |
| 25 | **The design language sheet** | one canvas 1600 x 1200, Light and Dark halves: the type ramp · colour roles · the row and its five variants · header, label, fold and finished-group rows · list card and banner card · chip and badges · tiles · buttons · field · state block · glass recipe | The reference for whoever builds it; the owner can skip it | new, shared (sections 2 and 3) |

Not drawn now: the People widget and "Birthdays & Dates" (People's second batch).

---

## 8. Top 10 things the owner will notice

1. **Nothing is cut off.** No "…" on any tab, widget or the Windows app. Long titles wrap; Sarah's whole sentence shows on the review card; "Things to remember" is whole in the iPad sidebar.
2. **The bottom bar has nothing behind it.** Your day, your people and your lists scroll under the glass. When the bar shrinks you really do get the room, and the last row always comes to rest just above it.
3. **The three tabs start the same way.** "Today", "People" and "Lists" sit in the same spot with their round buttons beside them, and the first thing under each title starts on the same line. Switching tabs no longer makes the page jump.
4. **A to-do looks the same everywhere.** The same ring, the same line under it, the same swipe (right for Done, left for Later or Delete) on Today, on Sarah's page and in every list. Tapping one opens the same sheet with Mark Done and Move at the bottom.
5. **Red means two things only: now, and overdue.** The word "Overdue" is red and the ring is red; the rest of the line is ordinary text. Teal is only "You promised". Whole red and teal lines are gone.
6. **Everything says "Overdue".** Not "late" in one place, "2 days late" in another and a red date in a third.
7. **Buttons are quiet.** Grey capsules with black words, and one blue button on a screen at most. The pink "Gifts" pill and the four big blue tiles on Sarah's page are gone.
8. **The home screen widget finishes its sentence.** "The rest of today is yours" on two lines; on very large text, "Today is yours". The green "NOTHING ELSE" above it is gone because the sentence already says it.
9. **Lists and people are tidier inside.** One white card with slim labels in it, not a bold heading and a separate white pill for every aisle, day or person. Three groceries take a little over half the room they take now.
10. **Ask, photos and "nothing here" look the same wherever they appear.** Ask is always the blue ring. Someone with no photo always gets the same grey circle with white initials. An empty list, a lost connection and working offline each have one design and one short line.
