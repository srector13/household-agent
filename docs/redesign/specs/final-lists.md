# Lists — final redesign spec and mockup brief ("Lists v3")

Scope: the Lists tab and every page it opens, on iPhone, iPad, Windows and widgets. Nothing in the repo was changed and nothing here is built. This document replaces `recommended-lists.md`; every blocker and should-fix in `critique-lists.md` is resolved in section 6.

Screens looked at (CI demo data, iPhone 402 x 874 pt, iPad 1210 x 834 pt landscape):

| Shot | What is on it today |
|---|---|
| `11-lists.png` | About 100 pt of empty page above "Lists"; a grey search capsule "Search to-dos and saved things"; four white tiles where the 28 pt numbers 6, 4, 1, 6 are black and the names are grey; "Your Lists" with Groceries 3, Household "8 from messages" 12, Work 1, and a fourth row "⏳ Waiting on" that repeats the orange Waiting On tile; the word "Saved" half-erased by the fade above the bar |
| `12-list-upcoming.png` | A three-way control "By Day / By Person / By List", then four to-dos in three separate cards under three 20 pt bold headers with grey counts ("Tomorrow 1", "Mon Dec 28 2", "Fri Jan 1, 2027 1"); "Household" under all four titles; a photo and a teal sparkle at the right of two rows; the lower third empty |
| `12b-list-swipe.png` | The only swipe on a list row: a green "Done" pill at the left of "Do our taxes" |
| `13b-groceries.png` | "Add an item…" in a white pill that looks like a row; Produce / Pantry / Household headers, each over one white pill holding one word; three groceries take the top two thirds of the screen |
| `13-saved-cards.png` | The only small centred title in the section; "All / Want / Done / Loved"; "1 saved · newest first"; one card that is mostly a pink gradient with a pin; a grey "S" for Sarah; three capsules "Want / Done / Loved" |
| `25-lists-dark.png` | Same layout in Dark; the Someday circle almost disappears into its tile |
| `31-reminder-actions.png` | Today's Move sheet: Later Today ("Two hours from now"), This Evening, Tomorrow, Next Week, "Pick a Date & Time…", all in blue. Lists has no way to reach it |
| `65-ipad-lists.png` | White tiles over grey cards with grey headers; a sidebar block "SAVED LISTS" where "Things to reme…" is cut off; an empty white pane "Pick a list"; two sidebar toggles |
| `66-ipad-list.png` | Groceries open with no highlight on its row, a back chevron that leads to the empty pane, and three pills about 540 pt wide holding one word each |

---

## 1. Summary

Lists keeps the shape you signed off — four tiles, your lists, Saved — and everything now sits on one screen with room to spare, because search becomes a round button beside the title, the same as on People. Opening a list shows **one card** with slim day or aisle labels inside it, instead of a bold header and a separate white pill for every day or aisle. Every to-do looks and behaves the same as it does on Today and People: a bigger ring to tick, swipe right for Done, swipe left for Later or Delete, tap for details — and that now works on your own Apple reminders too, which do nothing when tapped today. Groceries becomes a shopping list you can use one-handed: tap anywhere on a row to tick it, ticked things drop into "In Cart" so the list gets shorter as you go, and it opens with no signal. Saved things become compact rows with Sarah's photo and her words instead of a tall pink banner. Nothing is cut off with "…", nothing sits behind the bottom bar except your own list scrolling under it, and iPad, Windows and the widgets get the same changes.

## 2. What changes, at a glance

| Area | Today | Redesign | Why |
|---|---|---|---|
| Top of Lists | Empty band, then the title, then a search field | Title where Today's is; search is a round glass button beside it | Gives back about 100 pt; the same header on Today, People and Lists |
| The four tiles | Big number, grey name, nothing else | Same tiles; name in black; "2 late" in red on Today; who you are waiting on as faces; Someday no longer counts the groceries | The numbers now mean something |
| Your lists | Re-sorts by count; "8 from messages"; a second "Waiting on" | Fixed order you set with Edit; one line per list; one Waiting On | Lists stay where you left them |
| Saved on the home | Half hidden under the bar | Both collections and Completed visible without scrolling | Everything reachable from one screen |
| Opening a list | A header and a white card per day; "By Day / By Person / By List" bar; "Household" printed on every row | One card with slim day labels; grouping in the "…" menu and remembered | Four to-dos take 308 pt instead of about 430 |
| Ticking | Small ring; row vanishes at once | The ring has a 44 pt touch area; the row is crossed out where it is, then moves to "Completed" at the foot of the list two seconds after you stop | Easy to hit, easy to undo, nothing jumps under your thumb |
| "Not today" | Tap, wait for the sheet, "Change the date…" | Swipe left, "Later" — the same sheet Today uses | One way to move a to-do, on every tab |
| Your own Apple reminders | Tapping does nothing; cannot be moved | Tap opens a short sheet (Mark Done, Move); swipe works | Half of Upcoming is these rows |
| Groceries | A heading and a pill per aisle; ring-only ticking; needs signal | One card; tap the row to tick; "In Cart"; opens and ticks offline | Built for the shop |
| Adding | "Add an item…" pill; an alert for duplicates | Grey field "Add to Groceries"; commas add several; "Milk is already on the list" under the field | Faster, no pop-ups |
| Saved things | 266 pt card, 140 pt of it a placeholder; All/Want/Done/Loved bar | About 100 pt row: ring = done, heart = loved, Sarah's photo and words; big picture in the sheet | Twice as many on a screen; no fake pictures |
| Done | Mixes finished, deleted, rejected and failed, all struck through | "Completed" (finished only, yours included) with a folded "Removed" | Says what it is |
| Search | Misses your own reminders ("milk" finds nothing) | Finds every open to-do, grocery, saved thing and event; "Add to Groceries" when nothing matches | It was missing most of the lists |
| Bottom bar | A fade and a solid block behind it | Nothing behind it; lists scroll beneath; the last row can always clear it | As you asked |
| iPad, Windows, widgets | Empty "Pick a list" pane; cut-off sidebar label; Windows elides titles; no list widget | A list is open on arrival and highlighted; text wraps everywhere; a Groceries widget and an "Add to Groceries" control | Same change on every client |

---

## 3. Final spec — iPhone

All positions are for the 402 x 874 pt phone at the default text size, Light. Y-values are from the top of the screen.

### 3.1 Shared parts

These come from the shared design language (`audit-design-system.md` section 8). Where this document and that section name the same thing, that section wins; Lists adds nothing of its own to it.

**Surfaces, edges, type**

| Thing | Value |
|---|---|
| Page | `Color(.systemGroupedBackground)` |
| Card, tile | `Color(.secondarySystemGroupedBackground)`, radius 24 continuous, no stroke, no shadow, never glass |
| Add field | `Color(.tertiarySystemFill)` capsule, 44 pt high |
| Left edges | Two: **16 pt** (title, field, tiles, card edges) and **32 pt** (section headers and everything inside a card). Today there are three (16, 28, 36) |
| Gaps | Between tiles 10; title band to first content 12; above a section header 24, below it 8; between cards 16 |
| Type — five sizes on the home, no others | Large title bold 34 (page titles) · `.title.weight(.bold).monospacedDigit()` 28 (tile counts, the shared "Stat" style) · `.title3.weight(.semibold)` 20 (section headers) · `.body` 17 (row titles) · `.subheadline` 15 (meta, labels, counts, tile names and status) |
| Icon tile | 30 x 30 pt, radius 10 (`Radius.chip`), a **solid** colour with a white glyph, 15 pt semibold. One treatment for lists, saved collections and Completed; no washed tiles, no gradients |
| Glass | Only the bottom bar, the +, the title-row buttons (search, back, `ellipsis`), toasts and sheets. Nothing in content |
| Our own strings | Title Case on iOS, sentence case on Windows. No helper sentences. No in-content label ends in "…" ("Move", "Edit", "Pick a Date"). The iPad menu bar keeps the platform's "…" on items that open a dialog |

**Colour by role**

| Role | Colour | Used for |
|---|---|---|
| Late | Red | A late date in a meta line, the "Overdue" label, "2 late" on the Today tile, a late ring. Nothing else is red |
| Promise | Teal | The words "You promised", a promise's ring |
| Waiting on | Orange | A waiting-on's ring, the Waiting On tile's circle |
| Done | Green | The Done swipe only |
| Loved | Pink | A filled heart |
| Ours | Accent blue | The sparkle, links, the one prominent button, saved rings, saved icon tiles, the Today tile's circle |
| A list's own colour | From Reminders | Its icon tile (as a fill), its rings and its add glyph (as strokes) |
| Neutral | Slate, system grey | Upcoming and Someday circles, the Completed tile |

**Contrast rule for strokes and small text.** A colour used as a 2 pt ring, a glyph without a fill, or text is first clamped to at least 3 : 1 against the card (4.5 : 1 for text under 18 pt): darkened in Light, lightened in Dark. The raw colour is used only as a fill behind a white glyph. An orange Reminders list therefore has an orange tile and a darker-orange ring (#D97800 in Light, 3.2 : 1; the raw #FF9500 is 2.2 : 1). One function, `Tone.stroke(_:)`, next to `Tone.wash`.

**The one to-do row** — the shared `BrainRow`; it replaces `ListLineRow` and `ReminderRow`, and Today's rail and a person's page draw a to-do with the same view.

```text
┌──────────────────────────────────────────────────┐
│16│<- lead 36 ->│12│ title ......................│16│   from the card edge; text column 290 pt
│   (  ○  )   Call the plumber ✦                   │   title .body, primary
│             3:00 PM · Household · (S) Sarah      │   meta .subheadline, secondary
└──────────────────────────────────────────────────┘
```

| Part | Spec |
|---|---|
| Ring | `circle`, 24 pt, 2 pt stroke, centred in the 36 pt lead slot on the title's first line, inside a **44 x 44 pt** button. Colour: red when late; teal for a promise; orange for a waiting-on; else the list's colour; else `.secondary` — each through `Tone.stroke`. Done: `checkmark.circle.fill`, same colour. `@ScaledMetric` 24 → 34 pt. Identifier `line-done` |
| Title | `.body`, `.primary`. Whole, in up to **3 lines**. Only if it needs more: the brain's short form, then the tiny form; with neither, it keeps wrapping. A bare `lineLimit` is never the last step (`FitTitle`) |
| Sparkle | `sparkle`, `.caption2.weight(.bold)`, accent, joined to the title's last word with a word joiner so it can never wrap onto a line of its own. Shown when the to-do **came from a message, mail, screenshot or call** (`from_label != nil`). A to-do you typed yourself has none. VoiceOver "From a message" |
| Meta | `.subheadline`, `.secondary`, whole parts in the order **when · list · who**. If the three do not fit one line they wrap onto two at a " · " (`ViewThatFits`: one line → "when · list" over "who" → one part per line). **No part is ever dropped and no word is cut.** "who" is a 20 pt photo (monogram if none) and the name; a sender who is not one of your people is `envelope` or `message` 13 pt and the label ("Mail"). A late "when" is red. "You promised" is teal. A waiting-on reads "Waiting on Sarah" |
| When, in words | Under a day label: the time only, or nothing. Elsewhere: "Today", "Tomorrow", "Yesterday", the weekday within six days ("Monday"), otherwise "Thu, Dec 24"; a time follows after a comma ("Tomorrow, 3:00 PM") |
| Parts left out by rule, per page | The date under a day label. The list name on a list's own page, under a list label, and when every row on the page is on the same list. The person under a person label |
| Trailing edge | Empty. The title has the full 290 pt |
| Height | 44 pt (title only), 56 pt with a meta line; each extra title line adds 22, each extra meta line 20 |
| Tap on the ring | Done; again, not done. `.sensoryFeedback(.success)` |
| Tap on the row | Opens the details sheet at once from the row's own data; steps, the source message and history load inside it. An Apple-only reminder opens the short sheet in 3.10. Every row opens something. The row is a `Button` |
| Swipe right (full swipe) | **Done** — `checkmark`, green. As in `12b-list-swipe.png` |
| Swipe left | **Later** — `clock`; opens the Move sheet. **Delete** — `trash`, red. These are the labels, glyphs and behaviour Today and People already use (`Design/ItemActions.swift:44-56`); Lists adopts that modifier unchanged. An Apple-only reminder shows Later alone (the Mac agent cannot delete one) |
| Touch and hold | Done · Move · Focus on This · Break It Down · Edit · Show Message (when it came from one) · Delete |
| Trailing glyph | One shared `Chevron` view (`chevron.right`, `.footnote.weight(.semibold)`, `.tertiary`) on rows that push a page; none on to-do rows |
| VoiceOver | One element. "Call the plumber. Today, 3 PM. Household. From Sarah. Button." A promise reads "You promised Sarah"; a waiting-on "Waiting on Sarah"; a late row adds "Overdue". Actions: Mark Done, Later, Delete |

**Label row** (a group name inside a card): 36 pt high, text at the 32 pt edge, `.subheadline.weight(.semibold)`, `.primary`; an optional second part in regular `.secondary` ("Monday" + "Dec 28"). A hairline (`Color(.separator)`, x 32–370) above every label except the first. No count beside it. "Overdue" is the only coloured label (red) and the only one that can carry a button; that row is 44 pt. `.isHeader`.

**Finished group**: the last label row of a card, **44 pt high**, collapsed: "Completed  2", "In Cart  3", "Done  3" (count in `.secondary`), `chevron.down` at the trailing edge, the whole row a button. VoiceOver "In Cart, 3, collapsed". It opens by itself the first time something is ticked on a visit. Rows inside it: filled ring, title in **`.primary`** with no strike-through — the filled ring carries the state, so nothing readable is greyed out.

**Ticking, exactly**

1. Tap the ring: it fills, the title gets a strike-through, and the row **stays where it is**.
2. Two seconds after the **last touch anywhere on the list** (a tick, a scroll, a finger resting), every struck row moves together into the page's finished group and loses its strike-through. Until then nothing moves.
3. Tapping a filled ring, before or after the move, puts the to-do back.
4. A **repeating** to-do does not go to the finished group: its ring fills for a moment, the row moves to its next date, and a toast says "Next: Mon, Jan 4 · Undo" (the brain already answers `repeats: true` with the next date, `daily.py:436`). Undo moves it back to the old date.
5. **Toast rule, one for the whole app:** a tick shows "Done · Undo" only where the row leaves the screen (Today, People, search results). On a list page the row itself is the undo, so there is no toast.
6. **How it holds still.** Each list page keeps its own small record of what was ticked on this visit (`[id: time]`) and draws it over the brain's answer. A reload — from your own tick, or from your spouse's phone through the live stream — is held while a finger is down or the two-second window is open, then applied in one step. Without this, every tick would reload the page and the row would vanish at once (`AppModel.swift:240-247`).
7. **VoiceOver or Switch Control on:** struck rows stay put until you leave the page or open the finished group; focus never moves by itself. **Reduce Motion:** a cross-fade instead of a move.

**Page header** on every pushed page: system glass back button top-left; a glass `ellipsis` button top-right only where the page has options. The page's name is **not** a navigation large title (those cannot wrap and end in "…"): it is the first row of the content, `.largeTitle.bold()`, wrapping to as many lines as it needs, set before the data arrives. Once that row has scrolled away the bar shows the name inline, through `ViewThatFits` of the whole name → nothing.

### 3.2 Lists home

```text
┌──────────────────────────────────────────────────┐
│ 9:41                               wifi  battery │  0–62
│  Lists                                     ( ⌕ ) │  62–106 · same band as "Today"
│ ╭─────────────────────╮  ╭─────────────────────╮ │  118–198 · tiles 180 x 80
│ │ (sun)             6 │  │ (calendar)        4 │ │
│ │ Today        2 late │  │ Upcoming            │ │
│ ╰─────────────────────╯  ╰─────────────────────╯ │
│ ╭─────────────────────╮  ╭─────────────────────╮ │  208–288
│ │ (hourglass)       1 │  │ (tray)            3 │ │
│ │ Waiting On      (S) │  │ Someday             │ │
│ ╰─────────────────────╯  ╰─────────────────────╯ │
│                                                  │
│   Your Lists                               Edit  │  312–337
│ ╭──────────────────────────────────────────────╮ │  345
│ │ [cart]  Groceries                       3  › │ │  52
│ │ [list]  Household                      12  › │ │  52
│ │ [list]  Work                            1  › │ │  52
│ ╰──────────────────────────────────────────────╯ │  501
│                                                  │
│   Saved                                          │  525–550
│ ╭──────────────────────────────────────────────╮ │  558
│ │ [card]  Things to remember              1  › │ │  52
│ │ [pin]   Places to try                   1  › │ │  52
│ ╰──────────────────────────────────────────────╯ │  662
│ ╭──────────────────────────────────────────────╮ │  678
│ │ [check] Completed                 5 today  › │ │  52
│ ╰──────────────────────────────────────────────╯ │  730
│                                                  │  52 pt of plain page
│  (( today   people  [lists]  gear ))       ( + ) │  782–838 · bar, nothing behind it
└──────────────────────────────────────────────────┘  874
```

"5 today" is illustrative. The demo shows Someday 6; three of those are the groceries, which leave Someday here, so it reads 3. "2 late" is the demo's two overdue to-dos ("Return library books", "Return the package").

**What fits, stated honestly.** At the default text size the whole home ends above the bar when "Your Lists" and "Saved" hold **up to five rows between them** — the demo — on both the 402-pt phone (52 pt to spare) and the 390-pt phone (37 pt to spare). With more lists, or larger text, the page continues beneath the bar and scrolls: Your Lists first, then Saved, then Completed. There is no "Show All" cap; you shorten the list yourself with Edit (hide, reorder). The gain is "everything reachable from one screen without the fade", not "never scrolls".

| Element | Position, size | Style and colour | Symbol | Strings | Behaviour |
|---|---|---|---|---|---|
| Title | x 16, y 62–106 | `.toolbarTitleDisplayMode(.inlineLarge)` (the mode Today uses, `TimelineView.swift:58`), large title bold, primary | — | "Lists" | Same component and height as Today and People; the empty band above it is gone |
| Search button | 44 x 44 glass circle, x 342–386, y 62–106 | Glyph 17 pt semibold, primary | `magnifyingglass` | Label "Search", identifier `lists-search` | The same control, in the same place, as People's `people-search`. Opens search (3.3). The field is not on screen at rest |
| Tile (x 4) | 180 x 80, radius 24, padding 14 H / 12 V. Row 1 (34 pt): 30 pt circle left, count right. Row 2 (20 pt), 2 pt below: name left, status right | Count `.title.weight(.bold).monospacedDigit()`, primary. Name `.subheadline.weight(.semibold)`, **primary** (grey today, 4.0 : 1). Circle: Today accent blue, Waiting On orange, Upcoming slate, Someday system grey; white glyph 15 pt semibold | `sun.max.fill`, `calendar`, `hourglass`, `tray.fill` | "Today", "Upcoming", "Waiting On", "Someday" | Tap pushes the smart list. Identifiers `tile-<key>`, `lists-tiles` kept. VoiceOver reads the name first: "Today, 6 to-dos, 2 late" |
| Tile status | Bottom-right of the tile | `.subheadline.weight(.semibold)`, red | — | Today: "2 late" when anything is overdue, else nothing. Waiting On: up to **two** 20 pt photos, overlapped 6 pt. Upcoming, Someday: nothing | If name and status do not fit one line the status drops under the name, and **both tiles in that grid row take the taller height** |
| Tile at zero | — | `checkmark`, `.title3`, `.tertiary`, in place of the number | `checkmark` | — | No bold "0" |
| Section header | x 32 | `.title3.weight(.semibold)`, primary | — | "Your Lists", "Saved" | "Your Lists" carries one trailing text button "Edit" (`.subheadline`, accent, right edge x 370, 44 pt hit area) → Edit Lists (3.4) |
| List row | 52 pt. Icon tile x 32–62; name from x 74; count ends x 354; chevron x 362–370; separators x 74–370 | Name `.body`, primary, wraps (row grows). Count `.subheadline.monospacedDigit()`, `.secondary` | `cart.fill` on shopping lists, `list.bullet` otherwise; white on the list's colour | "Groceries", "Household", "Work" | Tap pushes the list (`mylist-<name>` kept). Touch and hold: "Add Item", "Shopping List" (a tick when on), "Hide List". **Order is fixed**: shopping lists first, then the order set in Edit Lists (A–Z until then). It never re-sorts by count. No second line: "2 late" lives on the Today tile only |
| "⏳ Waiting on" row | not shown | — | — | — | It is Second Brain's own Reminders list and holds the same item as the Waiting On tile. It starts hidden and can be shown from Edit Lists. A leading emoji is removed from **this** list's name only; a "🎄 Christmas" list keeps its tree |
| "8 from messages" | removed | — | — | — | A statistic with nothing to do about it. The sparkle marks each such to-do, and now means exactly "came from a message" |
| Saved row | 52 pt, same geometry as a list row | Label `.body`, wraps. Count as above | Existing glyphs kept: `gift.fill`, `person.text.rectangle.fill`, `mappin.and.ellipse`, `play.rectangle.fill`, `fork.knife`; "Ideas" changes from `sparkles` to `lightbulb.fill` because the sparkle now has one meaning. White on **accent blue** for every collection | "Things to remember", "Places to try", … | Tap pushes the saved page (`saved-<key>` kept). Collections with nothing in them are not listed. One line: no preview of what is inside |
| Completed row | Own card, 52 pt, 16 pt below Saved | `.body`; trailing `.subheadline`, `.secondary` | `checkmark`, white on system grey | "Completed"; trailing "5 today", nothing at zero | Pushes Completed (3.9). Replaces "Done" |

Hues on this screen: blue, orange, slate, grey, plus red only when something is late. Today's screen has six (blue, red, orange, slate, grey, teal). Saved tiles lose their per-collection colours on purpose: places were red and facts teal, and red and teal now mean "late" and "you promised".

What each number counts: Today = open to-dos due today or earlier ("2 late" = due before today). Upcoming = dated after today. Waiting On = things you are waiting on someone for. Someday = no date and not on a shopping list. A grocery that has a date (the Kit fixture has one, due Dec 24) still shows in Today or Upcoming. A list row = open items on that list. A saved row = things in that collection.

### 3.3 Search

```text
┌──────────────────────────────────────────────────┐
│  Lists                                           │  62–106
│ [ (magnifyingglass)  pa            (x) ]  Cancel │  114–158 · field 296 x 44
│ ╭──────────────────────────────────────────────╮ │  170
│ │ Household                                    │ │  36 · label = the list it is on
│ │  ○   Renew passport                          │ │  56
│ │      Monday                                  │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Groceries                                    │ │  36
│ │  ○   Paper towels                            │ │  44
│ ╰──────────────────────────────────────────────╯ │  342
│           [ keyboard ]                           │
└──────────────────────────────────────────────────┘
```

| Element | Spec |
|---|---|
| Opening | Tap the search button: a field (the add field's grey capsule, x 16–312, 44 pt, placeholder "Search", `.body`) appears under the title with the cursor in it, "Cancel" (`.body`, accent) to its right, keyboard up, bar hidden. The search button hides while the field is showing. An empty field leaves the home visible below it |
| What is searched | Everything open: Second Brain's to-dos, your own Apple reminders, groceries, saved things, and — as today — Second Brain's events and things waiting for review. By title, person, list, note and link. Today "milk" answers `Nothing matches “milk”.` while Milk is on Groceries |
| Where it runs | **On the phone**, over one saved "everything open" payload (section 8). Instant, works offline, one code path, and the same payload on Windows |
| Results | One card. Label rows name the list or collection each hit is on, in the home's order, then "Calendar" and "To Review"; tapping a label opens that list. No aisle is shown here |
| Tap on a result | **Always opens, never ticks.** A to-do: its details sheet. A grocery: its list, with that row flashed once. A saved thing: its sheet. An event: its details. A thing waiting for review: Review |
| Ring on a result | Ticks, with the toast "Done · Undo" (the row leaves the results). Whole-row ticking exists only on a shopping list's own page |
| Nothing found | `magnifyingglass` 28 pt `.tertiary`; "No Results" `.title3.weight(.semibold)`; then one `.bordered` capsule per shopping list, 44 pt high: "Add to Groceries". Tapping it adds what was typed. No second sentence |

### 3.4 Edit Lists (sheet, medium and large detents)

```text
┌──────────────────────────────────────────────────┐
│                   ▂▂▂▂                           │
│                Edit Lists                   Done │
│ ╭──────────────────────────────────────────────╮ │
│ │ (●) Groceries                       Hide  ≡  │ │
│ │ (●) Household                       Hide  ≡  │ │
│ │ (●) Work                            Hide  ≡  │ │
│ ╰──────────────────────────────────────────────╯ │
│   Hidden                                         │
│ ╭──────────────────────────────────────────────╮ │
│ │ (●) Waiting on                          Show │ │
│ ╰──────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────┘
```

- Rows 52 pt: a 12 pt dot filled with the list's colour, the name (`.body`, wraps), "Hide" / "Show" (`.subheadline`, accent, 44 pt hit area), the system reorder handle.
- Drag to set the order. Shopping lists stay first as a group.
- **Tapping a hidden list's name opens it** (the sheet closes, the list is pushed), so a hidden list can still be read, as it can today.
- Replaces the "N hidden" disclosure at the foot of the card.

### 3.5 Smart list page — Today, Upcoming, Waiting On, Someday

Upcoming with the exact rows of `12-list-upcoming.png`:

```text
┌──────────────────────────────────────────────────┐
│ 9:41                               wifi  battery │
│  ( ‹ )                                     ( … ) │  62–106 · glass
│  Upcoming                                        │  116–157 · first content row, wraps
│ ╭──────────────────────────────────────────────╮ │  169
│ │ Tomorrow  Dec 27                             │ │  36
│ │  ○   Pick up eggs ✦                          │ │  56
│ │      (S) Sarah                               │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Monday  Dec 28                               │ │  36
│ │  ○   Mow the lawn                            │ │  44
│ │  ○   Renew passport                          │ │  44
│ │ ──────────────────────────────────────────── │ │
│ │ Friday  Jan 1                                │ │  36
│ │  ○   Do our taxes ✦                          │ │  56
│ │      (S) Sarah                               │ │
│ ╰──────────────────────────────────────────────╯ │  477
│                                                  │
│  (( today   people  [lists]  gear ))       ( + ) │
└──────────────────────────────────────────────────┘
```

Four to-dos take 308 pt and start at 169. Today they take about 430 pt and start at about 250, under a segmented control. "Household" is not printed four times because every row is on Household.

Today (illustrative rows, to show Overdue and mixed lists):

```text
│ ╭──────────────────────────────────────────────╮ │
│ │ Overdue                         ( Move All ) │ │  red label, 44 pt row
│ │  ○   Return library books                    │ │  red ring
│ │      Thu, Dec 24 · Household                 │ │  date in red
│ │  ○   Return the package ✦                    │ │
│ │      Yesterday · Household                   │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Today                                        │ │
│ │  ○   Call the plumber ✦                      │ │
│ │      3:00 PM · Household · (S) Sarah         │ │
│ │  ○   Send Sarah the photos ✦                 │ │  teal ring
│ │      You promised · Household · (S) Sarah    │ │  "You promised" in teal
│ │  ○   Submit expense report                   │ │
│ │      5:00 PM · Work                          │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Completed  1                              ⌄  │ │  44 · appears once something is ticked
│ ╰──────────────────────────────────────────────╯ │
```

| Element | Spec | Strings |
|---|---|---|
| `ellipsis` menu | Glass, 44 pt, top-right. One section with a tick on the current choice. Hidden when the list is empty | "Group By": "Day", "Person", "List" |
| Grouping | Replaces the segmented control. **Remembered per list** (`@AppStorage`). Starts: Today and Upcoming by Day, Waiting On by Person, Someday by List | — |
| Day labels | Label rows | "Overdue" (red), "Today", "Tomorrow" + date, then the weekday for the next six days with the date in grey ("Monday" "Dec 28"), then the month ("January"; "February 2027" outside this year), then "No Date". Under a month label each row's meta starts with its date ("Fri, Jan 15") |
| Person labels | 20 pt photo + name | "Sarah", …, "Just You" last |
| List labels | 10 pt dot filled with the list's colour + name | "Household", "Work" |
| "Move All" | Only on the Overdue label, trailing. `.bordered`, capsule, `.controlSize(.small)`, label `.subheadline.weight(.semibold)` primary, 44 pt hit area. Opens the Move sheet for every overdue row; the sheet's title reads "2 Overdue" | "Move All" |
| Completed | Finished group; holds what was ticked on this visit | "Completed  1" |
| Empty | Centred in the page, no card, no `ellipsis`: `checkmark.circle` 28 pt `.tertiary` + `.title3.weight(.semibold)` | "All Clear" |

Fifty upcoming to-dos over thirty days produce at most ten labels (Overdue, Today, Tomorrow, six weekdays, months) instead of thirty cards.

### 3.6 A to-do list — Household

Rows beyond the four in the screenshot are illustrative.

```text
┌──────────────────────────────────────────────────┐
│  ( ‹ )                                     ( … ) │  62–106
│  Household                                       │  116–157
│ ╭──────────────────────────────────────────────╮ │  169–213 · add field, grey capsule
│ │ (plus)  Add to Household                     │ │
│ ╰──────────────────────────────────────────────╯ │
│ ╭──────────────────────────────────────────────╮ │  225
│ │ Overdue                         ( Move All ) │ │  44
│ │  ○   Return library books                    │ │  56
│ │      Thu, Dec 24                             │ │
│ │  ○   Return the package ✦                    │ │  56
│ │      Yesterday                               │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Today                                        │ │  36
│ │  ○   Call the plumber ✦                      │ │  56
│ │      3:00 PM · (S) Sarah                     │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Tomorrow  Dec 27                             │ │  36
│ │  ○   Pick up eggs ✦                          │ │  56
│ │      (S) Sarah                               │ │
│ │  ○   Send Sarah the photos ✦                 │ │  56
│ │      You promised · (S) Sarah                │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Monday  Dec 28                               │ │  36
│ │  ○   Mow the lawn                            │ │  44
│ │  ○   Renew passport                          │ │  44
│ │   …  Friday Jan 1 · No Date · Completed 2    │ │  continues beneath the bar
│ ╰──────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────┘
```

| Element | Spec | Strings |
|---|---|---|
| `ellipsis` menu | Every one of your lists has it. Section 1: "Group By" — "Day", "Person". Section 2: "Shopping List" (a tick when on). Section 3: "Hide List" | "Group By", "Day", "Person", "Shopping List", "Hide List" |
| "Shopping List" | The off switch. The brain guesses from the name; this overrides it either way and is remembered. A list called "Marketing" or "Food drive" that opens as a shopping list is fixed in two taps, from the page where the mistake shows | — |
| "Hide List" | Hides it and returns to Lists with the toast "Household hidden · Undo" | — |
| Add field | x 16–386, y 169–213, **field-grey capsule**, no longer a white pill that looks like a row. Leading `plus`, `.body.weight(.semibold)`, in the list's stroke colour. Identifier `list-add-field` kept | Placeholder "Add to Household" (`.secondary`; "Add an item…" was 1.7 : 1). At the largest sizes: "Add" |
| Adding | Return adds and keeps the keyboard up. **Commas do not split on a to-do list** ("Call Dr. Lee about Emma, then the school" is one to-do). Pasted lines add one each | — |
| Already on the list | No alert. One line directly under the field, which stays **until the next keystroke or the next add** (no timer): the text, `.subheadline`, wrapping, and a `.bordered` capsule with a 44 pt hit area. It names what it matched, because "2% milk" matches "Milk". The matching row flashes once | "Call the plumber is already on the list" · "Add Anyway" |
| The round + in the bar | **Unchanged: it is Capture on every page**, tap and hold alike. It does not turn into "add to this list". To get back to the add field from far down, flick up or tap the top of the screen | — |
| List | One card, grouped by day; the list name is never in the meta here | — |
| Completed | Finished group, filled from the brain's `checked` (last two days, newest first) plus this visit's ticks. Rows are title-only. Tap a filled ring to put it back. Replaces "N checked · tap to re-add" and the blue "Add Again" | "Completed  2" |
| Empty | The add field stays; below it, centred | `checkmark.circle`; "All Clear" |

### 3.7 A shopping list — Groceries

A list is a shopping list when the brain's guess from its name says so **or** you switched "Shopping List" on in its `ellipsis` menu; the switch wins. The demo list, at rest:

```text
┌──────────────────────────────────────────────────┐
│  ( ‹ )                                     ( … ) │  62–106
│  Groceries                                       │  116–157
│ ╭──────────────────────────────────────────────╮ │  169–213 · add field
│ │ (plus)  Add to Groceries                     │ │
│ ╰──────────────────────────────────────────────╯ │
│ ╭──────────────────────────────────────────────╮ │  225
│ │  ○   Bananas                                 │ │  56
│ │      Produce                                 │ │
│ │  ○   Coffee beans                            │ │  56
│ │      Pantry                                  │ │
│ │  ○   Paper towels                            │ │  56
│ │      Household                               │ │
│ ╰──────────────────────────────────────────────╯ │  393
│                                                  │
│  (( today   people  [lists]  gear ))       ( + ) │
└──────────────────────────────────────────────────┘
```

Three groceries take 168 pt in one card. In `13b-groceries.png` they take 284 pt (three headings, three pills).

A fuller list, mid-shop, scrolled (items other than Bananas, Coffee beans, Paper towels, Milk and Eggs are illustrative):

```text
┌──────────────────────────────────────────────────┐
│  ( ‹ )           Groceries                 ( … ) │  inline name once the title row has scrolled away
│ ╭──────────────────────────────────────────────╮ │
│ │ Produce                                      │ │  36
│ │  ○   Bananas                                 │ │  48 · tap anywhere to tick
│ │  ○   Avocados                                │ │  56
│ │      (S) Sarah                               │ │  Sarah asked for them
│ │ (✓)  S̶p̶i̶n̶a̶c̶h̶                                 │ │  just ticked: struck, still here
│ │ ──────────────────────────────────────────── │ │
│ │ Dairy & eggs                                 │ │
│ │  ○   Eggs                                    │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Pantry                                       │ │
│ │  ○   Coffee beans                            │ │
│ │  ○   Olive oil                               │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Household                                    │ │
│ │  ○   Paper towels                            │ │
│ │ ──────────────────────────────────────────── │ │
│ │ In Cart  3                                ⌃  │ │  44 · open while you shop
│ │ (✓)  Milk                                    │ │  48
│ │ (✓)  Bread                                   │ │
│ │ (✓)  Yogurt                                  │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Bought Earlier  12                        ⌄  │ │  44 · yesterday and the day before
│ ╰──────────────────────────────────────────────╯ │
│  ( lists )                                 ( + ) │  bar collapsed while scrolling down
└──────────────────────────────────────────────────┘
```

| Element | Spec | Strings |
|---|---|---|
| `ellipsis` menu | "Shopping List" (ticked), "Hide List". No Group By | — |
| Add field | As 3.6, `plus` in the list's stroke colour. **Commas and new lines split here**: "milk, eggs, bread" adds three. Toast on add: "Added to Produce" (kept); for several, "Added 3" | "Add to Groceries" |
| Already on the list | The same line as 3.6, kept until the next keystroke. One match: "Milk is already on the list". Several from one line: "Milk and Eggs are already on the list"; the rest are added. "Add Anyway" adds every one named | "Add Anyway" |
| Layout, chosen **once when the page opens** from open + in-cart items, and not changed during the visit | **Fewer than 8:** one flat card in store order; the aisle is the row's meta line, under the title, so it never squeezes the title. **8 or more:** label rows in store order (the brain's 15 aisles) and no aisle in the meta | "Produce", "Bakery", "Dairy & eggs", … |
| Row | 48 pt (title only) or 56 pt (with meta). Ring 24 pt in the list's stroke colour. Title `.body`, wraps. **Tap anywhere on the row to tick** — the whole 370 pt wide row. VoiceOver hint "Double tap to tick" | "Bananas" |
| Meta | The same grammar as every row: **when · aisle · who**. "when" only if the item has a date, red if late ("Thu, Dec 24"); the aisle only in the flat layout; "who" (20 pt photo + name) only when someone asked for it in a message | "Produce" · "Thu, Dec 24 · Other" · "(S) Sarah" |
| Ticking | As 3.1: struck in place, then, two seconds after the last touch on the list, ticked rows drop together into "In Cart"; an aisle with nothing left loses its label, so what is still to buy keeps rising to the top | — |
| "In Cart" | Finished group. Open during a visit in which you tick; collapsed on a fresh visit. Holds what was ticked **today** (yours and Second Brain's alike, see section 8). Tap a row or its ring to put it back | "In Cart  3" |
| "Bought Earlier" | A second collapsed row under In Cart, shown only when there is something: what was ticked yesterday and the day before (up to 30, as today). Rows lead with `plus.circle` in the list's stroke colour; tapping one adds it to the list again (toast "Added to Produce"). Replaces "N checked · tap to re-add" and "Add Again", and takes the place of add-again chips: nothing appears or jumps while you shop | "Bought Earlier  12" |
| Swipe right | "Done" (the same gesture on every list) | — |
| Swipe left | **Aisle** — `arrow.up.arrow.down`: a medium sheet titled with the item, the 15 aisles as rows, a tick on the current one; toast "Moved to Pantry". **Delete** | "Aisle", "Delete" |
| Touch and hold | Done · Move to Aisle · Details · Edit · Delete | — |
| Screen | Stays awake while this page is frontmost (the call Focus uses, `FocusView.swift:40`) | — |
| No signal | Opens from its own saved copy. Ticks and adds are kept and sent when the brain answers. A queued add sits at the top of the card with a small `clock` after its name until it is sent, then moves to its aisle; its toast is "Added"; a duplicate found on sending merges quietly. A 28 pt strip (`wifi.slash`, `.footnote`, `.secondary`) at the top of the content says so | "Offline · 2 changes waiting" |
| Empty | Add field stays; below, centred: `cart` 28 pt `.tertiary`; "Bought Earlier" still listed if there is any | "Nothing to Get" |

25 items in 10 aisles: 25 x 48 + 10 x 36 = 1,560 pt against about 1,970 pt today, and the list shortens with every tick.

### 3.8 Saved things

"Places to try" with the one saved place from `13-saved-cards.png`:

```text
┌──────────────────────────────────────────────────┐
│  ( ‹ )                                           │  62–106
│  Places to try                                   │  116–157 · wraps if it has to
│ ╭──────────────────────────────────────────────╮ │  169
│ │  ○   Taqueria El Sol on Main St              │ │
│ │      (S) Sarah · example.com                 │ │
│ │      “We should try the new taco             │ │
│ │      place on Main”                          │ │
│ ╰──────────────────────────────────────────────╯ │  267
└──────────────────────────────────────────────────┘
```

A fuller page, "Watch & read" ("The Bear" is from the fixture `saved_cards.json`; the Loved and Done rows are illustrative):

```text
│ ╭──────────────────────────────────────────────╮ │
│ │  ○   The Bear                       ┌──────┐ │ │  56 x 56 picture, only when
│ │      (S) Sarah · FX                 │ pic  │ │ │  the link has one
│ │      “You have to watch The Bear”   └──────┘ │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Loved                                        │ │  36
│ │ (✓)  Severance                           ♥   │ │  title primary; heart.fill, pink
│ │      (S) Sarah                               │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Done  3                                   ⌄  │ │  44
│ ╰──────────────────────────────────────────────╯ │
```

One saved place is 98 pt, against a 267 pt card today of which 140 pt is a pink placeholder.

| Element | Spec | Strings |
|---|---|---|
| Header | Title as the first content row (3.1), set from the home's data before the page loads. No segmented control, no "1 saved · newest first", no `ellipsis` | "Places to try" |
| Layout | One card, three groups in a fixed order: not done yet (no label), "Loved", then "Done  N" collapsed. The groups do the job the All / Want / Done / Loved bar did. The same on iPhone, iPad and Windows | "Loved", "Done  3" |
| Ring | The same ring as a to-do, accent blue, 44 pt target. Tap = done; again = not done. **Exactly the timing in 3.1**: struck in place, then into "Done" two seconds after the last touch, where it is shown without a strike. Identifier `saved-status-done` | — |
| Title | `.body`, `.primary` in every group, wraps (`FitTitle`) | "Taqueria El Sol on Main St" |
| Meta | `.subheadline`, `.secondary`: 20 pt photo — the person's real photo — then the name, then the site when there is a link. On gift ideas it says who the idea is for | "(S) Sarah · example.com" · "For (S) Sarah" |
| Quote | `.subheadline`, `.secondary`, curly quotes, wraps. Shown only when it can be shown **whole**: the opening sentence or sentences of the message, links removed, **70 characters at most** (two lines in the full column); if the first sentence is longer, no quote on the row. The full message is always in the sheet. The phone also strips links itself, so an older brain cannot put a URL in a quote | “We should try the new taco place on Main” |
| Picture | 56 x 56 pt, radius 10, trailing, top-aligned with the title, only when the link has one **and** the text column beside it is at least 200 pt (so not on 320-pt phones or at large text sizes, where the row simply has none). No placeholder, ever. The large picture is in the sheet | — |
| Heart | Only on rows that are done: `heart` 20 pt `.secondary` in a 44 pt button at the trailing edge; `heart.fill` pink when loved, `.isSelected`. A loved row moves to "Loved". Identifier `saved-status-loved` | — |
| Done and Loved rows | Filled ring, title `.primary`, the who line, no quote, no picture | — |
| Tap on the row | Always the sheet (3.10); never straight out of the app | — |
| Swipe right | "Done" | — |
| Swipe left | "Open" — `safari`, only with a link. "Delete" | "Open", "Delete" |
| "Things to remember" | Facts about people: no ring, no heart, no groups. Lead: a 36 pt photo of the person the fact is about (an accent `person.text.rectangle.fill` tile when there is no person). Title = the fact, meta = their name. Tap opens the sheet, which has a row to that person's page | "Loves fly fishing" / "Nick" |
| "Someday / ideas" | Renamed, so there is one Someday in the app | "Ideas" |
| Empty | Centred: the collection's glyph, 28 pt `.tertiary` | "Nothing Saved Yet" |

The words Want / Done / Loved are no longer printed on any row, so they can no longer be the wrong words for a collection.

### 3.9 Completed

```text
┌──────────────────────────────────────────────────┐
│  ( ‹ )                                           │
│  Completed                                       │
│ ╭──────────────────────────────────────────────╮ │
│ │ Today                                        │ │
│ │ (✓)  Take out the recycling                  │ │  title primary
│ │      Household                               │ │
│ │ (✓)  Milk                                    │ │
│ │      Groceries                               │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Yesterday                                    │ │
│ │ (✓)  Water the plants                        │ │
│ │      Household                               │ │
│ │ ──────────────────────────────────────────── │ │
│ │ Removed  4                                ⌄  │ │  44
│ ╰──────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────┘
```

(Rows illustrative.)

- Only things that were **completed in Second Brain** (the app, a widget, Windows), newest first, under "Today", "Yesterday", weekday, then month labels. Your own Apple reminders are included once the brain records them (section 8). Something ticked inside Apple's Reminders app itself does not appear here, on "5 today", or in any finished group.
- Row: the one row with a filled ring; meta is the list. Tap the ring: back on its list, toast "Back on Household · Undo". **No Delete swipe** — the brain refuses to delete a finished item (`quick.py:61-67`); put it back first.
- "Removed  4": a collapsed group at the end holding what was deleted (in the app or in Reminders). Swipe right "Restore" appears only on things deleted in the app, which is the only kind the brain can restore (`quick.py:137-141`).
- Things Second Brain proposed and you turned down, and sends that failed, are **no longer on this page**: they were never your to-dos. They stay in Settings → Activity.
- Empty: `checkmark.circle`; "Nothing Completed Yet".

### 3.10 Sheets

**To-do details** — the existing `ItemDetailSheet`, same content, medium and large detents. Changes: it opens at once from the row's data; "Change the date…" becomes "Move" and opens the sheet below; shopping items gain "Move to Aisle".

**A reminder that lives only in Apple Reminders** (these rows do nothing when tapped today) — medium detent: the title (`.title3.weight(.semibold)`, wraps), rows "Due" and "List", then two full-width 50 pt buttons: "Mark Done" (`.borderedProminent`, capsule) and "Move" (`.bordered`, capsule). No Edit or Delete: the Mac agent cannot rename or delete a reminder, and the sheet shows fewer buttons rather than buttons that fail.

**Move** — the sheet Today already has (`31-reminder-actions.png`), lifted out of `TimelineView.swift` into `Design/` and used by every "move it" in the app. On Today it keeps its other rows (Focus, Break It Down, Show Message, Edit, Delete, `TimelineView.swift:1066-1090`); from Lists it shows the Move section alone.

```text
┌──────────────────────────────────────────────────┐
│                   ▂▂▂▂                           │
│               Do our taxes                       │  .headline, wraps
│  Move                                            │
│ ╭──────────────────────────────────────────────╮ │
│ │ (clock.arrow.circlepath)  Later Today  11:41 AM │
│ │ (moon)        This Evening           6:00 PM │ │
│ │ (sunrise)     Tomorrow               7:00 AM │ │
│ │ (calendar)    Next Week           Mon, Jan 4 │ │
│ │ (tray)        No Date                        │ │  new: sends it to Someday
│ │ (calendar.badge.clock)  Pick a Date          │ │
│ ╰──────────────────────────────────────────────╯ │
└──────────────────────────────────────────────────┘
```

- Labels `.body` `.primary`, glyphs accent (today the labels are blue too). The trailing time or date (`.subheadline`, `.secondary`, monospaced digits) replaces the helper line "Two hours from now".
- For Second Brain's own to-dos the choices and their times still come from the brain, as today; for an Apple-only reminder the phone works out the same four. "This Evening" is hidden after 6 PM, as today.
- "No Date" works for both kinds (one small brain change, section 8). "Pick a Date" opens the existing `DatePickSheet`.
- "Move All" on an Overdue group opens this sheet titled "2 Overdue" and applies the choice to each row.
- After a move: toast "Moved to Tomorrow · Undo".

**Saved thing** — `ItemDetailSheet` with a saved header:

```text
┌──────────────────────────────────────────────────┐
│                   ▂▂▂▂                           │
│ Edit           Places to try                Done │
│ ┌──────────────────────────────────────────────┐ │
│ │            (picture, 16:9, 190 pt)           │ │  only when the link has one
│ └──────────────────────────────────────────────┘ │
│ Taqueria El Sol on Main St                       │  .title3 semibold, wraps
│ (S) Sarah · Dec 20                               │  .subheadline secondary
│ ▎“We should try the new taco place on Main”      │  .body, the whole message
│ ╭─────────────────────╮  ╭─────────────────────╮ │
│ │      ✓  Done        │  │     ♡  Loved        │ │  50 pt, .bordered capsules;
│ ╰─────────────────────╯  ╰─────────────────────╯ │  filled + .isSelected when on
│ ╭──────────────────────────────────────────────╮ │
│ │                 Open Link                    │ │  .borderedProminent, only with a link
│ ╰──────────────────────────────────────────────╯ │
│ Open Sarah's Message                             │  existing row
│ Delete                                           │  red, last
└──────────────────────────────────────────────────┘
```

### 3.11 States

| State | Lists home | A list page |
|---|---|---|
| **Empty** | Tiles show a grey `checkmark`. Every list is still listed, with no count beside an empty one. "Saved" is not shown until something is saved. "Completed" has no trailing text | "All Clear" / "Nothing to Get" / "Nothing Saved Yet", centred, the add field still on top, the `ellipsis` kept on your own lists (Shopping List, Hide List) |
| **First run** (the Mac has not sent Reminders yet) | Title, search button and the four tiles with grey checkmarks. Under "Your Lists" one card with one grey row: "No Lists Yet". No "Edit". Nothing else, no paragraph | Not reachable |
| **Loading** | The saved copy, refreshed in place (the usual case). First ever load: the real layout with `.redacted(reason: .placeholder)` — four tiles, three rows | Title and add field at once (the home already knows the name, colour and whether it is a shopping list); three placeholder rows in a card. No bare spinner |
| **Error, nothing saved** | One card under the title: `exclamationmark.triangle` (orange), "Couldn't Load", a `.bordered` capsule "Try Again". No raw system message | The same card under the title row |
| **Offline** | Saved copy with the 28 pt strip: "Offline · 9:12 AM". Search still works (it runs on the phone) | Every list page has its own saved copy. Ticks and adds are queued: "Offline · 2 changes waiting" |

| | 1 item | 50 items |
|---|---|---|
| Lists home | One 52 pt row under its header | 50 lists: one card in the saved order, scrolling beneath the bar; hidden ones only in Edit Lists; search finds a list by name |
| Upcoming | One label, one row: 92 pt | At most ten labels: about 50 x 52 + 10 x 36 = 2,960 pt; today, with a card and a 62 pt band per day over 30 days, about 5,200 pt |
| Groceries | One 56 pt row with its aisle under it | 50 x 48 + 15 x 36 = 2,940 pt; today about 3,600 pt; what is left to buy is always on top |
| Saved | One row, about 98 pt | 50 places at 98 to 120 pt each (a picture row with a two-line quote in the narrower column runs to about 120): roughly 5,000 to 6,000 pt; today 50 x 280 = 14,000 pt. Done ones are folded |

**A long title** — "Ask Dr. Lee's office to send Emma's records to the new school" (61 characters; the brain's short form is "Send Emma's records"):

```text
│ │  ○   Ask Dr. Lee's office to send         │ │  290 pt column holds about 34 characters
│ │      Emma's records to the new school ✦   │ │  of .body: two lines, nothing cut
│ │      Tomorrow, 3:00 PM · Household        │ │  meta did not fit one line,
│ │      (S) Sarah                            │ │  so "who" wraps to a second
```

On a 320-pt phone or at the largest standard text size the same title takes three lines and is still shown whole. The short form appears in a list row only when the full title would need a fourth line; tiles, widgets and chips use short forms sooner.

**Largest Dynamic Type (AX5)**

```text
│ ╭──────────────────────────────────────────────╮ │
│ │ (sun)  Today                               6 │ │  tiles: one per row
│ │        2 late                                │ │
│ ╰──────────────────────────────────────────────╯ │
│ ╭──────────────────────────────────────────────╮ │
│ │  ○   Send Emma's                             │ │  short form: the full title
│ │      records ✦                               │ │  would need six lines
│ │      Tomorrow, 3:00 PM                       │ │  meta parts,
│ │      Household                               │ │  one per line
│ │      (S) Sarah                               │ │
│ ╰──────────────────────────────────────────────╯ │
```

- Tiles go from 2 x 2 to one column (`ViewThatFits`). Rings, icon tiles and photos use `@ScaledMetric` (ring 24 → 34, icon tile 30 → 44, photo 20 → 28).
- Label rows, tile names, list names, page titles and menu items wrap. The add field's placeholder steps from "Add to Groceries" to "Add". Saved rows have no picture.

**Dark Mode** — black page, #1C1C1E cards (the structure already holds in `25-lists-dark.png`). Upcoming's slate circle becomes #6B7690 and Someday's is system grey, both about 4 : 1 against the tile (Someday is 1.6 : 1 today). Rings and coloured text are lightened by the contrast rule. Red text #FF6961; the heart is system pink.

### 3.12 How nothing ends in "…"

| Text | When it does not fit |
|---|---|
| To-do, grocery and saved titles | Wrap (3 lines) → the brain's short form → tiny form → with neither, keep wrapping |
| Meta line | Wraps onto two lines at a " · "; at the largest sizes one part per line. Never drops a part, never cuts a word |
| Page title on a pushed page | Drawn in the content, wraps. The inline name after scrolling is the whole name or nothing |
| Tile name, list name, collection name, label row, sheet title | Wrap |
| Tile status | At most "99 late"; drops under the name, and the neighbouring tile grows with it |
| Quote | Shown whole (70 characters or fewer) or not at all |
| Duplicate line, toasts | Wrap to two lines. Longest toast: "Added to Dairy & eggs" |
| Placeholders | "Search"; "Add to Groceries" → "Add" |
| iPad sidebar | "Things to remember" wraps (4.1) |
| Windows | `wrap: word-wrap` in place of every `overflow: elide` on a title, label or quote |
| Widgets | Section 4.3 |

Review rule for the build: in Lists, a bare `.lineLimit(1)` with no shorter form behind it does not pass. One UI test asserts that no static text **in the content of these screens** ends in "…" (the iPad menu bar is excluded).

### 3.13 Bottom bar and scrolling (iPhone)

The mechanics belong to the shared bar spec (`audit-design-system.md` section 4.2) and are made once, in `PhoneBar` and `underPhoneBar()`. What Lists relies on:

- **Content scrolls beneath the bar.** Rows and cards are drawn to the bottom of the screen and are visible through the glass capsule, through the + circle and plainly in the gap between them. The 36 pt gradient and the solid block behind the bar (`SecondBrainApp.swift:303-314`) are deleted and nothing replaces them: no fade, no colour, no material.
- **End padding is one number: 68 pt above the bottom safe area** (56 pt bar + 2 pt lift + 10 pt of air). Scrolled to the end, the last row of any page rests 10 pt above the bar. The same 68 pt applies when the bar is collapsed, so nothing jumps. No Lists page adds a spacer of its own.
- **At rest.** The home ends 52 pt above the bar in the demo. A long list (Household, 12 to-dos) simply continues under the bar from the first frame, with more rows visibly following; there is never a lone last card parked half behind it.
- **Collapsed** (scrolling down more than 28 pt, unchanged): only the Lists icon bottom-left and the + bottom-right remain; the 250 pt between them is list.
- **Taps.** The gap between the two glass shapes passes touches to the rows. A row under the glass can be seen but the bar takes the touch; the end padding guarantees it can always be scrolled clear.
- **Keyboard.** When the search or add field has focus the bar is hidden (unchanged).
- **Toasts** sit 8 pt above the bar, on glass.
- **Reduce Transparency:** the bar and the + become opaque in the card colour; content still scrolls beneath, still no fade. **Increase Contrast:** a 1 pt `Color(.separator)` stroke on both. These two lines are for the shared bar spec; they are restated here because Lists has the densest text under the bar.
- **Narrow phones.** The bar's fixed frames need 358 pt and do not fit a 320-pt screen today; that is the shared bar spec's to fix, and Lists mockups are not drawn at 320.
- To check in CI: Household scrolled mid-list with the bar expanded and collapsed, Light and Dark, and with Reduce Transparency on; a red ring passing under the selected-tab pill.

### 3.14 Every string

| Where | iPhone / iPad | Windows |
|---|---|---|
| Title, sections | Lists · Your Lists · Saved · Completed · Edit | Lists · Your lists · Saved · Completed |
| Tiles | Today · Upcoming · Waiting On · Someday | Today · Upcoming · Waiting on · Someday |
| Status | 2 late · 5 today | 2 late · 5 today · 2 hidden |
| Edit Lists | Edit Lists · Hide · Show · Hidden · Done | Move up · Move down · Hide from lists · Show on lists |
| List menu | Group By · Day · Person · List · Shopping List · Hide List | Group by · Day · Person · List · Shopping list · Hide from lists |
| Search | Search · Cancel · No Results · Add to Groceries · Calendar · To Review | Search · No results · Add to Groceries · Calendar · To review |
| Labels | Overdue · Today · Tomorrow · Monday Dec 28 · January · No Date · Just You | same, "No date", "Just you" |
| Finished groups | Completed 2 · In Cart 3 · Bought Earlier 12 · Done 3 · Loved · Removed 4 | Completed 2 · In cart 3 · Bought earlier 12 · Done 3 · Loved · Removed 4 |
| Row actions | Done · Later · Aisle · Open · Delete · Restore · Move All | Done · Move · Aisle · Open · Delete · Restore · Move all |
| Touch and hold | Move · Focus on This · Break It Down · Edit · Show Message · Move to Aisle · Details · Add Item | same, sentence case |
| Add | Add to Groceries · Add · Milk is already on the list · Add Anyway | Add to Groceries · Milk is already on the list · Add anyway |
| Move sheet | Move · Later Today · This Evening · Tomorrow · Next Week · No Date · Pick a Date · 2 Overdue | same, sentence case |
| Sheets | Mark Done · Due · List · Open Link · Open Sarah's Message · Loved | same, sentence case |
| Empty | All Clear · Nothing to Get · Nothing Saved Yet · Nothing Completed Yet · No Lists Yet | All clear · Nothing to get · Nothing saved yet · Nothing completed yet · No lists yet |
| Toasts | Done · Undo · Added to Produce · Added 3 · Added · Moved to Pantry · Moved to Tomorrow · Undo · Next: Mon, Jan 4 · Undo · Deleted · Undo · Back on Household · Undo · Household hidden · Undo | same |
| Offline, error | Offline · 9:12 AM · Offline · 2 changes waiting · Couldn't Load · Try Again | same, sentence case |

One spelling of each. Today there are "Hide List" / "Hide from Lists", "Show on Lists" / "Show in Lists", "Add Again" / "Re-add", "All Clear" / "Nothing here." / "Nothing finished yet", "Recommended by Sarah" / "from Sarah". The swipe says "Later" because that is what it says on Today and People; the sheet it opens and the menu item are "Move".

### 3.15 What is given up, on purpose

Listed so nothing disappears quietly.

| Gone | Instead |
|---|---|
| The always-visible search field | A search button, as on People (decision 1) |
| "By Day / By Person / By List" as a visible bar | The same three choices in the `ellipsis` menu, remembered per list |
| "8 from messages" under a list name; "3 things · 8 from messages" on Windows | The sparkle on each such to-do |
| One tap from a saved card straight to its link | Tap, then "Open Link"; or swipe left, "Open" |
| "Start: first step", the place, and the link glyph on search and Done rows (`Rows.swift:28-38`) | In the details sheet |
| Rejected and failed items on the Done page | Settings → Activity |
| Per-collection colours (places red, gifts orange, recipes green, facts teal) | One blue for saved things, because red, orange, green and teal now each mean one thing |
| The `sparkles` glyph for Someday / ideas | `lightbulb.fill`, "Ideas". Every other collection glyph is unchanged |
| A sparkle on to-dos you typed yourself | Sparkle only on what came from a message |
| "Add Again" buttons | Tap a row under "Bought Earlier" |
| The visible "Hide from Lists" button on Windows | In the list's "⋯" menu |

---

## 4. Final spec — iPad, Windows, Widgets

### 4.1 iPad (regular width, 1210 x 834 pt landscape)

Shown after tapping Household; on arrival Groceries is open.

```text
┌──────────────────────┬─────────────────────────────────┬──────────────────────────────────────────────────────┐
│ Second Brain         │  Lists                    ( ⌕ ) │                                                ( … ) │
│                      │ ╭────────────╮ ╭────────────╮   │  Household                                           │
│  Today               │ │(sun)     6 │ │(cal)     4 │   │ ╭──────────────────────────────────────────────────╮ │
│  People              │ │Today 2 late│ │Upcoming    │   │ │ (plus)  Add to Household                         │ │
│ [Lists]              │ ╰────────────╯ ╰────────────╯   │ ╰──────────────────────────────────────────────────╯ │
│  Review       2      │ ╭────────────╮ ╭────────────╮   │ ╭──────────────────────────────────────────────────╮ │
│  Settings            │ │(hrgl)    1 │ │(tray)    3 │   │ │ Overdue                             ( Move All ) │ │
│                      │ │Waiting  (S)│ │Someday     │   │ │  ○   Return library books                        │ │
│ PEOPLE               │ ╰────────────╯ ╰────────────╯   │ │      Thu, Dec 24                                 │ │
│  (S) Sarah           │  Your Lists              Edit   │ │  ○   Return the package ✦                        │ │
│                      │ ╭───────────────────────────╮   │ │      Yesterday                                   │ │
│                      │ │ [cart] Groceries     3  › │   │ │ ──────────────────────────────────────────────── │ │
│                      │ │▒[list] Household    12  ›▒│   │ │ Today                                            │ │
│                      │ │ [list] Work          1  › │   │ │  ○   Call the plumber ✦                          │ │
│                      │ ╰───────────────────────────╯   │ │      3:00 PM · (S) Sarah                         │ │
│                      │                                 │ │ ──────────────────────────────────────────────── │ │
│                      │  Saved                          │ │ Tomorrow  Dec 27                                 │ │
│                      │ ╭───────────────────────────╮   │ │  ○   Pick up eggs ✦                              │ │
│                      │ │ [card] Things to remember │   │ │      (S) Sarah                                   │ │
│                      │ │                      1  › │   │ │  ○   Send Sarah the photos ✦                     │ │
│                      │ │ [pin]  Places to try 1  › │   │ │      You promised · (S) Sarah                    │ │
│ Ask your brain  ⌘K   │ ╰───────────────────────────╯   │ │ ──────────────────────────────────────────────── │ │
│ [ + Capture ]        │ ╭───────────────────────────╮   │ │ Monday  Dec 28                                   │ │
│                      │ │ [check] Completed 5 today›│   │ │  ○   Mow the lawn                                │ │
└──────────────────────┴─────────────────────────────────┴──────────────────────────────────────────────────────┘
   sidebar 280             Lists column 350                 detail 580 (content column 548)
```

| Part | What it becomes |
|---|---|
| App sidebar | One rule for both shortcut groups, shared with the People spec: **a sidebar group is hidden while its own tab is open**, because the column beside it shows the same things. So "SAVED LISTS" is not drawn while Lists is selected (which also removes the cut-off "Things to reme…" from this screen). On other tabs it stays, its names **wrap**, and its rows open the new saved page. Review keeps `tray`; the Someday tile uses `tray.fill`, so the two stop looking identical |
| Lists column (350 pt) | The same home as iPhone, including the title row with the glass search button: page-grey background, **white** tiles and **white** cards with primary-colour headers (grey cards under white tiles today). Tiles are 154 pt wide here; "Waiting On" and two faces need about 122 of the 126 pt inside, so all four tiles keep the 80 pt height (if they ever do not fit, the faces drop under the name and both tiles in that row grow together). One sidebar toggle, not two |
| Selection | The open list is highlighted with the shared wash (`Tone.wash(.accentColor)`) as the row's background, edge to edge inside the card; a selected tile takes the same wash as its fill. No leading bar. This is the People column's rule too. Read from `app.paths[.lists]` |
| Opening the tab | The detail shows the first shopping list, else Today (what Windows already does). "Pick a list" appears only when there are no lists at all |
| Detail header | The name is the first content row, wrapping, as on iPhone. **No back chevron** at the root of the detail (this needs `SplitTab` restructured, `IPadShell.swift:139-143`; People needs the same change, so it is done once). `ellipsis` where the page has options. Page grey in every state |
| Detail, to-do lists and saved pages | The single card of 3.5, 3.6 and 3.8, held to 640 pt and centred when the pane is wider. These are `List`s, so every swipe works as on iPhone. Saved things are the **same rows** as iPhone, with the same "Loved" and "Done 3" groups — not a grid of cards |
| Detail, shopping lists with 8 or more items | Two columns of aisle cards (minimum 260 pt each; three with the sidebar hidden), then "In Cart" and "Bought Earlier" as the last cards. **This grid has no swipes** (swipes exist only inside a `List`). Tap ticks; touch and hold, or a secondary click, gives Done · Move to Aisle · Details · Edit · Delete; drag an item onto another aisle's card to move it. Under 8 items: the single card, with swipes |
| Tapping a to-do | Always the sheet (a form sheet on iPad). Lists does not use the trailing inspector, so the same tap never does two different things depending on whether the sidebar is showing; People made the same choice |
| Keyboard, menu bar | Rows are focusable; the focused row becomes `app.inspect`, so the existing Item menu (Mark Done, Edit, Later Today, Tomorrow, Delete) works in Lists for the first time. New in `BrainCommands` (`IPadShell.swift`): ⌘F Search Lists · ⌥⌘N Add to This List · Space Mark Done · ⌘⌫ Delete. ⌘3 still opens Lists. Menu items that open a dialog keep the platform's "…" |
| Narrow (portrait split, resized window) | Falls back to the iPhone layout by size class |
| Bottom bar | Not present on iPad |

### 4.2 Windows (Slint, 1280 x 800 px)

```text
┌──────────────┬──────────────────────────────┬────────────────────────────────────────────────────────────┐
│ (app nav)    │ Lists                        │ Groceries                                            [ ⋯ ] │
│  Today       │ [ Search                  ]  │ [ + Add to Groceries                                     ] │
│  People      │                              │ ┌────────────────────────────────────────────────────────┐ │
│ ▌Lists       │ (sun)   Today    2 late   6  │ │ ( ) Bananas                                            │ │
│  Review      │ (cal)   Upcoming          4  │ │     Produce                                            │ │
│  Settings    │ (hrgl)  Waiting on        1  │ │ ( ) Coffee beans                                       │ │
│              │ (tray)  Someday           3  │ │     Pantry                                             │ │
│              │                              │ │ ( ) Paper towels                                       │ │
│              │ Your lists                   │ │     Household                                          │ │
│              │▌(cart)  Groceries         3  │ └────────────────────────────────────────────────────────┘ │
│              │ (list)  Household        12  │                                                            │
│              │ (list)  Work              1  │                                                            │
│              │                              │                                                            │
│              │ Saved                        │                                                            │
│              │ (card)  Things to remember 1 │                                                            │
│              │ (pin)   Places to try     1  │                                                            │
│              │                              │                                                            │
│              │ (check) Completed   5 today  │                                                            │
└──────────────┴──────────────────────────────┴────────────────────────────────────────────────────────────┘
   228 px          280 px                          772 px
```

| Part | What it becomes |
|---|---|
| Left column (280 px) | Same order as iOS: the four smart lists (no "SMART" header), "Your lists", "Saved", "Completed". Headers sentence case, Body Strong 14/20 (12 px uppercase today). Rows 36 px, 4 px radius; the selected row keeps its tinted background and 3 px accent bar (the Windows idiom). **A different glyph per row** instead of one glyph tinted. "2 late" in red Caption 12 before the Today count only. Names **wrap** (`wrap: word-wrap`). Empty saved collections are not listed. Hidden lists fold into a "2 hidden" expander, and a hidden list can still be opened from it |
| Order, hide, shopping | A "⋯" button on the hovered or focused list row (the menu pattern the aisle rows already use): "Move up", "Move down", "Shopping list" (ticked when on), "Hide from lists". No drag-to-reorder and no right-click menus — neither exists in this app today |
| Search | A box at the top of the left column (Ctrl+F), a box rather than a button because that is the Windows convention and what the People column does. The same on-device search over the same payload; results in the right pane grouped by list. Clicking a result opens it; only the round check ticks |
| Right pane header | Title 28 px semibold in the list's colour, clamped to 3 : 1. A "Group by" drop-down (Day / Person / List) on smart lists and to-do lists — the grouping `docs/PARITY.md` row 30 says Windows has and it does not. A "⋯" button with "Shopping list" and "Hide from lists" replaces the visible "Hide from Lists" button |
| Row (`ItemLine`) | Min 40 px. A **round** check (list colour clamped, red when late, teal for a promise) instead of the square box. Title Body 14, **wraps**, short form past 3 lines. Meta moves from a right-aligned, elided 220 px column to a Caption 12 line under the title: "Tomorrow · Household · Sarah", wrapping, with a 20 px photo (photos are new plumbing on Windows, shared with the People work). Sparkle after the title. On hover and keyboard focus: "Move" (a flyout with the same six choices as the iOS sheet) and "Delete" |
| Done look | A filled round check and the title at 60 % opacity while it waits in place; **no strike-through** (Slint's `Text` has none in this codebase and it cannot be faked on a wrapped title). Then the same two-second move into the finished group, where the title is full strength |
| Clicking a row | Opens the item panel. For a reminder that lives only in Apple Reminders: a small flyout with the title, "Due", "List", and two buttons, "Mark done" and "Move" — the same two actions as the iOS short sheet |
| Smart list | One card with label rows ("Overdue" with a "Move all" link, "Today", "Tomorrow", …), not a flat card. The add field Windows already has on smart lists stays |
| Shopping list | Fewer than 8 items: one card, aisle as the caption under each item (as drawn). 8 or more: aisle cards in two balanced columns (kept). A click anywhere on a row ticks it. "Checked · N / last 2 days" becomes two cards, "In cart 3" and "Bought earlier 12". The per-row "⋯" for aisles stays. Placeholder "Add to Groceries"; commas split; the inline "Milk is already on the list" line with "Add anyway", kept until the next keystroke |
| Saved | The same rows as iOS in one column, at most 720 px wide: round check, title (wraps), photo + "Sarah · example.com", quote (whole or absent), a 56 px picture when there is one, a heart on done rows, "Open" as a link button. "Loved" as a label row and "Done 3" as an expander, in that order. The 120 x 84 thumbnail-or-site-name box goes |
| Completed | New page (Windows has none today), as 3.9 with the "Removed" expander |
| Offline | Windows already keeps a copy of each list for reading. **The queue for ticks and adds made offline is deferred on Windows** — it is a desk machine, and the queue is the riskiest piece of the batch — with a line in `docs/PARITY.md` Gaps |
| Tray | One new item, "Add to Groceries", which opens the window on that list with the add field focused: the Windows counterpart of the Add to List control. The List widget has no Windows counterpart (➖ in the parity table) |
| Tests to update | `present.rs` `lists_v2_helpers` pins the literal headers "SMART" / "YOUR LISTS" / "SAVED", the nav order and the sub-texts "from Sarah" and "Today · Work"; `models.rs` `decodes_lists_v2` gains the optional fields. `default_list_key` is unchanged |

### 4.3 Widgets

| Widget | Change |
|---|---|
| **To-Dos** (all sizes) | Tapping it, and "N more ›", opens the **Today list** (`secondbrain:///lists/smart/today`) — the list its rows came from — instead of the Lists home. Ring colours follow the one-row rule, including the contrast clamp. Empty copy is a ladder that cannot cut off: "Nothing Due Today" → "All Clear". The line `Only older ones from other people — tap “more”.` (`TodayWidget.swift:864`) becomes the same ladder |
| **Today** | Its "TO-DOS" block follows the same row; no layout change from Lists. "The rest of tod…" is fixed by the copy ladder in the Today spec, not here |
| **List** — new; closes the gap at `docs/PARITY.md:53` | Configurable: pick one of your lists (default: the first shopping list). The picker shows the lists last fetched, and needs a connection to refresh them. Small, medium, large, iOS 27 tall, iPad extra large, Lock Screen rectangular. **Header:** the list name, `.headline`, in the list's stroke colour, **wrapping to two lines**; the count (`.title2.weight(.bold)`, rounded, primary) sits at the trailing edge of the first line. A name that still does not fit two lines falls to the name alone without the count; nothing is elided (today `FitLine`'s last candidate truncates, `TodayWidget.swift:965,970`; here its last step wraps). **Rows:** the same ring, tickable from the Home Screen (the existing `TickIntent` already takes an Apple reminder id), titles full → short → tiny. One column on small, large and tall; two on medium; three on extra large, filled aisle by aisle. More than fit: "5 more ›". Empty: "Nothing to Get" → "All Clear". Tap: `secondbrain:///lists/mine/Groceries` (the name percent-encoded). A tick from a widget needs a connection: if it fails the row stays unticked. Tinted and clear appearances: ring and title in the primary group, list name `widgetAccentable` |
| Lock Screen rectangular (List) | The name alone on the first line (no count), then two item lines |
| **Add to List** control — new (Control Center, Lock Screen, Action button) | One button, `cart.badge.plus`, label "Add to Groceries" (the list is configurable). Opens `secondbrain:///lists/mine/Groceries?add=1`: that list, add field focused. Beside Ask / Type / Talk in `QuickWidgets.swift` |

```text
┌─────────────────────────────────────────────────────────────────────┐
│ Groceries          3 │ Groceries                                  3 │
│                      │                                              │
│ ○ Bananas            │ ○ Bananas              ○ Paper towels        │
│ ○ Coffee beans       │ ○ Coffee beans                               │
│ ○ Paper towels       │                                              │
└─────────────────────────────────────────────────────────────────────┘  small (170 x 170) · medium (364 x 170)

  A long name, small:      │ Costco & Target    6 │
                           │ run                  │
```

### 4.4 Every client, one line each

| Change | iPhone | iPad | Widgets | Windows |
|---|---|---|---|---|
| Home: header, tiles with status, fixed order, one Waiting On, Completed | 3.2 | Same home in the 350 pt column | — | Left column, same order and counts |
| Search over everything open | Button, then field | Same; ⌘F | — | Box in the left column; Ctrl+F |
| One card with label rows; grouping in a menu | 3.5, 3.6 | Same, 640 pt wide | — | Card with label rows; "Group by" drop-down |
| One row, 44 pt ring, strike then sink | 3.1 | Same; Space ticks | Same ring colours | Round check, dim instead of strike |
| Later / Move sheet on every row, Apple reminders included | Swipe + sheet | Swipe, Item menu | — | "Move" flyout |
| Shopping layout, whole-row tick, In Cart, Bought Earlier, "Shopping List" switch | 3.7 | Aisle cards in two columns at 8+ | List widget | Aisle cards at 8+, "In cart", "⋯" menu |
| Saved rows, Loved / Done groups, sheet | 3.8, 3.10 | Same rows, 640 pt | — | Same rows, 720 px |
| Completed with Removed | 3.9 | Same | — | New page |
| Per-list offline copy | Yes | Yes | Shows last fetched | Yes (exists) |
| Queue for offline ticks and adds | Yes | Yes | No (needs a connection) | **Deferred** — Gaps row |
| Edit Lists (order, hide) | Sheet | Sheet | — | "⋯": Move up / Move down / Hide from lists |
| No cut-off text | 3.12 | Sidebar names wrap | Name wraps; copy ladders | `word-wrap` everywhere |
| Bottom bar | 3.13 | n/a | n/a | n/a |
| List widget, Add to List control | — | Extra large size | New | Tray "Add to Groceries"; no widget (➖) |

---

## 5. Option B

Omitted. The only structural alternative the proposals produced — Lists opening on three "lenses" (To-Dos / Groceries / Saved) with your lists as chips — scored 20 of 35 against 29 for this design, would be the third Lists structure in a year, puts a second agenda beside the Today tab, and rebuilds the iPad and Windows pages. Its real advantages (Groceries without a push, content first) are already here: iPad and Windows open on Groceries, the tab keeps its place while the app is open, and the List widget and the control reach Groceries from outside the app. The choices that are still open are smaller than a second design and are in section 9.

---

## 6. Critique log

Every finding in `critique-lists.md`, in its order. "Checked" names what was verified in the repo before deciding. 48 accepted, 2 accepted in part (1 and 50), none rejected outright.

### Blockers

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 1 | "Fits one screen" is true only for the demo, and the Completed card sat half under the bar | **Accepted; the suggested "Show All 8" cap is not taken** | Search became a title-row button (−56 pt) and saved rows became one line (−16 pt), so the home ends at y 730, 52 pt above the bar on the 402-pt phone and 37 pt on the 390-pt phone. The claim is now "up to five rows across Your Lists and Saved at the default size" (3.2). No cap: a "Show All" row is one more control and hides lists by an arbitrary number, while Edit already lets the owner hide and order them; when there are more, Your Lists leads and the page scrolls beneath the bar |
| 2 | System large titles cannot wrap; the truncation ladder for page titles was wrong | **Accepted** | Pushed pages no longer use a navigation large title. The name is the first content row, `.largeTitle.bold()`, wrapping; the inline name after scrolling is whole-or-nothing through `ViewThatFits` (3.1, 3.12). The root "Lists" keeps `.inlineLarge` (five characters) |
| 3 | "One row" specified three ways across the documents; Lists and People chose opposite search patterns | **Accepted** | Each row of the critique's table is settled by taking the shared value, so Lists no longer has an opinion of its own: swipe left is "Later, Delete" (the modifier already in `Design/ItemActions.swift:44-56`, which People also keeps; checked); a tick shows a toast only where the row leaves the screen (3.1); the meta wraps to two lines and never drops a part (`audit-design-system.md` 8.3); tile counts are `.title.weight(.bold)` (8.2); icon tiles have radius 10; search is a glass button in the title row on both tabs; iPad selection is the wash alone, through the one `Tone.wash` function. Two things the shared spec has to carry because they touch all three tabs: the wash strength (People writes 12 % / 15 %, the shared token is 15 % / 26 %) and the sparkle rule in finding 14 |
| 4 | Shopping mode had no off switch on top of a substring match | **Accepted** | Checked `lists.py:52-53,75-76`: "store", "market", "food", "target" match inside any name. Added a per-list "Shopping List" switch (the list's `ellipsis` menu and the home row's menu — on the page where a wrong guess is visible, rather than in Edit Lists), stored by the brain as an override; the name match moves to whole words. Shopping rows keep a date, red when late. Only **undated** items on shopping lists leave Someday; dated ones stay in Today and Upcoming (3.2, 3.7, section 8) |
| 5 | In search the same tap opened one row and completed the next | **Accepted** | In results a row tap always opens; only the ring ticks, with "Done · Undo". Whole-row ticking exists only on a shopping list's own page (3.3) |

### Feasibility

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 6 | "No Date" cannot work on Apple-only reminders | **Accepted, by making it work** | Checked: `AppleMove.due` is a required date (`api_v1.py:146-148`), but the Mac agent already clears a due date (`EventKitService.swift:404-406`). So the fix is brain-only and small: `due` becomes nullable on `apple/{id}/move`, and `BrainAPI.appleMove` takes `due: String?`. "Move All" then works over a mixed Overdue group |
| 7 | Delete on Completed rows fails | **Accepted** | Checked `quick.py:61-67`. The Delete swipe is gone from Completed; put the item back first (3.9) |
| 8 | Restore works for one of five statuses | **Accepted** | Checked `quick.py:137-141`. "Removed" holds deleted things only (`cancelled`, `deleted`); Restore shows on `cancelled` alone. Rejected, failed and undone items leave the page and stay in Settings → Activity (3.9, 3.15) |
| 9 | Completed, "5 today" and finished groups could not include the couple's own reminders | **Accepted** | Checked `external.py:100-107` (a bare id list) and `lists.py:211-215`. One brain change, costed M: `apple/{id}/done` records `{apple_id, title, list, at}`, which feeds `checked[]`, history and `done_today`. 3.9 says plainly that things ticked inside Apple's Reminders app never appear |
| 10 | Un-ticking a repeating to-do silently does nothing | **Accepted** | Checked `daily.py:387-391, 436`. A repeating row moves to its next date with "Next: Mon, Jan 4 · Undo" and never enters a finished group (3.1 step 4) |
| 11 | Strike-then-sink fights the reload model | **Accepted** | Checked `AppModel.swift:185-247`. 3.1 step 6 specifies the per-page overlay of ticked ids, reloads held while a finger is down or the window is open, and a timer that restarts on any touch on the list |
| 12 | Two search implementations implied | **Accepted** | One: `GET /api/v1/lists/all`, saved on the device and searched there. The `/lists/search` endpoint is dropped. `_all_open()` exists (`lists.py:126-128`) |
| 13 | Offline adds under-specified | **Accepted** | 3.7 "No signal": queued adds sit at the top with a `clock`, toast "Added", duplicates merge on sending; widget ticks need a connection (4.3) |
| 14 | The sparkle did not mean "from a message" | **Accepted** | Checked `lists.py:91-103`: `ours` is true for typed items; `from_label` is set only for other people's messages, mail, screenshots and calls. The sparkle now shows when `from_label != nil`. Because the row is shared, this is a proposal for Today and People too |
| 15 | "From Mail" had no place in the meta | **Accepted** | "who" is a glyph (`envelope` or `message`) and the label when there is no person (3.1) |
| 16 | Slint: strike-through, right-click menus, photos, drag-reorder are all new | **Accepted** | Checked: no strike-through, `ContextMenuArea` or pointer-move handling anywhere in `windows/ui`. Windows done look is a filled check and a dimmed title; ordering and hiding are "Move up / Move down / Hide from lists" in a "⋯" menu; photos are counted as new plumbing shared with People (4.2) |
| 17 | Swipes do not exist in grids | **Accepted** | Saved grids are gone (rows in a `List` on every client). The one grid left — iPad aisle cards at 8 or more items — says it has no swipes and names what replaces them (4.1) |
| 18 | "System disclosure chevron" conflicts with `Button` rows | **Accepted** | One shared `Chevron` view (3.1) |
| 19 | Data notes a–e | **Accepted** | (a) Completed-group rows are title-only (3.6). (b) "In Cart" filters `at` to today on the client (3.7). (c) List names are percent-encoded in links, and `?add=1` is added (4.3, section 8). (d) The phone strips links from quotes itself (3.8). (e) `who_ref` / `person_ref` are objects; mockups say "Sarah" |

### Fit and overflow

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 20 | The long-title mock-up did not fit its own column | **Accepted** | Redrawn in 3.11 with the meta on two lines |
| 21 | Dropping meta parts made rows disagree and lost the list name where it matters | **Accepted** | The meta wraps and never drops a part (3.1) |
| 22 | A 60-character title is three lines on small phones, and the short form loses the owner's wording | **Accepted** | Three lines in list rows before any short form; the sparkle is joined to the last word |
| 23 | A trailing aisle squeezes titles and the layout flips at 8 items mid-shop | **Accepted, with one variation** | The aisle moved **under** the title as the row's meta, so it takes no title width at any size. The layout is chosen once when the page opens, from open + in-cart items. The two layouts are kept on purpose: always using label rows would put a heading over every single item again (three groceries 252 pt instead of 168). The aisle called "Household" is left as the brain names it; it is not shown in search results, and renaming it needs a migration of saved aisle choices, so it is not in this batch unless it reads wrong in the mockup |
| 24 | Add-again chips made the list jump | **Accepted, by removing the chips** | "Bought Earlier" is a collapsed row at the foot of the list; nothing appears while you shop |
| 25 | Saved rows with a picture are taller than claimed and cramped on small phones | **Accepted** | Quote capped at 70 characters; the picture is left off when the text column would be under 200 pt (simpler than moving it, and the sheet has it); the 50-item estimate is restated as 5,000–6,000 pt |
| 26 | Tiles differ in height at larger text | **Accepted** | Both tiles in a grid row take the taller height; at most two faces |
| 27 | Number mismatches | **Accepted** | Three groceries are 168 pt everywhere. Kinds of row, counted honestly: three (the to-do row, of which a grocery and a finished row are states; the saved row; the fact row), not "one" |
| 28 | The bar does not fit a 320-pt screen | **Accepted as out of scope** | Noted in 3.13 for the shared bar spec |

### Regressions

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 29 | Search stopped finding events and things waiting for review | **Accepted** | Both are in the payload and appear under "Calendar" and "To Review" (3.3) |
| 30 | A hidden list could no longer be opened | **Accepted** | Tapping its name in Edit Lists opens it (3.4); on Windows the "2 hidden" expander still opens them |
| 31 | Re-adding yesterday's shop was capped at six | **Accepted** | "Bought Earlier" holds up to 30, as today |
| 32 | The duplicate notice no longer said what it matched and vanished on a timer | **Accepted** | "Milk is already on the list" · "Add Anyway", kept until the next keystroke or add (3.6) |
| 33 | Comma-splitting breaks real to-dos | **Accepted** | Commas split on shopping lists only; several duplicates from one line are named in one line |
| 34 | Smaller losses left implicit | **Accepted** | 3.15 lists each one. The Move sheet keeps the brain's choices and times, the after-6 PM rule and, on Today, its other rows (3.10). The sidebar's saved shortcuts stay on other tabs (4.1). Collection glyphs are unchanged except one; the colour change has a stated reason |

### Taste

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 35 | A row half behind the bar at rest | **Accepted** | See 1; 3.13 "At rest" |
| 36 | The saved second lines were the weakest text on the page | **Accepted** | Saved rows are one line; the `saved[].latest` field is dropped |
| 37 | The round + meant two things | **Accepted, by withdrawing the change** | + is Capture on every page. The People critique asks People to drop its silently seeded + for the same reason, so the button has one meaning on all three tabs. The add field is not pinned either: a second bar while scrolling is the opposite of what the collapsing bar is for |
| 38 | Finished and loved things were greyed out | **Accepted** | Titles are `.primary` in every finished group; the filled ring carries the state. Saved rows follow the one timing in 3.1; the contradiction is removed |
| 39 | Three saved layouts on three clients | **Accepted** | One: rows with a 56 pt picture, with the groups drawn the same way on iPhone, iPad and Windows |
| 40 | Smaller taste points | **Accepted** | The time sits at the trailing edge of each Move row. Emoji are removed only from Second Brain's own waiting list. "2 late" is on the tile only. The menu bar keeps "…" and the UI test excludes it. Glyph swaps are reverted except `sparkles` → `lightbulb.fill`, which has a reason |

### Accessibility

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 41 | Rings in a list's own colour fail contrast | **Accepted** | `Tone.stroke`: any colour used as a ring, bare glyph or text is clamped to 3 : 1 (4.5 : 1 for small text); raw colours only as fills (3.1), on Windows and widgets too |
| 42 | Rows that relocate on a timer are hostile to VoiceOver and Switch Control | **Accepted** | With either on, ticked rows stay until the page is left or the group is opened (3.1 step 7) |
| 43 | Two controls missed 44 pt; one was on a timer | **Accepted** | The finished-group row is 44 pt; the duplicate line has no timer |
| 44 | Nothing on Reduce Transparency or Increase Contrast | **Accepted** | Stated in 3.13 and handed to the shared bar spec; a CI shot is added |
| 45 | VoiceOver wording | **Accepted** | "You promised Sarah", "Waiting on Sarah", "From Sarah" by kind; "Double tap to tick" on shopping rows |

### Parity

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 46 | Windows under-costed at M–L | **Accepted** | Costed L. Drag-reorder is replaced by menu items; the offline queue is deferred on Windows with a Gaps row |
| 47 | Windows detail gaps | **Accepted** | An Apple-only reminder opens a two-button flyout; saved groups are drawn; the tray gains "Add to Groceries"; the List widget is marked not applicable (4.2) |
| 48 | The List widget had no fit rule for the list's name | **Accepted** | The name wraps to two lines with the count on the first; Lock Screen shows the name alone; colour clamped; the picker needs a connection (4.3) |
| 49 | iPad details | **Accepted** | A to-do always opens a sheet, never the inspector. Selection is the wash alone — the accent wash rather than the system's grey selection, so the Lists and People columns match. The `SplitTab` change is costed once with People |

### Clutter

| # | Finding | Verdict | What changed |
|---|---|---|---|
| 50 | The first screen was more complete, not calmer; the colour count left things out | **Accepted, except one suggestion** | Taken: one-line saved rows; "2 late" on the tile only; one solid icon-tile treatment; tile status in `.subheadline`; the claim is now "everything reachable from one screen". Not taken: Completed as the last row of the Saved card — it holds finished to-dos, so it would sit under the wrong heading, and the 16 pt it would save is no longer needed. The recount is below |

Recount of the home at rest (402 x 874, Light, demo data), like for like with the critique's table:

| | v2 today | v3 final |
|---|---|---|
| Things you can tap | 9 | 12 (three more destinations are on screen: Edit, and Saved and Completed, which were under the fade) |
| Text strings | 21 | 25 |
| Type sizes | 5 | 5 (34, 28, 20, 17, 15) |
| Text styles (size + weight + colour) | 8 | 8 |
| Hues in content | 6 | 4, plus red only when something is late |
| Container styles in content | 5 | 4 (tile, card, solid circle, solid square) |
| Whole rows above the bar | 4 tiles + 4 rows, "Saved" half-erased | 4 tiles + 6 rows, nothing under the bar |

The honest summary: the home shows more and uses fewer colours and shapes to do it; it is not emptier. The pages are where it gets calmer.

Kept untouched because the critique called them right: one card per list with label rows; the 24 pt ring in a 44 pt target; whole-row ticking on a shopping list's own page; the bar treatment; search over the couple's own reminders; per-list saved copies; one Waiting On and an honest Someday; Completed apart from Removed; red means late only; the whole-quote rule; routes, test identifiers and the right-swipe on "Do our taxes".

---

## 7. Mockup brief

For a designer drawing static mockups. Everything needed is in this section; nothing else has to be read. Six boards. Units are points on iPhone and iPad, pixels on Windows. Coordinates are x from the left edge, y from the top edge of the frame.

**Shared rules for every board**

- Font: SF Pro (Segoe UI Variable on Windows). iOS sizes / line heights: 34/41 bold (page title) · 28/34 bold (tile count) · 20/25 semibold (section header) · 17/22 regular (row title) · 15/20 regular or semibold (meta, labels, counts, tile names) · 13/18 (offline strip only) · 11 bold (sparkle glyph).
- Cards and tiles: flat fill, corner radius 24 (continuous), no border, no shadow, no gradient, no blur. Icon tiles: 30 x 30, radius 10, flat fill, white glyph.
- Glass is used **only** for: the bottom bar capsule, the round + button, and the round buttons in the title row (search, back, "…"). Draw glass as a translucent, lightly blurred layer with a thin bright edge; whatever is behind it stays visible.
- The page background runs to the bottom edge of the screen. **Nothing is drawn behind the bottom bar**: no fade, no gradient, no solid strip.
- No text anywhere ends in "…". If a string does not fit, wrap it.
- Demo data only. The one person is Sarah (a round photo; use a neutral avatar placeholder).

**Colours (role → suggested hex)**

| Role | Light | Dark |
|---|---|---|
| Page | #F2F2F7 | #000000 |
| Card, tile | #FFFFFF | #1C1C1E |
| Field fill (add field, search field) | #E3E3E9 | #1C1C1F |
| Primary text | #000000 | #FFFFFF |
| Secondary text | #8A8A8E | #98989F |
| Tertiary (chevrons, empty-state glyphs) | #C4C4C6 | #5A5A5E |
| Hairline | #C6C6C8 | #38383A |
| Accent blue (sparkle, links, saved tiles and rings, selected tab, Today tile) | #0088FF | #0091FF |
| Late — text | #D70015 | #FF6961 |
| Late — ring | #FF3B30 | #FF453A |
| Promise teal — text and ring | #008299 | #40C8E0 |
| Orange — fill (Waiting On circle, Groceries tile) | #FF9500 | #FF9F0A |
| Orange — ring or glyph on a card (Groceries rings, its plus) | #D97800 | #FF9F0A |
| Household blue — tile fill and rings | #007AFF | #0A84FF |
| Slate (Upcoming circle) | #333D52 | #6B7690 |
| Grey fill (Someday circle, Work tile and rings, Completed tile) | #8E8E93 | #8E8E93 |
| Done green (swipe only) | #34C759 | #30D158 |
| Loved pink (filled heart) | #FF2D55 | #FF375F |
| Selection wash (iPad) | #D9EDFF | #153A59 |
| Tab badge red | #FF3B30 | #FF453A |

**Parts used on several boards**

- **Bottom bar, expanded** (iPhone): glass capsule x 20, y 782, 250 x 56. Four icons in 58 x 44 cells, 2 pt apart, 6 pt inset: `calendar.day.timeline.left`, `person.2.fill`, `square.grid.2x2.fill`, `gearshape.fill`, 21 pt medium, primary. The third (Lists) is accent blue on a capsule of primary at 10 % opacity. A red badge "2" (white 11 pt bold, 18 pt capsule) on the gear's top-right. Round + button: glass circle 56 x 56 at x 326, y 782, `plus` 22 pt semibold, accent blue.
- **Bottom bar, collapsed**: one glass circle 56 x 56 at x 20, y 782 holding the Lists icon in accent blue; the + circle unchanged at x 326. Between them (x 76–326) there is nothing: the list shows.
- **To-do row**: inside a card that spans x 16–386. Ring: `circle`, 24 x 24, 2 pt stroke, at x 38, vertically centred on the title's first line. Title: x 80, 17/22, primary, wraps within x 80–370. Sparkle: `sparkle` 11 pt bold, accent blue, 4 pt after the last word of the title, on the same line. Meta: x 80, 2 pt under the title, 15/20, secondary; parts separated by " · "; a person is a 20 pt round photo, 4 pt gap, then the name. Row height 44 with a title only, 56 with a meta line. Nothing at the right edge.
- **Label row**: 36 pt high; text at x 32, 15/20 semibold, primary; an optional second part 6 pt to its right in 15/20 regular, secondary. A hairline (0.5 pt, x 32–370) on the top edge of every label row except the first in a card.
- **Finished-group row**: 44 pt high; "Completed" 15/20 semibold primary at x 32, the count 6 pt to its right in secondary; `chevron.down` (collapsed) or `chevron.up` (open), 13 pt semibold, tertiary, right edge x 370.
- **Separators between rows of the same group**: 0.5 pt hairline from x 80 to x 370.

### Board 1 — iPhone Lists (light)

Canvas 402 x 874. Page colour edge to edge.

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0, 0, 402 x 62 | "9:41", signal, wifi, battery | System |
| 2 | Title | 16, 62, — x 44 | "Lists" | 34 bold, primary |
| 3 | Search button | 342, 62, 44 x 44 | `magnifyingglass` 17 pt semibold | Glass circle, glyph primary |
| 4 | Tile "Today" | 16, 118, 180 x 80 | Circle 30 at (30, 132), accent-blue fill, white `sun.max.fill` 15 pt. Count "6", right edge x 182, centred on the circle. Name "Today" at (30, 166). Status "2 late", right edge x 182, same line as the name | Card fill, radius 24. Count 28 bold primary. Name 15 semibold **primary**. Status 15 semibold, late-red text |
| 5 | Tile "Upcoming" | 206, 118, 180 x 80 | Circle at (220, 132), slate fill, white `calendar`. Count "4", right edge x 372. Name "Upcoming" at (220, 166). No status | As 4 |
| 6 | Tile "Waiting On" | 16, 208, 180 x 80 | Circle at (30, 222), orange fill, white `hourglass`. Count "1". Name "Waiting On" at (30, 256). Status: Sarah's photo, 20 pt round, right edge x 182, same line | As 4 |
| 7 | Tile "Someday" | 206, 208, 180 x 80 | Circle at (220, 222), grey fill, white `tray.fill`. Count "3". Name "Someday" at (220, 256). No status | As 4 |
| 8 | Section header | 32, 312, — x 25 | "Your Lists" | 20 semibold, primary |
| 9 | Header action | right edge x 370, same baseline | "Edit" | 15 regular, accent blue |
| 10 | Lists card | 16, 345, 370 x 156 | Three rows of 52 | Card fill, radius 24 |
| 10a | Row | y 345–397 | Icon tile at (32, 356): orange fill, white `cart.fill`. "Groceries" at x 74. "3", right edge x 354. `chevron.right` 13 pt semibold, x 362–370 | Name 17 primary. Count 15 secondary. Chevron tertiary |
| 10b | Row | y 397–449 | Icon tile: Household blue, white `list.bullet`. "Household". "12" | Hairline on its top edge, x 74–370 |
| 10c | Row | y 449–501 | Icon tile: grey, white `list.bullet`. "Work". "1" | Hairline as 10b |
| 11 | Section header | 32, 525, — x 25 | "Saved" | 20 semibold, primary |
| 12 | Saved card | 16, 558, 370 x 104 | Two rows of 52 | Card |
| 12a | Row | y 558–610 | Icon tile: accent blue, white `person.text.rectangle.fill`. "Things to remember". "1". Chevron | As 10a |
| 12b | Row | y 610–662 | Icon tile: accent blue, white `mappin.and.ellipse`. "Places to try". "1". Chevron | Hairline on its top edge |
| 13 | Completed card | 16, 678, 370 x 52 | Icon tile: grey, white `checkmark`. "Completed". "5 today", right edge x 354. Chevron | Name 17 primary; "5 today" 15 secondary |
| 14 | Plain page | y 730–782 | Nothing | Page colour |
| 15 | Bottom bar, expanded | y 782–838 | As "Parts" | Glass; the page colour shows through |
| 16 | Home indicator | centred, y 861 | System | — |

Must NOT appear: a search field; any empty band between the status bar and the title; a second line under any row ("8 from messages", "1 from messages", "Loves fly fishing"); a "⏳ Waiting on" row; "2 late" on the Household row; a red Upcoming circle; teal or red saved tiles; gradients on icon tiles; a row called "Done"; any fade, gradient or solid strip behind or above the bar; grey tile names.

Before (against `11-lists.png`), the five most visible differences:
1. "Lists" sits at y 62 beside a round search button; the 100 pt empty band and the grey search field are gone, so the tiles start at y 118 instead of about y 222.
2. Tile names are black, the Today tile says "2 late" in red, the Waiting On tile shows Sarah's photo, Upcoming's circle is slate instead of red, and Someday reads 3 instead of 6.
3. "Your Lists" has three one-line rows (no "8 from messages", no "⏳ Waiting on") and an "Edit" button on its header.
4. "Saved", both its rows and a "Completed" row are fully visible; today "Saved" is half-erased by the fade.
5. There is clear page between the last card and the bar, and nothing behind the bar.

### Board 2 — iPhone Lists scrolled / secondary screen

Two frames, each 402 x 874, side by side. The Lists home does not scroll with the demo data, so this board shows the two screens one tap away from it.

**Frame 2A — Upcoming (light)**

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0–62 | "9:41" | System |
| 2 | Back button | 16, 62, 44 x 44 | `chevron.left` 17 pt semibold | Glass circle, glyph primary |
| 3 | Menu button | 342, 62, 44 x 44 | `ellipsis` 17 pt semibold | Glass circle, glyph primary |
| 4 | Page name | 16, 116, — x 41 | "Upcoming" | 34 bold, primary. Part of the page content, not the bar |
| 5 | Card | 16, 169, 370 x 308 | One card holding everything below | Card fill, radius 24 |
| 5a | Label row | y 169–205 | "Tomorrow" + "Dec 27" | Label row |
| 5b | To-do row | y 205–261 | Ring. "Pick up eggs" + sparkle. Meta: Sarah's photo + "Sarah" | Ring Household blue |
| 5c | Label row | y 261–297 | "Monday" + "Dec 28" | Hairline on top |
| 5d | To-do row | y 297–341 | Ring. "Mow the lawn". No sparkle, no meta | — |
| 5e | To-do row | y 341–385 | Ring. "Renew passport" | Separator on top, x 80–370 |
| 5f | Label row | y 385–421 | "Friday" + "Jan 1" | Hairline on top |
| 5g | To-do row | y 421–477 | Ring. "Do our taxes" + sparkle. Meta: Sarah's photo + "Sarah" | — |
| 6 | Plain page | y 477–782 | Nothing | — |
| 7 | Bottom bar, expanded | y 782–838 | As "Parts" | — |

Must NOT appear: the "By Day / By Person / By List" control; 20 pt bold date headers outside the card; a count beside a label ("Tomorrow 1"); the year ("2027"); "Household" under any title; a photo or a teal sparkle at the right edge of a row; more than one card.

Before (against `12-list-upcoming.png`):
1. One card instead of three, with slim labels inside it instead of bold headers above each.
2. The segmented control is gone; the first to-do starts at y 205 instead of about y 281.
3. "Household" is no longer printed under all four titles.
4. Sarah's photo and name sit under the title; the sparkle is small, blue and directly after the title — nothing at the right edge.
5. Labels read "Monday Dec 28" and "Friday Jan 1" with no counts and no year.

**Frame 2B — Search (light, keyboard up)**

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0–62 | "9:41" | — |
| 2 | Title | 16, 62 | "Lists" | 34 bold. No search button while the field is open |
| 3 | Search field | 16, 114, 296 x 44 | `magnifyingglass` 15 pt at x 28; typed text "pa" at x 52; `xmark.circle.fill` 17 pt, right edge x 302 | Capsule, field fill. Glyphs secondary, text 17 primary |
| 4 | Cancel | right edge x 386, centred on the field | "Cancel" | 17 regular, accent blue |
| 5 | Results card | 16, 170, 370 x 172 | — | Card |
| 5a | Label row | y 170–206 | 10 pt dot (Household blue) + "Household" | Label row |
| 5b | To-do row | y 206–262 | Ring (blue). "Renew passport". Meta "Monday" | — |
| 5c | Label row | y 262–298 | 10 pt dot (orange fill) + "Groceries" | Hairline on top |
| 5d | To-do row | y 298–342 | Ring (orange ring colour). "Paper towels". No meta | 44 pt |
| 6 | Keyboard | 0, 538, 402 x 336 | System keyboard, light | — |

Must NOT appear: the bottom bar or + (hidden while the keyboard is up); a "Results 2" header; an aisle name on "Paper towels"; a second sentence; tiles behind the results.

Before: today's search is the grey field on `11-lists.png`; typing "pa" there would not find "Paper towels" at all, and results are a flat list under a "Results" header.

### Board 3 — iPhone list page

Two frames, 402 x 874 each. Household: the four to-dos from the screenshot plus illustrative ones, twelve in all.

**Frame 3A — Household at rest (light)**

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0–62 | "9:41" | — |
| 2 | Back button | 16, 62, 44 x 44 | `chevron.left` | Glass circle |
| 3 | Menu button | 342, 62, 44 x 44 | `ellipsis` | Glass circle |
| 4 | Page name | 16, 116, — x 41 | "Household" | 34 bold |
| 5 | Add field | 16, 169, 370 x 44 | `plus` 17 pt semibold at x 32, Household blue. Placeholder "Add to Household" at x 58 | Capsule, field fill. Placeholder 17 secondary |
| 6 | Card | 16, 225, 370 x (runs off the bottom) | — | Card |
| 6a | Label row, 44 pt | y 225–269 | "Overdue". Trailing capsule button "Move All", right edge x 370, 30 pt high | "Overdue" 15 semibold, late-red text. Button: field fill, 15 semibold primary |
| 6b | To-do row | y 269–325 | Ring. "Return library books". Meta "Thu, Dec 24" | Ring late-red; meta in late-red text |
| 6c | To-do row | y 325–381 | Ring. "Return the package" + sparkle. Meta "Yesterday" | As 6b |
| 6d | Label row | y 381–417 | "Today" | Hairline on top |
| 6e | To-do row | y 417–473 | Ring. "Call the plumber" + sparkle. Meta "3:00 PM · " + Sarah's photo + "Sarah" | Ring Household blue |
| 6f | Label row | y 473–509 | "Tomorrow" + "Dec 27" | — |
| 6g | To-do row | y 509–565 | Ring. "Pick up eggs" + sparkle. Meta: photo + "Sarah" | Blue ring |
| 6h | To-do row | y 565–621 | Ring. "Send Sarah the photos" + sparkle. Meta "You promised · " + photo + "Sarah" | **Teal** ring; "You promised" in teal text; rest secondary |
| 6i | Label row | y 621–657 | "Monday" + "Dec 28" | — |
| 6j | To-do row | y 657–701 | Ring. "Mow the lawn" | Blue ring |
| 6k | To-do row | y 701–745 | Ring. "Renew passport" | — |
| 6l | Label row | y 745–781 | "Friday" + "Jan 1" | — |
| 6m | To-do row | y 781–837 | Ring. "Do our taxes" + sparkle. Meta: photo + "Sarah" | **Lies under the bar**: visible through the glass capsule and the + and plainly in the gap x 270–326 |
| 6n | Label row | y 837–873 | "No Date" | At the very bottom edge; the list continues |
| 7 | Bottom bar, expanded | y 782–838 | As "Parts" | Glass over row 6m, no fade |

Must NOT appear: a white add pill; "Add an item…"; a segmented control; "Household" in any meta line; a trailing photo; a count beside a label; any fade above the bar; a card edge ending just above the bar (the card runs on past the bottom of the screen).

Before (against `12-list-upcoming.png` and `13b-groceries.png`, the closest current pages):
1. The add field is a grey capsule reading "Add to Household", not a white pill reading "Add an item…".
2. One continuous card with day labels inside it.
3. "Overdue" is a red label with a "Move All" button; late dates are red text.
4. A promise has a teal ring and the words "You promised".
5. The list runs under the bar with nothing hiding it.

**Frame 3B — Household scrolled, bar collapsed (Dark)**

The same list scrolled up by 256 pt, drawn in Dark. Page #000000, card #1C1C1E.

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0–62 | "9:41" | White |
| 2 | Back button | 16, 62, 44 x 44 | `chevron.left` | Glass circle |
| 3 | Inline name | centred at x 201, y 62–106 | "Household" | 17 semibold, white (the page name row has scrolled away) |
| 4 | Menu button | 342, 62, 44 x 44 | `ellipsis` | Glass circle |
| 5 | Card | 16, from above the top, to y 871 | — | #1C1C1E |
| 5a | To-do row | y 69–125 | "Return the package" + sparkle / "Yesterday" | Passing under the top buttons; soften with the system's top-edge blur |
| 5b | Label row | y 125–161 | "Today" | — |
| 5c | To-do row | y 161–217 | "Call the plumber" + sparkle / "3:00 PM · (photo) Sarah" | — |
| 5d | Label row | y 217–253 | "Tomorrow" + "Dec 27" | — |
| 5e | To-do row | y 253–309 | "Pick up eggs" + sparkle / "(photo) Sarah" | — |
| 5f | To-do row | y 309–365 | "Send Sarah the photos" + sparkle / "You promised · (photo) Sarah" | Teal ring, teal words |
| 5g | Label row | y 365–401 | "Monday" + "Dec 28" | — |
| 5h | To-do row | y 401–445 | "Mow the lawn" | — |
| 5i | To-do row | y 445–489 | "Renew passport" | — |
| 5j | Label row | y 489–525 | "Friday" + "Jan 1" | — |
| 5k | To-do row | y 525–581 | "Do our taxes" + sparkle / "(photo) Sarah" | — |
| 5l | Label row | y 581–617 | "No Date" | — |
| 5m | To-do row | y 617–661 | "Paint the fence" | — |
| 5n | To-do row | y 661–705 | "Clean the gutters" | — |
| 5o | To-do row | y 705–761 | "Book Emma's checkup with Dr. Lee" + sparkle / "(photo) Sarah" | — |
| 5p | To-do row, two-line title, 66 pt | y 761–827 | "Ask Dr. Lee's office to send" / "Emma's records to the new school" + sparkle | Whole title on two lines. **In the bar's band**: readable in the gap x 76–326 |
| 5q | Finished-group row | y 827–871 | "Completed" + "2", `chevron.down` | — |
| 6 | Bottom bar, collapsed | y 782–838 | Lists circle at x 20; + circle at x 326 | Dark glass; row 5p shows between and through them |

Must NOT appear: the four-icon bar; any dark strip, fade or gradient behind the two circles; a truncated title; strike-through on anything; grey titles.

Before: there is no current screenshot of a scrolled list; compare with the bar on `25-lists-dark.png`, where "Saved" is faded out above a solid black band.

### Board 4 — iPhone groceries / shopping

Two frames, 402 x 874 each.

**Frame 4A — Groceries at rest (light), the three demo items**

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0–62 | "9:41" | — |
| 2 | Back button | 16, 62, 44 x 44 | `chevron.left` | Glass circle |
| 3 | Menu button | 342, 62, 44 x 44 | `ellipsis` | Glass circle |
| 4 | Page name | 16, 116, — x 41 | "Groceries" | 34 bold |
| 5 | Add field | 16, 169, 370 x 44 | `plus` 17 pt semibold at x 32, orange ring colour. Placeholder "Add to Groceries" | Capsule, field fill; placeholder secondary |
| 6 | Card | 16, 225, 370 x 168 | Three rows of 56 | Card |
| 6a | Row | y 225–281 | Ring. "Bananas". Meta "Produce" | Ring in orange ring colour (#D97800); title 17 primary; meta 15 secondary |
| 6b | Row | y 281–337 | Ring. "Coffee beans". Meta "Pantry" | Separator on top, x 80–370 |
| 6c | Row | y 337–393 | Ring. "Paper towels". Meta "Household" | Separator on top |
| 7 | Plain page | y 393–782 | Nothing | — |
| 8 | Bottom bar, expanded | y 782–838 | As "Parts" | — |

Must NOT appear: a white "Add an item…" pill; an orange filled circle with a plus; bold "Produce 1 / Pantry 1 / Household 1" headers; one pill per item; aisle names at the right edge; sparkles (these three were not from messages); chips under the add field.

Before (against `13b-groceries.png`):
1. One card with three rows instead of three headers and three separate pills: 168 pt instead of 284.
2. The aisle is a small grey line under each item, not a bold heading with a count.
3. The add field is a grey capsule reading "Add to Groceries".
4. Rings are a darker orange that can be seen on white.
5. The lower half of the screen is plain page; nothing is faded above the bar.

**Frame 4B — Groceries mid-shop, scrolled, bar collapsed (light)**

A longer list (items beyond the demo's are illustrative), scrolled up by 112 pt.

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0–62 | "9:41" | — |
| 2 | Back button | 16, 62, 44 x 44 | `chevron.left` | Glass circle |
| 3 | Inline name | centred, y 62–106 | "Groceries" | 17 semibold |
| 4 | Menu button | 342, 62, 44 x 44 | `ellipsis` | Glass circle |
| 5 | Card | 16, 113, 370 x 720 | — | Card |
| 5a | Label row | y 113–149 | "Produce" | — |
| 5b | Row, 48 pt | y 149–197 | Ring. "Bananas" | Orange ring colour |
| 5c | Row, 56 pt | y 197–253 | Ring. "Avocados". Meta: Sarah's photo + "Sarah" | — |
| 5d | Row, 48 pt | y 253–301 | **Filled** ring (`checkmark.circle.fill`). "Spinach" with a strike-through | Title still primary; this is the just-ticked state |
| 5e | Label row | y 301–337 | "Dairy & eggs" | Hairline on top |
| 5f | Row | y 337–385 | Ring. "Eggs" | — |
| 5g | Label row | y 385–421 | "Pantry" | — |
| 5h | Row | y 421–469 | Ring. "Coffee beans" | — |
| 5i | Row | y 469–517 | Ring. "Olive oil" | — |
| 5j | Label row | y 517–553 | "Household" | — |
| 5k | Row | y 553–601 | Ring. "Paper towels" | — |
| 5l | Finished-group row, open | y 601–645 | "In Cart" + "3", `chevron.up` | Hairline on top |
| 5m | Row | y 645–693 | Filled ring. "Milk" | Title primary, **no** strike-through |
| 5n | Row | y 693–741 | Filled ring. "Bread" | — |
| 5o | Row | y 741–789 | Filled ring. "Yogurt" | Its lower edge is in the bar's band |
| 5p | Finished-group row, collapsed | y 789–833 | "Bought Earlier" + "12", `chevron.down` | In the bar's band; readable between the two circles |
| 6 | Bottom bar, collapsed | y 782–838 | Lists circle at x 20; + at x 326 | Glass; rows 5o and 5p show between and through them |

Must NOT appear: chips ("+ Milk"); a "Clear" button; aisle names in meta lines (this is the labelled layout); counts beside aisle labels; grey or struck titles under "In Cart"; a fade behind the bar.

Before (against `13b-groceries.png`): today a ticked grocery vanishes into a "checked" disclosure and every aisle is a separate header and pill; here ticked things stay visible under "In Cart" and the whole list is one card.

### Board 5 — iPad Lists

Canvas 1210 x 834 (landscape), Light. Three columns: app sidebar x 0–280, Lists column x 280–630, detail x 630–1210. Shown with Household selected.

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Status bar | 0, 0, 1210 x 24 | "9:41 AM  Sat Dec 26", wifi, battery | System |
| 2 | App sidebar | 0–280 | As it is today (`65-ipad-lists.png`): "Second Brain"; rows Today, People, **Lists** (selected, accent capsule), Review "2", Settings; group "PEOPLE" with Sarah; at the bottom "Ask your brain ⌘K" and the accent "+ Capture" button. **No "SAVED LISTS" group.** One sidebar toggle, at the sidebar's top right | System sidebar |
| 3 | Column title | 296, 32, — x 44 | "Lists" | 34 bold |
| 4 | Search button | 570, 32, 44 x 44 | `magnifyingglass` | Glass circle |
| 5 | Tile "Today" | 296, 88, 154 x 80 | Blue circle `sun.max.fill`; "6"; "Today"; "2 late" | As Board 1, narrower |
| 6 | Tile "Upcoming" | 460, 88, 154 x 80 | Slate circle `calendar`; "4"; "Upcoming" | — |
| 7 | Tile "Waiting On" | 296, 178, 154 x 80 | Orange circle `hourglass`; "1"; "Waiting On"; Sarah's photo | — |
| 8 | Tile "Someday" | 460, 178, 154 x 80 | Grey circle `tray.fill`; "3"; "Someday" | — |
| 9 | Header | 312, 282 | "Your Lists"; "Edit" right edge x 598 | 20 semibold; "Edit" 15 accent |
| 10 | Lists card | 296, 315, 318 x 156 | Groceries 3 · **Household 12 (selected)** · Work 1; icon tiles and chevrons as Board 1 | **White** card. The Household row (y 367–419) is filled edge to edge with the selection wash |
| 11 | Header | 312, 495 | "Saved" | — |
| 12 | Saved card | 296, 528, 318 x 104 | "Things to remember" 1 · "Places to try" 1 | White card, blue icon tiles |
| 13 | Completed card | 296, 648, 318 x 52 | Grey `checkmark` tile, "Completed", "5 today" | — |
| 14 | Column divider | x 630 | 0.5 pt hairline | — |
| 15 | Menu button | 1150, 32, 44 x 44 | `ellipsis` | Glass circle. **No back chevron** anywhere in the detail |
| 16 | Page name | 646, 88, — x 41 | "Household" | 34 bold |
| 17 | Add field | 646, 141, 548 x 44 | `plus` (Household blue) + "Add to Household" | Capsule, field fill |
| 18 | Card | 646, 197, 548 x (to the bottom edge) | The rows of Frame 3A, same heights, text column x 710–1178: Overdue + "Move All" 197–241 · Return library books 241–297 · Return the package 297–353 · Today 353–389 · Call the plumber 389–445 · Tomorrow Dec 27 445–481 · Pick up eggs 481–537 · Send Sarah the photos 537–593 · Monday Dec 28 593–629 · Mow the lawn 629–673 · Renew passport 673–717 · Friday Jan 1 717–753 · Do our taxes 753–809 · No Date from 809 | White card on page grey. Same rings, colours and metas as Frame 3A |

Must NOT appear: "Pick a list"; a back chevron in the detail; a second sidebar toggle in the Lists column; the "SAVED LISTS" group or "Things to reme…"; grey cards or grey headers in the Lists column; a bottom tab bar; an inspector panel; a blue bar at the edge of the selected row.

Before (against `65-ipad-lists.png` and `66-ipad-list.png`):
1. A list is open on arrival; the empty "Pick a list" pane is gone.
2. The open list is highlighted in the column; today nothing shows which one is open.
3. The column's cards are white with black headers, matching the tiles, not grey on grey.
4. The sidebar no longer has "SAVED LISTS" with "Things to reme…" cut off, and there is one sidebar toggle.
5. The detail is one card of to-dos with a grey add field and no back chevron, instead of 540 pt wide pills.

Optional second frame, same canvas: Groceries selected with the longer list of Frame 4B, drawn as two columns of aisle cards (each 266 wide, 16 apart, at x 646 and x 928): left column Produce, Dairy & eggs; right column Pantry, Household, then "In Cart 3" (open) and "Bought Earlier 12".

### Board 6 — Windows Lists

Canvas 1280 x 800 px, Light, Windows 11 look (Mica page, Segoe UI Variable, Segoe Fluent Icons). Three columns: app navigation x 0–228 (unchanged, Lists selected), lists column x 228–508, pane x 508–1280. Sentence case throughout.

Suggested colours: page #F3F3F3 / #202020; card #FFFFFF / #2D2D2D; text #1B1B1B / #FFFFFF; secondary #5F5F5F / #C5C5C5; accent #005FB8 / #60CDFF; selected-row tint: accent at 10 %; late red #C42B1C / #FF99A4; hairline #E5E5E5 / #3A3A3A.

| # | Element | x, y, w x h | Content | Style |
|---|---|---|---|---|
| 1 | Title bar | 0, 0, 1280 x 32 | "Second Brain", window buttons | System |
| 2 | App navigation | 0–228 | Existing items; "Lists" selected (tint + 3 px accent bar) | Unchanged |
| 3 | Column title | 244, 48 | "Lists" | 28 semibold |
| 4 | Search box | 244, 96, 248 x 32 | Placeholder "Search" | Standard text box, 4 px radius |
| 5 | Smart rows, 36 px each | y 140–284 | Glyph 16 px at x 252, label at x 280, count right-aligned at x 484: "Today" **"2 late"** 6 · "Upcoming" 4 · "Waiting on" 1 · "Someday" 3 | Label Body 14. "2 late" Caption 12, late red, 8 px left of the count. A different glyph per row (sun, calendar, hourglass, tray). No "SMART" header |
| 6 | Header | 244, 300 | "Your lists" | Body Strong 14/20, sentence case |
| 7 | List rows, 36 px | y 324–432 | "Groceries" 3 (**selected**: tinted background, 3 px accent bar at x 244) · "Household" 12 · "Work" 1 | Glyphs: cart, list, list, each in the list's colour |
| 8 | Header | 244, 448 | "Saved" | — |
| 9 | Saved rows | y 472–544 | "Things to remember" 1 · "Places to try" 1 | Different glyphs (person card, pin) |
| 10 | Completed row | y 560–596 | Check glyph, "Completed", "5 today" right-aligned | "5 today" Caption 12 secondary |
| 11 | Pane title | 532, 48 | "Groceries" | 28 semibold, darker orange (#B45F00) |
| 12 | Menu button | 1224, 48, 32 x 32 | "⋯" | Subtle button |
| 13 | Add field | 532, 100, 724 x 36 | "+" then placeholder "Add to Groceries" | Text box |
| 14 | Card | 532, 152, 720 x 144 | Three rows of 48 px | Card, 8 px radius |
| 14a | Row | y 152–200 | Round check 20 px at x 548 (orange outline). "Bananas" at x 580, Body 14. Caption "Produce" under it | Caption 12 secondary |
| 14b | Row | y 200–248 | Round check. "Coffee beans". "Pantry" | — |
| 14c | Row | y 248–296 | Round check. "Paper towels". "Household" | — |
| 15 | Rest of the pane | y 296–800 | Empty page | — |

Must NOT appear: uppercase headers ("SMART", "YOUR LISTS", "SAVED"); square checkboxes; the subtitle "3 things · 8 from messages"; a visible "Hide from Lists" button; one tinted glyph repeated on every row; any text ending in "…"; three separate aisle cards for three items; "Checked · 0 / last 2 days".

Before (the current Windows Lists page; there is no CI screenshot of it, so this is from `windows/ui/app.slint`):
1. Sentence-case headers and no "SMART" header.
2. A search box at the top of the column, which does not exist today.
3. Round checks instead of square boxes; the aisle as a caption under each item.
4. "2 late" in red beside Today; a different glyph for every row.
5. A "⋯" menu in place of the "Hide from Lists" button and the "3 things · 8 from messages" subtitle.

---

## 8. Build notes

### 8.1 New or changed API

Everything is optional and additive; against an older brain each client leaves that part out.

| For | Field or endpoint | Brain cost |
|---|---|---|
| "2 late" on the Today tile | `smart[].overdue` (count) in `GET /api/v1/lists` | Tiny (entries already carry `late`) |
| Faces on the Waiting On tile | `smart[].people` — up to two `{key, label, photo}` | Tiny |
| Someday without the groceries | In `smart()`, skip **undated** entries on shopping lists; dated ones stay in Today and Upcoming | One condition |
| One Waiting On | `mine[].system: true` on Second Brain's own waiting list; clients treat it as hidden until shown | Tiny |
| "Shopping List" switch | `PUT /api/v1/lists/mine/{name}` also accepts `{"shopping": true \| false \| null}` (today it takes only `hidden`); stored beside `lists_hidden`. `is_shopping()` matches whole words, not substrings (`lists.py:52-53,75-76`), and the stored choice wins | Small |
| Fixed order | `PUT /api/v1/lists/order {"names": [...]}`; drop `-count` from the sort (`lists.py:172`) | Small |
| "5 today" | `done_today` in `GET /api/v1/lists` | One count |
| Titles that shorten | `short_title` / `tiny_title` on list entries (the fields exist and arrive `null`) | Small |
| Sarah's photo on saved things; "For Sarah" | `who_ref`, `person_ref` — `{key, label, photo}` — on saved cards | Small |
| Whole quotes | `quote_short`: opening sentence(s), links stripped, 70 characters at most, absent when the first sentence is longer. Older brain: the client strips links and shows `quote` only when 70 characters or fewer remain | Small |
| No ring or heart on facts | `saved[].tracks_status` (false for `about_person`); older brain: the client knows that one key | Tiny |
| "Ideas" | Collection label in config | Config |
| Search, on the device | `GET /api/v1/lists/all` → every open entry (`_all_open()`), every saved card, Second Brain's events and things waiting for review. Saved by each client and filtered locally. Replaces the three calls the home makes today for search | Small to medium |
| Your own reminders in "In Cart", "Completed" and "5 today" | `POST /api/v1/apple/{id}/done` records `{apple_id, title, list, at}` (today a bare id, `external.py:100-107`); those rows are returned in `checked[]` (with `apple_id`), in the history tab and in `done_today` | **Medium** |
| "No Date" on your own reminders | `AppleMove.due` becomes nullable (`api_v1.py:146-148, 1060-1074`). The Mac agent already clears a date (`EventKitService.swift:404-406`) | Small |
| A repeating to-do's next date | `repeats: true` and `due` in the answer to a tick | **Exists** (`daily.py:436`) |
| Move and un-tick on your own reminders; un-tick, delete, restore on Second Brain's | `appleMove`, `appleDone(done: false)`, `setDone(_, false)`, `delete`, `restore` | **Exist** |
| Promise and waiting rings, "You promised", sparkle, "Show Message" | `entry.category`, `entry.person`, `entry.from_label`, `entry.origin_event_id` | **Returned today** |
| Picture, site and page title on saved rows | `image`, `site`, `link_title` | **Returned today** |
| Completed against Removed | `Item.status` from `GET /api/v1/items?tab=history` | **Returned today** |
| Offline list pages and the queue | Client only | None |
| Links to one list | Client only: `secondbrain:///lists/smart/today`, `/lists/mine/<name, percent-encoded>` with optional `?add=1`, `/lists/saved/places`; `/items` keeps opening the home | None |

Dropped from the earlier draft: `GET /api/v1/lists/search` and `saved[].latest`.

### 8.2 Files to change

| Client | Files | Size |
|---|---|---|
| Brain | `brain/app/lists.py` (shopping match and override, `smart()` rule, overdue and people on smart lists, `system`, order, `done_today`, `checked[]` with Apple rows, saved card fields, the all-open payload) · `brain/app/api_v1.py` (`AppleMove`, `lists_hide` body, `/lists/order`, `/lists/all`, `apple_done`) · `brain/app/external.py` (`mark_done` keeps title, list and time) · `brain/app/short.py` (short forms on list entries) | **M** |
| SecondBrainKit | `Models.swift` (optional fields on `ListsHome`, `ListLine`, `ListDetail.checked`, `SavedCard`; a `ListsAll` model) · `BrainAPI.swift` (`listsAll()`, `setListOrder(_:)`, `setListShopping(_:_:)`, `appleMove(_:due: String?, …)`) · `TitleForms.swift` (title forms for list entries) | **S** |
| iPhone | `Screens/ListsView.swift` (home, search, Edit Lists; `.searchable` removed) · `Screens/ListPages.swift` (smart, list, shopping and saved pages; the per-page tick record) · `Design/Rows.swift` (`BrainRow`, with the People work) · `Design/Components.swift` (`Tone.stroke`, `Chevron`, `FitTitle`, label row, finished group, the offline store) · `Design/ItemActions.swift` (Apple-only and shopping variants of the shared swipes) · new `Design/MoveSheet.swift` (lifted from `Screens/TimelineView.swift:1066-1090`) · `App/SecondBrainApp.swift` (bar per the shared spec, link routes) · `App/AppModel.swift` (held reloads, the offline queue) | **L** |
| iPad | `App/IPadShell.swift` (`SplitTab` root without a back chevron — shared with People; the sidebar group rule; `BrainCommands`) plus the same screen files (selection, default list, 640 pt column, aisle cards) | **M** |
| Widgets | `ios/SecondBrainWidgets/TodayWidget.swift` (link target, copy ladders, `FitLine`'s last step) · new `ListWidget.swift` · `QuickWidgets.swift` (Add to List control) · `SecondBrainWidgets.swift` (bundle) · `FitLine` moves to `ios/SecondBrain/Shared/` | **S** (links, copy) + **M** (List widget) + **S** (control) |
| Windows | `windows/ui/app.slint` (`ItemLine` at :298, the lists column, the list, saved and new Completed pages) · `windows/ui/parts.slint`, `theme.slint` (round check, clamped colours) · `windows/src/present.rs` (`list_nav` at :778, grouping, on-device search) · `windows/src/models.rs`, `api.rs`, `store.rs` (new fields, the all-open copy) · `windows/src/app.rs` (callbacks, tray "Add to Groceries") | **L** |
| Demo data | `ios/ci/devhost.py`: at least 8 groceries with two ticked, an overdue pair, a promise, an Apple-only reminder, a 61-character title, and per collection more than one saved thing including one with a picture, one done and one loved — otherwise CI never shows density, wrapping or the groups | **S** |
| Docs | `docs/PARITY.md`: rows 29–31 rewritten; new rows for search, Completed, the List widget and control; Gaps: remove the shopping-list half of line 53, add "Windows: ticks and adds made offline are not queued" and "Windows: no List widget (tray 'Add to Groceries' instead)" | **S** |

### 8.3 Tests and screenshot identifiers

| Kind | What |
|---|---|
| Identifiers kept | `tab-Lists`, `lists-tiles`, `tile-<key>`, `mylist-<name>`, `saved-<key>`, `line-done`, `list-add-field`, `saved-status-done`, `saved-status-loved`; the right-swipe on "Do our taxes" |
| Identifier removed | `saved-status-want` |
| Identifiers new | `lists-search`, `lists-edit`, `list-menu`, `move-all`, `finished-group` |
| Shots re-baselined (`ios/SecondBrainUITests/ScreenshotTests.swift:174-200, 267-269, 308-321`) | `11-lists`, `12-list-upcoming`, `12b-list-swipe`, `13b-groceries`, `13-saved-cards`, `25-lists-dark`, `65-ipad-lists`, `66-ipad-list` (which now needs no tap: Groceries is open on arrival) |
| Shots new | Search with hits and with none; Edit Lists; Today list with Overdue; Household scrolled under the bar, expanded and collapsed, Light, Dark and Reduce Transparency; Groceries mid-shop with 8 or more items; a saved page with a picture, "Loved" and "Done"; the saved sheet; Completed; the Move sheet opened from Lists; the home and one list at AX5; iPad Groceries in two columns |
| Brain (`brain/tests/test_v2.py`, `test_quick.py`, `test_short_titles.py`) | Whole-word shopping match ("Marketing" is not one) and the override; Someday keeps a dated grocery out and Today keeps it in; list order; `apple/{id}/move` with no date; a ticked Apple reminder appears in `checked[]`, history and `done_today`; `/lists/all`; `quote_short` |
| Kit (`DecodingTests.swift`; fixtures via `WRITE_FIXTURES=1`) | One decoding test per new field; `lists_v2.json`, `list_detail.json`, `saved_cards.json` regenerated; new `lists_all.json` |
| Windows | `present.rs` `lists_v2_helpers` (headers, order, sub-texts); `models.rs` `decodes_lists_v2` |
| UI rule | No static text in the content of Lists screens ends in "…" (menu bar excluded) |

### 8.4 Order and risk

Order that keeps every step shippable: (1) the shared row, tokens and bar change, with People and Today, and label-row cards on the existing pages; (2) the home, search and Edit Lists; (3) the shopping layout, per-list saved copies and Apple ticks recorded; (4) saved rows, the sheet, Completed; (5) the offline queue on iPhone and iPad; (6) the List widget and the control. iPad, Windows and widgets move with each step, except the Windows queue.

Riskiest parts: the row merge touches People and message detail; label rows, 48 pt rows and swipe actions inside one `List` section need a CI pass in Light, Dark and AX5; the tick record against the live stream with two phones (rule: the brain's answer wins, and a tick on something already done is a no-op); the page name as a content row with the inline name appearing on scroll; turning off the system's bottom scroll-edge effect (the API name has to be confirmed in the CI build; if it cannot be turned off, the bar spec decides the fallback).

---

## 9. Decisions for the owner

Four choices that change what gets built. Each can be answered from the mockups.

| # | Decision | Recommendation | The alternative |
|---|---|---|---|
| 1 | **Search: a round button beside the title, on both People and Lists** — or a search field always showing, on both | **The button.** Today, People and Lists then share one header, 56 pt comes back, and the whole Lists home sits above the bar. Search is one tap further | A field on both tabs. On Lists the Completed row would then touch the bar on your phone |
| 2 | **Shopping lists: tap anywhere on a row to tick, and ticked things drop into "In Cart"** | **Yes.** A whole row is a far easier target in a shop than a ring, the list shrinks as you go, and a mis-tap is one tap to undo. Any list can be switched in or out of this with "Shopping List" | Ring-only ticking as on other lists: one rule everywhere, slower in the aisle |
| 3 | **Saved things as compact rows, with the big picture in the sheet** | **Yes.** A place saved from a text goes from 267 pt to 98 pt and nothing is a placeholder. This is the change most likely to feel like "less" than v2's cards | Keep a wide picture (about 150 pt) on rows whose link has a real one, plain rows for the rest — on iPhone, iPad and Windows alike |
| 4 | **How much ships in this batch**: the Groceries widget, the "Add to Groceries" control, and ticking with no signal | **Widget and control: yes** — they close the widget gap recorded in `docs/PARITY.md` and are separable. **Ticking with no signal: yes on iPhone and iPad, as the last step; Windows later.** Opening a list with no signal ships either way | Ship only the fixed widget links now, keep the gap line, and add the widget and the queue in a later batch |

Smaller defaults chosen in the spec, easy to flip at mockup review: grouping lives in the "…" menu instead of a visible bar and is remembered; the round + stays Capture on every page; the "⏳ Waiting on" Reminders list starts hidden; "8 from messages" is removed; every saved collection has a blue tile; "Bought Earlier" replaces "Add Again"; the swipe reads "Later" (as on Today and People) and opens "Move".
