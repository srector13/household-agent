# Audit — the current People section (v2)

Scope: People tab, person page, and the sheets reached from them (Add Someone, Rename or Merge, Remove, Ask about a person, About edit, Add a Date), plus the message page a timeline row opens. Read-only audit; nothing was changed in the repo.

Sources: the Swift, Slint, Rust and Python named in each finding, and the CI screenshots in `the CI screenshot artifact (secondbrain-screenshots-84)` (demo data). iPhone screenshots are 1206 × 2622 px = 402 × 874 pt at 3x; every "pt" figure marked *(measured)* was taken from those pixels. Colours marked *(sampled)* were read from the PNGs.

Paths are relative to `/home/user/household-agent`.

---

## 1. Inventory

### 1a. iPhone — People tab (`ios/SecondBrain/Screens/PeopleView.swift`, shot `08-people.png`)

Data: one call, `GET /api/v1/people` → `PeopleList { people, attention, sections }` (`BrainAPI.peopleHome()`), kept offline as `people.v2`.

| # | Element (top to bottom) | Driven by | Tap / swipe / hold |
|---|---|---|---|
| 1 | Toolbar: one glass circle, `person.badge.plus`, top right. Rest of the bar is empty. | static | Opens the system Contacts picker, then the **Add Someone** sheet |
| 2 | Large title "People" | static | — |
| 3 | Search field "Search people" | local filter over `label + contact_name + relationship` (line 85) | Typing filters; hides Needs Attention |
| 4 | Section header "Needs Attention" + grey count "1" | `attention.count` | — |
| 5 | Attention row: 38 pt avatar with an 18 pt coloured badge (gift / hourglass / bubble / phone), bold title "Sarah’s birthday in 9 days", grey subtitle "Jan 4", capsule button "Gifts" | `PeopleAttention.title / subtitle / action / kind / photo` (strings are composed by the brain, `social.py` 229–278) | Row → person page. Button: `Reply` opens Messages (`sms:`), `Call` dials (`tel:`), `Gifts` and `Nudge` just open the person page (same as the row). Swipe left: Snooze (3 days), Dismiss / "Not This Time". Hold: Snooze ▸ Tomorrow / In 3 Days / Next Week, Dismiss |
| 6 | Header "Family" | `sections[]` title where `person.section == "family"` | — |
| 7 | Family as faces: 64 pt avatar, blue count badge "11" top right, name "Sarah", "21 min ago" | `Person.photo, label, promises+waiting+todos, last_talked` | Face → person page |
| 8 | Header "Group chats" (also Friends, School & kids, Providers, Others when present) | `sections[]` | — |
| 9 | Person row: 34 pt avatar (group symbol or initials), name, grey one-line caption "talked 41 min ago", grey count "1", chevron | `PersonCaption.line` = relationship · next date within 30 days, else "talked …", else "mentioned in messages" | Row → person page. No swipe, no hold menu |
| 10 | Header "Also Mentioned" | people with `mentioned == true` | — |
| 11 | Same row: "Nick", caption "brother-in-law (Sarah's brother) · men…" | as 9 | as 9 |
| 12 | Bottom bar (4 tabs in a glass capsule, People selected) + round "+" | app shell | "+" opens Capture, not Add Someone |

States: empty roster → a `ContentUnavailableView` row "No One Yet / Tap + to add someone from Contacts."; first load → a centred spinner; load failure with no saved copy → "Couldn't load" + the raw error text + "Try Again"; offline with a saved copy → a grey "Offline · showing …  Retry" strip. Search with no match → nothing at all (blank list).

### 1b. iPhone — person page (`PersonPage.swift`, shots `09-person`, `10-person-scrolled`, `10b-person-timeline`)

Data: `GET /api/v1/people/{key}` → `PersonDetail`. No offline copy.

| # | Element | Driven by | Tap / swipe / hold |
|---|---|---|---|
| 1 | Toolbar: back circle (left), "…" circle (right). No title. | — | "…" → Rename or Merge…, Remove… |
| 2 | Header: 72 pt avatar with a blue camera badge; name (`.title.bold`); caption "wife · last talked 21 min ago" | `person.photo/label`, `profile.relationship` (or `contact_name`), `last_talked` | Avatar → "Choose Photo / Remove Photo". Name and caption do nothing |
| 3 | Four action tiles, 84 × 63 pt *(measured)*: Message (solid blue), Call or Mail, Ask, Add (pale blue) | `person.handle` (Message/Call/Mail only when there is one and it isn't a group) | Message → Messages app; Call → phone; Ask → Ask sheet; Add → Capture seeded "For Sarah: " |
| 4 | "Coming Up": tile icon (green calendar / pink gift), bold title, "Today · 11:00 PM", "In 9 days · from Contacts" | `coming_up[]` (dates ≤ 30 days + future events tied to them) | **Nothing.** Rows are not tappable |
| 5 | "Open Between You 11": optional owed-reply row (quoted text, "Sarah asked 2 h ago", blue "Reply" capsule), then promises → waiting → todos as `ReminderRow`s; folds after 5 with "Show all 11" | `owes_reply`, `promises`, `waiting`, `todos` | Circle → done. Row → item Details sheet. Swipe right: Done. Swipe left: Delete, Later. Hold: full item menu. Reply → Messages |
| 6 | "Gift Ideas N": open ideas, then given ones ("✓ title … Given · Tue") | `gifts[]`, `gifts_given[]` | Idea row → Details sheet (+ item swipes). Given rows: nothing |
| 7 | "About": Relationship, Also called, "Gift Ideas" (likes joined by " · "), each fact with an ⓘ icon, grey summary sentence, "Edit"; footer "Updated 16 min ago" | `profile.*` | Only "Edit" (opens About sheet) |
| 8 | "Dates": label left, "Jan 4 · in 9 days · from Contacts" right; "+ Add a Date" | `dates[]` | Swipe left "Remove" on non-Contacts dates. Rows don't open. Add → sheet |
| 9 | "Keep in Touch": "How often" picker (Off / Every week / 2 weeks / month / 3 months); "Last Talked — 21 min ago" | `person.cadence_days`, `last_talked` | Picker saves immediately with a toast |
| 10 | "Things to Remember N", "Saved N" | `facts[]`, `other[]` (items) | as item rows |
| 11 | "Timeline" + day; later days as separate small grey headers. Rows: 26 pt tinted circle icon, title (messages in quotes), "Added · 2:32 PM" | `timeline[]`, first 30 | Rows with an `event_id` push the **Message** page (`17-message.png`: "What It Made", "Why", "How It Was Handled: Received / Allowlist / Gate…"). Rows without one do nothing. `item_id` is ignored |
| 12 | "Done Lately" | `done[]` (8) | as item rows |

Sheets: **Add Someone** (96 pt photo, name, "From Contacts · photo included", "Show As" field, "Watch Texts From" picker, "This Is Me" toggle with footer "For notes you text yourself."). **Rename or Merge** (`38-rename-merge.png`: "New Name" field, footer "Pick an existing name to merge them.", "Merge into" list of every other non-group person; Save turns into "Merge"). **Remove** (avatar, "Remove Sarah?", "Nothing is deleted.", three green-check lines, red "Remove Sarah", Cancel; undo toast). **Ask** (`39-ask-person.png`: nav title "Ask about Sarah", then a 56 pt avatar and a second heading "Ask About Sarah", four suggestion pills, a capsule input). **About edit** (four text fields, comma / line separated). **Add a Date** (What / When / Every year).

### 1c. iPad (`63-ipad-people.png`, `64-ipad-person.png`; both PNGs are the landscape screen saved rotated 90°)

Same views inside `SplitTab` (`App/IPadShell.swift` 121–152): a three-pane screen — app sidebar, People list column (min 300 / ideal 350 / max 420 pt), detail.

What differs from iPhone, as seen:
- "People" is a small centred inline title; the add-person button sits beside a second glass button (column toggle).
- The list column is drawn on the sidebar material: page `#E6E9EE`, **cards `#D7DADF` (grey)** and section headers render **grey `#808187`** instead of black *(sampled)*. On iPhone the same cards are white on `#F2F2F7` with black headers.
- The attention title wraps to two lines ("Sarah’s birthday in / 9 days"); Nick's caption cuts earlier ("brother-in-law (Sarah's broth…").
- Before a pick, the detail pane (about 48 % of the screen) is white with a `person.2` icon and "Pick Someone".
- After a pick: the same single-column person page stretched to the pane; each of the four action tiles is roughly 185 pt wide. A back button appears at the top left of the detail (it pops to "Pick Someone"). The chosen person is **not highlighted** in the list.
- The app sidebar repeats people ("PEOPLE — Sarah") under "SAVED LISTS" (`SidebarShortcuts`, up to 6 watched non-group people); "Things to reme…" is cut off there.
- Menu bar: Go ▸ People ⌘2 only. Nothing People-specific (no search shortcut, no "Add Someone", and the Item menu acts only on Today's selection).

### 1d. Windows (`windows/ui/app.slint` 1209–1704, `windows/src/app.rs` 1085–1230, `present.rs` 424–700)

- Left column 280 px: "People" 20 px semibold; **Needs attention** as one orange-tinted box (title "Needs attention · N", 12 px one-line rows: title + sub, both `overflow: elide`, sub capped at 110 px, red sub for reply/waiting; a "…" on hover opens Tomorrow / 3 days / Next week / Dismiss). No avatars and **no action button** (no Reply / Call / Gifts).
- People: UPPERCASE section captions, then 52 px rows: 32 px circle with one initial on a per-person tint (8 fixed colours), name 14 px semibold, sub 12 px "Wife · 2h". Selected row gets a tint and a 3 px accent bar. Family is rows, not faces. Mentioned people are not separated. **No photos, no search, no add.**
- Detail: 64 px initial avatar, 28 px name, sub ("wife · also called “…” · last talked 2h"), buttons **Check in** (makes a "Call Sarah" reminder) and **Remove…**; an inline **Ask** field ("Ask about Sarah — e.g. “what size shoe?”") with the answer in a card; a pivot **Overview | Timeline | About**.
  - Overview, two columns: Coming up + Gift ideas | Open between you + Dates. Every card has an empty line ("Nothing in the next 30 days.", "None saved yet.", "Nothing open.", "No dates yet.").
  - Timeline: one card of one-line rows; a click opens the **item** (`item_id`).
  - About: summary (or "Nothing learned yet. The nightly job fills this in from your messages."), green like-chips, facts joined by " · ", teal "Learned from your messages · updated Dec 3", Recent messages; **Keep in touch** card with the sentence "When it's been this long, Sarah shows up in Needs attention and Plan my day.", a combo box and "Call Sarah today".

### 1e. Widgets, Lock Screen, Control Center, notifications

No widget, Lock Screen widget or control shows anything from People. The only trace of a person is the " · Sarah" tag at the end of a to-do line (`ios/SecondBrainWidgets/TodayWidget.swift` 435, 527). `docs/PARITY.md` marks People rows ➖ for widgets and lists "a birthday … widget isn't in this round" under Gaps. Birthdays do reach the phone as pushes (2 weeks / 1 day / day of).

---

## 2. Measured facts

### 2a. From the code

Containers
- Both screens: `List { … }.listStyle(.insetGrouped)`; section headers `HeaderRow(title, detail:)` with `.headerProminence(.increased)`; count is `Text(detail).font(.subheadline).foregroundStyle(.secondary)` (`Design/Rows.swift` 379–387).
- Corner tokens (`Design/Components.swift` 402–409): `Radius.card = 24`, `Radius.inner = 14`, `Radius.chip = 10`.
- Family grid: `GridItem(.adaptive(minimum: 78, maximum: 110), spacing: 8)`, row spacing 16, `.padding(.vertical, 8)`, clear row background, insets 4 (PeopleView 33, 58–63).
- Person header: `VStack(alignment: .leading, spacing: 14)`, `HStack(spacing: 14)`, row insets `top 4, leading 4, bottom 8, trailing 4`, clear background (PersonPage 16–20, 106).

Text
- Attention title `.subheadline.weight(.semibold)` `lineLimit(2)`; subtitle `.footnote` secondary `lineLimit(2)` (PeopleView 119–120).
- Person row: name unstyled (body, regular); caption `.footnote` secondary **`lineLimit(1)`**; count `.subheadline` secondary monospaced; chevron `.footnote.weight(.semibold)` tertiary (196–202).
- Face: name `.footnote.weight(.medium)` **`lineLimit(1)`**; time `.caption2` secondary `lineLimit(1)`; badge `.caption2.weight(.bold)` white on accent, padding 6 × 2, 2 pt stroke in the page colour (234–244).
- Person name `Text(p.label).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.7)`; caption `.subheadline` secondary `lineLimit(2)` (PersonPage 116–117).
- Action tile label: icon `.body.weight(.semibold)`, text `.caption.weight(.medium)`, `.frame(maxWidth: .infinity, minHeight: 50)`, `.buttonBorderShape(.roundedRectangle(radius: 14))`, first one `.borderedProminent`, the rest `.bordered` (182–198).
- Coming Up: icon `.subheadline.weight(.semibold)` in a 30 × 30 tile, `opacity(0.14)` fill, `Radius.chip`; title `.subheadline.weight(.semibold)`; detail `.footnote` (207–213).
- Item rows (`ReminderRow`): title body regular; meta `.subheadline` `lineLimit(2)`; check `Image(systemName: "circle").font(.title3)` in a `.borderless` button (Rows.swift 22–33, 55–59).
- Timeline row: icon `.footnote.weight(.semibold)` in a 26 × 26 circle `opacity(0.14)`; title `.subheadline` `lineLimit(2)`; sub `.caption` (415–419).
- Owed reply: text `.subheadline` `lineLimit(2)`; "Reply" `.borderedProminent` capsule `.controlSize(.small)` (234–241).
- Avatar fallback: `LinearGradient(colors: [Color(white: 0.72), Color(white: 0.56)])`, initials `.system(size: size * 0.4, weight: .semibold, design: .rounded)` white; `.accessibilityHidden(true)` (Components.swift 69–84).

Colours by role
- Attention badge / button tint: reply `.blue`, waiting `.orange`, date `.pink`, check-in `.green` (PeopleView 163–170).
- Coming Up: date `.pink`, event `.green` (PersonPage 208–210).
- Item rows: event `.red`, any collection `.orange`, promise `.teal`, waiting `.blue`, else `.green` (`Color.category`, Components.swift 18–26).
- Timeline: message `.blue`, sent `.cyan`, added `.teal`, event `.green`, done `.gray` (424–432).

### 2b. From the screenshots (iPhone, 402 × 874 pt)

People tab (`08-people.png`)
- Toolbar button 44 pt circle at y 62–106; large title baseline ≈ 151; search field y 169–211 (43 pt). **First content pixel (the "Needs Attention" header) is at y ≈ 236 — 27 % of the screen is above it.**
- Attention card y 266–333 (67 pt). "Gifts" capsule ≈ 54 × 28 pt.
- "Family" header at 365; the single face occupies y 407–501 at the far left; next header at 551. **One family member costs 186 pt of height and leaves three quarters of the width empty.**
- Header-to-header pitch for a one-row section: 121–129 pt (header + gaps + 67 pt row).
- Between y 236 and the bar at y 782 the screen shows **four section headers and 3½ entries** (1 nudge, 1 face, 1 group, half of Nick).
- Colours *(sampled)*: page `#F2F2F7`, card `#FFFFFF`, search `#E3E3E9`, "Gifts" pill `#FFD9E0` with `#FF2D55` text, count badge `#0088FF`, placeholder avatar ≈ `#AEAEAE`. Dark (`24b-people-dark.png`): page `#000000`, card `#1C1C1E`, pill `#49212B`.

Person page (`09-person.png`)
- Toolbar circles y 62–106; avatar y 155–227 (49 pt of nothing between them); tiles y 241–305; "Coming Up" header at 353; "Open Between You" header at 610; **the first to-do row starts at y ≈ 633 (72 % down)**. One and a half open items are visible on the first screen.
- Item row pitch ≈ 72 pt; Coming Up row ≈ 65 pt; timeline row ≈ 64 pt; About rows 51–72 pt.
- Tiles *(sampled)*: Message `#0088FF`, others `#C6DFF8`; calendar tile `#E3F7E8`; gift tile `#FFE2E7`.

Contrast, computed from the sampled colours (WCAG ratio; 4.5 is the bar for text under 18 pt)
| Pair | Ratio |
|---|---|
| "Gifts" `#FF2D55` on `#FFD9E0` (15 pt semibold) | 2.8 |
| Dark mode "Gifts" on `#49212B` | 3.9 |
| Call / Ask / Add label `#0088FF` on `#C6DFF8` (12 pt) | 2.6 |
| "Message" white on `#0088FF` (12 pt); "11" badge white on `#0088FF` (11 pt) | 3.5 |
| White initials on the grey avatar (`#B8B8B8` top → `#8F8F8F` bottom) | 2.0 → 3.2 |
| Secondary text `#8A8A8E` on white / on `#F2F2F7` (13 pt captions) | 3.4 / 3.1 |
| Estimate, not in the demo data: orange "Nudge" and green "Call" on their own 15 % tint | ≈ 2.0 |

### 2c. The same kind of thing styled two (or more) ways

| Thing | Variants in this section |
|---|---|
| Row title | 15 pt semibold (attention, Coming Up) · 17 pt regular (person rows, item rows) · 15 pt regular (timeline, owed reply). In `09-person.png` "Soccer practice" is bold 15 and, one card down, "Send Sarah the photos" is regular 17 |
| Row secondary line | `.footnote` 13 (attention, person row, Coming Up) · `.subheadline` 15 (item meta) · `.caption` 12 (timeline) · `.caption2` 11 (face) |
| Leading icon holder | 30 pt rounded square, 14 % tint (Coming Up) · 26 pt circle, 14 % tint (timeline) · bare glyph 24 pt wide (item rows) · ⓘ `Label` (About facts) · 18 pt solid badge on an avatar (attention). The shared `IconTile` component is used by none of them |
| An event | green calendar tile in Coming Up, **red** calendar glyph in Open Between You (same "Dentist", same page), green circle in Timeline |
| A gift | pink (attention, Coming Up) · orange `gift` glyph (item row) · orange on the Learned card · green chips on Windows |
| "Waiting" | orange (attention) · blue (item rows) |
| Small action button | `.bordered` capsule small, tinted (attention) · `.borderedProminent` capsule small (Reply) · `.bordered` rounded-rect 14 (header tiles) · bare text button ("Show all 11", "Edit") · `Label` button ("Add a Date") · `.bordered` capsule regular (Restore) |
| Section header | black 20 pt-class prominent (`HeaderRow` + `.increased`) · small grey (timeline days after the first; "Why", "How It Was Handled" on the message page; "New Name" / "Merge into" in the sheet) |
| Header capitalisation | "Needs Attention", "Also Mentioned" (client, Title Case) vs "Group chats", "School & kids" (brain, sentence case); "New Name" vs "Merge into"; nav "Ask about Sarah" vs heading "Ask About Sarah" |
| Avatar size | 12 sizes: 18, 22, 28, 34, 38, 40, 44, 48, 56, 64, 72, 96 |
| Avatar fallback | iOS: one grey gradient for everybody, two initials · Windows: 8 colour tints, one initial, never a photo |
| "How long ago" | "21 min ago" (face) · "talked 41 min ago" (row) · "last talked 21 min ago" (header) · "Last Talked — 21 min ago" (Keep in Touch) · Windows "2h" |
| A date | "Jan 4" (attention sub) · "Birthday · Jan 4 / In 9 days · from Contacts" (Coming Up) · "Jan 4 · in 9 days · from Contacts" (Dates) |

---

## 3. What works (keep)

1. **Needs Attention comes first and is ranked by the brain** (reply owed → late waiting-on → dates in 14 days → keep-in-touch). It answers "who do I owe something?" without reading a list. Keep the ranking and the four kinds.
2. **Snooze / dismiss with undo**, and the rule that a keep-in-touch nudge returns next cycle. Shared with the Plan my day card through `NudgeMenu`.
3. **Family as faces.** It is the only place the tab feels personal, and photos come free from Contacts.
4. **The caption idea** — one line that says why this person matters now (relationship, then the next date or last talked). Right idea; the execution truncates (problem 1).
5. **Open items fold after five** ("Show all 11"), promises before waiting before the rest.
6. **Message / Call go straight to the system apps**, and Add seeds Capture with "For Sarah: ".
7. **Ask about one person**, with four ready questions.
8. **Remove is safe and says so** ("Nothing is deleted", undo toast, Removed People list). The wording is short.
9. **Photos**: Contacts photo by default, own photo override, kept through a rename.
10. **Old-brain fallbacks and an offline copy of the list.**
11. **Windows' two-column Overview** uses a wide window better than the iPad's single column, and its pivot keeps the page short. Windows timeline rows open the item, which is the more useful target.
12. Short labels almost everywhere on iOS; system list, system materials, glass only in the navigation layer.

---

## 4. Problems

Severity: **High** = breaks a stated taste rule or hides the section's purpose; **Medium** = costs time or causes confusion; **Low** = polish.

### Truncated text

1. **Person caption is cut off on the first screen.** `08-people.png` and `24b-people-dark.png`: "brother-in-law (Sarah's brother) · men…"; iPad `63`: "brother-in-law (Sarah's broth…". Cause: `.lineLimit(1)` on a string built from free-text `relationship` + a second clause (PeopleView 197, 212–219). The model is told to write relationships like "brother-in-law (Sarah's brother)" (`brain/app/profiles.py` 49). **High** — the owner's "I don't like cut off text", on the tab's landing screen.
2. **Family names truncate in a 78–110 pt column.** `Face` name is `.footnote` `lineLimit(1)` (line 241). "Sarah" fits; "Dr. Lee's office" or a two-word name will not. Not visible with demo data. **High** (latent).
3. **Person page name shrinks, then cuts.** `.lineLimit(1).minimumScaleFactor(0.7)` (PersonPage 116). A group chat name or "Dr. Lee's office" shrinks to 70 % and then ends in "…". **Medium**.
4. **Two-line limits on text the user needs whole**: attention title and subtitle (a quoted question up to 240 characters, PeopleView 119–120), owed-reply quote (PersonPage 234), timeline messages (418). The brain also hard-cuts at 240 characters with no mark (`social.py` 140, 300). **Medium**.
5. **iPad sidebar**: "Things to reme…" (`63`, `IPadShell.swift` 39 `lineLimit(1)`). Outside People but on every People screenshot. **Medium**.
6. **Windows elides almost every People string**: list name and sub, attention title, attention sub (110 px cap), every `ItemLine` title and its 220 px sub (`app.slint` 1264, 1272–1273, 1346, 1352, 333, 342), and `app.rs` chops quotes at 120 / 140 characters without an ellipsis (1199, 1206). **High** for the same taste rule.

### Wasted vertical space and weak hierarchy

7. **The People tab shows 3½ entries on the first screen.** 27 % of the height is toolbar + title + search; each one-row section costs 121–129 pt; the single-face Family section costs 186 pt (§2b). With four sections for five people, headers outnumber content. **High**.
8. **A whole toolbar row for one button.** The 44 pt add-person circle sits alone in a 60 pt band above the title (`08`). **Medium**.
9. **On the person page the first to-do is 72 % down the screen.** Blank 49 pt under the toolbar, a 72 pt avatar row, 63 pt tiles, then Coming Up (three rows) before Open Between You (`09`). What you came to do sits under a schedule. **High**.
10. **Four big blue tiles dominate the page.** 336 × 63 pt of saturated blue; Message / Call (reach them) and Ask / Add (app functions) look the same. For a mentioned person with no number only Ask and Add remain, each half the width. **Medium**.
11. **Section order follows data types, not use**: Coming Up → Open → Gift Ideas → About → Dates → Keep in Touch → Things to Remember → Saved → Timeline → Done Lately — up to ten prominent headers of equal weight. Settings-like things (Keep in Touch picker, Dates) sit between content sections. **Medium**.
12. **Section titles carry all the hierarchy; rows carry none.** Every header is the same black bold; within sections, titles alternate 15 semibold / 17 regular / 15 regular (§2c). The eye lands on headers, not on the one thing that needs doing. **Medium**.

### Redundancy

13. **The birthday appears three times** — Needs Attention (tab), Coming Up, Dates — in three formats (§2c). **Medium**.
14. **"Dentist" appears twice on one page with two colours**: green tile in Coming Up, red calendar glyph in Open Between You (`09`, `10`). Cause: `todos` includes events (`people.py` detail: `category IN ('todo','event')`) and `coming_up` lists the same events. **Medium**.
15. **Two things called "Gift Ideas"**: the section (saved items) and a row inside About (`profile.gift_likes`, really "likes": "insulated water bottles · pottery", `10`). **Two things called "Things to Remember"**: the section (items) and the About edit field for `profile.facts` (LearningViews 73), which the page then shows as ⓘ rows inside About ("Ring size 6"). **Medium** — the user cannot tell where a fact lives or where to edit it.
16. **"Open Between You 11" is not what the title says.** It counts every open item tied to Sarah, including "Pay the water bill", "Do our taxes", "Pick up eggs" (`10`, `10b`). The same 11 is the blue badge on her face. A wife who texts the grocery list will always show a large badge, so the badge stops meaning "needs you". **High** — the main signal on the tab is noise.
17. **The capsule button repeats the row tap** for `Gifts` and `Nudge` (PeopleView 173–183: default case navigates to the person page, top of page, not to gifts). It looks like a distinct action. **Medium**.
18. **iPad lists people twice** (app sidebar "PEOPLE" and the People column) and adds a back button that only returns to "Pick Someone" (`64`). **Low**.
19. **Ask sheet says its title twice** ("Ask about Sarah" bar + "Ask About Sarah" heading, `39`). **Low**.
20. **Camera badge is permanent chrome** on the header avatar (`09`), and tapping the avatar opens a photo dialog — the largest tap target on the page does the rarest thing. **Low**.

### Row anatomy, tappability, icons

21. **Looks the same, behaves differently.** Coming Up rows, Dates rows, given gifts and About rows do nothing; item rows open Details; timeline rows with a chevron push a page; the first timeline row in `10b` ("Babysitter answer") has no chevron and does nothing. No visual rule tells them apart. **Medium**.
22. **Timeline rows open the pipeline page** — `17-message.png`: "What It Made", "Why: Clear request.", "How It Was Handled: Received, Allowlist, Gate passed". From a person's history a non-technical user lands on a debug trace; the item itself (`item_id`) is never offered on iOS. **High** for these users.
23. **Timeline is a wall of "Added · 2:32 PM".** In `10b`, 7 of the 11 visible rows are the same teal sparkles icon with the same time (one message produced several items). "Soccer practice — Event · 2:32 PM" shows when it was *added*, while the practice is at 11:00 PM. Day headers switch style after the first day; only 30 of the brain's 40 moments show, with no "more". **Medium**.
24. **The badge on the attention avatar is 18 pt with a 10 pt glyph** — the only cue for the kind besides colour. `bubble.left.and.text.bubble.right` at 10 pt is a smudge. **Low**.
25. **A bare number.** The grey "1" before the chevron (`08`, Family group) and the blue "11" have no noun and no legend. **Medium**.
26. **Lowercase leftovers**: "wife · last talked 21 min ago", "talked 41 min ago", "wife" as the Relationship value (`09`, `10`), next to Title Case labels. **Low**.
27. **Family vs everyone else use different anatomy** (faces with time vs rows with caption + count + chevron), so the same person looks different depending on a keyword match on their relationship (`social.py` `group_for`). There is no way to move someone between sections except rewording Relationship. **Medium**.

### Colour

28. **Too many meanings per colour** (§2c): green = event in two places and to-do in another; red = event in a third; orange = waiting or gift or saved; blue = reply, waiting, message, accent, and all four tiles. On `09` the first screen carries solid blue, pale blue, green, pink and (after a scroll) red, teal, cyan. **Medium**.
29. **Tinted pills and tiles fail contrast**: "Gifts" 2.8, tile labels 2.6, white on accent 3.5 at 11–12 pt, initials on grey 2.0–3.2 (§2b). **Medium** (accessibility).

### Dark mode

30. Only the tab is shot in dark (`24b`): it holds up — `#1C1C1E` cards on black, pill `#49212B`. Two notes: the placeholder avatar's light-grey gradient is the brightest object on a dark screen, brighter than the text; and **there is no dark screenshot of the person page**, so the blue tiles, tinted icon tiles and the camera badge's page-colour stroke are unverified. **Low**, plus a test gap.

### Dynamic Type

31. **Fixed-width layouts that cannot grow**: four tiles across with `minHeight: 50` and 12 pt labels; faces in 78–110 pt columns with `lineLimit(1)`; `HeaderRow` keeps title + count on one line; the attention row keeps avatar + text + button on one line; avatar initials and the badge glyph use fixed `.system(size:)`. At the larger accessibility sizes the tiles and faces truncate and the attention text column collapses to a few characters per line. No large-type screenshot exists. **Medium**.

### Accessibility

32. **Targets under 44 pt**: "Gifts" / "Reply" capsules ≈ 28 pt tall (`.controlSize(.small)`); the to-do circle is a 20 pt glyph in a borderless button (Rows.swift 49–59); Windows attention rows are 22 px, snooze buttons 24 px. **Medium**.
33. **VoiceOver**: item rows use `.onTapGesture` (Rows.swift 41), so they are not announced as buttons; the open count reads as a bare "1"; the face label omits last-talked; the kind of nudge is carried by the badge glyph alone; Coming Up and Dates rows have no combined label. Windows gives roles and labels to almost nothing in People (one `accessible-label`, "Snooze or dismiss"). **Medium**.
34. **Colour-only meaning**: Windows marks reply / waiting nudges only by red sub-text (`app.rs` 1106). **Low**.

### Empty, loading and error states

35. **Search with no match shows a blank list** — there is no "No results" (`PeopleHome` only handles an empty roster, line 40). Search also covers only name, contact name and relationship — not facts, gift ideas or dates ("who likes pottery?" finds nobody). **Medium**.
36. **"Tap + to add someone from Contacts."** There are two pluses on screen; the big round one opens Capture. The right control is the small person icon at the top. **Medium**.
37. **The person page has no offline copy** and shows the raw `localizedDescription` on failure; a person merged or removed elsewhere yields the same "Couldn't load". First load is a bare spinner on both screens. **Low**.
38. **iOS hides empty sections; Windows prints an empty line for each.** A new person on iOS is a header, tiles, "About — Nothing learned yet. — Add Details", Dates, Keep in Touch: the page gives no hint of what will appear. **Low**.

### Scale: 0, 1, 50

39. **1 family member**: the lonely left-aligned face (`08`). **0 nudges**: fine. **50 people**: sections are a fixed order with no collapse, no index, no sort choice; Others and Also Mentioned grow without limit; Needs Attention is uncapped, so a dozen birthdays and call nudges push every person below the fold. **Medium**.
40. **Long lists on a person**: each category is capped at 50 by the brain without telling the client; the timeline shows 30. **Low**.

### Behaviour risks found while reading

41. **Merge has no confirmation and offers everyone**: `38-rename-merge.png` offers to merge Sarah into "Dr. Lee's office"; tapping a name then "Merge" moves everything, with no undo offered (Editing.swift 286–336). **Medium**.
42. **Keep in Touch is offered for people with no number**; with no thread the nudge fires at once ("Call Nick?") and its Call button can only open his page (`social.py` 261–272, PeopleView 178). **Low**.
43. **Reply leaves the app without showing the question in full** (two-line limit, then `sms:`). **Low**.
44. **Ask answers never show their sources.** `AskAnswer.sources` is decoded and `TurnView` receives `openItem` / `openEvent`, but nothing renders them (AskView.swift 130–165), although the file's own comment promises "with the sources underneath". **Medium**.
45. **Content fades out above the bottom bar** on every People screenshot (Nick's row in `08`, "Waiting on Sarah" in `09`, the last quote in `10b`): the gradient + solid block behind `PhoneBar` (`SecondBrainApp.swift` 305–314). The owner has asked for content to scroll beneath the bar with no fade. Cross-cutting, listed here because it hides People rows. **High** (already on the batch list).

---

## 5. Data available but unused — and data a redesign would wish for

### Already returned, ignored by the apps

| Field | Where it comes from | Today |
|---|---|---|
| `attention[].event_id`, `item_id`, `at` | `social.py` 236–250 | Not in the Kit model (`PeopleAttention`). Would let Reply open the exact message, Nudge open the late item, and show "2 h ago" |
| `attention[].rank`, `on` | same | Decoded, unused |
| `coming_up[].item_id` | `social.py` 332 | Not in `PersonDetail.ComingUp`; this is why Coming Up rows cannot open their event |
| `timeline[].item_id` | `social.py` 305–309 | Decoded; unused on iOS (Windows uses it) |
| `owes_reply.event_id` | — | Decoded, unused |
| `person.gifts`, `person.facts` (counts) | `people.py` `_counts` | Unused on the iOS list |
| `person.handle`, `contact_name` | — | Handle is never shown (which number is watched); contact name only as a fallback caption |
| `person.cadence_days` on the list | — | Not shown; no way to see who is on a rhythm |
| `person.next_date` beyond 30 days | brain computes 366 days ahead | Ignored after 30 — a year of birthdays is already there |
| `profile.pinned`, `profile.updated_at` per field | `profile_dto` | Only a footer "Updated …"; nothing shows which lines you wrote vs it learned |
| `messages[]` (15, with status) | `people.py` detail | iOS uses it only on old brains |
| Item `origin` (who said it, the quote) on gift rows | item DTO | Windows shows "from Sarah"; iOS gift rows show a bare title |
| `AskAnswer.sources` | `/ask` | Decoded, never drawn |
| Roster `enabled` (watching paused) | `people.py` roster | Not in `person_dto` at all |

### Cheap to add on the brain

1. **A short relationship** (≤ 14 characters: "Brother-in-law", "Emma's teacher") next to the full one. The short-title machinery exists (`brain/app/short.py`, `TitleForms.swift`); it removes problem 1 at the source.
2. **Structured nudges**: `days`, `late_days`, `gap_days`, `cadence_days`, `gift_count`, plus a `short_title` — so each client lays out without wrapping or eliding pre-composed English.
3. **Split the open count**: `between_you` (promises + waiting + owed reply) vs `from_them` (to-dos and events they triggered). Fixes the badge (problem 16) with one extra `GROUP BY`.
4. **Last message snippet and direction** per person (`last_text`, `last_from_me`) — the query already finds the newest row.
5. **`days_since_talked` / `overdue_days`** for keep-in-touch, so rows can say "5 days over" without date maths in three clients.
6. **An "upcoming dates" list across everyone** (next 60 days), for a birthdays strip and a widget.
7. **Timeline grouping**: one moment per source message with `count` and child titles ("5 things added"), and the event's own start time on event moments.
8. **De-duplicate events** between `coming_up` and `todos`, or flag them, so a page lists "Dentist" once.
9. **`watched` / `can_message` / `can_call` booleans** on the person, instead of each client re-deriving from `handle`, `mentioned`, `group` and "@".
10. **Search on the brain** (`/people?q=`) over facts, likes, gift ideas and dates.
11. **One home for facts**: either expose `profile.facts` and `about_person` items as one list with a `source`, or stop producing both.
12. **A section override** per person (`section` settable), so "Family" is the user's choice, not a keyword match.

---

## 6. Cross-client gaps

| Capability | iPhone | iPad | Windows | Widgets |
|---|---|---|---|---|
| Photos | yes | yes | **no** — initials on a tint | — |
| Search people | yes (name only) | yes | **no** | — |
| Add someone | Contacts picker | yes | **no** (no Contacts; not in PARITY Gaps) | — |
| Rename / merge | yes | yes | **no** (not in PARITY Gaps) | — |
| Change photo | yes | yes | **no** | — |
| Edit About, add / remove a date | yes | yes | **no** — read-only | — |
| Needs Attention actions (Reply / Call / Gifts) | button per row | same | **none** — click opens the person; snooze via "…" | — |
| Message / Call / Mail | yes | yes | no (documented: "Check in" instead) | — |
| Family as faces; Also Mentioned separated | yes | yes | no — all rows, mentioned mixed into sections | — |
| Things to Remember, Saved, Done Lately sections | yes | yes | **no** | — |
| Last talked in Keep in Touch | yes | yes | no | — |
| Timeline row opens | the message trace | same | the item | — |
| Empty-section lines | hidden | hidden | shown | — |
| Selected person highlighted | n/a | **no** | yes | — |
| Wide layout | n/a | single stretched column; empty "Pick Someone" pane | two columns + pivot | — |
| List column look | white cards, black headers | **grey cards, grey headers** | flat rows | — |
| Explainer sentences | none | none | **three** (Keep in touch, About empty, Ask placeholder) — against "no explainy text" | — |
| Keyboard | — | ⌘2 only | Ctrl+K ask; no People keys | — |
| Anything about people | — | — | — | **nothing** (birthday widget listed as a gap) |

`docs/PARITY.md` rows for People all read ✅ on Windows; the missing photos, search, rename / merge, photo and About editing are not listed under Gaps.

---

## 7. Constraints a redesign must respect

Navigation
- One route: `Route.person(String)` → `PersonView(key:)` in `withRoutes()` (`SecondBrainApp.swift` 358–377). Every tab can push it; Today's timeline avatar pushes it inside the Today stack (`TimelineView.swift` 936), the iPad inspector jumps to the People tab (`IPadToday.swift` 56), the iPad sidebar too (`IPadShell.swift` 57).
- `app.navigate(.person(key), in: .people)`: on iPad it **replaces** the detail path (`AppModel.swift` 297–303); on iPhone it appends.
- Deep links `/people` and `/people/<key>` are handled on iOS (`AppModel.swift` 423–424) and Windows (`windows/src/app.rs` 304); they mirror the web dashboard's `/people` pages (`brain/app/main.py` 633–637). I did not find a push that sends one today, but the handlers must keep working.
- `PersonView` rewrites every tab's path after a merge changes the key, and pops after a remove (PeopleView 277–298). A new page must keep both.
- `withRoutes()` applies `.underPhoneBar()`; a page pushed by a plain `NavigationLink` must add it itself. The bar's inset and collapse-on-scroll read scroll geometry from the screen's scroll view, so the People screens must stay a single vertical scroll container (List or ScrollView).
- iPad: `SplitTab` (list column 300 / 350 / 420) with `PeoplePlaceholder`; the menu bar lives in `BrainCommands`.

Shared components other screens depend on
- `AvatarView` (Today timeline, iPad inspector, Review, Learned deck, Ask, message rows, Settings profile card, sidebar, item edit picker) — changing its fallback look changes all of them.
- `HeaderRow`, `ReminderRow`, `RowMeta`, `ItemDetailSheet`, `.itemActions` (Lists, message page, Today).
- `Radius`, `Pill`, `IconTile`, `CheckCircle`, `NudgeMenu` (also the Plan my day call card).
- `AskView(initial:about:)`, `AboutSection` (lives in `LearningViews.swift`), `RenamePersonSheet`, `PersonPickerRow`, `EditablePhoto` (also Settings' profile card) in `Design/Editing.swift`.
- `RemovedPeoplePage` sits in `PeopleView.swift` but is a Settings page — leave it alone.
- `api.people()` (the plain list) feeds the iPad sidebar, the item edit sheet, the merge list and Windows' review picker.
- House rules written in the code: "Liquid Glass stays in the navigation layer … never on rows or cards" (`Rows.swift` 4–6); "no purple anywhere in this app" (`Components.swift` 15).

Screenshot tests (`ios/SecondBrainUITests/ScreenshotTests.swift` 145–171, 264–266, 308–320)
- Identifiers in use or defined: `add-person`, `people-grid`, `attention-<kind>`, `person-menu`, `person-remove`, `person-remove-confirm`, `person-ask`, `person-add`, `person-open-all`, `person-add-date`, `person-cadence`, `about-edit`, `add-person-confirm`, `rename-field`, `person-picker`, and the bar's `tab-People`.
- The iPhone test opens Sarah with **`label BEGINSWITH 'Sarah'`** on buttons, taps the literal menu item **"Rename or Merge…"**, and closes Ask with a button labelled **"Close"**.
- The iPad test finds a person with **`label CONTAINS ' open'`** — it depends on the face's accessibility label format "Sarah, 11 open" (PeopleView 249). Change that string and `64-ipad-person` silently stops being taken.
- Shots: `08-people`, `09-person`, `10-person-scrolled`, `10b-person-timeline`, `24b-people-dark`, `38-rename-merge`, `39-ask-person`, `63-ipad-people`, `64-ipad-person`. There is no dark, large-type, empty, long-name or 50-people shot.

API contracts
- `GET /api/v1/people` → `{people[], attention[], sections[]}`; `GET /people/{key}`; `POST /people`; `DELETE /people/{key}`; `POST /people/restore`; `GET /people/removed`; `POST /people/{key}/rename`; `POST` / `DELETE /people/{key}/photo`; `PUT /people/{key}/profile`; `PUT /people/{key}/cadence`; `POST /people/attention`; `POST /people/{key}/checkin`; `POST /ask` with `person`.
- v2 fields are optional so old brains still decode (`attention`, `sections`, `coming_up`, `dates`, `timeline`, `gifts_given`, `owes_reply`); new fields must be additive and optional in `SecondBrainKit/Models.swift` **and** `windows/src/models.rs`.
- Fixtures `people.json`, `people_v2.json`, `person.json`, `person_v2.json` are decoded in `DecodingTests.swift` (184, 199, 330, 332, 407) and regenerated with `WRITE_FIXTURES=1`; brain tests in `brain/tests/test_people.py`, `test_api_v1.py`, `test_v2.py`; Windows tests `people_v2_helpers`, `people_grouped_by_section` in `present.rs`.
- The offline copy is keyed `people.v2`; a shape change that is not backward-decodable needs a new key.

Process (CLAUDE.md)
- A People change ships on iPhone, iPad, widgets and Windows together, or names the deferred client and adds a row to `docs/PARITY.md` Gaps. New screens need iPhone, iPad and Windows boards on the design canvas before they are built.
- Platform limits that are real: Windows cannot send iMessage or read Contacts; widgets cannot scroll and have few tap targets.
- People v2 was signed off from mockups once. A v3 has to be visibly better on the measurable points above: entries on the first screen (now 3½), position of the first to-do on a person page (now 72 % down), truncated strings (now at least one per screenshot), and the meaning of the count badge.
