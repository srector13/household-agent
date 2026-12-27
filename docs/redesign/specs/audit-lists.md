# Lists — audit of the current section (v2)

Scope: the Lists tab and every page it opens, on iPhone, iPad, Windows and widgets. Read-only audit; nothing in the repo was changed.

How to read this:

- **Seen** = I opened the PNG and am describing pixels. **Code** = read from source, not visible in a screenshot. **Inferred** = arithmetic or reasoning from code, not verified on a device.
- Screenshots are 1206 x 2622 px = **402 x 874 pt @3x** (iPhone). Point values marked "measured" were taken by scanning pixel rows/columns in the original PNG and dividing by 3.
- The two iPad PNGs are stored rotated 90 degrees. Upright copies I made for reading: `tmp-lists/65-ipad-lists-rot.png` and `tmp-lists/66-ipad-list-rot.png` (2420 x 1668 px = 1210 x 834 pt @2x).
- Paths are relative to `/home/user/household-agent`.
- One correction to the brief: the saved-card views are in `ios/SecondBrain/Screens/ListPages.swift` (lines 285-415), not `LearningViews.swift`. `LearningViews.swift` holds the People "About" section, the learned-things deck and the Nightly Learning settings page; none of it is part of Lists.

---

## 1. Inventory

### 1.1 iPhone — Lists home (`ListsView` / `ListTiles`, `ListsView.swift:4-140`) — seen in `11-lists.png`, `25-lists-dark.png`

Loads three endpoints at once (`ListsView.swift:8-13`): `GET /api/v1/lists` (`ListsHome`), `GET /api/v1/items?tab=todos` and `GET /api/v1/items?tab=collections` (both only to feed search). Saved offline as `lists.v2`.

| # | Element (top to bottom) | What I see | Data | Tap | Swipe | Long-press |
|---|---|---|---|---|---|---|
| 1 | Empty navigation bar row | 44 pt of blank space above the title; no toolbar buttons | none | — | — | — |
| 2 | Large title "Lists" | 34 pt bold, left edge 16 pt | static string | — | — | — |
| 3 | Search field | Grey capsule, 44 pt tall, placeholder "Search to-dos and saved things" | `@State query`; filters `todos.items` + `collections.groups[].people[].items` on title, person, collection label, list, my notes, url (`ListsView.swift:129-139`) | Focus, keyboard; bottom bar hides | — | — |
| 4 | Smart tiles, 2 x 2 grid | White rounded tiles: a white glyph on a 32 pt coloured circle top-left, a 28 pt bold count top-right, a grey 15 pt semibold title bottom-left. Today (blue, sun) 6 · Upcoming (red, calendar) 4 · Waiting On (orange, hourglass) 1 · Someday (dark slate, tray) 6 | `ListsHome.smart[]`: `key`, `title`, `count`. Symbol is client-side (`Models.swift:2082-2089`), colour is client-side (`ListsView.swift:119-126`) | Push `Route.list("smart:<key>")` | — | — |
| 5 | Header "Your Lists" | ~20 pt bold, left edge 36 pt | static; section hidden when `mine` is empty | — | — | — |
| 6 | Your-list rows (one white card) | 32 pt rounded-square gradient icon (cart for shopping lists, bulleted list for the rest) in the list's Reminders colour; name 17 pt; optional grey 15 pt second line "8 from messages"; grey count; grey chevron. Seen: Groceries 3 · Household "8 from messages" 12 · Work 1 · "⏳ Waiting on" "1 from messages" 1 | `ListsHome.mine[]`: `name`, `color`, `count`, `from_messages`, `shopping`, `hidden` | Push `Route.list("mine:<name>")` | — | Context menu with one item: "Hide List" / "Show on Lists" → `PUT /api/v1/lists/mine/{name}` |
| 7 | "N hidden" disclosure (last row of the card, only if any are hidden) | Not in the screenshots (code) | `mine[]` where `hidden` | Expands the hidden lists inline, names in grey | — | Same context menu |
| 8 | Header "Saved" | Seen only as a half-faded "Saved" sliding under the gradient above the bottom bar (`11-lists.png`, y ≈ 2270 px) | static; section hidden when every collection has `count == 0` | — | — | — |
| 9 | Saved rows (below the fold) | Seen on iPad (`65-ipad-lists.png`): 32 pt icon tile (teal "person card" for Things to remember, red pin for Places to try), label, grey one-line preview "Loves fly fishing", count, chevron | `ListsHome.saved[]`: `key`, `label`, `count`, `preview[]` (first 3 titles, joined with ", ", `lineLimit(1)`). Icon and colour are client-side (`ListStyle`, `ListsView.swift:177-200`) | Push `Route.list("saved:<key>")` | — | — |
| 10 | "Done" row (own card, last) | Not visible in any screenshot (code): green check icon tile, "Done", chevron, no count | static | Push `Route.list("done")` → legacy history page | — | — |
| 11 | Bottom bar | Glass capsule with four icons (Lists selected: blue grid on a grey pill; Settings carries a red "2" badge) and a separate round glass + button. A 36 pt gradient plus a solid block of page colour sits behind it (`SecondBrainApp.swift:305-314`) | `AppModel.barCollapsed`, `info.reviewCount` | Tab switch; tapping Lists again pops to the home | — | + press-and-hold = dictate |

While searching (code, `ListsView.swift:41-51`): the tiles and sections are replaced by one section headed "Results N" of `ReminderRow`s, or the line `Nothing matches “query”.`

### 1.2 iPhone — smart list page (`SmartListPage`, `ListPages.swift:90-162`) — seen in `12-list-upcoming.png`, `12b-list-swipe.png`

Data: `GET /api/v1/lists/smart/{key}` → `{key, entries: [ListLine]}`. A `ListLine` is a timeline entry plus `list`, `from_label`, `from_at`, `aisle`.

| # | Element | What I see | Data | Tap | Swipe | Long-press |
|---|---|---|---|---|---|---|
| 1 | Back button | Round glass button with a chevron, top-left | — | Pop | Edge-swipe back | — |
| 2 | Large title "Upcoming" | 34 pt bold | client-side map from key (`ListPages.swift:129`) | — | — | — |
| 3 | Segmented control | "By Day" (selected) · "By Person" · "By List", 32 pt tall | `@State mode`; default By Day, By List for Someday; not remembered between visits | Regroups the same entries | — | — |
| 4 | Group header | ~20 pt bold title with a small grey count beside it: "Tomorrow 1", "Mon Dec 28 2", "Fri Jan 1, 2027 1". By Person adds a 20 pt avatar before the name; "Overdue" is red | By Day: `entry.late` → "Overdue", else `BrainDate.niceDay(due)`, else "No Date". By Person: `entry.person.label` or "Just You". By List: `line.list` or "Reminders" | — | — | — |
| 5 | Row (`ListLineRow`) | Blue ring; title 17 pt; grey 13 pt line "Household"; on two of the four rows a 24 pt contact photo and a small teal sparkle at the right edge. Each date group is its own white card | Ring colour: red if `entry.late`, else `entry.color` (the list's colour), else grey. Title `entry.title`. Line 2: due date/time, list name (hidden in By List), `from_label` + day (only when there is no person). Avatar `entry.person`. Sparkle when `entry.ours` | Row: fetches `GET /api/v1/items/{id}` then opens `ItemDetailSheet` — **only if `entry.itemId` exists**; rows that are plain Apple reminders do nothing. Ring: marks done (`setDone` or `appleDone`), toast, no undo | Right-swipe (leading edge): green "Done" (seen in `12b-list-swipe.png`: a green pill with a check, the word "Done" under it, the row turns grey and slides right). **No trailing swipe.** | Context menu: "Done" only (plus "Move to Aisle" on shopping lists) |
| 6 | Empty state | Code: "All Clear" with a checklist icon, under the segmented control | `entries.isEmpty` | — | — | — |

### 1.3 iPhone — one of your lists (`MyListPage`, `ListPages.swift:167-283`) — seen in `13b-groceries.png`

Data: `GET /api/v1/lists/mine/{name}` → `ListDetail {name, color, shopping, count, hidden, sections[{title, entries}], checked[{item_id, title, at}], aisles[]}`.

| # | Element | What I see | Data | Tap | Swipe | Long-press |
|---|---|---|---|---|---|---|
| 1 | Back button, "…" button | Two round glass buttons | — | "…" opens a menu with one item: "Hide from Lists" / "Show on Lists" | — | — |
| 2 | Large title "Groceries" | 34 pt bold | `d.name` | — | — | — |
| 3 | Add field (own white card) | Orange filled plus circle, placeholder "Add an item…" ("Add a to-do…" on non-shopping lists) | `d.color` tints the plus; `@State draft` | Keyboard; Return → `POST /api/v1/lists/mine/{name}/items {title, force}`; toast "Added to Produce"; field keeps focus. A near-duplicate raises the alert "Already on the list" with "Add Anyway" / "OK" | — | — |
| 4 | Re-add chips (second row of the same card, only when something was ticked in the last 2 days) | Not in the screenshot (code): horizontally scrolling small capsules "+ Bananas", up to 6 | `d.checked[].title` minus what is open | Adds it again | Horizontal scroll | — |
| 5 | Aisle header | ~20 pt bold with a small grey count: "Produce 1", "Pantry 1", "Household 1". Non-shopping lists have one section and no header | `sections[].title`, `entries.count` | — | — | — |
| 6 | Row | Orange ring, title ("Bananas", "Coffee beans", "Paper towels"). One row per card, so each card is a 54 pt pill | as 1.2 #5 | as 1.2 #5 | Right-swipe: Done | Context menu: "Done", "Move to Aisle ▸" (15 aisles; the current one is disabled) → `POST /lists/mine/{name}/aisle`, toast "Moved to Dairy & eggs — it goes there from now on" |
| 7 | Checked disclosure (last card, only when `checked` is non-empty) | Not in the screenshot (code): grey label "3 checked · tap to re-add"; expanded rows show a green check, grey title and a blue "Add Again" text button | `d.checked[]` | Expand; "Add Again" re-adds with `force` | — | — |
| 8 | Empty state | Code: "Nothing on Groceries" with a cart icon, under the add field | `sections.isEmpty` | — | — | — |

### 1.4 iPhone — saved things (`SavedCardsPage` / `SavedCardView`, `ListPages.swift:289-415`) — seen in `13-saved-cards.png`

Data: `GET /api/v1/lists/saved/{key}` → `{key, label, cards[]}`, card = `{item_id, title, url, image, site, link_title, who, person, quote, at, status, notes}`.

| # | Element | What I see | Data | Tap | Long-press |
|---|---|---|---|---|---|
| 1 | Back button + **inline** title "Places to try" | Small centred 17 pt semibold title — the only list page without a large title | `d.label` | Pop | — |
| 2 | Segmented control | "All" (selected) · "Want" · "Done" · "Loved", 31 pt tall | `@State filter` on `card.status` | Filters | — |
| 3 | Summary line | Grey 15 pt "1 saved · newest first" | `cards.count`, count where status ≠ want | — | — |
| 4 | Card header | 140 pt tall pink-to-red gradient with a white pin glyph in the middle and a dark capsule "example.com" bottom-left. No photo in the demo | `card.image` (AsyncImage over the gradient), `card.site`; glyph and tint from `ListStyle` | Whole card: opens `card.url` in the browser if there is one, otherwise the detail sheet | Context menu: "Open Link", "Details" |
| 5 | Card title | "Taqueria El Sol on Main St", 17 pt semibold, max 2 lines | `card.title` | (card tap) | — |
| 6 | Who + quote | A 20 pt grey circle with the initial "S", then grey 13 pt "Recommended by Sarah · “We should try the new taco place on Main”" on two lines, max 2 lines | `card.who`, `card.quote` (first 140 characters of the message) | (card tap) | — |
| 7 | Status buttons | Three capsules: "Want" with a bookmark (blue text on pale blue = selected), "Done" with a check and "Loved" with a heart (grey on grey). Measured 28 pt tall, 81-90 pt wide | `card.status` | `POST /api/v1/items/{id}/saved_status`; optimistic, reverts on error | — |
| 8 | Empty state | Code: "Nothing here" with the collection's glyph | filtered `cards.isEmpty` | — | — |

### 1.5 iPhone — legacy pages still reachable (`ListDetailView` / `ItemsList`, `ListsView.swift:231-354`)

- **Done** (`Route.list("done")`): `GET /api/v1/items?tab=history` (up to 200 items with status completed, cancelled, undone, rejected, failed or deleted). One section of `ReminderRow`s. Empty: "Nothing finished yet".
- **`col:<key>`**: saved things as plain `ReminderRow`s grouped per person. Reachable only from the iPad sidebar's "Saved Lists" shortcuts (`IPadShell.swift:44`). Empty: "Nothing Saved Yet".
- Keys `scheduled`, `all`, `waiting` are still handled (`ListsView.swift:253-272`) but nothing navigates to them any more.

`ReminderRow` (`Rows.swift:12-68`) is a different row from `ListLineRow`: grey ring or a category glyph, title with no line limit, optional "Start: first step", a 15 pt metadata line (when · where · who, red when late), a link glyph. Tap opens the detail sheet. Right-swipe Done; **left-swipe Later and Delete**; a seven-item context menu (Mark done, Focus on this, Remind me later…, Pick a date…, Break It Down, Edit…, Delete).

### 1.6 Sheets a list row can open

- `ItemDetailSheet` (`Rows.swift:97-217`), medium/large detents: kind label + title + first step; Due / List / Person / Tags / link; Steps checklist with "Break It Down"; "Where it came from" with the quoted message and "Open Sarah's message"; Mark done / Focus on this / Change the date… / Delete; History. "Edit" top-left, "Done" top-right.
- `ItemEditSheet` (`Editing.swift:8-183`): Title, Short Title, Due (Date, Time, Repeat), Person, Notes.
- `DatePickSheet` (`ItemActions.swift:144-221`) and the "Remind me" confirmation dialog built from `GET snooze options` (`ItemActions.swift:72-78`).
- `31-reminder-actions.png` shows a **different** sheet: the one Today's timeline opens on long-press (`TimelineView.swift:1063-1100`). Seen: a translucent sheet titled "Return library books", a "Move" section with five rows in blue text with blue icons — "Later Today / Two hours from now", "This Evening", "Tomorrow", "Next Week", "Pick a Date & Time…". Blurred colour from the Today screen shows through the sheet. Lists does not use this sheet at all.

### 1.7 iPad — seen in `65-ipad-lists.png`, `66-ipad-list.png`

Three columns: app sidebar (~280 pt), the Lists home as the split view's list column (350 pt ideal, `IPadShell.swift:139`), and the detail (~580 pt in landscape). Differences from iPhone:

- The Lists column has an **inline** "Lists" title and a glass search field; there is a second sidebar-toggle button at its top-right in addition to the one above the app sidebar.
- Tiles are white, but "Your Lists" / "Saved" headers are grey and lighter, and the row cards are **grey**, not white (the column takes the sidebar list look).
- Before a list is picked the detail is pure white with a grid icon and "Pick a list" (`SecondBrainApp.swift:152`). After picking, the detail is the same page as iPhone on the light-grey grouped background, with an inline title, a "…" button, and a **back chevron** top-left.
- The picked list (Groceries in `66-ipad-list.png`) is **not highlighted** in the Lists column.
- Picking a list replaces the detail rather than stacking (`AppModel.navigate`, `AppModel.swift:297-305`).
- The app sidebar carries its own "SAVED LISTS" block (`IPadShell.swift:34-47`): blue bookmark, label, count. Seen: "**Things to reme…**" 1 (cut off) and "Places to try" 1. These push `col:<key>`, the legacy page, not the cards page.
- The sidebar's Review item uses the same tray icon as the Someday tile.
- Menu bar (`BrainCommands`, `IPadShell.swift:169-241`): ⌘3 opens Lists. The whole "Item" menu (Mark Done, Edit…, Later Today, Tomorrow, Delete…) acts on `app.inspect`, which only Today's inspector sets, so it is disabled everywhere in Lists.
- Saved cards use `GridItem(.adaptive(minimum: 300, maximum: 520))`; in a ~580 pt detail that is one column (inferred: two columns need 646 pt).

### 1.8 Windows — read from `windows/ui/app.slint:1706-2026`, `windows/src/present.rs:713-826`, `windows/src/app.rs:1327-1540`

- **Left column, 280 px**: "Lists" 20 px semibold; then one flat list with caption headers "SMART", "YOUR LISTS", "SAVED" (12 px, weight 600, grey). Each row is 36 px, radius 5 px: the **same** list glyph for every row tinted by a colour, label 14 px (`overflow: elide`), count 14 px semibold grey. Selected row: tinted background plus a 3 x 16 px accent bar. Hidden lists last at 55 % opacity. Saved collections with zero items are listed too.
- **Opens on** the first visible shopping list, else Today (`default_list_key`) — never an empty placeholder.
- **Right pane** (28 px padding): title 28 px semibold (in the list's colour for your lists), subtitle "3 things · 8 from messages", a "Hide from Lists" text button for your lists.
- **Add field** on smart lists and your lists: placeholder `Add an item (Enter) — e.g. “2 avocados”` or "Add to Today". On a smart list the text goes through capture ("Added — your brain is filing it.").
- **Smart list**: one card, flat rows, **no grouping control** (no By Day / By Person / By List). Empty: "Nothing here."
- **Your list**: aisle cards in two balanced columns, card title 14 px semibold; each shopping row has a "…" button that opens a modal "Move “Bananas” to" with the 15 aisles; then a "Checked · N" card captioned "last 2 days" with a "Re-add" button per row. Empty: "Nothing on this list."
- **Row** (`ItemLine`, `app.slint:298-352`): 44 px min height, a **square** checkbox, title 14 px (elided), right-aligned grey 13 px sub-text (elided, max 220 px): "from Sarah", or "Tomorrow · Household". No avatar, no sparkle, no red for late. Click opens the item only when it has an `item_id`.
- **Saved**: horizontal cards — 120 x 84 px thumbnail (or the site name as text), title 15 px semibold (elided), teal 12 px "example.com · from Sarah", quote 13 px (2 lines, elided), buttons Want / Done / Loved (28 px tall, the selected one filled with the accent) and "Open". **No All/Want/Done/Loved filter.**
- Not on Windows at all: search in Lists, the Done page, Later / Delete / Edit on a list row, re-add chips, the "N hidden" disclosure (hidden lists are simply dimmed).
- Each list is cached for offline use (`fetch(..., "list-<key>")`, `app.rs:770-800`).

### 1.9 Widgets — `ios/SecondBrainWidgets/TodayWidget.swift`

Only one widget is about lists: **To-Dos** (`TodosWidget`, lines 194-207; view lines 803-890). Sizes: small, medium, large, iPad extra large, iOS 27 tall, Lock Screen rectangular.

- Data: `WidgetData.todayTodos` (today's reminders, overdue first, timed ones with their time) and `todayTodoTotal`. It is not driven by any Lists endpoint.
- Header: "To-Dos" in the tint colour (headline), "N more ›" link (not on small), total count in rounded bold title2.
- Rows (`TodoRow`, lines 412-440): a ring (red if late, teal if a promise, else the list's colour) that ticks the item from the Home Screen (`TickIntent`); a one-line title through `FitLine` (full → short ≤ 21 → tiny ≤ 12) with the time in front ("5:00 Pick up dry cleaning") and " · Sarah" at the end on large sizes.
- Columns: 1 (small, large, tall), 2 (medium), 3 (extra large).
- Empty: green "All clear" with a check. When only faded items exist: "Only older ones from other people — tap “more”."
- Lock Screen rectangular: "4 to-dos" plus two lines.
- Tap anywhere: `secondbrain:///items` → the Lists **home** (`AppModel.swift:422`), not the Today list the rows came from.
- The Today widget has a "TO-DOS" section using the same row. `QuickWidgets.swift` (Ask, Type, Talk controls and the Quick Actions widget) has nothing to do with lists.
- No widget shows a chosen list (Groceries), a smart list other than today's, or saved things. `docs/PARITY.md:53` records this as a gap.

---

## 2. Measured facts

### 2.1 Vertical budget on iPhone (measured from the PNGs, 874 pt tall screen)

| Screen | First content starts at | What fits before the bar's fade begins (743 pt) |
|---|---|---|
| Lists home (`11-lists.png`) | Search field at 168 pt | Search 44 pt, 10 pt gap, two tile rows of 85.7 pt with a 12 pt gap (182 pt), a 62 pt header band, four list rows (61 pt single-line, 69-70 pt two-line). **4 tiles + 4 rows.** Saved and Done are off-screen |
| Upcoming (`12-list-upcoming.png`) | Segmented control at 179 pt | Four to-dos take 395 pt: rows 68 pt each, plus a 71 pt band above the first card and 61 pt between cards. About 1 pt of header band for every 1.4 pt of row |
| Groceries (`13b-groceries.png`) | Add field at 168 pt (53.7 pt tall) | Three items take 284 pt: 53.7 pt per row plus a 61.7 pt header band above each. **95 pt per grocery item** |
| Places to try (`13-saved-cards.png`) | Segmented control at 132 pt | One card is 266 pt: a 140 pt placeholder gradient plus 126 pt of content |

### 2.2 Type, as written in code

| Thing | Swift | File:line |
|---|---|---|
| Tile count | `.font(.title.bold()).monospacedDigit().foregroundStyle(.primary)` | `ListsView.swift:218` |
| Tile title | `.font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)` | `ListsView.swift:220` |
| Tile glyph | `.font(.body.weight(.semibold)).foregroundStyle(.white).frame(width: 32, height: 32).background(color, in: .circle)` | `ListsView.swift:215-216` |
| Section header | `HeaderRow("Your Lists")` + `.headerProminence(.increased)`; count beside it `.font(.subheadline).foregroundStyle(.secondary)` | `ListsView.swift:73-75`, `Rows.swift:380-386` |
| Your-list / saved row name | default body, no modifier | `ListsView.swift:84`, `152` |
| Your-list / saved second line | `.font(.subheadline).foregroundStyle(.secondary).lineLimit(1)` | `ListsView.swift:85`, `153` |
| Row count | `.foregroundStyle(.secondary).monospacedDigit()` | `ListsView.swift:88`, `156` |
| Hand-drawn chevron | `Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)` (written three times) | `ListsView.swift:89`, `107`, `157` |
| List-line title | `Text(e.title).strikethrough(done)....lineLimit(2)` | `ListPages.swift:31` |
| List-line second line | `.font(.footnote).foregroundStyle(e.late ? Color.red : .secondary).lineLimit(1)` | `ListPages.swift:32` |
| List-line ring | `Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title3)` | `ListPages.swift:23-24` |
| Sparkle | `Image(systemName: "sparkles").font(.caption).foregroundStyle(.teal)` | `ListPages.swift:36` |
| Legacy row second line | `meta.font(.subheadline).lineLimit(2)` | `Rows.swift:32` |
| Saved card title | `.font(.headline).lineLimit(2)` | `ListPages.swift:362` |
| Saved card quote | `.font(.footnote).foregroundStyle(.secondary).lineLimit(2)` | `ListPages.swift:367`, `370` |
| Saved summary | `.font(.subheadline).foregroundStyle(.secondary)` | `ListPages.swift:308` |
| Saved status button | `Label(...).font(.subheadline.weight(.semibold))` + `.buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.small)` | `ListPages.swift:375-378` |
| Site chip | `.font(.caption.weight(.semibold)).foregroundStyle(.white)` on `.black.opacity(0.45)` capsule | `ListPages.swift:352-354` |
| Re-add chip | `.font(.subheadline)` + bordered capsule, `.controlSize(.small)` | `ListPages.swift:194-196` |

### 2.3 Spacing, sizes, radii

- Page margin 16 pt (system inset-grouped list; `.padding(16)` on the saved page, `ListPages.swift:316`).
- Tiles: `GridItem(.flexible(), spacing: 12)` x 2, grid `spacing: 12`, tile `.padding(12)`, inner `VStack(spacing: 10)` (`ListsView.swift:34`, `54`, `213`, `222`). Measured 85.7 pt tall, ~178 pt wide.
- All rows: `HStack(spacing: 12)`.
- Icon tile on rows: `IconTile(..., size: 32)` → `cornerRadius: size * 0.28` ≈ 9 pt, `color.gradient` fill, glyph `size * 0.5` = 16 pt semibold (`Components.swift:425-436`). Settings uses the same component at 29.
- Avatars: 24 pt on list lines (`ListPages.swift:35`), 20 pt in By Person headers (`:119`) and on saved cards (`:365`).
- Saved card: header `.frame(height: 140)`, body `.padding(14)` with `spacing: 8`, grid `spacing: 14`, status row `spacing: 6`.
- Radii: `Radius.card = 24`, `Radius.inner = 14`, `Radius.chip = 10` (`Components.swift:402-409`). Tiles and saved cards use `Radius.card`; list sections use the system inset-grouped radius, which at these row heights turns any one-row section into a full pill (seen in `13b-groceries.png`).
- Left edges on the Lists home (measured): title, search, tiles and cards at 16 pt; tile glyph at ~28 pt; section headers and row icons at ~36 pt. Three different left edges on one screen.
- Bottom bar: capsule ~55 pt tall, `PhoneBar.height = 60` reserved by `safeAreaInset` on every screen (`SecondBrainApp.swift:263`, `394`).

### 2.4 Colours, as written

- Backgrounds: `Color(.systemGroupedBackground)` page (measured #F2F2F7 light, black dark); `Color(.secondarySystemGroupedBackground)` tiles and cards (white light, #1C1C1E dark).
- Smart tile colours: `today → .blue`, `upcoming → .red`, `waiting → .orange`, `default → .slate` where `static let slate = Color(red: 0.20, green: 0.24, blue: 0.32)` (`ListsView.swift:119-126`, `Components.swift:16`).
- Your lists: `Color(hex: l.color) ?? .blue` (the Reminders list colour).
- Saved collections (`ListStyle.color`): gift ideas orange, things to remember teal, places red, recipes green, someday yellow, everything else blue.
- Ring: `done ? Color.green : e.late ? Color.red : Color(hex: e.color) ?? .secondary` (`ListPages.swift:24`).
- Status button tint: `st == s ? (s == "loved" ? Color.pink : Color.accentColor) : Color.gray` (`ListPages.swift:379`).
- Card placeholder: `LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.8)], ...)` with a 34 pt white glyph at 70 % opacity (`ListPages.swift:341-342`).
- Overdue header: `.foregroundStyle(g.title == "Overdue" ? Color.red : Color.primary)`.
- Colours on the Lists home in the demo data, counted from the screenshots: blue, red, orange, slate, orange, blue, grey, teal, then teal and red in Saved and green for Done. **Eleven coloured icon containers in seven hues on one page.**

### 2.5 Contrast, measured from the PNGs (text colour against its own background)

| Text | Light | Dark |
|---|---|---|
| Tile title ("Today") | 4.0 : 1 | 5.2 : 1 |
| Row count, second line, summary, quote (system secondary) | 3.4 : 1 | 5.9 : 1 |
| Header count ("Tomorrow **1**") | 3.3 : 1 | — |
| Search placeholder | 3.1 : 1 | — |
| "Add an item…" placeholder | 1.7 : 1 | — |
| Chevron | 1.7 : 1 | 2.5 : 1 |
| Teal sparkle (12 pt) | 2.2 : 1 | — |
| Orange ring on white | 2.2 : 1 | — |
| "Want" selected: blue text on pale blue | 2.8 : 1 | — |
| "Done" / "Loved" unselected: grey text on grey | 2.7 : 1 | — |
| Someday tile's slate circle against the dark tile | — | 1.6 : 1 |

### 2.6 The same thing styled two (or more) ways

1. **A to-do row.** `ListLineRow` (smart lists, your lists) versus `ReminderRow` (search results, Done, the iPad sidebar's saved lists). They differ in ring colour (list colour vs grey), done glyph (`checkmark.circle.fill` green vs `largecircle.fill.circle` accent), second-line font (13 pt footnote vs 15 pt subheadline), title line limit (2 vs none), swipes (Done only vs Done + Later + Delete), context menu (1-2 items vs 7), tap (network fetch, sometimes nothing, vs immediate sheet), and row alignment (centred vs first-baseline).
2. **A check circle.** Five implementations: `ListLineRow` (`ListPages.swift:23`), `ReminderRow` (`Rows.swift:55`), `StepsChecklist` (`Rows.swift:237`), the `CheckCircle` component (`Components.swift:438`, used only by Focus), the widget's `TodoRow`. Windows uses a square.
3. **An icon container.** Circles on the smart tiles, rounded squares on list rows, on one screen.
4. **A page title.** Large on Lists, smart lists and your lists; inline on saved pages (`13-saved-cards.png`); inline everywhere on iPad.
5. **A group of rows.** One card per section in lists; a `LazyVGrid` of free-standing cards on saved pages; tiles on the home.
6. **A "move it" flow.** Today's five-option sheet (`31-reminder-actions.png`); the server-driven "Remind me" dialog on `ReminderRow`; "Change the date…" in the detail sheet; nothing on `ListLineRow`.
7. **Saved things.** Cards (`saved:`) from the Lists home; plain grouped rows (`col:`) from the iPad sidebar.
8. **Capitalisation.** "Waiting On" (tile) vs "⏳ Waiting on" (list) vs "Places to try", "Things to remember" (sentence case) vs "Your Lists" (title case); "All Clear" (app) vs "All clear" (widget); "Nothing Saved Yet" vs "Nothing finished yet" vs "Nothing here".
9. **Date headers.** "Mon Dec 28" (no comma) vs "Fri Jan 1, 2027" (`BrainDate.niceDay`, `dateFormat = "EEE MMM d"`).
10. **Chevrons.** Hand-drawn three times instead of using a navigation link's own indicator.

---

## 3. What works (keep)

1. **One place for everything.** Second Brain's to-dos and the owner's own Apple Reminders appear in the same lists and can be ticked from either (`setDone` / `appleDone`). This is the section's reason to exist.
2. **The four smart lists as a concept.** Today, Upcoming, Waiting On, Someday partition every open reminder exactly once (the demo counts 6 + 4 + 1 + 6 equal the list counts 3 + 12 + 1 + 1). The mental model is sound even where the presentation is not.
3. **Lists keep their Reminders colour.** Groceries is orange in the icon, the add button and the rings (`13b-groceries.png`); Household is blue. It matches what the couple already see in Reminders.
4. **Add without duplicates.** "2% milk" when "Milk" is on the list raises "Already on the list" with "Add Anyway". The field keeps focus so several items can be typed in a row.
5. **Aisles that learn.** A keyword map first, the model for the rest, and a manual move is remembered "from now on". The data and endpoints are right; only the way to reach "Move to Aisle" is hidden.
6. **Re-add what was just bought.** `checked` (last two days) is the right data for a weekly shop.
7. **Saved things remember who recommended them and what they said.** "Recommended by Sarah · “We should try the new taco place on Main”" is the most human detail in the section.
8. **Want / Done / Loved.** Three states, one tap, optimistic.
9. **Row basics.** 12 pt spacing, a ring at the left, one line of metadata, a detail sheet rather than a pushed page — it matches Reminders, and matches the rule stated at `Rows.swift:4-6` (glass stays in the navigation layer, never on rows or cards).
10. **Right-swipe to finish** with the iOS 26 pill action (`12b-list-swipe.png`).
11. **Offline copy of the home** (`saveAs: "lists.v2"`) with the "Offline · showing …" bar.
12. **Dark mode is structurally fine** (`25-lists-dark.png`): black page, #1C1C1E cards, no stray light surfaces. Secondary text is more legible in dark than in light.
13. **Hide a list** — the right feature for the Reminders lists nobody wants to see.
14. **Windows opens on Groceries** instead of an empty pane, shows aisles in two columns and has an explicit "Open" button on saved cards. Those are better decisions than the iPad's.
15. **The widget's ring ticks from the Home Screen** and its titles use full → short → tiny forms, so they do not cut off.

---

## 4. Problems

Severity: **high** = breaks a stated taste rule, loses function, or fails a basic accessibility bar; **medium** = clearly worse than it should be; **low** = polish.

### Structure and hierarchy

1. **Half the first screen is spent before any of the owner's own lists appear, and the most distinctive content is below the fold.** *Evidence:* `11-lists.png` — content starts at 168 pt; the tiles take 182 pt; only four list rows fit; "Saved" is a faded fragment at the bottom edge and "Done" is not visible. *Severity:* high. *Consequence:* Saved things (gift ideas, places, recipes) — the part no other app gives them — need a scroll to discover.
2. **The biggest thing on the page is a number.** *Evidence:* `11-lists.png` — the 28 pt bold counts outweigh the 15 pt grey tile titles and the 17 pt list names. `ListsView.swift:218-220`. *Severity:* medium. *Consequence:* the eye lands on "6 4 1 6" before any word; the numbers carry no urgency (none says how many are late).
3. **"Today" exists twice and means different things.** *Evidence:* the Today tab (timeline) and the Today tile (`ListsView.swift:56`); the tile's count is everything due today **or earlier** (`brain/app/lists.py:149`). *Severity:* medium. *Consequence:* "6" on the tile will not match what the Today tab shows; nothing on the tile says some are overdue.
4. **"Waiting On" appears twice on one screen.** *Evidence:* `11-lists.png` — the orange "Waiting On 1" tile and the teal "⏳ Waiting on 1" row. The second is Second Brain's own Reminders list (`brain/app/config.py:186`). *Severity:* medium. *Consequence:* two entries, two capitalisations, one emoji, same single item.
5. **"Someday" appears twice with different meanings, and the tile's count includes the shopping list.** *Evidence:* the Someday tile is "every open reminder with no date" (`lists.py:147-148`), which sweeps in Bananas, Coffee beans and Paper towels (inferred: none of the three has a due date, so they are three of the demo's 6); the saved collection `someday` is labelled "Someday / ideas" (`Fixtures/lists_v2.json`). *Severity:* high. *Consequence:* the Someday number is inflated by groceries and the page behind it lists them; a second "Someday" can appear under Saved.
6. **Lists reorder themselves.** *Evidence:* `lists.py:171` sorts by hidden, shopping, **count descending**, name. *Severity:* medium. *Consequence:* Work jumps above Household the day it has more items; the row is never where the thumb expects.
7. **Done is a lone card at the very bottom, with no count, and it is not only "done".** *Evidence:* `ListsView.swift:101-112`; the page loads completed, cancelled, undone, rejected, failed **and deleted** items (`api_v1.py:450-452`). *Severity:* medium. *Consequence:* deleted and rejected things show up struck through under a heading that says Done.

### Wasted space and redundant chrome

8. **One card per section turns short lists into mostly headers.** *Evidence:* `13b-groceries.png` — three groceries occupy 284 pt (95 pt each; the row itself is 54 pt). `12-list-upcoming.png` — four to-dos occupy 395 pt. *Severity:* high. *Consequence:* a 25-item shop across 10 aisles is roughly four screens of scrolling; the aisle name (20 pt bold) is louder than the items (17 pt regular).
9. **One-row sections render as pills that look like text fields.** *Evidence:* `13b-groceries.png` — "Add an item…" and "Bananas" are the same white pill shape and height; only the glyph differs. *Severity:* medium. *Consequence:* rows read as inputs, the input reads as a row.
10. **The header count is noise at these sizes.** *Evidence:* `12-list-upcoming.png` — "Tomorrow 1", "Fri Jan 1, 2027 1"; `13b-groceries.png` — "Produce 1". *Severity:* low. *Consequence:* a grey digit beside a heading that sits on top of exactly that many visible rows.
11. **"Household" is printed under every row of a list where every row is Household.** *Evidence:* `12-list-upcoming.png` — four rows, four identical grey "Household" lines. *Severity:* medium. *Consequence:* each row is 68 pt instead of ~54 pt for no information.
12. **A glass "…" button that holds one rarely used command.** *Evidence:* `13b-groceries.png`; `ListPages.swift:236-244` (only "Hide from Lists"). *Severity:* low.
13. **A 140 pt decorative banner on every saved card that has no picture.** *Evidence:* `13-saved-cards.png` — the pink gradient with a pin is 53 % of the card. Things saved from a text usually have no link, so this is the common case. *Severity:* high. *Consequence:* one saved place fills a third of the screen; 20 places are ~13 screens on iPhone.
14. **A four-way filter and a summary line for one card.** *Evidence:* `13-saved-cards.png` — "All / Want / Done / Loved" and "1 saved · newest first". *Severity:* medium. *Consequence:* "newest first" is exactly the explanatory text the owner had removed elsewhere.
15. **An empty 44 pt bar above the Lists title.** *Evidence:* `11-lists.png` — nothing between the status bar and "Lists". *Severity:* low.
16. **The bottom bar fades and blocks content.** *Evidence:* `11-lists.png` and `25-lists-dark.png` — the "Saved" heading dissolves into the gradient above the bar; `SecondBrainApp.swift:305-314` draws a 36 pt gradient plus a solid block, and `:394` reserves 60 pt so nothing can scroll beneath. *Severity:* high (the owner has asked for exactly the opposite). *Consequence:* content never passes under the bar, and the last visible row is always half-erased.

### Row anatomy and actions

17. **Two different to-do rows inside one section of the app.** *Evidence:* section 2.6 item 1. *Severity:* high. *Consequence:* the same to-do looks and behaves differently depending on whether it was reached from a tile, from search, or from Done.
18. **On the main list pages a to-do cannot be postponed, edited or deleted from the row.** *Evidence:* `ListLineRow` has only a leading "Done" swipe and a "Done" context item (`ListPages.swift:40-57`); `12b-list-swipe.png` shows the only swipe there is. Search results and Done have Later, Delete, Edit, Pick a date, Focus, Break It Down. *Severity:* high. *Consequence:* the most common list chore after ticking — "not today" — needs tap, wait, sheet, "Change the date…".
19. **Rows that look tappable but are not.** *Evidence:* `ListPages.swift:81-84` returns when `itemId` is nil. In `12-list-upcoming.png`, "Mow the lawn" and "Renew passport" have no sparkle (not Second Brain's), and they look identical to the two rows that do open. *Severity:* high. *Consequence:* tapping half the rows does nothing, with no feedback; those rows also cannot be moved or edited anywhere in Lists, although the API can move an Apple reminder (`appleMove`, used by Today).
20. **Tapping a row waits on the network with no sign of life, and fails silently.** *Evidence:* `detail = try? await api.item(id)` (`ListPages.swift:83`). *Severity:* medium.
21. **Ticking has no undo and cannot be reversed from the row.** *Evidence:* `tick()` always sends `true` (`ListPages.swift:76-79`); the toast has no Undo, whereas the legacy row's does (`ItemActions.swift:90`). *Severity:* medium. *Consequence:* a mis-tick in the supermarket means opening the Checked disclosure at the bottom of the page.
22. **The ring is a ~22 pt target sitting inside a row whose tap does something else.** *Evidence:* a `.title3` glyph in a `.plain` button with no frame (`ListPages.swift:22-27`); measured ring ≈ 19-20 pt across in `12-list-upcoming.png`. *Severity:* high. *Consequence:* one-handed in a shop, a near miss opens a sheet instead of ticking.
23. **"Move to Aisle" is only behind a long-press.** *Evidence:* `ListPages.swift:43-57`. *Severity:* medium. *Consequence:* the feature that makes aisles trustworthy is undiscoverable; Windows gives every row a visible "…" for it.
24. **The sparkle is unexplained and unreadable.** *Evidence:* `12-list-upcoming.png` — a 12 pt teal glyph at the far right of two rows; 2.2 : 1 contrast; no label. *Severity:* medium. *Consequence:* the only marker of "your brain added this" is a decoration nobody can decode, sharing the trailing edge with the avatar.
25. **Promises and waiting-ons look like ordinary to-dos.** *Evidence:* `ListLineRow` ignores `entry.category`; the widget draws promises with a teal ring (`TodayWidget.swift:419`) and the legacy row says "Promised Sarah" (`Rows.swift:82`). *Severity:* medium.
26. **One ring colour carries three meanings.** *Evidence:* `ListPages.swift:24` — list colour, red for late, green for done; and the Upcoming tile itself is red (`ListsView.swift:122`) while red everywhere else means late. *Severity:* medium.
27. **Tapping a saved card leaves the app.** *Evidence:* `ListPages.swift:389-391` opens the URL when there is one and the detail sheet when there is not. *Severity:* medium. *Consequence:* the same gesture goes to two different places depending on invisible data.
28. **Sarah has a photo on to-do rows and a grey "S" on saved cards.** *Evidence:* `12-list-upcoming.png` (photo) vs `13-saved-cards.png` (initial); `AvatarView(name: who, size: 20)` has no photo because the card carries only a name (`ListPages.swift:365`). *Severity:* medium.
29. **Unselected status buttons look disabled.** *Evidence:* `13-saved-cards.png` — "Done" and "Loved" are grey text on grey capsules. *Severity:* medium.
30. **"Want" and "Done" are the wrong words for some collections.** *Evidence:* the same three labels serve places, shows, recipes, gift ideas and "Things to remember" (`ListPages.swift:373`). *Severity:* low. *Consequence:* "Want · Done · Loved" on "Loves fly fishing" (a fact about a person) makes no sense.

### Truncation (the owner's "no cut-off text" rule)

31. **A visibly cut-off label today.** *Evidence:* `65-ipad-lists.png` — sidebar "Things to reme…"; `IPadShell.swift:39` (`lineLimit(1)` in a fixed-width row). *Severity:* high.
32. **The saved-row preview will cut off as soon as a collection has two or three items.** *Evidence:* `c.preview.joined(separator: ", ")` with `.lineLimit(1)` (`ListsView.swift:85`); the demo has one item per collection so it happens to fit. *Severity:* high.
33. **Quotes on saved cards will cut off.** *Evidence:* the brain sends up to 140 characters (`lists.py:314`); the card allows two 13 pt lines, about 90 characters after "Recommended by Sarah · " (`ListPages.swift:366-367`). *Severity:* high.
34. **Other limits in this section:** to-do title 2 lines and second line 1 line (`ListPages.swift:31-32`; "Tomorrow, 3:00 PM · Household · from Mail · Tue" will not fit beside an avatar); card title 2 lines (`:362`); legacy row first step and metadata 2 lines (`Rows.swift:29`, `32`); a long list name in a large navigation title. *Severity:* medium.
35. **The brain's short titles never reach Lists.** *Evidence:* `lists.py:109-116` builds entries without `short_title` / `tiny_title` (the fixture shows both `null`), so `titleForms` has only the full title. *Severity:* medium. *Consequence:* the tool that prevents truncation on widgets is unavailable here.
36. **Windows elides everywhere.** *Evidence:* `overflow: elide` on list names (`app.slint:1766`), row titles and sub-text (`:333`, `:342`, max 220 px), card titles, meta and quotes (`:1985`, `:1991`, `:1999`), checked titles (`:1921`). *Severity:* high for parity with the rule.

### Search

37. **Search cannot find the owner's own reminders.** *Evidence:* `matches()` searches `items(tab: "todos")` and collections only (`ListsView.swift:129-139`); those are Second Brain's items. "Milk" and "Eggs" on Groceries are Apple reminders (`Fixtures/list_detail.json`, `item_id: null`). *Severity:* high. *Consequence:* searching "milk" says `Nothing matches “milk”.` while it is on the list.
38. **Search results use the other row** (see 17) and cannot open the list an item is on. *Severity:* medium.
39. **The home makes three requests and fails as a whole if either search feed fails.** *Evidence:* `ListsView.swift:9-12`. *Severity:* low.

### States

40. **Groceries does not work without a connection.** *Evidence:* only the home is saved (`saveAs: "lists.v2"`); `MyListPage`, `SmartListPage` and `SavedCardsPage` use the plain `Loader` (`ListPages.swift:100`, `177`, `297`). Windows caches each list. *Severity:* high. *Consequence:* in a shop with no signal the home opens, then Groceries shows "Couldn't load".
41. **The error state shows a raw system message** with a prominent "Try Again" (`Components.swift:307-314`). *Severity:* low.
42. **Loading is a bare spinner; the saved page has no title until it loads.** *Evidence:* `.navigationTitle(d.label)` is inside the loaded content only (`ListPages.swift:319`), which is the probable reason the title is inline in `13-saved-cards.png`. *Severity:* low.
43. **Empty states are inconsistent** in wording and capitalisation (2.6 item 8), and the empty smart list keeps its three-way grouping control above "All Clear". *Severity:* low.
44. **Zero.** Tiles still show a bold "0"; with no lists and nothing saved the home is four tiles and "Done". *Severity:* low.
45. **Fifty.** 50 groceries: up to 15 aisle headers, the add field scrolls away (it is a list row, not pinned), Checked is below everything. 50 upcoming to-dos across 30 days: 30 headers. 50 saved places: ~13,000 pt of cards. 50 lists: one flat, self-reordering card. *Severity:* medium.
46. **Grouping choice is forgotten** every time a smart list is opened (`@State mode`, `ListPages.swift:92`), and Waiting On opens By Day although By Person is its natural view. *Severity:* low.

### Accessibility

47. **Controls under 44 pt.** Status buttons 28 pt tall (measured); re-add chips the same style; the ring ~22 pt; the "Add Again" text button. *Severity:* high.
48. **Text under 4.5 : 1 in Light Mode.** Section 2.5: secondary text 3.4, tile titles 4.0, status labels 2.7-2.8, placeholder 1.7. Most are system defaults, but the status buttons and tile titles are this app's choices. *Severity:* medium.
49. **Selection shown by colour only.** *Evidence:* the chosen status is a tint change with no `.isSelected` trait (`ListPages.swift:379`). *Severity:* medium.
50. **VoiceOver cannot tell a row is actionable, and loses who it is from.** *Evidence:* rows use `.onTapGesture`, not a button (`ListPages.swift:39`, `389`); `AvatarView` is `accessibilityHidden` (`Components.swift:84`) and the text "from Sarah" is dropped whenever the avatar is shown (`ListPages.swift:71-72`); the sparkle and chevrons are unlabelled images. *Severity:* high.
51. **Tiles read as "6, Today"** — glyph, number, then name, with no unit. *Severity:* low.
52. **Fixed sizes ignore Dynamic Type.** Icon tiles (32), avatars (24, 20), tile circles (32), the 140 pt card header and the two-column tile grid are constants; no `@ScaledMetric`. No large-text screenshot exists, so behaviour at accessibility sizes is unverified. *Severity:* medium.
53. **Dark mode: the Someday circle nearly disappears** (1.6 : 1 against the tile, `25-lists-dark.png`). *Severity:* low.

### iPad

54. **No selection highlight in the Lists column.** *Evidence:* `66-ipad-list.png` — Groceries is open on the right; its row on the left looks like every other row. *Severity:* high.
55. **A back chevron in the detail that leads to an empty pane.** *Evidence:* `66-ipad-list.png`, top-left of the detail; the placeholder is the stack's root (`IPadShell.swift:141-143`). *Severity:* medium.
56. **White tiles above grey row cards with grey headers** in the same column. *Evidence:* `65-ipad-lists.png`. *Severity:* medium. *Consequence:* the column looks like two design systems stacked.
57. **The detail wastes its width.** *Evidence:* `66-ipad-list.png` — ~540 pt wide pills holding the single word "Bananas"; nothing uses the right two-thirds. *Severity:* medium.
58. **The detail's background flips** from pure white ("Pick a list") to light grey once a list is open. *Evidence:* both iPad screenshots. *Severity:* low.
59. **The sidebar's "Saved Lists" duplicate the column's "Saved" section, with different icons, and open a different (older) page.** *Evidence:* `65-ipad-lists.png` (blue bookmarks vs coloured tiles); `IPadShell.swift:44` pushes `col:`. *Severity:* high.
60. **Two sidebar-toggle buttons** within 350 pt of each other. *Evidence:* `65-ipad-lists.png`. *Severity:* low.
61. **The menu bar's Item commands never work in Lists** and there is no keyboard route to search or to add to the open list. *Evidence:* `IPadShell.swift:195-239`. *Severity:* medium.

---

## 5. Data available but unused, and data a redesign would wish for

### 5.1 Already returned, ignored by the Lists UI

| Field | Where | Possible use |
|---|---|---|
| `entry.category` (todo / promise / waiting) | every `ListLine` | Distinguish "You promised" and "Waiting on" rows |
| `entry.origin_event_id` | every `ListLine` | "Show message" straight from the row |
| `from_at` when a person is attached | `ListLine` | "from Sarah · Tue" is dropped when the avatar shows |
| `entry.apple_id` + `appleMove` | `ListLine`, `BrainAPI.swift:538` | Move / postpone the owner's own reminders (Today already does) |
| `ListDetail.count` | your-list page | A total in the header |
| `checked[].at` | your-list page | "Bought yesterday" ordering or grouping |
| `SavedCard.link_title`, `notes`, `person`, `at` | saved page | A better title for bare links; the owner's note; who it is *for* (gift ideas) vs who sent it; "saved in March" |
| `ItemsPage.counts` (`todos`, `collections`, `history`) | already fetched by the home for search | A count on Done; totals |
| `ItemsPage.upcoming` | same | unused agenda |
| `Item.repeat`, `steps` / `steps_done`, `tags`, `location` | search / Done rows | Repeat glyph, "2 of 5 steps" |
| `MyList.shopping` | home | Only picks an icon today; could decide layout |
| Saved collections with `count == 0` | home | Hidden on iPhone, shown on Windows |

### 5.2 Cheap to add on the brain

1. **`short_title` / `tiny_title` on list entries.** `shorts.for_item` already exists and Today uses it; `lists.py:109` just does not pass them. Unblocks no-truncation rows.
2. **`overdue` per smart list and per list** in `GET /lists` (the entries already carry `late`). Lets the home say "2 late" instead of a bare total.
3. **A next-item preview per list** (`next: {title, due}`) — the overview already computes `inside` for each list.
4. **A person reference on saved cards** (`{key, label, photo}` instead of the bare `who` string) — `_people_index()` is already used for to-dos. Gives photos and a tap-through to the person.
5. **Status counts per collection** (`want`, `done`, `loved`) in the overview; one extra `GROUP BY`.
6. **Collection symbol and colour from config** rather than hard-coded on each client (`ListStyle` on iOS, one teal for all on Windows).
7. **Keep shopping lists out of Someday**, or flag entries `shopping: true` so clients can. One condition in `smart()`.
8. **A stable list order** (stop sorting by count; optionally a saved manual order next to `lists_hidden`).
9. **A search endpoint over everything open** — `_all_open()` already merges Second Brain's items and Apple reminders.
10. **A `done` count / "done today"** for the home.
11. **`repeat` on list entries** (one field from item state).
12. **`added_by` / `from_me`** on list entries — the event row is already read for `from_label`.

### 5.3 Wished for, not cheap

- Quantities on shopping items ("2 avocados" → quantity 2). Today `norm()` throws the number away for duplicate matching only.
- The Reminders list's own icon/emoji from the Mac snapshot (the catalog carries title, colour and kind only).
- "Usuals": items bought repeatedly over weeks, beyond the two-day `checked` window.
- Map/photo previews for saved places that came without a link.
- Moving an item to another list.

---

## 6. Cross-client gaps

| Capability | iPhone | iPad | Windows | Widgets |
|---|---|---|---|---|
| Group a smart list by day / person / list | Yes | Yes | **No** (flat card), although `docs/PARITY.md:30` marks it shipped | — |
| Search in Lists | Yes (Second Brain's items only) | Yes | **No** | — |
| Done / history page | Yes | Yes | **No** | — |
| Filter saved by All / Want / Done / Loved | Yes | Yes | **No** | — |
| Later / Delete / Edit on a list row | Only on search and Done rows | same | **No** | — |
| Avatar, sparkle, red-when-late on rows | Yes | Yes | **No** (text only) | Ring colour only |
| Selection highlight for the open list | — | **No** | Yes | — |
| Sensible default instead of an empty pane | — | **No** ("Pick a list") | Yes (first shopping list) | — |
| Add field on smart lists | No (global + only) | No | Yes | — |
| Visible "move to aisle" control | No (long-press) | No (long-press) | Yes ("…" per row) | — |
| Explicit "Open link" on a saved card | No (card tap) | No | Yes | — |
| Works offline per list | **No** (home only) | **No** | Yes | Last day cached |
| Empty saved collections listed | No | No | Yes | — |
| Distinct icon per list | Yes | Yes | **No** (one glyph, tinted) | — |
| Check control | Circle | Circle | Square | Circle |
| Saved cards in a grid | 1 column | 1 column in practice (inferred) | 1 column | — |
| A list other than today's to-dos | Yes | Yes | Yes | **No** — no Groceries, Upcoming, Waiting On or Saved widget (`docs/PARITY.md:53`) |
| Widget tap lands on the list shown | — | — | — | **No** — To-Dos opens the Lists home |
| Keyboard: act on the selected to-do | — | **No** (Item menu is Today-only) | n/a | — |
| Sidebar shortcuts to saved lists | — | Yes, but to the legacy page and truncated | No | — |

Copy that differs for the same thing: "Hide List" (home context menu), "Hide from Lists" (page menu and Windows), "Show on Lists" (iOS) vs "Show in Lists" (Windows); "Add Again" (iOS) vs "Re-add" (Windows); "N checked · tap to re-add" (iOS) vs "Checked · N / last 2 days" (Windows); "All Clear" (iOS) vs "Nothing here." (Windows) vs "All clear" (widget); "Recommended by Sarah" (iOS) vs "from Sarah" (Windows).

---

## 7. Constraints a redesign must respect

### Navigation

- One route carries everything: `Route.list(String)` (`AppModel.swift:24`), dispatched in `withRoutes()` (`SecondBrainApp.swift:370`) to `ListDetailView(key:)`. Key grammar: `smart:<today|upcoming|waiting|someday>`, `mine:<list name>`, `saved:<collection key>`, `done`, `col:<collection key>`, plus dead `scheduled` / `all` / `waiting`. Windows uses the same `smart:` / `mine:` / `saved:` keys (`present.rs:782-804`).
- `app.navigate(_:in:)` appends on iPhone and **replaces** the detail path on iPad for `.list` and `.person` (`AppModel.swift:297-305`). Selection state for the iPad column has to come from `app.paths[.lists]`.
- `SplitTab` (`IPadShell.swift:121-152`) is shared with People; changing it changes both tabs.
- Every tab can push every route (`withRoutes`), and every pushed page gets `underPhoneBar()`: the 60 pt bottom inset, the hidden system tab bar and the scroll reporting that collapses the bar (`SecondBrainApp.swift:387-405`). The bar's fade/solid block lives in `PhoneBar` (`:305-314`). Any "scroll beneath the bar" change is made there, once, for all tabs.
- Deep links: `secondbrain:///items` → Lists home (`AppModel.swift:422`), used by the To-Dos widget (`TodayWidget.swift:201`, `854`). There is no deep link to a specific list yet.
- iPad menu: ⌘3 = Lists; ⌘N = Capture; ⌘K = Ask (`IPadShell.swift:173-183`).

### Shared components other screens depend on

- `ReminderRow`: People (`PersonPage.swift:36`, `51`, `94`, `143`), message detail (`MessagesViews.swift:177`), Lists search / Done.
- `ItemDetailSheet`, `ItemEditSheet`, `DatePickSheet`, `StepsChecklist`, `ItemActions` / `ItemRef`: used from Today, People, Focus and Lists.
- `HeaderRow`: about 15 call sites outside Lists.
- `IconTile`: Settings (many, at size 29) and Plan.
- `AvatarView`, `Loader` (+ `OfflineStore`), `ToastView`, `Radius` tokens, `Color.slate` ("no purple anywhere in this app", `Components.swift:15`).
- `ListStyle` is internal, used only by the two Lists files.
- Today's `ReminderActionsSheet` is `private` to `TimelineView.swift`; reusing it for list rows means lifting it into `Design/`.
- Stated house rule (`Rows.swift:4-6`): content follows Apple's own apps — plain grouped lists, one metadata line, details in a sheet; Liquid Glass stays in the navigation layer, never on rows or cards.

### Screenshot tests (`ios/SecondBrainUITests/ScreenshotTests.swift:174-202`, `267-269`, `308-321`)

Identifiers and behaviours the tests rely on:

- `tab-Lists` (bottom bar) and `tab-bar-collapsed`.
- `tile-upcoming` (pattern `tile-<key>`), `mylist-Groceries` (pattern `mylist-<name>`, also tapped on iPad), `saved-places` (pattern `saved-<key>`).
- The static text "Do our taxes" must exist on Upcoming and respond to **`swipeRight()`** with a visible action (shot `12b-list-swipe`).
- A back button reachable by the `back(app)` helper on each list page.
- Also declared: `lists-tiles`, `line-done`, `list-add-field`, `saved-status-want|done|loved`.
- Shot names produced: `11-lists`, `12-list-upcoming`, `12b-list-swipe`, `13b-groceries`, `13-saved-cards`, `25-lists-dark`, `65-ipad-lists`, `66-ipad-list`. There is no shot of search, Done, an empty list, the Checked disclosure, a saved card with a photo, or any large-text size; a redesign should add them.
- The demo data has one saved item per collection and three groceries, so truncation and density problems do not show up in CI as it stands.

### API contracts (`brain/app/api_v1.py:1147-1241`, `docs/API.md:531-532`)

- `GET /api/v1/lists` → `{smart[{key, title, count}], mine[{name, color, count, from_messages, shopping, hidden}], saved[{key, label, count, preview[]}]}`
- `GET /api/v1/lists/smart/{key}` → `{key, entries[ListLine]}`
- `GET /api/v1/lists/mine/{name}` → `ListDetail`; `PUT` same path `{hidden: bool}`
- `POST /api/v1/lists/mine/{name}/items` `{title, force}` → `{ok, status ("merged" when a duplicate), existing?, aisle?}`
- `POST /api/v1/lists/mine/{name}/aisle` `{title, aisle}` (aisle must be one of the 15 in `lists.AISLES`)
- `GET /api/v1/lists/saved/{key}` → `{key, label, cards[]}`; `POST /api/v1/items/{id}/saved_status` `{status: want|done|loved}`
- `GET /api/v1/items?tab=todos|collections|history` (legacy pages and search)
- Clients decode leniently and must keep working against older brains (the code comments gate Lists v2 at brain ≥ 0.24; current is 0.31.0). **New fields must be optional and additive.**
- Things pinned by tests: `Fixtures/lists_v2.json`, `list_detail.json`, `saved_cards.json`, `items_*.json` (regenerated with `WRITE_FIXTURES=1`); `DecodingTests.testListsV2`; `brain/tests/test_v2.py` (`test_lists_overview_smart_and_mine`, `test_saved_cards_preview_and_status`); `windows/src/models.rs` `decodes_lists_v2`; `windows/src/present.rs` `lists_v2_helpers`, which asserts the nav order, the literal headers "SMART" / "YOUR LISTS" / "SAVED", the default list key and the sub-text strings "from Sarah" and "Today · Work".
- Offline store name `lists.v2` (iOS) and `lists-v2` / `list-<key>` (Windows).

### Process (`CLAUDE.md`, `docs/PARITY.md`)

- Any change ships on iPhone, iPad, widgets and Windows together, or the deferral is written into the Gaps section of `docs/PARITY.md`. Rows 29-32 of the feature table describe Lists today; row 30's Windows tick for "by day/person/list" is not true of the code.
- New screens need a mockup board for iPhone, iPad and Windows before they are built.
- Settings is out of scope. People and Lists were each redesigned once already; this audit's high-severity items (1, 5, 8, 13, 16-19, 22, 31-33, 36, 37, 40, 47, 50, 54, 59) are the ones that would make a second redesign visibly better rather than different.
