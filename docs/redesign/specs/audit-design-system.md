# Design-system audit: Today, People, Lists

Scope: `ios/SecondBrain/Design/*.swift`, the tab shell (`App/SecondBrainApp.swift`, `App/IPadShell.swift`), the row/section code of `Screens/TimelineView.swift`, `PeopleView.swift`, `PersonPage.swift`, `ListsView.swift`, `ListPages.swift` (plus the cards Today pulls in from `WeatherViews.swift`, `PlanViews.swift`, `LearningViews.swift`, `IPadToday.swift`), `ios/SecondBrainWidgets/*.swift`, `windows/ui/theme.slint` + `parts.slint` (+ the shared components at the top of `app.slint`), `SecondBrainKit/TitleForms.swift`, `docs/PARITY.md`.

Screenshots opened and measured: 02, 03, 08, 09, 11, 12, 13b, 24, 24b, 25, 52, 60, 63, 65, 34 in `the CI screenshot artifact (secondbrain-screenshots-84)`. iPhone shots are 1206 x 2622 px = 402 x 874 pt @3x; every point value below marked "measured" was taken from those pixels. The three iPad shots are stored rotated 90 degrees.

Two things I could not verify by looking:

- **No screenshot in the set shows a rendered widget.** `34-widget-setup.png` is the Settings > Widgets & Share page (a "Copy Connection Code" row and a "Hide Others' Overdue After / 3 Days" picker). Everything in section 5 is from code plus a height budget I worked out by hand; it has not been checked against a real Home Screen.
- Nothing was built or run. SwiftUI API names for iOS 26 in section 4 need a CI build to confirm.

---

## 1. Tokens in use

### 1.1 What `Design/` actually defines

`Design/` defines **three radii, one custom colour, one colour function, two symbol functions and six small views**. There is no spacing scale, no type ramp, no colour-role names, no card modifier and no chip used by the three sections. Everything else is written inline at the call site.

| Token | Defined | Value | Used in Today / People / Lists | Deviations |
|---|---|---|---|---|
| `Radius.card` | `Components.swift:404` | 24 | Today cards (`TimelineView.swift:389-390`, `WeatherViews.swift:39`, `PlanViews.swift:448`, `LearningViews.swift:132`), Lists tiles (`ListsView.swift:223`), saved cards (`ListPages.swift:387-388`), Remove sheet (`PeopleView.swift:335`), iPad side cards (`IPadToday.swift:205,215`) | System inset-grouped sections (all of People, Person, Lists rows) use the system radius, which renders slightly rounder than 24 next to the custom cards in screenshot 11 (tiles vs. "Your Lists" card). |
| `Radius.inner` | `Components.swift:406` | 14 | Week-strip selected day (`TimelineView.swift:325`), event block (`:816`), reminder selection tint (`:902`) | Literal `14` instead of the token: `PersonPage.swift:182,184,189` (Message/Call/Ask/Add buttons), `QuickWidgets.swift:129`. |
| `Radius.chip` | `Components.swift:408` | 10 | Now-line time pill (`TimelineView.swift:717`), all-day chip (`:744`), Coming Up icon tile (`PersonPage.swift:210`) | `IconTile` uses `size * 0.28` = 8.96 at 32 pt (`Components.swift:434`); chat bubble 18 (`PersonPage.swift:451`); widget "today" column 10 literal (`TodayWidget.swift:1260`); `LearningViews.swift:309` uses `size * 0.3`. |
| `Color.slate` | `Components.swift:16` | rgb(0.20, 0.24, 0.32) | Someday tile (`ListsView.swift:124`) | Only custom colour in the app. |
| `Color.category(_:)` | `Components.swift:18-26` | event red, saved orange, promise teal, waiting **blue**, to-do green | Only `Rows.swift:64,111` (the non-check leading icon in `ReminderRow`, and the detail sheet) | Today does its own mapping (`TimelineView.swift:944-954`: promise teal, late red, else calendar hex). "Waiting" is blue here but **orange** on the Lists tile (`ListsView.swift:123`) and in People's attention tint (`PeopleView.swift:166`). Events are red here but drawn in the calendar colour, default green, on Today (`TimelineView.swift:794`). |
| `Color(hex:)` | `Components.swift:8-13` | calendar / list colours from the Mac | Today blocks, rings, all-day chips; list icon tiles and circles | Duplicated as `Color(widgetHex:)` in `TodayWidget.swift:1008-1015`. |
| `Symbols.item` / `Symbols.status` | `Components.swift:29-51` | SF Symbol per item kind / message status | `Rows.swift` only | Today and Lists pick symbols inline (`ListStyle.symbol`, `ListsView.swift:178-188`; literals in `PersonPage.swift:207`). |
| `AvatarView` | `Components.swift:56-92` | grey gradient circle (white 0.72 to 0.56), initials at 0.4 x size rounded semibold | all three | **14 different sizes**: 18 (`TimelineView.swift:935`), 20 (`ListPages.swift:119,365`), 22 (`IPadShell.swift:52`, `TimelineView.swift:660`), 24 (`ListPages.swift:35`), 26 (`TimelineView.swift:431`), 32 (`:500`), 34 (`PeopleView.swift:194,389`), 36 (`TimelineView.swift:375`), 38 (`PeopleView.swift:111`), 40 (default), 48 (`PeopleView.swift:319`), 64 (`:231`), 72 (`PersonPage.swift:113`), 96 (`PeopleView.swift:466`). |
| `Pill` | `Components.swift:413-423` | caption semibold, H8 V3, tint 14 % capsule | **None of the three sections** (Settings only) | Today, People and Lists each draw their own chips and badges (section 3). |
| `IconTile` | `Components.swift:425-436` | white symbol on `color.gradient`, rounded square 0.28 x size, default 30 | Lists rows at 32 (`ListsView.swift:82,104,150`) | Lists smart tiles use a flat **circle** 32 (`ListsView.swift:215-216`) on the same screen (visible in 11: round icons in tiles, square icons in rows). Person "Coming Up" uses a 30 pt tinted square with a coloured glyph (`PersonPage.swift:207-210`); Person timeline uses a 26 pt tinted circle (`:415-416`). Four icon-container styles. |
| `CheckCircle` | `Components.swift:438-452` | 24 pt ring, 2 pt stroke, blue fill + white checkmark | **None of the three sections** (FocusView only) | Five other check controls exist (section 2.2). |
| `HeaderRow` | `Rows.swift:368-394` | title + optional detail (subheadline, secondary) + trailing | People x3, Person x9, Lists x7 | Today never uses it; iPad side column and sidebar use uppercase footnote headers instead (section 3.1). |
| `ReminderRow` | `Rows.swift:12-68` | Reminders-style to-do row | Person page, Lists search results, old list pages | Today uses `ReminderLine`; Lists v2 uses `ListLineRow`; iPad uses `AnytimeRow` (section 2). |
| `ToastView` | `Components.swift:108-135` | `.glassEffect(.regular, in: .capsule)`, H16 V12 | app-wide | Fine. Clamped at 3 lines (`:116`). |
| `OfflineBar` | `Components.swift:378-395` | `.background(.bar)`, footnote | all three | Only material in the three sections. |
| `SwipeDeck` shadow | `SwipeDeck.swift:48` | black 10 % / 5 %, radius 14, y 6 | Review, Learned, Plan decks | Only shadow reachable from Today. Cards in the three sections have none (good). |

### 1.2 Tokens that do not exist, and what the screens use instead

| Would-be token | What the code does today | Spread |
|---|---|---|
| Page background | `Color(.systemGroupedBackground)` written out | `TimelineView.swift:199,446,585`, `ListPages.swift:318`, `SecondBrainApp.swift:319` (bar backdrop); system List supplies it elsewhere |
| Card surface | `Color(.secondarySystemGroupedBackground)` written out | 19 call sites in 12 files |
| Neutral fill | `Color(.tertiarySystemFill)` | dismiss buttons `PlanViews.swift:442`, `LearningViews.swift:126` |
| Tint wash | `.opacity(0.14)` (Pill, Coming Up, Moment, widget chip), `.opacity(0.16)` (event block `TimelineView.swift:816`, all-day chip `:744`), `.opacity(0.12)` (selection `:928`, `IPadToday.swift`, quick tile), `0.06` (widget today column) | four values for the same idea |
| Row gap (lead to text) | `spacing: 12` almost everywhere | consistent; exceptions 10 (`TimelineView.swift:430,499`, `ListPages.swift:180`), 14 (`PersonPage.swift:107`) |
| Title-to-meta gap | `spacing: 1` (Today `TimelineView.swift:376,887`), `2` (People `PeopleView.swift:118,195`, Lists `ListsView.swift:83,151`, `ListPages.swift:30`, event block `TimelineView.swift:798`), `3` (`Rows.swift:24`) | three values |
| Page margin | 20 (Today subtitle `TimelineView.swift:151`, PhoneBar `SecondBrainApp.swift:301`), 16 (cards `:185`, `:235`, saved page `ListPages.swift:316`), 12 (week strip `TimelineView.swift:165`), 0 leading on the timeline itself (`:190` pads trailing only) | four values on one screen |
| Card padding | H14 V12 (`TimelineView.swift:388`, `PlanViews.swift:447`, `LearningViews.swift:131`), 14 all round (`WeatherViews.swift:38`, `ListPages.swift:384`, `PeopleView.swift:333`), 12 (`ListsView.swift:222`), 8 (`IPadToday.swift:214`), 20 (`TimelineView.swift:538`) | five values |
| Row title style | `.body.weight(.medium)` (Today reminder `TimelineView.swift:889`), `.body.weight(.semibold)` (event `:800`), `.body` regular (`Rows.swift:25`, `PeopleView.swift:196`, `ListsView.swift:84,152`, `ListPages.swift:31`), `.subheadline.weight(.semibold)` (attention `PeopleView.swift:119`, Coming Up `PersonPage.swift:212`, Today cards) | four |
| Row meta style | `.subheadline` (Today `TimelineView.swift:803,940`; `Rows.swift:29,32`; `ListsView.swift:85,153`) vs `.footnote` (`PeopleView.swift:120,197`; `ListPages.swift:32`; `IPadToday.swift:236`; `PersonPage.swift:213,235`) vs `.caption` (`PersonPage.swift:419`) | three sizes (15 / 13 / 12) for the same role; within Lists the home row meta is 15 pt and the list-page row meta is 13 pt |
| Meta separator | `" · "` (Today, People, Lists) vs `"  ·  "` with a tertiary dot (`Rows.swift:90`) | visible in 09: "Today  ·  Promised Sarah" is wider-spaced than everything else |
| Glass | `.glassEffect(.regular, in: .capsule)` (bar `SecondBrainApp.swift:297`, toast), `.glassEffect(.regular.interactive(), in: .circle)` (+ button `:342`), `.buttonStyle(.glassProminent)` (FocusView only) | No `GlassEffectContainer`; the bar's two glass shapes are independent |
| Button shape | `.buttonBorderShape(.capsule)` + `.controlSize(.small)` for in-row actions (Attention, Reply, Move It/Keep, Want/Done/Loved, re-add chips) | The four Person actions are `roundedRectangle(radius: 14)` (`PersonPage.swift:182-189`): the only non-capsule buttons in the three sections (screenshot 09) |

### 1.3 Verdict

The three sections agree on four things: page and card colours, 12 pt lead gap, capsule small buttons, and the chevron (`chevron.right`, footnote semibold, tertiary; `ListsView.swift:89,107,157`, `PeopleView.swift:202`, `TimelineView.swift:386`). They disagree on title weight, meta size, title-to-meta gap, page margin, card padding, check control, icon container, badge, "added by Second Brain" marker and section header. The agreement is a side effect of two of the three sections sitting in a system inset-grouped `List`; Today is hand-laid-out and shares almost no code with them.

---

## 2. Row anatomy

All measurements in points. "(m)" = measured from a screenshot; otherwise from code.

### 2.1 Every row design

**A. Today reminder** — `ReminderLine`, `TimelineView.swift:854-920` (screenshots 02, 03)

```
|<- 54 ->|6|<---- 36 ---->|6|
|  5:00  | |    ( O )     | | Pay the water bill  +        |16|
| caption| |  ring 24,    | | body .medium, max 2 lines     |
| medium | |  2pt stroke  | | (o18) Sarah                   |
| mono   | |  hit 36x44   | | subheadline, 1 line, coloured |
min height 54 (m 54) · no card · title/meta gap 1 · spine: 2pt separator line at x = 78
```
Ring colour: teal = promise, red = late, else list colour (`:944-948`). Done = ring filled with its own colour + white `checkmark` caption bold. Marker: `sparkle` caption2 bold in the accent colour after the title. Avatar 18 leads the meta. Selected (iPad) = accent 12 % on a radius-14 rect.

**B. Today event** — `EventBlock`, `TimelineView.swift:787-851`

```
|<- 54 ->|6|<- 36 ->|6|<------------- block ------------->|16|
|  4:00  | | [26pt ] | | 12 | Piano lesson            | 12 |
|        | | capsule | |    | body .semibold, 2 lines      |
|        | | full h  | |    | 4:00 PM–5:00 PM · Ms. Lee's  |
|        | | cal col | |    | subheadline secondary, 1 line|
block: calendar colour 16 %, radius 14, padding H12 V10
height = clamp(minutes x 0.9, 60...140), +4 top/bottom · past = whole row 45 % opacity
```
Event title text starts at x = 114 (m); reminder title text starts at x = 102 (m). **Titles on the same timeline are 12 pt out of line** (03: "Piano lesson" sits right of "Pay the water bill").

**C. Now line** — `NowLine`, `TimelineView.swift:709-730`

```
|2|<- 58, trailing ->|<- 36 ->|
|  [ 2:46 ]          |  (*)   |==================== 2pt red
   caption bold white   12 dot
   on red, r10, H6 V3   + 4pt 20% halo            V padding 8
```

**D. All-day chip** — `AllDayChip`, `TimelineView.swift:732-747`: 7 pt dot + "All day · title" footnote medium, 1 line, H10 V6, calendar colour 16 %, radius 10 (a rounded rect, 27 high (m)), in a horizontal scroller.

**E. Week-strip day** — `WeekStrip`, `TimelineView.swift:298-363`: weekday caption2 semibold uppercase / day number body bold or medium / 5 pt dot; gap 4; V padding 7; selected = `Color.primary` fill radius 14 (black in Light, white in Dark; 52 x 60 (m)); today's number red.

**F. Today cards** (all `secondarySystemGroupedBackground`, radius 24)

```
Review (TimelineView.swift:367-402)              58 high (m), orange stroke 1.5 at 80 %
| 14 | (o36) | 12 | Add “Call the plumber about…   | [2] | > | 14 |
                    subheadline semibold, 1 line
                    Sarah: “maybe get the plumber to l…   footnote, 1 line

Weather (WeatherViews.swift:6-41)                117 high (m), padding 14
| icon 30 | 12 | Rain 70% Monday         footnote semibold secondary
                 Move **Mow the lawn** to tomorrow?   subheadline, wraps
                 Dry, 61°                caption secondary
| [   Move It   ] 8 [    Keep    ] |     capsule, small

Plan / Learned (PlanViews.swift:423-456, LearningViews.swift:112-139)
| 14 | icon 34 | 12 | Plan Your Day  subheadline semibold | (x) 28 | 14 |   V 12
```
In Light Mode the weather card's icon is `cloud.rain.fill` in `.multicolor` on a white card (`WeatherViews.swift:14`): the cloud is white on white, so only three blue rain strokes show (02, 52, 60). In Dark Mode the cloud is visible (24).

**G. People: needs-attention row** — `AttentionRow`, `PeopleView.swift:101-146` (08)

```
| 20 | (o38 + 18 badge) | 12 | Sarah's birthday in 9 days    | [Gifts] | 20 |
                               subheadline semibold, 2 lines   bordered capsule
                               Jan 4   footnote, 2 lines       small, tinted
67 high (m) · system list row
```

**H. People: person row** — `PersonLine`, `PeopleView.swift:187-208`

```
| 20 | (o34) | 12 | Nick                         body        |  1  >  | 20 |
                    brother-in-law (Sarah's brother) · men…   count subheadline,
                    footnote secondary, 1 line                chevron footnote
67 high (m)
```

**I. People: family face** — `Face`, `PeopleView.swift:222-251`: avatar 64 + count badge (caption2 bold white on accent capsule, 2 pt page-colour ring), name footnote medium 1 line, "21 min ago" caption2; adaptive grid 78–110, on the bare page (no card).

**J. Person header + actions** — `PersonPage.swift:105-137, 164-200` (09): avatar 72, name title bold (1 line, shrinks to 70 %), caption subheadline; four buttons 84 x 64 (m), radius 14, gap 8: Message filled blue, Call / Ask / Add pale-blue tinted.

**K. Person: coming up** — `ComingUpRow`, `PersonPage.swift:202-222`: 30 pt square radius 10 at 14 % tint with a coloured glyph (subheadline semibold), title subheadline semibold, sub footnote.

**L. Person / search / old lists: to-do** — `ReminderRow`, `Rows.swift:12-68` (09 "Open Between You")

```
| 20 |  O  | 12 | Send Sarah the photos         body, wraps freely
      title3      Today  ·  Promised Sarah      subheadline, 2 lines, grey,
      grey 60 %                                  wide "  ·  " separators
```
Circle is always grey whatever the item is; done = `largecircle.fill.circle` in the accent colour; no avatar; no marker; a `link` glyph when there is a URL.

**M. Person: owed reply** (`:225-245`), **dates** (`:258-263`: body / subheadline), **moment** (`:410-439`: 26 pt tinted circle, subheadline 2 lines, caption), **gift given** (`:53-62`), **chat bubble** (`:441-455`, radius 18).

**N. Lists: smart tile** — `Tile`, `ListsView.swift:202-228` (11)

```
| 12 | (o32 flat circle, white glyph)            6 | 12 |   count: title bold (28)
| 12 | Today                                       | 12 |   label: subheadline semibold secondary
178 x 85 (m) · radius 24 · 2 columns, gap 12
```

**O. Lists: list row** — `MyListRow` / saved row, `ListsView.swift:79-95, 143-175`

```
| 20 | [32 gradient square r9] | 12 | Household              body     | 12  > | 20 |
                                      8 from messages  subheadline      count body
59 high one line, 70 with sub (m)
```

**P. Lists: to-do on a list** — `ListLineRow`, `ListPages.swift:8-59` (12, 13b)

```
| 20 |  O  | 12 | Pick up eggs        body, 2 lines        | (o24) | ✦✦ | 20 |
      title3      Household           footnote, 1 line       avatar  `sparkles`
      list colour                                            right   caption teal
67 high with sub, 53 without (m)
```
Circle in the list's colour (red if late); done = `checkmark.circle.fill` **green**.

**Q. Lists: add row** (`ListPages.swift:180-188`), **saved card** (`:329-399`: 140 pt image, padding 14, headline 2 lines, footnote 2 lines, three capsule buttons, radius 24), **iPad Anytime row** (`IPadToday.swift:222-243`: grey circle title3, body 2 lines, person as footnote text, H14 V10).

**R. Widget rows** (`TodayWidget.swift:366-440`): schedule = 38 pt time + 4 pt colour bar + subheadline title; to-do = `circle` body medium in ring colour + subheadline title.

### 2.2 Where the same thing looks different

**A to-do is drawn six ways.**

| Where | Check control | Open colour | Done look | Title | Meta | Who | "Added by Second Brain" |
|---|---|---|---|---|---|---|---|
| Today `TimelineView.swift:873-893` | drawn ring 24, 2 pt | teal / red / list colour | ring colour fill + white check | body medium | subheadline, coloured | avatar 18 before meta | `sparkle`, accent, after title |
| Person, search `Rows.swift:47-67` | SF `circle` title3 | always grey 60 % | `largecircle.fill.circle` accent | body | subheadline grey, wide dots | text in meta | none |
| Lists v2 `ListPages.swift:22-36` | SF `circle` title3 | list colour / red | `checkmark.circle.fill` green | body | footnote | avatar 24 trailing | `sparkles` (plural glyph), teal, trailing |
| iPad Anytime `IPadToday.swift:229-236` | SF `circle` title3 | grey 70 % | `checkmark.circle.fill` accent | body | footnote | text | none |
| Steps `Rows.swift:237-239` | SF `circle` title3 | grey 60 % | `checkmark.circle.fill` accent | body | — | — | — |
| Widget `TodayWidget.swift:419-437` | SF `circle` body medium | red / teal / list colour | (disappears) | subheadline | tag | text tag | — |

Three done glyphs, three done colours, two markers in two colours, three places for the person. "Send Sarah the photos" has a teal ring and teal "You promised · Sarah" on Today (02) and a grey ring with grey "Today  ·  Promised Sarah" on Sarah's page (09).

**The words differ too.** Promise: "You promised · Sarah" (`TimelineView.swift:961-963`) vs "Promised Sarah" (`Rows.swift:82`). Waiting: "Waiting on · Sarah" on Today (a dot between "on" and the name, `:962-963`) vs "Waiting on Sarah" (`Rows.swift:83`). Late: "Overdue · Yesterday · Household" all red on Today vs a red date alone in `ReminderRow` vs a red circle and red sub in `ListLineRow`.

**Navigation rows**: People 34 pt round avatar + footnote meta + subheadline count; Lists 32 pt gradient square + subheadline meta + body count. Same shape, two type sizes.

**Icon containers**: flat circle (Lists tiles), gradient square (Lists rows), tinted square (Coming Up), tinted circle (Moments), bare glyph in a 30–34 frame (Today cards).

**Row heights (m)**: 53 (grocery item), 54 (Today reminder), 58 (review card), 59 / 70 (list row), 67 (person, attention, list to-do).

---

## 3. Section headers, cards, chips, badges, search fields, large titles, toolbars

### 3.1 Section headers — four styles

| Style | Where | Look |
|---|---|---|
| `HeaderRow` + `.headerProminence(.increased)` | People (`PeopleView.swift:51,68,76`), Person (9 uses), Lists (`ListsView.swift:49,73,97`; `ListPages.swift:120,212`) | Bold ~20 pt, primary, mixed case, optional count in subheadline secondary beside it. Starts at x = 36 (m) |
| Plain `Text` header, standard prominence | later days of a person's timeline (`PersonPage.swift:392-394`), deck "Coming up" (`SwipeDeck.swift:100`) | small grey system header |
| Uppercase footnote semibold secondary | iPad Today side column "ANYTIME TODAY" / "THIS WEEK" (`IPadToday.swift:196-197, 208-209`), iPad sidebar "SAVED LISTS" / "PEOPLE" (`IPadShell.swift:65-69`) | visible in 60 |
| Widget `SectionTitle` | `TodayWidget.swift:262-285` | symbol + uppercase caption2 bold secondary + count + "N more ›" |

Inconsistencies:

- **Today has no section header on iPhone at all**, so there is nothing to compare; the moment the iPad gives Today a second column, it uses a third style (uppercase) that appears nowhere in People or Lists.
- **The same `HeaderRow` renders differently on iPad.** In the split view's left column the headers are grey and smaller and the section cards are grey, not white (63, 65), because the list sits in a sidebar column. On iPhone they are black bold on white cards (08, 11). On 65 the white smart tiles (`ListsView.swift:223` forces the colour) sit directly above grey "Your Lists" rows.
- **Capitalisation**: "Needs Attention", "Also Mentioned", "Your Lists", "Coming Up" are Title Case from the app; "Group chats" is sentence case because it comes from the brain (`PeopleView.swift:68` prints `sec.title`). Both styles are on screen together in 08. Placeholders have the same split: "Pick Someone" (`SecondBrainApp.swift:240`) vs "Pick a list" (`:152`); "All Clear" vs "Nothing finished yet" (`ListsView.swift:299,306`).
- **Red "Overdue" header** is done by tinting the whole header (`ListsView.swift:313`, `ListPages.swift:122`), which also tints the count.

### 3.2 Cards

- Custom card = card colour + radius 24, no stroke, no shadow. Padding varies (section 1.2).
- System inset-grouped section = the other "card". **Single-row sections turn into pills**: on Groceries (13b) each aisle is its own header plus a 53 pt-high fully rounded capsule, so three items take about 400 pt of height. Same on Upcoming (12: "Tomorrow 1", "Fri Jan 1, 2027 1").
- Only stroked card: the review banner (orange 1.5 pt at 80 %, `TimelineView.swift:390`). At 58 pt high with radius 24 it reads as a capsule, while the weather card directly under it reads as a rounded rectangle (02).
- Weather icon white-on-white in Light Mode (section 2.1 F).
- Dark Mode (24): page is pure black, cards `#1C1C1E`. A past event block is 16 % colour at 45 % opacity on black: "Coffee with Jen" is close to invisible, and the all-day chip reads as dark brown. The 16 % wash was tuned for Light.

### 3.3 Chips and badges

| Element | Code | Look |
|---|---|---|
| `Pill` | `Components.swift:413` | caption semibold, H8 V3, 14 % capsule. Unused in the three sections |
| All-day chip | `TimelineView.swift:744` | footnote medium, H10 V6, 16 %, **rounded rect r10** |
| Now pill | `TimelineView.swift:715-717` | caption bold white on red, H6 V3, r10 |
| Review count | `TimelineView.swift:383-384` | footnote semibold white on **orange** capsule, H7 V2 |
| Family face count | `PeopleView.swift:234-238` | caption2 bold white on **accent** capsule, H6 V2, 2 pt ring |
| Attention kind badge | `PeopleView.swift:113-116` | 18 pt circle, 10 pt bold glyph, 2 pt ring |
| Tab-bar badge | `SecondBrainApp.swift:280-284` | caption2 bold white on **red**, min 18 |
| Site tag on saved card | `ListPages.swift:352-354` | caption semibold white on black 45 % capsule |
| Plain counts | header detail subheadline; `PeopleView.swift:201` subheadline; `ListsView.swift:88,156` body; tile `:218` title bold | three sizes of grey number |
| Widget `Chip` | `TodayWidget.swift:455-467` | caption2 semibold, H7 V3, 14 % capsule |

Three filled-badge colours (orange, accent, red) with three paddings and two fonts for "a number on a capsule"; two chip shapes.

### 3.4 Search fields

- People: `.searchable(text:prompt: "Search people")` (`PeopleView.swift:14`). Lists: `"Search to-dos and saved things"` (`ListsView.swift:17`). Both render the system field under the large title: 43 pt high capsule, 16 pt margins (m; 08, 11).
- **Today has no search.** Ask (the logo button) is the nearest thing and is only in Today's toolbar on iPhone (`TimelineView.swift:69-74`); People and Lists have no Ask entry on iPhone.
- Lists search replaces the whole page with a "Results" section of `ReminderRow`s (`ListsView.swift:41-51`): the search results use row style L while the lists themselves use row style P.
- Windows: `Field`, 32 px high, radius 4, accent underline on focus (`parts.slint:339-401`).

### 3.5 Large titles and toolbars

| Screen | Title mode | Toolbar | Title baseline (m) | First content (m) |
|---|---|---|---|---|
| Today | `.toolbarTitleDisplayMode(.inlineLarge)` (`TimelineView.swift:58`): big title **inside** the bar row | logo (Ask) + calendar, two 44 pt glass circles, both drawn at the right | y ≈ 84 | subtitle at 125, week strip at 150 |
| People | default large title **below** the bar row (`PeopleView.swift:13`) | one glass circle, `person.badge.plus` | y ≈ 140 | search at 168, first header at 235 |
| Lists | default large title (`ListsView.swift:16`) | **none**: an empty 44 pt bar row sits above the title (11: nothing between the status bar and "Lists") | y ≈ 140 | search at 168, tiles at 222 |
| Person | inline, **no title** (`PeopleView.swift:263`) | back + `ellipsis` | — | header at 155 |
| List pages | default large (`ListPages.swift:129,235`) | back (+ `ellipsis` on your own lists) | y ≈ 140 | 180 |

- Today's title sits one row (about 56 pt) higher than People's and Lists'. Switching tabs makes the title jump.
- Today's comment explains why it is inline-large: the collapsing large title "fought the scroll position" (`TimelineView.swift:27-28, 57`). People and Lists still use the collapsing kind.
- Today is the only root screen with a subtitle ("Saturday, December 26 · 16 added", subheadline secondary, x = 20).
- The scrolled Today bar (03) shows the system's soft blur under the title; that is the system top edge effect and is unrelated to the bottom bar.
- iPad (63, 65): People and Lists show a small centred inline title in the list column, not a large one; Today keeps its large title (60).

---

## 4. Bottom bar and scrolling

### 4.1 How it works today

**Shell** — `MainTabs.phone`, `SecondBrainApp.swift:116-134`

- The four screens live in a `TabView` whose system bar is hidden (`:137`, `.toolbarVisibility(.hidden, for: .tabBar)`).
- `PhoneBar` is an `.overlay(alignment: .bottom)` on that `TabView` (`:125-127`), removed while the keyboard is up.
- `.environment(\.phoneBarInset, keyboardUp ? 0 : PhoneBar.height)` (`:124`); `PhoneBar.height = 60` (`:263`).

**Bar** — `PhoneBar`, `SecondBrainApp.swift:245-330` (measured in 52)

```
|20|[ (58x44) 2 (58x44) 2 (58x44) 2 (58x44) ]      spacer      ( + )|20|
    padding 6, .glassEffect(.regular, in: .capsule)            56 circle,
    = 250 x 56                                       .glassEffect(.regular.interactive())
bottom padding 2, then the 34 pt home-indicator safe area
```
Icons 21 pt medium; selected = accent colour on a `Color.primary.opacity(0.1)` capsule; red count badge on the gear.

**The thing behind the bar** — `SecondBrainApp.swift:303-314, 319`

```swift
.background(alignment: .top) {
    VStack(spacing: 0) {
        LinearGradient(colors: [Self.page.opacity(0), Self.page], startPoint: .top, endPoint: .bottom)
            .frame(height: 36)
        Self.page                                  // Color(.systemGroupedBackground)
    }
    .padding(.top, -44)
    .ignoresSafeArea(edges: .bottom)
    .allowsHitTesting(false)
}
```
From the bottom of the screen up: 34 pt safe area + 2 + 56 bar + 8 above the bar = **100 pt of opaque page colour, full width**, then a **36 pt fade**. Total 136 pt, 15.6 % of an 874 pt screen. In 02 the fade starts at y = 738: "Call back Dr. Lee's office" is half-dissolved and its meta line is nearly gone. The block is not conditional on `collapsed`, so when the bar shrinks to one 56 pt circle (03), the same 136 pt full-width strip stays. Collapsing currently frees no reading room, which is the owner's complaint.

History, for context (`git log` on the file): fade (f3793d0) → material blur (78aaa3a) → "fades into the page background instead of a material blur", the grey-haze fix (ce3ed2b) → solid colour + short fade (f23bbcb). The haze was a backdrop we added, not something the system draws.

**Room for the bar** — `UnderPhoneBar`, `SecondBrainApp.swift:387-405`

- `.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: inset) }` (`:394`): 60 pt of clear inset. Scroll views already extend under it; the content is drawn there today and then painted over by the bar's backdrop.
- Applied by `withRoutes()` to each tab's root and every routed page (`:356-378`).
- Today adds its own spacer on top: `Color.clear.frame(height: 110)` at the end of the timeline (`TimelineView.swift:193`, "room to scroll the last thing above the floating +"). Today's last row can therefore travel 170 pt above the safe area; People and Lists get 60. The 110 also applies on iPad landscape, where nothing floats.

**Collapse logic** — `UnderPhoneBar` + `AppModel.swift:80-111`

- `.onScrollGeometryChange` reports the offset clamped to the scrollable range, so rubber-banding is ignored (`SecondBrainApp.swift:397-402`).
- `barScrolled(to:)`: 28 pt hysteresis (`turn`). Expanded and scrolled down more than 28 pt past the last turnaround → collapse. Collapsed and scrolled up more than 28 pt → expand. Within 4 pt of the top → expand.
- `barReset()` on every screen appear and tab change (`SecondBrainApp.swift:315, 403`). Tapping the collapsed icon expands (`:327`).
- Collapsed = only the selected tab's button, 44 wide, no selection pill (`:275-277, 323`); animated `.snappy(duration: 0.3)`.

### 4.2 What must change

Four edits, all in two files.

**1. Delete the backdrop.** Remove `SecondBrainApp.swift:303-314` (the comment and the whole `.background(alignment: .top) { … }`) and `:318-319` (`page`). Nothing replaces it: no colour, no gradient, no material.

**2. Size the inset to the bar and name it.**

```swift
private struct PhoneBar: View {
    /// Glass is 56 high and floats 2 above the safe area.
    static let glassHeight: CGFloat = 56
    static let lift: CGFloat = 2
    /// How far above the safe area the last row stops: the bar, its lift, and 10 pt of air.
    static let clearance: CGFloat = glassHeight + lift + 10        // 68
```
and in `MainTabs.phone`: `.environment(\.phoneBarInset, keyboardUp ? 0 : PhoneBar.clearance)`.

Today the inset is 60 against a 58 pt bar: the last row stops 2 pt above the glass. That was invisible behind the opaque block; without it, 10 pt of air is needed so the last row is clearly above the bar.

**3. Keep `safeAreaInset`, and switch off the bottom edge effect explicitly.**

```swift
private struct UnderPhoneBar: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.phoneBarInset) private var inset

    func body(content: Content) -> some View {
        content
            // Clear room at the end of every scroll view; rows are drawn (and visible) beneath the bar.
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: inset) }
            // No system fade at the bottom either.
            .scrollEdgeEffectHidden(true, for: .bottom)
            .toolbarVisibility(app.wide ? .automatic : .hidden, for: .tabBar)
            .onScrollGeometryChange(for: CGFloat.self) { /* unchanged */ } action: { _, y in app.barScrolled(to: y) }
            .onAppear { app.barReset() }
    }
}
```
- `safeAreaInset` stays (rather than `.contentMargins(.bottom, …, for: .scrollContent)`) because it also lifts screens that do not scroll: the "Pick a list" placeholder, empty states, a `Form`'s last row. `contentMargins` would leave those under the glass.
- Do **not** use `safeAreaBar`: that is the iOS 26 modifier that asks the system to draw an edge effect behind a custom bar, which is the fade the owner does not want.
- `scrollEdgeEffectHidden(_:for:)` is the iOS 26 name as I know it; confirm it compiles in CI. If the build rejects it, the fallback is to leave it out: with a clear `safeAreaInset` and the system tab bar hidden, nothing should draw a bottom effect anyway.

**4. Remove Today's extra 110 pt.** `TimelineView.swift:193` → delete on iPhone; keep clearance only where the iPad's floating + exists (portrait, `floatingCapture`, `SecondBrainApp.swift:99, 197-203`: 56 pt button + 24 pt bottom padding):

```swift
if app.wide { Color.clear.frame(height: 96) }     // iPad: clear the floating +; iPhone gets its room from underPhoneBar
```
Better still, expose `floatingCapture` through the environment so landscape iPad gets 0.

**Recommended at the same time (not required):** wrap the bar's two glass shapes in one container so they are sampled together and the collapse morphs instead of cross-fading:

```swift
GlassEffectContainer(spacing: 12) {
    HStack(spacing: 12) {
        tabs.padding(6).glassEffect(.regular, in: .capsule)
        Spacer(minLength: 0)
        CaptureButton()
    }
}
.padding(.horizontal, 20)
.padding(.bottom, PhoneBar.lift)
```

### 4.3 What the owner will see

- Expanded: rows visible right down to the home indicator, showing through the 250 pt glass capsule and the + circle, and clearly in the 64 pt gap between them.
- Collapsed: one 56 pt circle at the left and the + at the right; the 250 pt between them and everything below is content.
- Scrolled to the end: the last row rests 10 pt above the bar.
- Hit-testing: the `Spacer` between the two shapes is not hit-testable, so taps and scrolls in the gap reach the list (today the backdrop needs `allowsHitTesting(false)` for the same result).

### 4.4 Risks to check in CI screenshots

- Legibility of the four icons over busy rows relies on `.regular` glass alone. If a screenshot shows icons fighting text, the fix is inside the glass (`.glassEffect(.regular.tint(…))` at low opacity), never a backdrop.
- Add a UI-test shot scrolled mid-list in Light and Dark with the bar expanded, and one collapsed, next to 52 / 53.
- The selected-tab pill is `Color.primary.opacity(0.1)` (`:276`); over a dark event block in Light Mode it may disappear. Check.

### 4.5 Parity

iPhone only. iPad uses the system tab bar / sidebar, widgets and Windows have no bottom bar. Update the "Bottom bar" row in `docs/PARITY.md` to say content scrolls beneath it with no fade.

---

## 5. Widgets

### 5.1 Inventory (`SecondBrainWidgets.swift:6-19`)

| Widget | Families | Shows |
|---|---|---|
| **Today** (`TodayWidget.swift:180-192`) | small, medium, large, extra large (iPad), tall extra large (iOS 27 iPhone), Lock Screen rectangular / inline / circular | small: weekday + date, next thing, count chips. medium: same + one later event, and a to-do column. large / tall: one-line header (date, weather, chips), Schedule, To-Dos. XL: date + weather + next + chips, Schedule column, To-Dos column. rectangular: next + 2–3 to-dos. inline: "5:00 title" or "3 to-dos left". circular: done gauge |
| **To-Dos** (`:195-207`) | small, medium (2 columns), large, XL (3 columns), tall, rectangular | "To-Dos" + total + tickable rows |
| **Up Next** (`:210-222`) | small, medium, rectangular | date, next thing with countdown; medium adds "LATER" with 3 rows |
| **Week** (`:1106-1118`) | medium (3 day columns), large (7 rows), XL (7 columns) | weekday, date, weather, entries |
| **Quick Actions** (`QuickWidgets.swift:82-92`) | small, medium | Talk / Type / Ask tiles |
| **Capture a thought** (`SecondBrainWidgets.swift:38-47`) | Lock Screen circular + rectangular, small | mic / brain glyph + label |
| **Ask your brain** (`QuickWidgets.swift:39-48`) | Lock Screen circular, rectangular, inline | glyph + label |
| Controls | Capture, Type a thought, Ask your brain | Control Center / Lock Screen corners / Action button |

Background is solid black or white, never grey (`TodayWidget.swift:226-245`).

### 5.2 The "The rest of tod…" bug

`NextCard`, empty branch, `TodayWidget.swift:496-501`:

```swift
} else {
    VStack(alignment: .leading, spacing: 3) {
        Text("NOTHING ELSE").font(.caption.weight(.bold)).foregroundStyle(.green).widgetAccentable()
        Text("The rest of today is yours").font(.headline).lineLimit(2)
    }
}
```
The branch for a real next event (`:485-493`) has a `ViewThatFits` ladder. This branch has none; it trusts `lineLimit(2)`.

Why it cuts off in the **small Today widget** (`:630-645`), by my arithmetic (not seen on a device): the small widget is about 158 pt square with 16 pt margins, so about 126 x 126 of content.

| Piece | Height |
|---|---|
| `DateHeader(big: false)`: caption2 line + 24 pt numeral, spacing −2 | ≈ 40 |
| "NOTHING ELSE" caption + 3 | ≈ 19 |
| Headline, one line / two lines | 22 / 44 |
| Chips row (caption2 + V3 padding) | ≈ 19 |
| Three 6 pt gaps | 18 |
| **Total, two lines / one line** | **≈ 140 / 118** |

Two lines need about 140 pt; 126 are available. SwiftUI gives the text one line, and 26 characters of 17 pt semibold do not fit in 126 pt of width, so it ends "The rest of tod…". That is the exact string the owner quotes.

The same branch elsewhere:

| Surface | Fits? |
|---|---|
| Today small | **No** (above) |
| Today medium, left column ≈ 146 wide (`:649-656`) | Two lines fit (≈ 109 of 126), reading "The rest of today is / yours" |
| Today XL (`:692`) | Fits. `large: true` is ignored by this branch (it always uses `.headline`) |
| Up Next small / medium (`:913`) | Two lines fit (≈ 82 of 126) |
| Up Next Lock Screen rectangular (`:904`) | Needs ≈ 63 of ≈ 72 pt: fits with no margin; at risk on smaller phones and larger text |

**Fix options**

1. *Ladder for fixed phrases* (recommended): a helper beside `FitLine`, used wherever the widget prints its own sentence.
   ```swift
   /// One of our own phrases, never cut off: the longest form that fits whole, wrapping where there is room.
   struct FitPhrase: View {
       let forms: [String]                     // longest first; the last must fit one line at 120 pt
       var body: some View {
           ViewThatFits(in: .vertical) {
               ForEach(forms, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
           }
       }
   }
   // NextCard empty branch:
   FitPhrase(forms: ["The rest of today is yours", "Today is yours", "All yours"]).font(.headline)
   ```
   Each form wraps at the offered width and reports its true height; the first that fits wins. Small Today lands on "Today is yours" (one line); medium, XL and Up Next keep the full sentence.
2. *Shorter string per family*: `family == .systemSmall ? "All clear" : "The rest of today is yours"`. Simple, but breaks again at a larger text size or a 155 pt widget.
3. *One short string everywhere*: eyebrow "ALL CLEAR", title "Today is yours". Fewest moving parts; loses the sentence the owner already has on bigger sizes. Still needs option 1's ladder as a floor.
4. *Buy height in small*: drop the "NOTHING ELSE" eyebrow when the phrase already says it (saves 19 pt; two lines then need ≈ 121 of 126). Fits on paper with 5 pt to spare, which is too little to rely on.

Recommendation: option 1, and make it the rule for every fixed string in the widget target.

### 5.3 Every other place widget text can be cut off

| # | Code | What | Risk | Fix |
|---|---|---|---|---|
| 1 | `:282` `SectionTitle` … `.lineLimit(1)` on symbol + "TO-DOS" + count + "N more ›" | medium's 146 pt column needs ≈ 136 pt with a one-digit "more" | truncates at two digits | `ViewThatFits`: with count → without count → "N ›"; `.fixedSize()` on the link |
| 2 | `:386` `Text(w).font(.caption2.weight(.semibold))…lineLimit(1)` | event weather, e.g. "70% rain at 11 PM" | narrow columns | `FitLine(forms: [w, shortWeather])`, e.g. "70% rain" |
| 3 | `:388-390` `(Text(cd)… + Text(e.widgetSubtitle…)).font(.caption2).lineLimit(1)` | "in 42 min · until 4:15 PM · Riverside Park" | **likely daily** in large | reuse `NextCard.subtitle`'s forms (`:521-538`) through `FitLine`; drop place before countdown |
| 4 | `:392` `Text(sub).font(.caption2)…lineLimit(1)` | "until 5:00 PM · Legacy Barber Shop, 123 Main St" | likely | same ladder: full → place name before the comma → time only |
| 5 | `:465` `Chip` `.lineLimit(1)`, called with a full title at `:700` | XL all-day chips | long all-day titles | pass `titleForms` through `FitLine` inside the chip |
| 6 | `:492` `Text(e.titleForms.last ?? e.title).font(titleFont).lineLimit(1)` | last rung of the next-event ladder | a 12-character tiny title at title3 bold (Up Next small passes `large: true`, `:913`) is ≈ 135 pt in 126 | use `.headline` in small; allow two lines on the last rung |
| 7 | `:965` `(Text(before + c.main) + Text(c.tag ?? "")…).lineLimit(1)` | `FitLine`'s last candidate | only if even the tiny form + time prefix does not fit | acceptable floor; make sure every row has a tiny form |
| 8 | `:347` `Text(detail ?? "Check that the brain is running and your phone is on your network or tailnet.")…lineLimit(4)` | offline message; `detail` can be a raw system error | **cuts off in small**, and the title above it wraps to two lines first | small: glyph + "Offline". medium and up: "Can't reach your brain". No paragraph |
| 9 | `:358-359` `Text("Copy the code in Second Brain → Settings → Widgets & Share, then paste it in Edit Widget.").font(.caption)` (no limit) | setup text, 88 characters | ≈ 142 pt needed in a 126 pt small widget: **clipped** | `FitPhrase(["Paste your code in Edit Widget", "Paste your code"])` |
| 10 | `:864` `Text("Only older ones from other people — tap “more”.")` | To-Dos, everything faded | wraps to four lines in small, where the header hides the "more" link it refers to (`:853`) | "Only older ones" + the existing "+N more" |
| 11 | `:1197` `WeekWeather` `.lineLimit(1)` | "58° 70%" in an ≈ 84 pt column | fits now | leave; add `.fixedSize()` |
| 12 | `:1215` `Text(e.title.count > 30 ? (e.shortTitle ?? e.title) : e.title).lineLimit(2)` | Week XL columns ≈ 84 pt wide: two lines hold about 24 characters | **any 25–30 character title cuts off**; the 30 threshold is a guess | `ViewThatFits(in: .vertical)` over `titleForms`, each `.fixedSize(horizontal: false, vertical: true)` |
| 13 | `:544` "NOW · until 11:45 PM" caption bold, no limit | ≈ 140 pt in 126 | wraps (not cut), steals a line from the title | `FitLine(["NOW · until 11:45 PM", "NOW · to 11:45", "NOW"])` |
| 14 | `:718, :764` "Nothing else scheduled today" | XL column ≈ 215 pt | wraps | shorten to "Nothing scheduled" |
| 15 | `SecondBrainWidgets.swift:85` "Capture a thought" headline in small | ≈ 140 in 126 | wraps to two lines (fine) | none |
| 16 | `:378` time column `frame(width: 38)`, no line limit | "12:30" at a larger text size | wraps into two lines | `.lineLimit(1).fixedSize()` and let the column size itself |

Also: weather glyphs use `.symbolRenderingMode(.multicolor)` on the default white widget background (`:300, 686, 1188`), the same white-cloud-on-white problem as the Today card.

### 5.4 Parity note

`docs/PARITY.md` claims "Short titles … ✅ every row on every size". Rows 3, 4, 5 and 12 are exceptions: subtitles, XL all-day chips and Week XL titles do not go through `FitLine`.

---

## 6. Text truncation across the app

`TitleForms.of(title, short, tiny)` (`TitleForms.swift:6-14`) gives full → short (≤ 21) → tiny (≤ 12). Who has the fields:

| Model | Short / tiny? | Note |
|---|---|---|
| `TimelineEntry` | Yes, plus `titleForms` (`Models.swift:1390-1392, 1478`) | The brain fills them for a day's rows and the widget (`brain/app/timeline.py:188, 300`) |
| `Item` | Fields yes (`Models.swift:35-38`, from `api_v1.py:230-231`); **no `titleForms` property** | one-line addition |
| `ListLine` | Wraps a `TimelineEntry`, so the property compiles | I found no `shorts.annotate` call for smart-list / my-list rows; expect nil until the brain adds one |
| `Proposal`, `PeopleAttention`, `Person`, `SavedCard`, `WeatherSuggestion`, saved-collection preview | **No** | text composed by the brain or the user |

`FitLine` itself lives in the widget target (`TodayWidget.swift:957-979`); **the app has no `ViewThatFits` at all** in the three sections.

### 6.1 Sites in Today

| Code | Text | Seen cut off? | Short form? | Fix |
|---|---|---|---|---|
| `TimelineView.swift:377` `.lineLimit(1)` | review headline `Add “<title>”?` | **Yes**: "Add “Call the plumber about…" (02, 24, 52; iPad 60 "…plumber a…") | No (`Proposal`) | two lines; or brain sends `short_title` on proposals; or drop the `Add “…”?` wrapper so the title has the whole line |
| `:379` `.lineLimit(1)` | `Sarah: “<message>”` | **Yes**: "Sarah: “maybe get the plumber to l…" | No; it is a message | remove the quote from the banner (the review sheet shows it) and print "From Sarah" |
| `:739` `.lineLimit(1)` | "All day · title" | not in these shots; the chip row scrolls sideways, so long or several chips run off the screen edge | Yes | wrap chips onto a second row, or `FitLine` |
| `:800` `.lineLimit(2)` | event title | no | **Yes** | full if it fits two lines, else short |
| `:803` `.lineLimit(1)` | "11:00 PM–11:45 PM · Riverside Park" | fits at 402 wide (03); a street address will not | No short form for places; the widget derives a name by cutting at the first comma (`TodayWidget.swift:528-529`) | time on one line, place on the next; or the same comma ladder |
| `:806` `.lineLimit(1)` | "Also on Family" | no | n/a | fine |
| `:889` `.lineLimit(2)` | reminder title | no | **Yes** | as events |
| `:940` `.lineLimit(1)` | "Overdue · Yesterday · Household", "Earlier today · Dr. Lee's office" | fits (02) | n/a | ladder that drops the list name first |
| `:718`, `:781` | time pill / time label, scale to 70 % / 80 % | no ("11:32" fits 54 pt) | n/a | fine |
| `:434-435` `.lineLimit(1)` x2 | review deck "Coming up" rows | not in set | No | two lines |
| `:514`, `:535` `.lineLimit(3)` | quoted message, "why" on the review card | — | message text | acceptable: quotes may clamp (rule in 8.7) |
| `:523` `.lineLimit(2)` | proposal title on the review card | — | No | remove the limit; the card has room |
| `IPadToday.swift:235` `.lineLimit(2)` | Anytime title | no | Yes | as above |

### 6.2 Sites in People

| Code | Text | Seen cut off? | Short form? | Fix |
|---|---|---|---|---|
| `PeopleView.swift:197` `.lineLimit(1)` | relationship · status | **Yes**: "brother-in-law (Sarah's brother) · men…" (08, 24b); iPad "…(Sarah's broth…" (63) | No | under "Also Mentioned" the "mentioned in messages" half is redundant: drop it. Otherwise show one fact, or wrap to two lines |
| `:119-120` `.lineLimit(2)` x2 | attention title / subtitle | no; wraps to two lines on iPad | No | fine if the brain keeps titles ≤ 40 characters |
| `:241` `.lineLimit(1)` | face name in a 78–110 pt cell | "Sarah" fits | No | two centred lines |
| `:243` | "21 min ago" | no | n/a | fine |
| `PersonPage.swift:116` `.lineLimit(1).minimumScaleFactor(0.7)` | name, title bold | no | n/a | two lines instead of shrinking |
| `:117` `.lineLimit(2)` | "wife · last talked 21 min ago" | no | n/a | fine |
| `:234`, `:418` `.lineLimit(2)` | quoted messages | — | message text | acceptable |
| `Rows.swift:29, 32` `.lineLimit(2)` | first step / meta in `ReminderRow` (title has no limit) | no | n/a | fine |
| `IPadShell.swift:39` `.lineLimit(1)` | sidebar saved-list name | **Yes**: "Things to reme…" (60, 63, 65) | No | drop the count column for that row, or two lines |
| `IPadShell.swift:53` `.lineLimit(1)` | sidebar person | no | n/a | fine |

### 6.3 Sites in Lists

| Code | Text | Seen cut off? | Short form? | Fix |
|---|---|---|---|---|
| `ListsView.swift:85` `.lineLimit(1)` | comma-joined preview of saved titles | not in 11 (the Saved section is below the fold); it cuts by construction once there are two or three items | Items have short titles; the preview is a joined string | replace with a count ("3 places") or the newest item's short title alone |
| `ListsView.swift:153` `.lineLimit(1)` | "8 from messages" | no | n/a | fine |
| `ListPages.swift:31` `.lineLimit(2)` | to-do title | no | property exists, probably nil (above) | brain annotates list rows; then full → short |
| `ListPages.swift:32` `.lineLimit(1)` | "Tomorrow, 3:00 PM · Household · from Sarah" | no ("Household" only in 12) | n/a | ladder dropping "from …" first |
| `ListPages.swift:194` | "+ title" re-add chips in a sideways scroller | — | Yes | fine (scrolls), or wrap |
| `ListPages.swift:362` `.lineLimit(2)` | saved card title | not in set | No | three lines; cards have room |
| `ListPages.swift:367, 370` `.lineLimit(2)` | "Recommended by … · “quote”" | — | message text | acceptable |
| Large titles | list name as the large title (`ListPages.swift:235`) | "Groceries" fits | n/a | a long list name is shrunk or cut by the system; check with "Things to remember" |

### 6.4 Summary

- **Four truncations are visible in the screenshots**: the two review-banner lines, the "Also Mentioned" caption, the iPad sidebar list name.
- Titles of to-dos and events have short forms available and do not use them in the app.
- The cut-offs the owner can see today are all in text that has **no** short form (review banner, people captions, saved previews). Those need layout or copy changes, not `TitleForms`.

---

## 7. Windows theme vs iOS tokens

`theme.slint` is 24 colours and an icon font. Like iOS it has no spacing, radius or type tokens; those are literals in `parts.slint` and `app.slint` (3,969 lines).

### 7.1 Mapping

| Role | iOS | Windows | Verdict |
|---|---|---|---|
| Page | `systemGroupedBackground` (#F2F2F7 / black) | `Theme.mica` #EFF3F7 / #202020 | matched to platform |
| Card | `secondarySystemGroupedBackground` (white / #1C1C1E), no border | `Theme.card` white / #2D2D2D + 1 px `Theme.border` (`parts.slint:82-87`) | platform idiom; fine |
| Primary / secondary / tertiary text | `.primary` / `.secondary` / `.tertiary` | `text` / `sub` / `faint` | matched |
| Accent | `.tint(.blue)` (`SecondBrainApp.swift:41`) | `accent` #005FB8 / #60CDFF | platform blues |
| Late, now | `.red` | `red` #C42B1C in **both** modes (`theme.slint:25`) | **drift**: no dark value. #C42B1C on #202020 is about 2.9:1, under the 4.5:1 needed for the 11–12 px red text it is used for (now time `parts.slint:200-202`, late time `:229`, late sub `:279`) |
| Promise | `.teal` | `teal` | matched |
| Event | **calendar colour**, default green (`TimelineView.swift:794`) | `green` / `green-bg` for **every** event (`parts.slint:239, 246`); `Entry` has no colour field (`:4-15`) | **drift**: iPhone shows a blue Book club and an orange Soccer practice (03); Windows shows them all green |
| Reminder on Today | bare ring on the spine | bordered card with a 3 px accent bar, the same shape as an event (`parts.slint:236-247`) | **drift**: "events are blocks, reminders are circles on the line" is not on Windows |
| Now line | white-on-red time pill, 12 pt dot with halo, 2 pt rule | red 11 px bold text, 8 px dot, 2 px rule (`parts.slint:195-219`) | close; no pill |
| Selected day | `Color.primary` fill (black / white); today's number red | accent fill; today = accent **border** (`app.slint:263-265`) | **drift**: red means "today/now" on iOS; Windows uses blue for it |
| Check | circle | 18 px rounded square (`parts.slint:141-161`) | platform idiom; keep |
| Avatar | grey gradient + rounded initials (`Components.swift:69`) | **blue** gradient #4F8FD6 default (`parts.slint:165, 170`) | drift |
| Waiting / saved / weather | orange (and blue for waiting in `Color.category`) | `orange` for weather and saved glyphs (`app.slint:324`) | inherits the iOS inconsistency |
| Birthday / loved | `.pink` (`PeopleView.swift:167`, `PersonPage.swift:208`) | no token | missing |
| Selection | accent 12 % | `sel` (neutral 5.5 %) + 2 px accent border | platform idiom |
| Wash | 14–16 % of the colour | `green-bg`, `orange-bg` fixed pairs | only two washes exist |
| Radii | 24 / 14 / 10 | 8 card, 6 block, 4 control; strays 5 (x3), 9, 10, 12, 13, 2 | three real steps + five strays |
| Type | SwiftUI text styles | px literals: 28 title, 20 / 18 headings, 16, 14 body, 13, 12 caption, 11 | 14 / 12 dominate (33 / 40 uses); **13 px used 25 times** as a second caption; 15 px twice |
| Section header | bold ~20 pt + count | `SectionTitle` 14 px semibold + `Caption` (`app.slint:223-240`) | proportionate; one style used consistently, which iOS cannot say |
| Page title | large title | `PageTitle` 28 px semibold + 14 px subtitle (`app.slint:242-257`) | every Windows page can have a subtitle; on iOS only Today does |
| Spacing | 12 lead gap | 12 most common (30); also 8, 6, 16, 10, 14 | similar spread |
| Truncation | `lineLimit` | `overflow: elide` 33 times (27 `app.slint`, 6 `parts.slint`); the timeline title is one elided line (`parts.slint:254-260`) where iOS allows two | stricter than iOS: **more** cut-off text on Windows |
| Colours outside the theme | — | `app.slint:914` (#44272A / #FDE7E9), five `#00000030` scrims, drop-shadow colours | should be `Theme.error-bg`, `Theme.scrim`, `Theme.shadow` |
| Shadows | none on cards | drop shadows on dialogs | platform idiom |
| "No purple" | `Components.swift:15` | `theme.slint:1` | matched |

### 7.2 Where it has drifted, in order of how much the owner would notice

1. Events lose their calendar colour.
2. Reminders on Today are cards, not circles on the line.
3. "Today" is blue on Windows and red on iPhone.
4. Titles are elided to one line.
5. Red has no dark-mode value.
6. Avatars are blue instead of grey.
7. A 13 px size sits between body and caption with no rule for when to use it.

---

## 8. Recommendations for one design language

Everything here is an edit to `Design/*.swift` plus call-site replacements; nothing needs a new dependency. Names are suggestions.

### 8.1 Tokens (add to `Design/Components.swift`, or a new `Design/Tokens.swift`)

```swift
/// One spacing scale. Nothing in Today, People or Lists uses a number that is not here.
enum Space {
    static let hair: CGFloat = 2     // title → meta
    static let xs: CGFloat = 4
    static let s: CGFloat = 8        // between chips, between buttons
    static let m: CGFloat = 12       // lead → text, between cards
    static let l: CGFloat = 16       // page margin, card padding (horizontal)
    static let xl: CGFloat = 24      // between sections
}

enum Radius {                         // unchanged values
    static let card: CGFloat = 24
    static let inner: CGFloat = 14
    static let chip: CGFloat = 10     // icon tiles, small stamps
}
// Rule: anything under 40 pt tall that is a control or a tag is a capsule; never a literal radius.

enum Size {
    static let lead: CGFloat = 36     // the slot every row's leading element sits in (Today already uses 36)
    static let check: CGFloat = 24    // ring, 2 pt stroke
    static let tile: CGFloat = 30     // icon tile
    static let avatarS: CGFloat = 20  // inline, beside text
    static let avatarM: CGFloat = 36  // row lead
    static let avatarL: CGFloat = 64  // faces
    static let avatarXL: CGFloat = 80 // person header
    static let rowMin: CGFloat = 56   // two-line row; 44 for one line
}

extension Color {
    static let page = Color(.systemGroupedBackground)
    static let surface = Color(.secondarySystemGroupedBackground)
    static let fill = Color(.tertiarySystemFill)
    static let hairline = Color(.separator)
}

/// What a colour means. The only place these are decided.
enum Tone {
    static let now = Color.red          // now line, today's date, late
    static let promise = Color.teal     // "You promised"
    static let waiting = Color.orange   // one value: replaces .blue in Color.category
    static let done = Color.green
    static let date = Color.pink        // birthdays, loved
    static let ours = Color.accentColor // the sparkle
    /// A colour as a background wash: stronger in Dark so blocks stay visible on black.
    static func wash(_ c: Color, _ scheme: ColorScheme) -> Color { c.opacity(scheme == .dark ? 0.26 : 0.15) }
}
```
Fourteen avatar sizes become four; four wash opacities become one function; `Color.category`'s waiting case changes from `.blue` to `Tone.waiting` (`Components.swift:23`).

### 8.2 Type ramp (SwiftUI text styles only; no `font(.system(size:))` outside symbol sizing)

| Role | Style | Used for |
|---|---|---|
| Page title | system large title | Today, People, Lists, list pages |
| Section title | `.title3.weight(.semibold)` | every section header, on every screen |
| Stat | `.title.weight(.bold)` + `.monospacedDigit()` | tile counts |
| Row title | `.body` | every row; `.weight(.semibold)` only for events |
| Card title | `.subheadline.weight(.semibold)` | Today's cards, attention rows |
| Meta | `.subheadline`, `.secondary` | **every** second line (replaces `.footnote` at `PeopleView.swift:120,197`, `ListPages.swift:32`, `IPadToday.swift:236`, `PersonPage.swift:213,235`) |
| Small | `.footnote`, `.secondary` | timestamps under faces, tertiary notes |
| Time | `.caption.weight(.medium).monospacedDigit()` | timeline time column |
| Badge | `.caption2.weight(.bold)` | numbers on capsules |

```swift
extension Font {
    static let sectionTitle = Font.title3.weight(.semibold)
    static let rowTitle = Font.body
    static let cardTitle = Font.subheadline.weight(.semibold)
    static let meta = Font.subheadline
    static let timeLabel = Font.caption.weight(.medium).monospacedDigit()
    static let badge = Font.caption2.weight(.bold)
}
```
Today's reminder title drops from `.medium` to regular (`TimelineView.swift:889`); events stay semibold, which keeps "blocks are heavier than circles".

### 8.3 One row anatomy

```
|16|<- 36 lead ->|12| Title                       body, wraps to 2 lines      | trailing |16|
                    | Meta                        subheadline secondary, wraps to 2
min height 56 · title → meta 2 · lead centred on the first line
```
- **Lead** (36 pt slot): check ring 24 | icon tile 30 | avatar 36. Today's timeline is the same row with a 60 pt time gutter in front; `Size.lead` is already its column width.
- **Trailing**, one of: count (`.subheadline`, secondary, monospaced) + chevron; a small capsule button; a 20 pt avatar. Never two.
- **Event block** keeps its tinted block but its text starts at the same x as a reminder's: move the 12 pt inner padding into the block's bleed so "Piano lesson" and "Pay the water bill" line up.
- **Check ring**: one view, replacing the five in section 2.2. Promote `CheckCircle` (`Components.swift:438`): ring colour = `Tone.now` if late, `Tone.promise` if a promise, else the list colour, else secondary; done = filled in the same colour with a white `checkmark`. One done look everywhere.
- **Marker**: `Sparkle` (`sparkle`, caption2 bold, `Tone.ours`) directly after the title, on every surface. Move it from `TimelineView.swift:750` to `Design/`. Delete the teal `sparkles` at `ListPages.swift:36`.
- **Meta grammar**: `when · list · who`, single-space " · ", built by one function (extend `RowMeta` in `Rows.swift:71-93` to take a `TimelineEntry`, and delete `TimelineView.swift:956-968` and `ListPages.swift:62-74`). Late part in `Tone.now`; "You promised" in `Tone.promise`; "Waiting on Sarah" with no dot.

Implementable as `struct BrainRow<Lead: View, Trailing: View>` in `Rows.swift`, with `ReminderRow`, `ListLineRow`, `PersonLine`, `MyListRow`, `AnytimeRow` and `ReminderLine` as thin wrappers, then merged.

### 8.4 One section header

`HeaderRow` restyled, used everywhere a section has a name:

```
Needs Attention  1                                   See All
.sectionTitle     .meta secondary                    .meta, tint
```
- Title Case for app strings. Brain-supplied titles are fixed at the source ("Group Chats").
- Count is a separate secondary `Text`; a red "Overdue" tints the title only.
- Replaces the uppercase footnote headers at `IPadToday.swift:196-197, 208-209`. The iPad sidebar's own group labels (`IPadShell.swift:65-69`) may stay system-style: that is navigation, not content.
- On iPad, give the split view's list column the same white-card, black-header look as iPhone (`.listStyle(.insetGrouped)` is already set; the sidebar look comes from the column, so set `.scrollContentBackground(.hidden)` + `Color.page` behind it and check in a screenshot).

### 8.5 One card style

```swift
extension View {
    /// A card on the page: one padding, one colour, one radius. No stroke, no shadow.
    func card(padding: CGFloat = Space.l) -> some View {
        self.padding(.horizontal, padding).padding(.vertical, Space.m)
            .background(Color.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
    }
    /// The one card that asks for a decision (review): same card, 1.5 pt outline in its tone.
    func cardOutline(_ tone: Color) -> some View {
        overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(tone.opacity(0.8), lineWidth: 1.5))
    }
}
```
Replaces the 19 hand-written backgrounds. Card padding becomes H16 V12 everywhere (today: five values). Inside a card, a leading glyph is a 30 pt `IconTile` in the tone colour, which also fixes the white cloud: a tile gives the glyph a coloured ground in both modes.

Grouped lists: do not let a one-row section become its own pill with its own header. Rule for the Lists and People proposals: a header needs at least two rows under it on a list that is grouped by a property of the row (aisle, day); otherwise put the group name in the row's meta or use an in-card divider with a caption. That turns Groceries (13b) from three headers + three pills into one card.

### 8.6 One chip, one badge

```swift
/// A tag: capsule, tinted. Replaces Pill, AllDayChip, the widget Chip and the site tag.
struct Chip: View {
    var text: String; var symbol: String? = nil; var tone: Color = .secondary
    // .font(.caption.weight(.semibold)), padding H8 V4, Tone.wash(tone), capsule, foreground tone
}
/// A count on a capsule: white on the tone. Review count, face count, tab badge.
struct CountBadge: View {
    var count: Int; var tone: Color = .accentColor
    // .font(.badge), min 18 x 18, padding H5, capsule
}
```
Badge colour rule: red = needs you now (tab bar), orange = to review, accent = open items. Plain grey numbers are always `.meta` (15 pt): fixes the 15 / 17 pt split between People and Lists.

Buttons in content: `.bordered` or `.borderedProminent`, capsule, `.controlSize(.small)`; one prominent button per card at most. The four Person actions become capsules or circles, never `roundedRectangle(radius: 14)`.

### 8.7 Text rules ("no cut-off text")

1. **Titles never end in "…".** A title wraps to two lines; if the full title needs more, show the short form. One shared view:
   ```swift
   /// The longest form that fits whole in `lines` lines.
   struct FitTitle: View {
       let forms: [String]; var lines = 2
       var body: some View {
           ViewThatFits(in: .vertical) {
               ForEach(forms, id: \.self) { Text($0).lineLimit(lines).fixedSize(horizontal: false, vertical: true) }
           }
       }
   }
   ```
2. **Move `FitLine` out of the widget target** into `ios/SecondBrain/Shared/` (already compiled into the app, widgets and share extension per `project.yml`), with `FitTitle` and `FitPhrase` beside it. Add `titleForms` to `Item`.
3. **Meta lines drop parts, never letters**: `FitLine`-style ladder over `[when · list · who, when · who, when]`.
4. **Our own sentences use `FitPhrase`** with a last form that fits 120 pt.
5. **Quoted message text is the only thing that may clamp** (two lines), and only where a tap opens the full message.
6. **No string is built to be longer than its slot**: no comma-joined previews, no `Add “…”?` wrappers around a title, no second fact appended to a caption.
7. Brain work this implies: short titles on review proposals and on list rows; Title Case section names; attention titles ≤ 40 characters.

### 8.8 Glass vs plain surfaces

| Layer | Treatment |
|---|---|
| Floats above scrolling content: bottom bar capsule, + button, toolbar buttons (system), toast, iPad floating + | Liquid Glass (`.glassEffect(.regular…)`, `.interactive()` for single round buttons), grouped in one `GlassEffectContainer` per cluster |
| Behind glass | **Nothing.** No colour, gradient or material backdrop, ever (section 4) |
| Content: cards, rows, tiles, chips, blocks | Opaque system grouped colours and tone washes. Never glass (keeps the rule already written at `Rows.swift:4-6`) |
| Buttons inside content | `.bordered` / `.borderedProminent` capsules. `.glass` / `.glassProminent` only for controls that float (FocusView's are full-screen and fine) |
| Materials | `.bar` only for the offline strip |
| Shadows | Only on cards that physically move (swipe deck) |
| Widgets | Solid black / white container, tone washes, no glass |
| Windows | Mica page, `Card` layer; add `Theme.red` dark value, per-event colour, and `Theme.scrim` / `Theme.shadow` |

### 8.9 What each client has to do

| Change | iPhone | iPad | Widgets | Windows |
|---|---|---|---|---|
| Tokens (`Space`, `Size`, `Tone`, fonts) | call-site replacements in the five screen files | same code | adopt `Tone` and `Chip` in `TodayWidget.swift` | add `radius-*`, `font-*`, `space-*` properties to `Theme`; remove 13 px and stray radii |
| One row | merge six rows into `BrainRow` | Anytime and inspector rows follow | `TodoRow` uses the same ring colours (already does) | `TimelineRow`: reminders become a ring row; `ItemLine` title wraps |
| One header | People, Person, Lists unchanged in look | side column + split-view column match iPhone | `SectionTitle` stays (uppercase is right at caption2 size) | `SectionTitle` already single-style |
| One card / chip / badge | Today cards, tiles, saved cards | same | `Chip` shared | `Card` exists; add a `Chip` component |
| No cut-off text | `FitTitle` / meta ladder; review banner and people caption copy | sidebar list name | section 5 table | replace `overflow: elide` on titles with `wrap: word-wrap` + short forms |
| Event colour | — | — | — | carry `color` in `Entry` |
| Bottom bar | section 4 | n/a | n/a | n/a |
| `docs/PARITY.md` | update "Bottom bar" and "Short titles" rows; add a "One row / header / card style" row | | | |

### 8.10 Order that keeps each step shippable

1. Tokens + `card()` + `Chip` + `CountBadge` + check ring (no visual change beyond the unifications listed).
2. `FitLine` / `FitTitle` / `FitPhrase` shared; widget fixes from section 5 (includes "The rest of tod…").
3. Bottom bar (section 4).
4. Row merge, header unification, title alignment between tabs: these are the visible redesign and belong to the per-section proposals.
