# People — final redesign spec and mockup brief

This is the final People design. It starts from `recommended-people.md`, resolves every finding in `critique-people.md`, and is checked against the ten current screenshots and the code (`brain/app/social.py`, `people.py`, `calls.py`, `short.py`, `api_v1.py`; `ios/SecondBrain/Screens/PeopleView.swift`, `PersonPage.swift`, `MessagesViews.swift`; `ios/ci/devhost.py`; `windows/ui/app.slint`, `theme.slint`). Nothing in the repo was changed and nothing was built.

All sizes are points on the CI phone (402 × 874, a 6.3-inch iPhone) unless a line says otherwise. Every example uses what the CI demo actually holds, so the mockups are screens the app can reproduce. Three facts from the demo seed that the earlier write-up had wrong are corrected here:

- The missed call from Dr. Lee’s office is 20 minutes old when the demo is seeded, about 36 minutes old when the People screenshot is taken (Sarah’s "21 min ago" is a 5-minute-old text).
- Sarah has **no gift idea** in the demo. "Kindle Paperwhite" is waiting in Review (gift ideas go to Review by default, `planner.py:324`), so her Gift Ideas card shows likes only.
- Her history is 14 messages that made 12 things, one or two each. Nothing collapses to "Added 7 things".

---

## 1. Summary

People becomes three things on one screen. At the top are the few people you open every day, as faces, always in the same place. Under them is a short list of what you owe somebody right now (a missed call, a question you have not answered, a late promise, a birthday coming), and each line has one button that does exactly what it says: Call, Reply, Done, Gifts. Under that is everyone else in one plain list. A person's page opens on what is open between the two of you, then what is coming up, then everything else, and each thing is listed once. The number on a face now means only "open between you two", so Sarah shows 2, not 11. Nothing is cut off with "…": names and lines wrap, and where space is tight the layout changes before any letters are dropped. Buttons are quiet and neutral, with one blue button per page. The list scrolls beneath the floating bottom bar with nothing drawn behind it. iPad and Windows get the same sections, words and order.

---

## 2. What changes, at a glance

| Area | Today | Redesign | Why |
|---|---|---|---|
| Top of the People tab | Add button on its own row, then "People", then a search field. The first real content starts 27 % down the screen. | "People" and two round buttons (search, add) share one row, the way Today's title row works. Content starts 13.5 % down. | 118 pt more room for people on every visit. |
| Who is at the top | A "Family" header over one face in an otherwise empty band (186 pt for one person). | Your pinned people as a row of faces, no header. You choose who; it starts with the family you text. | The people you open daily sit in one fixed place (88 pt). |
| Needs Attention | One row. The pink "Gifts" pill is the brightest thing on screen and only opens Sarah's page. | Up to three rows, each with one neutral button that does its word. Missed calls and late promises join the list. | No button repeats the row tap, and the two things you most plainly owe someone are here. |
| The rest of the list | Three more headers ("Group chats", "Also Mentioned" …), each over one person. | One list, "Everyone Else". What the header used to say is each row's caption ("Provider", "Brother-in-law"). | Two headers where there were four. All 6 entries fit on the first screen; today it is 3½ of 5. |
| The number on a person | 11 on Sarah: every to-do with her name on it. | 2: promises you made her and things you are waiting on from her. It matches "Between You 2" on her page. | A number you can act on. |
| Cut-off text | "brother-in-law (Sarah's brother) · men…" | Short whole captions; long names wrap; the face grid becomes rows before a name is ever cut. | Your rule: no cut-off text. |
| Top of a person's page | Four large blue tiles. The first thing to do starts 72 % down. | Four small labelled circles (Message, Call, Ask, Add), one of them blue. The first thing to do starts 37 % down. | What is open comes first. |
| What is open with someone | "Open Between You 11" mixes in "Pay the water bill"; "Dentist" is listed twice, green then red. | "Between You 2", "Coming Up", "To-Dos 7". Each thing once. | The header means what it says. |
| About | A row called "Gift Ideas" that lists likes; "wife" in lower case; Dates and Keep in Touch as separate sections. | A Gift Ideas card with "Likes" in it; About holds relationship, dates and Keep in Touch. | Fewer headers: 8 at most, where there can be 10 today. |
| History (was Timeline) | 26 rows for Sarah, including seven that all read "Added · 2:32 PM". | 14 rows, one per text, each saying what it made ("2:17 PM · Added Do our taxes"). | Half the rows, and each one says something. |
| Tapping a text in History | A page with "Why: Clear request.", "Allowlist", "Gate passed". | The text, what it made, and Reply. The technical steps are one tap further in. | Plain words first. |
| The "Gifts" button | Opens the person's page. | Opens a small Gifts sheet: the date, saved ideas, likes, "Add Idea". | The button now has a job of its own. |
| Rename or Merge | Other people listed in blue; one tap and Save merges them. | "Merge Into…" opens a list; picking someone asks "Merge Sarah into Nick?" first. | Merging cannot happen by accident. |
| Bottom bar | The last row fades into a solid block behind the bar. | Rows show beneath the glass; nothing is drawn behind it; the last row stops 10 pt above the bar. | What you asked for. |
| iPad and Windows | iPad: grey cards, an empty "Pick Someone" pane, tiles stretched wide. Windows: no photos, no search, no buttons on Needs attention. | iPad: white cards, someone always selected. Windows: photos, search, buttons, the same sections and words. | One app on every screen. |

**What you give up.** Said plainly, so none of it is a surprise in the mockups:

- Sarah's number drops from 11 to 2. The other nine are on her page under "To-Dos 7" and "Coming Up".
- "21 min ago" no longer sits under a face. It is on the person's page and on rows in Everyone Else.
- A to-do that merely came from someone (Family group's "1", an event) no longer puts a number on the tab.
- "Family", "Group chats" and "Also Mentioned" stop being titled blocks. (Option B in section 5 keeps them.)
- Changing a photo moves from tapping the photo to the "⋯" menu. The blue camera badge goes.
- Search is one tap away instead of always showing (decision 3).
- "Done Lately" stops being its own section; finished things are rows in History.
- History opens with 10 rows and "Show Earlier", where it loads 30 today.

---

## 3. Final spec — iPhone

### 3.0 Rules every People screen follows

These are the shared tokens from `audit-design-system.md` section 8, plus two additions the People work needs, which go into the shared set so Today and Lists use the same ones: text-strength role colours ("ink", the same contrast rule the Lists spec calls `Tone.stroke`) and one neutral avatar. Row heights, the title row, meta lines and the bottom bar match the Lists final exactly.

| Thing | Rule |
|---|---|
| Container | One vertical `List`, `.insetGrouped`. No sideways scrolling anywhere in People. |
| Page / card | Page `Color(.systemGroupedBackground)`; card `Color(.secondarySystemGroupedBackground)`, radius 24 continuous, spanning x 16–386. No glass, stroke or shadow on content. |
| Spacing | Page margin 16 · card inner padding 16 (content starts at x 32) · 24 between a card and the next header · 8 from a header to its card · 12 lead to text · 2 title to meta. |
| Section header | `.title3.weight(.semibold)` (20 pt), primary, Title Case, at x 32. Optional count 8 pt after it in `.subheadline`, meta colour, monospaced digits. At most one trailing text action. When title + count + action do not fit one line, the count wraps under the title. |
| Row | `|32| 36 pt lead |12| title, .body regular, wraps |8| trailing |32|`. Meta 2 pt under the title, `.subheadline`, meta colour, wraps. Row insets top 6, bottom 6: a title-plus-meta row is **56 pt** at the default text size (the shared minimum, and the same as Lists); a one-line row is 44; each extra title line adds 22. |
| Lead (36 pt slot) | Avatar 36, or check ring 24 (2 pt stroke) inside a 44 pt target, or icon tile 30 (radius 10). |
| Trailing | Exactly one of: a capsule button; a short count phrase + chevron; a chevron; nothing. |
| Capsule button | `.bordered`, capsule, fill `Color(.tertiarySystemFill)`, label `.subheadline.weight(.semibold)` in primary colour (15:1 or better), one word, 34 pt tall, at least 60 wide, 44 × 44 hit area. Never tinted. |
| Avatar | Four sizes: 20 (inline), 36 (rows, sheets), 64 (faces; person header on iPhone), 80 (person header on iPad; Add Someone). A photo; else two white initials (`.rounded`, semibold, 40 % of the diameter) on one flat neutral disc, `#6C6C70` in Light and `#636366` in Dark (5.2:1 and 6.0:1). One colour for everybody, on every client. Group chats: white `person.3.fill` on the same disc. |
| Count badge on a face | The shared `CountBadge` with a new neutral tone: fill `Color.primary`, digits `Color(.systemBackground)` (21:1 both modes), `.caption2.weight(.bold)`, at least 20 × 20, 2 pt ring in the page colour. The token's rule changes from "accent = open items" to "neutral = open items". |
| Colour by role | Each role has a tone (tiles, washes, ring fills) and a darker **ink** used for words and for 2 pt ring strokes. Teal: "You promised" and a promise's ring. Orange: a waiting-on's ring. Pink: dates and gifts. Red: the words "N days late" only. Green: done only. Accent: the one Message button; link ink for text actions ("Show All 7", "Edit", "Add Idea"). Events are neutral. Every colour sits next to a word. Values and contrast are in 3.10. |
| Meta colour | "Meta colour" in this spec means system secondary (`.secondary`), as on Today and Lists: every second line, count, caption and day name. It is 3.4:1 on a white card and 3.1 on the page, the iOS standard and below 4.5; see the note under the table in 3.10. |
| How long ago | One wording: "Talked 21 min ago", "Talked 3 days ago", then "Talked Dec 3". |
| A date | One wording: "Jan 4 · In 9 days". A day with a time: "Mon, Dec 28 · 3:30 PM". |
| Capital letters | A relationship the brain learned in lower case gets a capital first letter ("wife" becomes "Wife"). Only an all-lower-case first word is changed, so "iPad case" stays as typed. |
| Tap rule | Every row does something. A chevron means it opens a page. No chevron means a sheet or an action in place. There are no dead rows. |
| Text | No `lineLimit` and no `minimumScaleFactor` in People rows. Names, titles, captions and meta wrap; nothing is dropped from a row to make it fit. Where a slot has a fixed size (a face cell, the bar title, widgets, the Windows tray) the layout picks among whole forms by measuring, never by counting characters. Details in 3.9. |

### 3.1 People tab

The CI demo, exactly:

```
+----------------------------------------------------+ 402 pt
| 9:41                                      wifi bat |
|                                                    |
| People                          (search) (add)     | y 62-106   title + two 44 pt glass circles
|                                                    |
|   (photo)2    (ooo)                                | y 118-182  faces 64 pt, 4 columns
|    Sarah   Family group                            | y 188-206  footnote medium
|                                                    |
| Needs Attention  2                                 | y 230-255
| +------------------------------------------------+ |
| | (DL)  Call back Dr. Lee’s office      ( Call ) | | y 263-319
| |       Missed call · 36 min ago                 | |
| | ---------------------------------------------- | |
| | (ph)  Sarah’s birthday in 9 days     ( Gifts ) | | y 319-375
| |       Jan 4                                    | |
| +------------------------------------------------+ |
|                                                    |
| Everyone Else                                      | y 399-424
| +------------------------------------------------+ |
| | (DL)  Dr. Lee’s office               1 open  > | | y 432-488
| |       Provider                                 | |
| | ---------------------------------------------- | |
| | (N)   Nick                                   > | | y 488-544
| |       Brother-in-law                           | |
| +------------------------------------------------+ |
|                                                    |
|              (238 pt of free page)                 |
|                                                    |
|  +----------------------+                  +----+  | y 782-838  glass bar; nothing behind it
|  | today PEOPLE lists set|                 | +  |  |
|  +----------------------+                  +----+  |
+----------------------------------------------------+
"2" on Sarah's photo = open between you.
```

Like for like with `08-people.png`: 6 whole entries under 2 headers, against 3½ of 5 under 4 headers. (The sixth entry is the missed call, which People does not show today.)

A fuller household (illustrative, demo names only) to show the shape on a busy day:

```
| People                          (search) (add)     |
|                                                    |
|   (photo)2     (E)        (J)        (ooo)         | y 118
|    Sarah       Emma       Jen     Family group     |
|                                                    |
| Needs Attention  5                                 | y 230
| +------------------------------------------------+ |
| | (ph)  “Can you get Emma from piano   ( Reply ) | | 78 pt (two-line title)
| |       at 5?”                                   | |
| |       Sarah asked · 2 h ago                    | |
| | ---------------------------------------------- | |
| | (DL)  Call back Dr. Lee’s office      ( Call ) | | 56 pt
| |       Missed call · 36 min ago                 | |
| | ---------------------------------------------- | |
| | (ph)  Sarah’s birthday in 9 days     ( Gifts ) | | 56 pt
| |       Jan 4 · 1 gift idea                      | |
| | ---------------------------------------------- | |
| | Show All 5                                     | | 44 pt
| +------------------------------------------------+ |
|                                                    |
| Everyone Else                                      | y 521
| +------------------------------------------------+ |
| | (G)   Grandma                                > | | y 554
| |       Family · Talked 3 days ago               | |
| | ---------------------------------------------- | |
| | (ML)  Ms. Lee                                > | | y 610
| |       Piano teacher · Talked 5 days ago        | |
| | ---------------------------------------------- | |
| | (DL)  Dr. Lee’s office               1 open  > | | y 666
| |       Provider                                 | |
| | ---------------------------------------------- | |
| | (N)   Nick                                   > | | y 722-778, just above the bar at 782
```

On a 6.3-inch phone that is 4 faces, 3 things to do and 4 people, all above the bar. On smaller phones the last rows sit beneath the bar, which is fine: it scrolls.

**Title row (y 62–106).** `.navigationTitle("People")` with `.toolbarTitleDisplayMode(.inlineLarge)`, the mode Today uses (`TimelineView.swift:58`), so "People" (34 pt bold, x 16) sits exactly where "Today" sits. Two 44 pt glass circles at the right, drawn the way Today's two are (x 286–330 and x 342–386):
- `magnifyingglass`, accessibility label "Search", identifier `people-search`. Opens search (3.2).
- `person.badge.plus`, label "Add Someone", identifier `add-person` (unchanged). Contacts picker, then the Add Someone sheet.
- After scrolling, the title shrinks to a centred "People" (17 pt semibold) in the same row, as Today's does in `03-today-scrolled.png`.

**Pinned faces (y 118, no header, no card).**
- A grid of four equal columns, 8 pt gutters, inside the 16 pt page margins: each column is 86.5 pt at 402 wide. A fifth to eighth person makes a second row (row spacing 16). It never scrolls sideways. Eight at most.
- Cell: avatar 64, centred; 6 pt; the name in `.footnote.weight(.medium)`, primary, centred. The name is always the whole name and wraps at spaces onto as many lines as it needs ("Dr. Lee’s" / "office").
- **Fit is measured, not guessed.** If any pinned name has a single word wider than its column, the grid uses three columns (118 pt each at 402). If a word is still too wide, or the text size is an accessibility size, the pinned people are drawn as ordinary rows instead (avatar 36, name wrapping) under a header "Pinned". No name is ever shortened, shrunk or cut.
- Count badge at the avatar's top-trailing edge (offset 4 right, 2 up), only when something is open between you: promises you made them + things you are waiting on from them + an open call-back + 1 if they asked a question you have not answered. Nothing else is drawn on a face: no time, no camera, no kind badge.
- **Who is pinned.** You choose. The first time, the brain pins the family you actually text (four at most), topped up to three with whoever you text most. People who are only mentioned are never pinned for you. After that first time the brain never changes your pins. Order is the order pinned and does not move from day to day. In the demo that is Sarah and Family group.
- Tap: the person's page. Touch and hold: Unpin, Message, Call, Ask About Sarah, Rename or Merge…, Remove… (only the ones that apply). Pin and Unpin live in two places only: this menu and the "⋯" menu on the person's page.
- Accessibility: each face is a button labelled "Sarah, 2 open" (keeps the " open" the iPad screenshot test looks for, and still begins with "Sarah" for the iPhone test). Identifier `people-grid` stays on the list.
- Nobody pinned: no grid; the list starts at y 118.

**Needs Attention (header y 230).** The name, snooze, dismiss and undo are unchanged. Shown only when there is something and search is empty.
- Header "Needs Attention" + the number of rows.
- One card, three rows at most. With more, a last row "Show All 5" (`.body`, link ink, 44 pt, identifier `attention-all`) opens the rest in place.
- Row: avatar 36 (no badge); title `.body`, wraps; meta; one capsule button. Beside a button the text column is about 216 pt. A second title line makes the row 78 pt, a third 100.
- **The button does its word. Tapping the row opens the person's page. No button repeats the row tap.** If the verb is impossible (no number to call or text), the row has no button, only a chevron.

| Order | Kind | Title | Meta | Button | What the button does |
|---|---|---|---|---|---|
| 1 | a date today, tomorrow or in 2 days | "Sarah’s birthday tomorrow" | "Jan 4", or "Jan 4 · 1 gift idea" | Gifts | opens the Gifts sheet (3.5) |
| 2 | call-back (new) | "Call back Dr. Lee’s office" | "Missed call · 36 min ago" | Call | dials the number the call came from |
| 3 | reply | the question, in curly quotes | "Sarah asked · 2 h ago" | Reply | opens your Messages thread with Sarah |
| 4 | promise, late (new) | "Send Sarah the photos" | "2 days late · You promised" ("2 days late" in red ink, "You promised" in teal ink) | Done | marks it done, with Undo |
| 5 | waiting, late | "Babysitter answer" | "2 days late · Waiting on Sarah" ("2 days late" in red ink) | Text | opens your Messages thread with Sarah |
| 6 | a date 3 to 14 days away | "Sarah’s birthday in 9 days" | "Jan 4" | Gifts | opens the Gifts sheet |
| 7 | keep in touch | "Call Jen" | "Talked 3 weeks ago" | Call | dials |

  - The order above is the ranking. Because a date within two days is first, three unanswered questions can no longer hide "Sarah’s birthday tomorrow" behind "Show All".
  - **A question is shown short.** The brain sends the last sentence of the text that ends in "?" (that is the actual ask), at most 80 characters, never cut mid-sentence. At 216 pt that is three lines at worst. If the question sentence is longer than 80 characters the title is "Sarah asked you something" instead. The whole text is on the Message page, one tap away from her page. A 120-character text therefore costs the queue 56 to 100 pt, not 240.
  - An item title that would need a third line shows the brain's short title instead (21 characters or fewer, `TitleForms.swift`).
  - Strings are composed on the device from fields the brain sends (name, days, title), so each client can lay them out and VoiceOver can speak them properly. Because the app composes them, it also keeps what belongs together on one line when a title has to wrap: a count phrase ("in 9 days") and a short name are not split when the unbroken phrase fits the line, so a narrow column reads "Sarah’s birthday" / "in 9 days" and "Call back" / "Dr. Lee’s office", not the awkward break in `63-ipad-people.png`.
  - **What belongs here.** Everything you owe a person that has slipped or is waiting on you, even when Today also lists it. A missed call and a late promise both appear on Today as well (`02-today.png` shows "Call back Dr. Lee's office"). Marking either done in one place clears it in both. A promise that is due today but not yet late is not shown here. Snoozing a row hides it in People only; the to-do stays on Today.
  - Swipe left: "Snooze" (`moon.zzz`, 3 days) and "Dismiss" ("Not This Time" for keep in touch). Touch and hold: Snooze ▸ Tomorrow / In 3 Days / Next Week, Dismiss. Same `NudgeMenu` and undo toast as today. Identifier `attention-<kind>` stays on the button.
  - After you tap Reply, Text or Call the row simply stays until the brain sees that you answered or called. There is no hidden timer.

**Everyone Else (header 24 pt below).** Everybody who is not pinned, in one card with no sub-sections.
- The header reads "Everyone Else" when there are faces above, "Everyone" when nobody is pinned, and is left out when the list is the only thing on the page.
- Row: avatar 36; name `.body`, wraps; caption; trailing "1 open" (`.subheadline`, meta colour, only when something is open between you) and `chevron.right` (`.footnote.weight(.semibold)`, tertiary).
- **Caption, one rule.** Up to two parts joined by " · ": who they are, then when. If both do not fit on one line the second part moves to its own line. Nothing is dropped.
  - Who they are: the relationship the brain learned, short form (the text before " (", when that is 16 characters or fewer: "Brother-in-law", "Piano teacher"). If there is none, or it is longer, the brain's own group for them as one word: "Family", "Friend", "School", "Provider", "Group chat". If neither, nothing.
  - When: a date in the next 30 days ("Birthday in 12 days"); otherwise "Talked 3 days ago" for people you text; otherwise nothing.
  - The word "Mentioned" is gone. Someone who phoned was never "mentioned", and the word explained the app rather than the person. A row with no caption is a 44 pt one-line row.
- Order: people you text, most recent first; then people you do not text, those with something open first, then A to Z. People you do not text fold after five behind "Show All 23".
- Tap: the person's page. Touch and hold: Pin to Top, Message, Call, Ask About Jen, Rename or Merge…, Remove…. There are no swipes on a person row, so a slip of the thumb can never dial or remove. With eight pinned, "Pin to Top" is dimmed.

**End of page.** 68 pt of clear room above the home indicator area, then the bar (3.11).

### 3.2 Search

```
| ( Search: pott|                     ) ( Cancel )   |
|                                                    |
| +------------------------------------------------+ |
| | (ph)  Sarah                                  > | |
| |       Wife                                     | |
| +------------------------------------------------+ |
```

- Tapping the search button puts the system search field where the title row was (prompt "Search"), keyboard up, bottom bar hidden as it already is with the keyboard.
- Results are one flat card of person rows, pinned people included, matched on name, Contacts name and relationship (what search covers today). Needs Attention is hidden while searching.
- No match: the system "No Results for “pott”" with one neutral capsule, "Ask Your Brain", which opens Ask with the typed text. Today the list just goes blank.
- Second batch (section 9, decision 4): search also finds what is known about people ("pottery" finds Sarah, caption "Likes pottery").
- Build note: the hidden-at-rest field is done with our own state (the `.searchable` modifier is attached only while searching). If that misbehaves on iOS 26 the fallback is today's always-visible field, which costs 55 pt and changes nothing else.

### 3.3 A person's page (Sarah)

```
+----------------------------------------------------+
| 9:41                                      wifi bat |
| ( < )                                      ( ... ) | y 62-106
|                                                    |
| (photo)   Sarah                                    | y 114-178  avatar 64 · name .title bold (28)
| (     )   Wife · Talked 21 min ago                 |            subheadline, meta colour
|                                                    |
|    (msg)       (phone)      (ask)       ( + )      | y 194-242  circles 48 pt
|   Message       Call         Ask         Add       | y 246-264  footnote
|                                                    |
| Between You  2                                     | y 288-313
| +------------------------------------------------+ |
| | ( o )  Send Sarah the photos                   | | y 321-377  first thing to do: 37 % down
| |        Today · You promised                    | |            (today: y 633, 72 %)
| | ---------------------------------------------- | |
| | ( o )  Babysitter answer                       | | y 377-433
| |        Expected Mon, Dec 28 · Waiting          | |
| +------------------------------------------------+ |
|                                                    |
| Coming Up                                          | y 457-482
| +------------------------------------------------+ |
| | [cal]  Soccer practice                         | | y 490-546
| |        Today · 11:00 PM                        | |
| | ---------------------------------------------- | |
| | [cal]  Dentist                                 | | y 546-602
| |        Mon, Dec 28 · 3:30 PM                   | |
| | ---------------------------------------------- | |
| | [gift] Birthday                      ( Gifts ) | | y 602-658
| |        Jan 4 · In 9 days                       | |
| +------------------------------------------------+ |
|                                                    |
| To-Dos  7                                          | y 682-707
| +------------------------------------------------+ |
| | ( o )  Pack a bag for the kids                 | | y 715-771
| |        Earlier today                           | |
|  +----------------------+                  +----+  | y 782-838  glass bar over the list;
|  | today PEOPLE lists set|  (rows carry on  | +  |  |            rows stay visible beneath it
|  +----------------------+   beneath)       +----+  |
+----------------------------------------------------+
```

Today's "Open Between You 11" is 1 promise + 1 waiting-on + 2 events + 7 other to-dos. They become "Between You 2", two event rows in Coming Up, and "To-Dos 7". Each is listed once.

Further down (same page, demo data):

```
| ( < )             (s) Sarah                ( ... ) |  name joins the bar once the header is gone
|                                                    |
| | ( o )  Pay the water bill                      | |
| |        Today · 5:00 PM                         | |
| | ( o )  Pick up eggs                            | |
| |        Tomorrow                                | |
| | ( o )  Do our taxes                            | |
| |        Fri, Jan 1                              | |
| | ( o )  Pick up milk                            | |
| | Show All 7                                     | |
| +------------------------------------------------+ |
|                                                    |
| Gift Ideas                                         |
| +------------------------------------------------+ |
| | Likes                                          | |
| | Insulated water bottles · Pottery              | |
| | ---------------------------------------------- | |
| | +  Add Idea                                    | |
| +------------------------------------------------+ |
|                                                    |
| About                                         Edit |
| +------------------------------------------------+ |
| | Loves the outdoors and good coffee.            | |
| | Relationship                              Wife | |
| | Birthday                                 Jan 4 | |
| | Keep in Touch                              Off | |
| | +  Add a Date                                  | |
| +------------------------------------------------+ |
|                                                    |
| Things to Remember  1                              |
| +------------------------------------------------+ |
| | Ring size 6 *                                  | |
| | +  Add                                         | |
| +------------------------------------------------+ |
|                                                    |
| Saved  1                                           |
| +------------------------------------------------+ |
| | [bkmk] Taqueria El Sol on Main St              | |
| |        Places to try                           | |
| +------------------------------------------------+ |
|                                                    |
| History                                            |
| +------------------------------------------------+ |
| | Today                                          | |
| | [msg]  “Alex's brother is really into fly    > | |
| |        fishing now”                            | |
| |        2:27 PM · * Added Loves fly fishing     | |
| | [msg]  “The gutters are overflowing again”   > | |
| |        2:22 PM · * Added Clean the gutters     | |
| | [msg]  “we should do our taxes before the    > | |
| |        end of the month”                       | |
| |        2:17 PM · * Added Do our taxes          | |
| | [msg]  “maybe get the plumber to look at     > | |
| |        the sink”                               | |
| |        2:12 PM · To Review                     | |
| | [msg]  “Dentist moved to Thursday 3:30”      > | |
| |        2:02 PM · * Added Dentist               | |
| |   … five more rows …                           | |
| | Show Earlier                                   | |
| +------------------------------------------------+ |
|          (68 pt of clear page, then the bar)       |
* = the small sparkle the app already uses for "made by your brain".
```

(Lines between rows are left out of this sketch to save space. The times follow the demo seed: one text every five minutes, the newest at 2:27 PM.)

**Toolbar (y 62–106).** System back circle at the left. At the right `ellipsis`, label "More", identifier `person-menu`: "Pin to Top" or "Unpin", "Choose Photo…", "Remove Photo" (only when you set one), "Rename or Merge…" (exact text kept; the UI test taps it), a divider, "Remove…" (red, identifier `person-remove`). Once the header has scrolled away the bar shows a 20 pt avatar and "Sarah" (`.headline`); if the name does not fit whole it shows the avatar alone.

**Header (y 114–178).** Clear background. Avatar 64 at x 16, no camera badge, not a button. 14 pt, then the name in `.title.weight(.bold)` (28 pt; today's size, so it stays clearly larger than the 20 pt section headers), wrapping to as many lines as it needs, never shrinking. Caption in `.subheadline`, meta colour: "Wife · Talked 21 min ago" on one line, or "Wife" then "Talked 21 min ago" on two when they do not fit. The relationship here is the full text: "Brother-in-law (Sarah’s brother)".

**Actions (y 194–264).** The four blue tiles become the row every iPhone contact card has: up to four 48 pt circles, each centred in one of four 86.5 pt columns (the same grid as the faces), with a one-word `.footnote` label 4 pt beneath in primary colour.
- `message.fill` "Message": accent fill, white symbol. The page's one tinted control. Opens Messages.
- `phone.fill` "Call" (`envelope.fill` "Mail" when the handle is an email address): `tertiarySystemFill` circle, primary symbol.
- `sparkle.magnifyingglass` "Ask": same neutral circle; identifier `person-ask`; opens Ask.
- `plus` "Add": same; identifier `person-add`; opens Capture seeded "For Sarah: ".
- Someone with no number, or a group chat, has two (Ask, Add) in the first two columns, neither tinted.
- When the four labels do not fit their columns (large text, a narrow window) the row becomes a 2 × 2 grid with each label beside its circle. Chosen by measuring.
- The round + in the bottom bar is not changed by being on a person's page. "Add" is the way to add something for Sarah.

**Between You (header y 288).** Only what the two of you owe each other, in this order: a question of theirs you have not answered, a call to return, your promises, what you are waiting on. Not drawn when empty.
- Unanswered question: icon tile `bubble.left.fill` (meta-colour glyph on `tertiarySystemFill`); the short question in curly quotes, `.body`; meta "Asked 2 h ago"; button "Reply" (opens the thread). Row tap: the Message page (3.6).
- Call to return: red-ink ring; "Call back Dr. Lee’s office"; meta "Missed call · 36 min ago"; button "Call" when the number is known.
- Promise: teal-ink ring; "Send Sarah the photos"; meta "Today · You promised" ("You promised" in teal ink; a late one reads "2 days late · You promised" with the first part in red ink).
- Waiting-on: orange ring (the shared stroke colour); "Babysitter answer"; meta "Expected Mon, Dec 28 · Waiting".
- Ring: done, with the undo toast. Row: the item's Details sheet. Swipe right: Done. Swipe left: Later, Delete. Touch and hold: the same, then the full item menu. All of this exists today; rows become real buttons for VoiceOver.
- Five rows, then "Show All 8" (identifier `person-open-all`); six or fewer are all shown.

**Coming Up (y 457).** Events with them that have not happened yet, and their dates in the next 30 days, soonest first. Three rows, then "Show All 5". Not drawn when empty.
- Event: neutral tile (`tertiarySystemFill`, primary glyph) with `calendar`; title `.body`; meta "Today · 11:00 PM" or "Mon, Dec 28 · 3:30 PM". Tap: the event's Details sheet. These rows do nothing today.
- Date: pink tile with `gift.fill` (`heart.fill` for an anniversary, `calendar.badge.clock` for anything else); "Birthday"; meta "Jan 4 · In 9 days"; button "Gifts". The row and the button both open the Gifts sheet, because for a date the row and the button mean the same thing.
- An event is listed here and not again under To-Dos.

**To-Dos (y 682).** Every other open to-do tied to them. The shared item row. Dated ones first, soonest first, then undated ones, newest first. Five rows then "Show All 7"; six or fewer are all shown (today's rule). A late one shows its "when" in red ink ("Earlier today", the wording Today uses).

**Gift Ideas.** Drawn when there is an idea, a like, something given, or a date within 30 days. The count is the number of open ideas; with none there is no count.
- Idea (none for Sarah in the demo; "Kindle Paperwhite" appears here once approved in Review): pink-ink ring; title; meta "Sarah said · Today". Tapping the ring marks it given. This is new: gift rows have no ring today. Row: Details.
- "Likes": the label in `.subheadline`, meta colour, over the likes as plain wrapping `.body` text joined by " · ", each with a capital first letter: "Insulated water bottles · Pottery". This is what About mislabels "Gift Ideas" today. (No chips: plain text wraps cleanly however long a like is.)
- "Given 2" (only when there are given gifts): a row that opens in place to "Scarf" / "Given · Tue".
- Last row "Add Idea" (`plus`, link ink): Capture seeded "Gift idea for Sarah: ".

**About.** Header with "Edit" at the right (`.subheadline.weight(.medium)`, link ink, inside a 44 × 44 hit area, identifier `about-edit`), which opens Edit Details (3.7). Not drawn for group chats.
- The summary sentence first, `.body`, whole.
- "Relationship" / "Wife"; "Also Called" / other names. Label `.body` primary at the left, value `.body` in meta colour at the right. When both do not fit on one line the value moves under the label and wraps.
- One row per date: "Birthday" / "Jan 4". The countdown lives in Coming Up only. A date you added swipes left to "Remove". Where a date came from ("From Contacts") is shown in Edit Details, which is also where you see that a Contacts date cannot be removed here.
- "Keep in Touch" / the current choice. The whole row is a menu: Off, Every Week, Every 2 Weeks, Every Month, Every 3 Months (identifier `person-cadence`; saves at once with the existing toast). It is our own menu row, not the system picker, so "Every 3 Months" moves under the label when it does not fit and is never cut. Hidden for someone with no number.
- Last row "Add a Date" (`plus`, link ink, identifier `person-add-date`): the existing What / When / Every Year sheet. One tap, as today.
- A value that is not set shows a link-ink "Add" in its place ("Relationship  Add"), which opens Edit Details at that field. A new person's page shows what can be filled in without a sentence of explanation.

**Things to Remember.** One list for the two places facts live today: what the brain learned ("Ring size 6") and notes you saved. `.body`, wrapping fully. A learned fact carries the small `sparkle` after its text (VoiceOver: "learned from messages"). When the same fact is in both places it is shown once (compared ignoring case and punctuation; the saved note wins because it knows where it came from). Tap a note: Details. Tap a learned fact: Edit Details at that line. Last row "Add" (`plus`, link ink): Capture seeded "Remember about Sarah: ". Five rows, then "Show All 12".

**Saved.** Only when other saved things are tied to them ("Taqueria El Sol on Main St" / "Places to try"). Three rows, then "Show All".

**History** (was Timeline; absorbs Done Lately). One card. Day names ("Today", "Yesterday", "Mon, Dec 21") are captions inside it, `.subheadline.weight(.semibold)`, meta colour, the same for every day.

| Row | Lead tile (neutral unless noted) | Title | Meta | Tap |
|---|---|---|---|---|
| A text of theirs or yours | `bubble.left.fill` theirs, `bubble.right.fill` yours | the text in curly quotes, `.body` | "2:17 PM · Added Do our taxes" (with the sparkle before "Added"); "Added 2 things" when it made more than one; "2:12 PM · To Review" when it is waiting for your yes; just "2:22 PM" when it made nothing | the Message page (chevron) |
| Something about them that came from someone else's text | `sparkle` | the item ("Loves fly fishing") | "From Sarah · 2:27 PM" | the Message page (chevron) |
| Something you added yourself | `plus` | the item | "You added · 1:40 PM" | the item's Details |
| An event that did not come from a text | `calendar` | the event | "Event · Today, 11:00 PM" (its own time, not when it was added) | the event's Details |
| Done | `checkmark` in green ink | the item, in meta colour | "Done · Tue" | the item, where it can be reopened |

- One row per text, not one per thing it made. The meta line wraps when it is long; nothing is dropped.
- A long text shows its opening sentences, whole, up to about 120 characters, always ending at the end of a sentence; the Message page has all of it. A single sentence longer than that is shown whole.
- Ten rows, then "Show Earlier" (20 more each time).
- Measured on the demo: Sarah's history is 26 rows today (14 texts plus 12 separate "Added" and "Event" rows, about 1,660 pt). It becomes 14 rows (about 980 pt). The first ten rows are taller than today's first ten (about 740 pt against 640) because each carries a whole quote and what it made, but they cover ten texts where today's ten cover five.

### 3.4 Someone you do not text

Nick (only ever mentioned):

```
| ( < )                                      ( ... ) |
|                                                    |
| ( N )     Nick                                     |
| (   )     Brother-in-law (Sarah’s brother)         |
|                                                    |
|    (ask)        ( + )                              |
|     Ask          Add                               |
|                                                    |
| Gift Ideas                                         |
| +------------------------------------------------+ |
| | Likes                                          | |
| | Fly fishing gear                               | |
| | +  Add Idea                                    | |
| +------------------------------------------------+ |
|                                                    |
| About                                         Edit |
| +------------------------------------------------+ |
| | Relationship                                   | |
| | Brother-in-law (Sarah’s brother)               | |
| | Also Called                     Alex’s brother | |
| | +  Add a Date                                  | |
| +------------------------------------------------+ |
|                                                    |
| Things to Remember  1                              |
| +------------------------------------------------+ |
| | Loves fly fishing                              | |
| | +  Add                                         | |
| +------------------------------------------------+ |
|                                                    |
| History                                            |
| +------------------------------------------------+ |
| | Today                                          | |
| | [*]   Loves fly fishing                      > | |
| |       From Sarah · 2:27 PM                     | |
| +------------------------------------------------+ |
```

No Message, no Call, no Keep in Touch. Sections appear as they gain content. There is no "Nothing learned yet" line and no "Mentioned".

Dr. Lee’s office: header "Dr. Lee’s office" / "Provider"; actions Ask and Add; "Between You 1" with the call-back row and its "Call" button; History with the missed call.

### 3.5 Gifts sheet (new)

Opened by every "Gifts" button (Needs Attention, Coming Up).

```
|  ---                                               |  grabber; medium and large detents
| Gifts for Sarah                             ( x )  |
| +------------------------------------------------+ |
| | [gift] Birthday                                | |
| |        Jan 4 · In 9 days                       | |
| +------------------------------------------------+ |
| +------------------------------------------------+ |
| | Likes                                          | |
| | Insulated water bottles · Pottery              | |
| | ---------------------------------------------- | |
| | +  Add Idea                                    | |
| +------------------------------------------------+ |
| +------------------------------------------------+ |
| | (ask)  What would Sarah like as a gift?        | |  runs Ask with that question
| +------------------------------------------------+ |
```

Inline title "Gifts for Sarah"; close button labelled "Close". The middle card is the same view as the Gift Ideas card on her page (so ideas, once there are any, appear above "Likes" with their rings). The last row reuses the first suggestion Ask already offers. This is what makes "Gifts" an action of its own and not a second way to open the page.

### 3.6 The Message page, tidied

History rows open the page they open today (`17-message.png`), reorganised so the plain parts come first. It stays a page, not a new sheet, so "Waiting for You" (Add / Skip) and the "⋯" menu (Undo Everything, Retry, Edit & Reprocess) keep working exactly as now.

```
| ( < )               Message                ( ... ) |
| +------------------------------------------------+ |
| | (ph)  Sarah                                    | |
| |       Today at 2:27 PM                         | |
| | ---------------------------------------------- | |
| | Alex's brother is really into fly fishing now  | |  .body, whole, selectable
| +------------------------------------------------+ |
|                                                    |
| Made From This                                     |  (was "What It Made")
| +------------------------------------------------+ |
| | [note] Loves fly fishing                       | |
| |        Things to remember · Nick               | |
| +------------------------------------------------+ |
| +------------------------------------------------+ |
| | Reply                                          | |  link ink; opens the thread
| | ---------------------------------------------- | |
| | How It Was Handled                           > | |  "Why" and the steps, one tap in
| +------------------------------------------------+ |
```

- "Made From This" is left out when the text made nothing. A text still waiting for your yes shows "Waiting for You" with the proposal and the existing Add and Skip buttons in its place.
- "Reply" appears for a text from someone you can message.
- "How It Was Handled" opens a page holding what is on the screen today: "Why", the steps (Received, Allowlist, Gate …), "Sent to the Mac", "Last Error". Opened from Settings → Activity, the page shows those sections inline as it does now; only the People path tucks them away.

### 3.7 Sheets that change

- **Ask** (`39-ask-person.png`). The 56 pt photo and the second "Ask About Sarah" heading go; the bar title, now "Ask About Sarah" in Title Case, is the only title and the four suggestions move up about 110 pt. The field's placeholder becomes "Ask about Sarah" (no "…"). The close button keeps the label "Close" (the test uses it). Under each answer, the items and texts it used are listed as tappable rows; the data already arrives and is never drawn.
- **Rename or Merge** (`38-rename-merge.png`). Title, "Cancel" and "Save" unchanged. A section "Name" with the field (identifier `rename-field`). Then one row, "Merge Into…" with a chevron, opening a searchable list of people (never group chats; identifier `person-picker`; names in primary colour, not blue). Picking someone asks once: "Merge Sarah into Nick?" with "Merge" (red) and "Cancel". The sentence "Pick an existing name to merge them." goes.
- **Edit Details** (was the About sheet). One form: "Relationship"; "Also Called"; "Likes" (one per line); "Things to Remember" (one per line); "Dates" (each with its day; a Contacts date shows "From Contacts" and has no remove; "Add a Date" at the end). "Cancel" / "Save". Opens at the field that was tapped. No footers.
- **Add Someone.** Photo 80, the name wrapping, "From Contacts", "Show As", "Watch Texts From", "This Is Me". The footer "For notes you text yourself." and the words "photo included" go. Identifier `add-person-confirm` kept.
- **Add a Date.** Unchanged except "Every year" becomes "Every Year".
- **Remove.** Unchanged: it is short, safe and says so.

### 3.8 States

| State | People tab | Person page |
|---|---|---|
| Nobody yet | `person.2`, "No One Yet", one prominent capsule "Add Someone". The line "Tap + to add someone from Contacts." goes (there are two pluses on screen). | — |
| Nothing needs you | The header and card are simply absent. No "All caught up" banner. | Between You is absent; the page starts at Coming Up, or About. |
| One person | One face under the title (88 pt, no header), or one row under no header. Today the same person costs 186 pt. | One-row cards, no "Show All". |
| 50 people, 12 things | Up to eight faces in two rows. Needs Attention stays three rows + "Show All 12", so it can never push people off the screen. Everyone Else by most recent, with people you do not text folded after five. Search reaches anyone in one tap and a few letters. | Between You 5, Coming Up 3, To-Dos 5, Things to Remember 5, Saved 3, History 10, each with "Show All" or "Show Earlier". |
| A 60-character to-do title | In Needs Attention it would need a third line, so the brain's short title (21 characters or fewer) is shown, whole. | In a 290 pt row it wraps to two whole lines. |
| A 120-character question | The short question (80 characters or fewer): at most three lines, a 100 pt row. | Same short question in Between You; the whole text on the Message page. |
| A long name | Under a face: wraps at spaces; one word too wide for the column switches the grid to three columns, then to rows. In a row: wraps. | Wraps beside the photo at 28 pt bold. In the bar after scrolling: the avatar alone. |
| Loading, first time | The real layout in placeholder grey (`.redacted`): four circles, two rows, three rows. No centred spinner. | Name, photo and caption straight from the row that was tapped; placeholder cards below. |
| Loading, later | The saved copy at once, refreshed in place. | The same; the person page gets a saved copy for the first time. |
| Cannot load | `wifi.exclamationmark`, "Can’t Load People", "Try Again". The raw error text is not shown. | "Can’t Load Sarah", "Try Again". If they were merged or removed on another device: "No Longer Here", "Back to People". |
| Offline with a saved copy | The existing strip: "Offline · Saved 2:41 PM" and "Retry"; when both do not fit, the time moves to a second line. Reply and Call still work; Done, Snooze and Pin are dimmed. | Same strip; rings and Edit dimmed. |
| Search, no match | "No Results for “pott”" + "Ask Your Brain". | — |
| Dark Mode | Page `#000000`, cards `#1C1C1E`. Buttons are white text on neutral fill, so no tinted pill can fail contrast (today's "Gifts" is 3.9:1 in Dark). Monogram discs are `#636366`, no longer the brightest thing on a black screen. The badge inverts (white, black digits). | The Message circle is the only saturated object. Washes use 26 % where Light uses 15 %. |
| Larger text, up to the biggest standard size | Faces: the measured rule (four columns, three, then rows). Queue rows: the button moves under the text when a title would need a third line beside it. | Actions: 2 × 2 when the labels do not fit. Header count wraps under its title. |
| Accessibility text sizes (AX1 to AX5) | Faces are always rows under "Pinned". Queue rows stack: text, then the button full width, 44 pt tall. "1 open" moves under the caption. | Photo above the name; actions 2 × 2 with each label beside its circle; About values under their labels; rings keep a 44 pt target. |

### 3.9 No cut-off text: the rules, and how they are checked

| Text | Rule |
|---|---|
| Names in rows, on the person header, in sheets | wrap; no line limit, no shrinking |
| Name under a face | whole, wrapping at spaces; the grid goes 4 columns → 3 columns → rows when a word does not fit |
| Name in the bar after scrolling | avatar + name, else the avatar alone |
| Row captions | two parts; the second moves to its own line; nothing dropped |
| Needs Attention title | wraps to two lines; a to-do that would need three shows its short title; a question is the short question |
| To-do titles in person cards | wrap |
| Texts in quotes | whole sentences (see History); the full text on the Message page |
| About values, Keep in Touch | move under their label and wrap |
| Likes | plain wrapping text |
| Header + count + action | the count wraps under the title |
| Button labels | fixed single words: Reply, Call, Done, Text, Gifts |
| Offline strip | the time moves to a second line |

The only "…" left on a People screen is the platform's own mark on a menu command that opens a dialog ("Rename or Merge…", "Remove…", "Choose Photo…") and on a button while it works ("Removing…").

**How this is checked.** A UI test cannot see truncation: it reads the string, not the drawn letters (today's cut "… · men…" would pass). So the check is four things that can:

1. **A source check in CI** that fails if `lineLimit(`, `minimumScaleFactor(` or `truncationMode(` appears in the People sources outside a short allow-list (the measuring helpers).
2. **A truncation probe** in test builds: the shared row text view compares the size its text wants with the size it got and, if it was squeezed, exposes an element with identifier `truncated`. The screenshot test asserts that no such element exists on the People tab or a person's page.
3. **Screenshots that provoke it**: the tab and Sarah's page at the largest standard text size, at 320 pt wide, and with a long-name fixture.
4. **The brain's short titles never add "…"**: `short.py:133-134` does today for one very long word; it will return the tiny form, or nothing, in that case.

### 3.10 Accessibility

**VoiceOver.**
- A face: "Sarah, 2 open", button.
- A Needs Attention row reads who first, then what: "Dr. Lee’s office, missed call 36 minutes ago". Activating it opens the person. Its button is a separate element with a full label: "Call Dr. Lee’s office", "Gifts for Sarah", "Reply to Sarah", "Mark Send Sarah the photos done". Snooze and Dismiss are custom actions on the row.
- Short times are spoken in full: "2 h ago" is read "2 hours ago".
- A person row: "Nick, Brother-in-law", button. With something open: "Dr. Lee’s office, Provider, 1 open".
- Action circles: "Message Sarah", "Call Sarah", "Ask about Sarah", "Add for Sarah".
- A learned fact: "Ring size 6, learned from messages".

**Settings the screens respect.**
- Reduce Motion: the bar's collapse and "Show All" opening cross-fade and do not slide.
- Reduce Transparency: the bar turns opaque; the 68 pt end padding already keeps the last row clear of it.
- Increase Contrast: ink colours and system secondary switch to their high-contrast variants, card separators use `opaqueSeparator`.
- Text size: see the two rows in 3.8. The accessibility layout starts at AX1.
- Targets: every control has a 44 × 44 hit area, including "Edit" beside a header and the 24 pt rings.

**Contrast, by role** (WCAG ratio; 4.5 is the bar for text, 3.0 for symbols and ring strokes):

| Role | Light value | on card `#FFFFFF` | on page `#F2F2F7` | Dark value | on card `#1C1C1E` |
|---|---|---|---|---|---|
| Primary text | `#000000` | 21 | 18.8 | `#FFFFFF` | 17 |
| Meta text (system secondary) | about `#8A8A8E` | 3.4 | 3.1 | about `#98989F` | 5.9 |
| Teal ink ("You promised", promise ring) | `#007A87` | 5.1 | 4.6 | `#40C8E0` | 8.6 |
| Red ink ("2 days late", call-back ring) | `#D70015` | 5.4 | 4.8 | `#FF6961` | 6.0 |
| Orange stroke (waiting ring; a ring, never text; the Lists spec's value) | `#D97800` | 3.2 | — | `#FF9F0A` | 8.3 |
| Pink ink (gift ring, gift glyph) | `#D30F45` | 5.4 | 4.8 | `#FF6482` | 6.0 |
| Green ink (done) | `#1E7B34` | 5.3 | 4.8 | `#30D158` | 8.4 |
| Link ink ("Show All 7", "Edit", "Add Idea", "Reply" row) | `#0066CC` | 5.6 | 5.0 | `#4DA3FF` | 6.5 |
| Capsule button label | primary on `tertiarySystemFill` | 15 or better | — | same | 13 or better |
| Monogram initials | white on `#6C6C70` | 5.2 | — | white on `#636366` | 6.0 |
| Face badge | `#FFFFFF` on `#000000` | 21 | — | `#000000` on `#FFFFFF` | 21 |
| Message circle | white symbol on accent `#0088FF` (a symbol, not text) | 3.5 | — | same | 3.5 |

Today's lowest are 2.0 (initials), 2.2 (teal words), 2.6 (tile labels) and 2.8 ("Gifts"). In this design every coloured word, button label, initial and badge is 4.5 or better, and every symbol and ring is 3.0 or better. **The one thing below 4.5 is meta text**, which stays system secondary so People looks the same as Today, Lists and the rest of iOS (3.4 on cards, 3.1 on the page; Increase Contrast raises it). Darkening it for the whole app (primary at 62 % gives 6.0 or better everywhere) is a one-token change worth making for all three sections together; it is not done in People alone.

### 3.11 Bottom bar and scrolling

- Both screens stay one vertical `List` with `.underPhoneBar()`. There is no sideways scroller in People, so nothing can confuse the bar's collapse.
- Content scrolls beneath the bar and nothing is drawn behind the glass: the gradient and solid block at `SecondBrainApp.swift:303-314` are deleted and the bottom scroll edge effect is switched off (`scrollEdgeEffectHidden(true, for: .bottom)`). Rows are readable through the capsule, through the + circle and in the gap between them. Today Nick's row dissolves there.
- End padding is one number for the whole app: 68 pt above the bottom safe area (56 glass + 2 lift + 10 air), the same expanded or collapsed. The last row comes to rest 10 pt above the bar. People adds no spacer of its own.
- Collapsed (after 28 pt of scrolling down): the People icon in a 56 pt circle at the left, + at the right, 250 pt of list between them.
- The top edge keeps the system's own effect under the title row.

### 3.12 Second batch on iPhone

Two additions, held for a follow-up release if you agree (decision 4). Neither changes anything above.

- **Birthdays & Dates.** A one-row card 12 pt under Everyone Else (pink tile, `gift.fill`, "Birthdays & Dates", chevron), shown when anyone has a date. It opens a page listing every date for the next twelve months, grouped by month ("January": "Sarah’s birthday" / "Jan 4 · In 9 days", with "Gifts" inside 30 days; other rows open the person). The brain already works these out a year ahead and the app ignores them after 30 days.
- **Search inside what you know.** Search also matches likes, facts, gift ideas and dates, and the caption shows the matching line whole: "Likes pottery", "Ring size 6", "Birthday · Jan 4".

---

## 4. Final spec — iPad, Windows, Widgets

### 4.1 iPad

The CI iPad is an 11-inch in landscape, 1210 × 834 pt: app sidebar 280, People column 350, detail pane 580 (measured from `64-ipad-person.png`). That is what the first sketch shows, and it is one column of cards, because two columns do not fit in 580 pt without squeezing every line.

```
+ sidebar 280 --+ People 350 ----------------+ detail 580 -----------------------------+
| Second Brain  | People      (search)(add)  |                                 ( ... ) |
|               |                            | (photo)  Sarah                          |
|  Today        | ((ph))2  (ooo)             | ( 80  )  Wife · Talked 21 min ago       |
| [People]      |  Sarah   Family            |                                         |
|  Lists        |          group             | (Message) ( Call ) ( Ask ) ( Add )      |
|  Review     2 |                            |                                         |
|  Settings     | Needs Attention  2         | Between You  2                          |
|               | +------------------------+ | +-------------------------------------+ |
| SAVED LISTS   | |(DL) Call back  ( Call )| | | ( o )  Send Sarah the photos        | |
|  Things to    | |     Dr. Lee’s office   | | |        Today · You promised         | |
|  remember   1 | |     Missed call ·      | | | ( o )  Babysitter answer            | |
|  Places to    | |     36 min ago         | | |        Expected Mon, Dec 28 · Waiting| |
|  try        1 | |------------------------| | +-------------------------------------+ |
|               | |(ph) Sarah’s birthday   | |                                         |
| PEOPLE        | |     in 9 days (Gifts)  | | Coming Up                               |
|  Sarah        | |     Jan 4              | | +-------------------------------------+ |
|  Family group | +------------------------+ | | [cal]  Soccer practice              | |
|               |                            | |        Today · 11:00 PM             | |
|               | Everyone Else              | | [cal]  Dentist                      | |
|               | +------------------------+ | |        Mon, Dec 28 · 3:30 PM        | |
| ( Ask your    | |(DL) Dr. Lee’s   1 open>| | | [gift] Birthday           ( Gifts ) | |
|   brain  ⌘K ) | |     office             | | |        Jan 4 · In 9 days            | |
| ( + Capture ) | |     Provider           | | +-------------------------------------+ |
|               | |(N)  Nick             > | | To-Dos  7                               |
|               | |     Brother-in-law     | | ...                                     |
+---------------+----------------------------+-----------------------------------------+
((ph)) = Sarah's face with the selection ring.
```

When the detail pane is 700 pt or wider (a 13-inch iPad in landscape gives 746; an 11-inch with the sidebar hidden gives 860) the same cards sit in two columns:

```
+ detail, 700 pt or wider ---------------------------------------------------+
|                                                                    ( ... ) |
| (photo)  Sarah                     (Message) ( Call ) ( Ask ) ( Add )      |
| ( 80  )  Wife · Talked 21 min ago                                          |
|                                                                            |
| Between You  2                      Gift Ideas                             |
| +--------------------------------+  +-----------------------------------+  |
| | ( o ) Send Sarah the photos    |  | Likes                             |  |
| |       Today · You promised     |  | Insulated water bottles · Pottery |  |
| | ( o ) Babysitter answer        |  | +  Add Idea                       |  |
| |       Expected Mon, Dec 28 ·   |  +-----------------------------------+  |
| |       Waiting                  |  About                            Edit  |
| +--------------------------------+  +-----------------------------------+  |
| Coming Up                           | Loves the outdoors and good       |  |
| +--------------------------------+  | coffee.                           |  |
| | [cal]  Soccer practice         |  | Relationship                 Wife |  |
| | [cal]  Dentist                 |  | Birthday                    Jan 4 |  |
| | [gift] Birthday      ( Gifts ) |  | Keep in Touch                 Off |  |
| +--------------------------------+  | +  Add a Date                     |  |
| To-Dos  7                           +-----------------------------------+  |
| ...                                 Things to Remember  1 · Saved  1       |
| History  (full width, under both columns)                                  |
+----------------------------------------------------------------------------+
```

- **People column** (300 / 350 / 420 pt, `SplitTab` as now). The iPhone tab as-is. At 350 pt the face columns are 73.5 pt and the avatars 56 pt; "Family group" wraps to two lines by the measured rule. White cards on the page colour with black headers, as on iPhone, not the grey-on-grey of `63-ipad-people.png`. The title row is the same as iPhone: "People" at the left, the search and add circles at the right.
- **Needs Attention in a narrow column.** The button stays beside the text while the title fits in two lines there; when it would need a third line the button moves under the text, full row width. One rule, tested by measuring.
- **Selection.** The chosen person stays highlighted: a 3 pt accent ring around a face (2 pt gap), an accent wash on a row (12 %, 15 % in Dark). On arrival someone is selected, so the detail is never the empty "Pick Someone" pane: the first pinned person, else the first person in Needs Attention, else the first row. In the demo that is Sarah. The placeholder remains only for an empty roster. There is no back button at the root of the detail. If the window becomes narrow enough to turn into a single stack, a person the app selected on its own is cleared, so you land on the list and not on a page you never picked.
- **Detail.** Header: photo 80, name `.largeTitle.bold()` wrapping, caption. The four actions are labelled capsules, 44 pt tall, symbol plus word ("Message" accent with white text; "Call", "Ask", "Add" neutral). They sit on the header's trailing side when there is room and under the name when there is not (at 580 pt they sit under). Under 700 pt: the iPhone order in one column, at most 640 pt wide, centred. At 700 pt and wider: two columns with a 24 pt gutter, left what to do (Between You, Coming Up, To-Dos), right what to know (Gift Ideas, About, Things to Remember, Saved), History full width underneath. The blue tiles of `64-ipad-person.png` (127 pt wide each) are gone.
- **Sheets.** Gifts, Ask and Edit Details are form sheets. The Message page pushes inside the detail pane.
- **App sidebar.** The "PEOPLE" group keeps its name and place and now lists your pins (six at most), so the sidebar and the tab agree on who "your people" are. It does not appear and disappear as you change tabs. The open person is highlighted.
- **Menu bar** (`BrainCommands`). A new Person menu, enabled when a person is open: Message ⇧⌘M, Call, Ask About Sarah… ⇧⌘K, Add To-Do for Sarah… ⇧⌘N, Pin to Top, Rename or Merge…, Remove…. In the existing groups: Find Person ⌘F, Add Someone… ⌥⌘N. None of these collide with shortcuts in use (`IPadShell.swift:175-237`).
- **Keyboard and pointer.** Up and Down move the selection in the column. Return opens the person and never dials or marks anything done. A row's verb is its button (Tab to it, then Space) or the right-click menu. No new shortcut is given to it: ⌘Return already means Item ▸ Mark Done (`IPadShell.swift:200`). Every touch-and-hold menu is also a right-click menu.

### 4.2 Windows

Same sections, same order, same words in sentence case ("Needs attention", "Everyone else", "Between you", "Coming up", "To-dos", "Gift ideas", "Things to remember", "History"). The default window is 1280 × 800: navigation 240, People column 300, detail pane 740.

```
+ nav 240 ---+ People 300 ---------------------+ detail 740 ------------------------------------------+
| Today      | People                          | (ph)  Sarah                    [Remind me] [Add] [⋯] |
| People  <  | [ Search                Ctrl+F ]|       Wife · Talked 21 min ago                       |
| Lists      | (ph)2   (ooo)                   | [ Ask about Sarah                                  ] |
| Review   2 | Sarah   Family                  |  Overview   History                                  |
| Ask        |         group                   |  --------                                            |
|            |                                 | Between you  2              Gift ideas               |
|            | Needs attention  2              | +------------------------+  +----------------------+ |
|            | +-----------------------------+ | | o Send Sarah the photos|  | Likes                | |
|            | |(DL) Call back               | | |   Today · You promised |  | Insulated water      | |
|            | |     Dr. Lee’s office        | | | o Babysitter answer    |  | bottles · Pottery    | |
|            | |     Missed call · 36 min ago| | |   Expected Mon, Dec 28 |  | + Add idea           | |
|            | |                      [Done] | | |   · Waiting            |  +----------------------+ |
|            | |(ph) Sarah’s birthday        | | +------------------------+  About             Edit   |
|            | |     in 9 days               | | Coming up                   +----------------------+ |
|            | |     Jan 4           [Gifts] | | +------------------------+  | Loves the outdoors   | |
|            | +-----------------------------+ | | Soccer practice        |  | and good coffee.     | |
|            | Everyone else                   | | Today · 11:00 PM       |  | Relationship    Wife | |
|            | (DL) Dr. Lee’s office           | | Dentist                |  | Birthday       Jan 4 | |
|            |      Provider · 1 open          | | Mon, Dec 28 · 3:30 PM  |  | Keep in touch [Off v]| |
|            | (N)  Nick                       | | Birthday       [Gifts] |  | + Add a date         | |
| Settings   |      Brother-in-law             | | Jan 4 · In 9 days      |  +----------------------+ |
+------------+---------------------------------+------------------------------------------------------+
```

- **People column, 300 px** (was 280). A real search box (Ctrl+F; filters names and relationships as on iPhone). Pinned faces as a grid of four 61 px columns, avatars 40 px, names 12 px wrapping at spaces, the same count badge; the same measured rule as iPhone (three columns, then rows) when a word does not fit. "Needs attention N" as an ordinary card, not the orange box; each row is title (14 px, wraps), sub-line (12 px, wraps), and one 32 px button at the row's bottom right. "Everyone else" rows are 52 px with the 3 px accent bar on the selected one; the open count joins the caption ("Provider · 1 open").
- **Photos.** Avatars load the same picture the iPhone uses (Windows already loads pictures, `app.rs:1411`). The fallback is the one neutral disc, `#6C6C70` with white initials, replacing the eight tints in `present.rs:425-428` (2.6 to 4.2 contrast with white today).
- **Text wraps.** Every `overflow: elide` in the People components becomes `wrap: word-wrap`; the 110 px cap on the Needs attention sub-line and the 120 / 140-character chops in `app.rs` go. Nothing is under 12 px. "You promised" uses `#007A87` (the theme's teal is 4.0:1 on white).
- **Verbs Windows can really do** (it cannot send an iMessage or place a call):

  | Kind | Button | What it does |
  |---|---|---|
  | call-back, late promise | Done | ticks the reminder that already exists (no second "Call …" reminder is made) |
  | reply, late waiting-on, keep in touch | Remind me | puts "Reply to Sarah" / "Text Sarah" / "Call Jen" on Today, and so on the phone |
  | date | Gifts | selects the person and brings their Gift ideas card into view |

  "2 days late" is written in words as well as in red. Snooze and Dismiss stay in the row's "⋯", always visible, and on right-click.
- **Detail.** Photo 64 px, name 28 px wrapping, caption 14 px. Buttons "Remind me" (was "Check in"), "Add", and "⋯" with Pin to top, Rename or merge…, Remove…. The inline Ask box keeps its place with the placeholder shortened to "Ask about Sarah". The pivot becomes **Overview | History**; About is a card on Overview, not a third tab. Overview is two columns when the detail pane is 700 px or wider (it is at the default window size), one column below that: left Between you, Coming up, To-dos; right Gift ideas, About, Things to remember, Saved. Empty cards are hidden, as on iOS. History uses the per-text rows; a click opens the text with what it made, or the item.
- **Sentences removed**: "When it's been this long, Sarah shows up in Needs attention and Plan my day.", "Nothing learned yet. The nightly job fills this in from your messages.", the long Ask placeholder, and the four empty-card lines ("Nothing open." and so on).
- **Windows gains, to reach real parity** (`docs/PARITY.md` marks these ✅ today although they are missing): photos, search, pins, buttons on Needs attention, Edit details, add and remove a date, Rename or merge with the same confirmation, To-dos, Things to remember and Saved cards.
- **Stays deferred, written under Gaps in the same commit**: Add someone (Windows cannot read Contacts), changing a photo, and Message / Call (already documented).
- **Keys**: Ctrl+F search; Up / Down in the list; Enter opens the person (it never ticks or reminds); Tab reaches a row's button; Ctrl+K Ask, as now.

### 4.3 Widgets

**First batch: no widget changes.** The " · Sarah" tag on to-do lines stays. Nothing in this redesign alters what Today, To-Dos, Up Next, Week or the Lock Screen widgets show. The People rows in `docs/PARITY.md` stay "➖" for widgets and the Gaps line about a birthday widget stays until the second batch. (The "The rest of tod…" fix belongs to the Today and widgets spec, not this one.)

**Second batch: a People widget** (decision 4). It shows the top of Needs Attention. No photos: the widget extension loads no images today, and a symbol says what kind of thing it is at a glance. `.privacySensitive()` on the Lock Screen families.

| Kind | Symbol | Title, longest whole form that fits | Second line |
|---|---|---|---|
| date | `gift.fill` | "Sarah’s birthday" → "Sarah" | "In 9 days · Jan 4" → "In 9 days" |
| call-back | `phone.arrow.down.left` | "Call back Dr. Lee’s office" → "Dr. Lee’s office" | "Missed call · 36 min ago" → "Missed call" |
| reply | `bubble.left.fill` | "Reply to Sarah" → "Sarah" (never the text itself) | "Asked 2 h ago" → "Asked" |
| late promise | `checkmark.circle` | the title → its short title → its tiny title | "2 days late · You promised" → "2 days late" |
| late waiting-on | `hourglass` | the same ladder | "2 days late" |
| keep in touch | `phone.fill` | "Call Jen" → "Jen" | "Talked 3 weeks ago" → "3 weeks" |

| Family | Layout | Type |
|---|---|---|
| Small (Home Screen, StandBy) | symbol in a 30 pt tile, top left; title on up to two lines; second line; "+2 more" at the bottom when there is more | title `.headline`, second line `.subheadline`, "+2 more" `.caption` |
| Medium | the top three as rows: 20 pt symbol, title on one line, a short right-hand note ("9 days", "36 min", "2 days late"). A row is whole or absent; rows drop from the end. A late promise carries the tick the To-Dos widget has (`TickIntent`). | title `.subheadline.weight(.semibold)`, note `.caption` |
| Lock Screen rectangular | symbol + title; second line | `.headline`, `.caption` |
| Lock Screen inline | `gift.fill` "Sarah’s birthday in 9 days" → "Sarah · 9 days" → "Sarah" | system |
| Nothing needs you | the next date ("Sarah’s birthday" / "Jan 4 · In 9 days"); with no dates either, "All caught up" → "All clear" | as above |

Every string is chosen with `ViewThatFits` from whole forms; none is shrunk or cut. Tapping opens the person; a date opens their Gifts sheet. Large, the iOS 27 tall size and iPad extra large are not offered for this widget; Today covers those sizes. iPad gets the same small and medium. Windows: the tray panel gains one line under its header when something needs you ("Sarah’s birthday in 9 days"), which opens People.

---

## 5. Option B — keep the sections

One real fork survives: **who decides the shape of the tab.** In the recommended design you do (your pins, then one list). In Option B the brain's sections stay, as in the version you signed off, and are tightened. Everything else is identical: Needs Attention and its buttons, search, the whole person page, the sheets, iPad and Windows detail.

Choose B if "Family" and "Providers" as visible blocks matter more to you than having your own faces in a fixed place.

```
+----------------------------------------------------+
| People                          (search) (add)     | y 62-106
|                                                    |
| Needs Attention  2                                 | y 118
| +------------------------------------------------+ |
| | (DL)  Call back Dr. Lee’s office      ( Call ) | |
| |       Missed call · 36 min ago                 | |
| | ---------------------------------------------- | |
| | (ph)  Sarah’s birthday in 9 days     ( Gifts ) | |
| |       Jan 4                                    | |
| +------------------------------------------------+ |
|                                                    |
| Family                                             | y 295
| +----------------------+  +----------------------+ |
| | (photo)2  Sarah      |  | ( N )   Nick         | | two tiles, 76 pt
| |           Talked 21  |  |         Brother-in-  | |
| |           min ago    |  |         law          | |
| +----------------------+  +----------------------+ |
|                                                    |
| Others                                             | y 419
| +------------------------------------------------+ |
| | (ooo)  Family group                          > | |
| |        Group chat · Talked 41 min ago          | |
| | ---------------------------------------------- | |
| | (DL)   Dr. Lee’s office              1 open  > | |
| |        Provider                                | |
| +------------------------------------------------+ |
```

- **Order.** Needs Attention first (the same card as 3.1), then Family, then the brain's other sections.
- **Family** is tiles, not lone faces: two columns, 8 pt gutter, each tile a card (radius 24, padding 12) 181 pt wide and at least 76 pt tall, holding a 52 pt photo with the count badge, the name in `.headline` wrapping, and one line in `.footnote` wrapping ("Talked 21 min ago", else the short relationship). An odd count makes the first tile full width, so one family member is one full-width tile and never a face in an empty band. Six tiles, then "Show All 9".
- **Other sections** (Friends, School & Kids, Providers, Group Chats) get a header and a card only when they hold two or more people. A section with one person is listed in a last card, "Others", with its kind as the caption.
- **No pins.** A "Section" row in About (Automatic, Family, Friends, School & Kids, Providers, Others) is how you say who is family; one small brain endpoint, the same cost as pins.
- **iPad** column: Family tiles one per row. **Windows**: Family is rows listed first under "Family".
- **What it costs against the recommendation**: three headers where the recommendation has two; faces shrink from 64 to 52 pt and stop being a row of faces; a "Group Chats" header appears the day a second group chat is added; your people move down the screen on a busy day because the queue is above them; and who counts as "Family" stays the brain's guess from a word list until you correct it person by person.

---

## 6. Critique log

Every finding in `critique-people.md`, in its numbering. "Verified" means I checked the cited code or screenshot myself.

**Blockers**

1. **A UI test cannot detect "…".** *Accepted.* Verified: the test reads strings, and `short.py:133-134` does append "…" for one long word. The claim to the owner is reworded ("nothing is cut off"; no promise of a magic test), and 3.9 replaces the test with four checks that can see it: a source check, a truncation probe, provoking screenshots, and a fix to `short.py`.
2. **"Seven rows become one" is false; History gets taller.** *Accepted, with one part kept.* Verified in `devhost.py:84-103, 287-300`: 14 texts, each making one or two things. History is redrawn from the real seed (3.3), the row drops from four lines to two or three by putting the time and "Added …" on one meta line, a third row type ("From Sarah · 2:27 PM") covers items whose source text is in someone else's thread (Nick), and "To Review" covers texts still waiting. Honest numbers replace the claim: 26 rows become 14. *Kept:* the quote stays `.body`, not `.subheadline`, so History uses the same row as every other card; the height is paid for by halving the row count. Long texts show whole opening sentences (no owner decision needed: the full text is one tap away).
3. **The iPad two-column mockup cannot appear on the CI iPad.** *Accepted.* Verified by measuring `64-ipad-person.png`: sidebar 280, column 350, detail 580; tiles are 127 pt, not 185. The 11-inch board is now drawn honestly as one 580 pt column; two columns start at 700 pt and are shown as a separate sketch (4.1). Lowering the threshold to 560 was rejected: two 262 pt columns wrap almost every line.
4. **A reply row shows a whole long text.** *Accepted.* Verified: `social.py:127-140` passes up to 240 characters. The queue, the person page and the widget now use a short question (the last sentence ending in "?", 80 characters at most, never cut mid-sentence), with "Sarah asked you something" as the fallback and the whole text on the Message page. A 120-character case is in the states table.
5. **"Lowest contrast 4.5" was untrue.** *Accepted.* The blanket claim is gone; 3.10 lists each role with its ratio. Coloured words and ring strokes get darker ink values that pass (the same rule as `Tone.stroke` in the Lists final). For meta text the critique offered two ways out; this spec takes the first ("system colours, same as iOS") so People matches Today and Lists, states the number honestly (3.4 and 3.1), and recommends darkening it app-wide as one shared token, not in People alone. The critique's other suggestion (system secondary on cards only) would still be 3.4.

**Feasibility**

6. **"Call" on a call-back has no number.** *Accepted.* Verified: the person has `handle: None`; the number is in the origin event (`calls.py:233`). The brain adds `handle` and `can_call` to a call-back nudge; with no number the row has a chevron and no button.
7. **"Mentioned" is wrong for someone who phoned.** *Accepted, with a simpler fix.* The word "Mentioned" is removed from the design altogether. The caption is who they are ("Provider", from the group the brain already computes) or nothing. No new `via` field is needed.
8. **A missed call already counts as "talked".** *Accepted.* Verified: `last_talked` (`social.py:110-125`) has no source filter and call events carry the caller's handle. It will ignore `source='call'` events; only answered or outgoing calls count, kept per number beyond the 48-hour call log.
9. **Gift "Sarah said · …" is not in the person payload.** *Accepted.* Verified at `api_v1.py:431`. One-line brain change (`with_origin=True` for gifts); moved from "already there" to "small" in the build notes.
10. **Windows "Remind me" on a call-back makes a second reminder.** *Accepted.* Verified at `api_v1.py:1268-1284`. Windows uses "Done" for call-backs and late promises (4.2).
11. **Short relationship and short name have no fallback.** *Accepted.* Relationship: the text before " (" when 16 characters or fewer, else the brain's group as one word, else nothing; only an all-lower-case first word is capitalised. Short names are dropped entirely: a face always shows the whole name and the layout adapts (finding 14).
12. **Pin seeding inherits a substring bug and pins people you never contact.** *Accepted.* Verified: `_has` (`social.py:29-31`) is a substring test, so "Jason" contains "son". It becomes a whole-word match. The first pins are only people you text, four family at most, topped up to three; never someone only mentioned.
13. **Smaller gaps.** *Accepted, all five.* "Opens the thread", not "the message". One neutral avatar makes the tint-hash question moot. The gift ring is described as new behaviour. The widget uses symbols, not photos. "No Longer Here" is shown for any missing person, with no claim to know whether they were merged or removed.

**Fit and overflow**

14. **A name under a face can still break or get "…".** *Accepted.* Fit is by measurement: four columns, then three, then rows; always rows at accessibility sizes. No two-line limit, no character counts.
15. **"Keep in Touch · Off" will cut its value.** *Accepted.* Our own menu row, laid out like the other About rows, replaces the system picker.
16. **Caption rule contradicts itself and drops the wrong part.** *Accepted.* One rule: the second part moves to its own line; nothing is ever dropped from a row. A date takes the "when" slot ahead of "Talked …".
17. **Action labels and headers at the edges.** *Accepted.* The 2 × 2 action grid is chosen by measuring; the header count wraps under the title.
18. **"Whole above the bar" is true only at 402 × 874.** *Accepted.* The spec says "on a 6.3-inch phone" and compares like with like: 6 of 6 against 3½ of 5.
19. **Likes as chips.** *Accepted.* Plain wrapping text under "Likes".

**Regressions**

20. **Things dropped or made harder.** *Accepted in part; each is now said out loud in section 2.* Restored: "Add a Date" as a one-tap row in About; where a date came from (in Edit Details); To-Dos folding at five as today; the Message page's "Waiting for You" and "Undo Everything" (by keeping the page and tidying it, 3.6, in place of a new sheet); a caption for people with no learned relationship (the brain's group). Kept deliberately and listed under "What you give up": no "21 min ago" under faces, no count for to-dos that merely came from someone, photo change in the "⋯" menu, History opening at 10 rows, Done Lately folded into History. Search is decision 3.
21. **The three-row cap can hide the most urgent thing; new kinds had no rank.** *Accepted.* A date within two days ranks first; the full order is in 3.1.
22. **The design broke its own "already on Today" rule.** *Accepted.* The rule is restated as what it really is ("what you owe a person, even when Today also lists it"), the snooze behaviour is stated, and the owner is asked directly (decision 2).

**Taste**

23. **Tinted monograms fight the role colours.** *Accepted.* One neutral disc on every client; it is added to the shared tokens. Coloured initials are not offered as a choice.
24. **Small explainy or odd things.** *Accepted, all five.* Widget empty text is "All caught up" → "All clear". The header reads "Everyone" or is left out when nobody is pinned. The round + is no longer silently seeded. The hidden 15-minute timer is gone. Return and Enter only open the person; the verb is the button or the right-click menu (the critique's ⌘Return is already Item ▸ Mark Done, `IPadShell.swift:200`, so it is not reused).
25. **Three additions are not what makes this better.** *Accepted for two, rejected for one.* Birthdays & Dates, the People widget and search inside facts move to a second batch (decision 4). **Pins stay**, trimmed. Reason: without them the face row is filled by the brain's "Family" guess, which finding 12 shows is unreliable, and the row has no stable, owner-controlled membership. The cost is cut to one stored flag, one endpoint and two menu entries (touch-and-hold, and "⋯" on the person): no swipe, no sidebar rename, no extra menu-bar item.

**Accessibility**

26. **VoiceOver for the queue was unspecified.** *Accepted.* Labels, button labels, custom actions and spoken times are in 3.10.
27. **Reduce Motion, Reduce Transparency, Increase Contrast, text sizes below AX5.** *Accepted.* One line each in 3.10; the accessibility layout starts at AX1 and the measured rules cover the sizes below it.
28. **"Edit" is under 44 pt.** *Accepted.* It keeps its place beside "About" with a 44 × 44 hit area and link ink.

**Parity**

29. **Widget text rules covered one kind of six.** *Accepted.* A table per kind and per family with type styles, symbols always shown, two title lines on small, "Reply to Sarah" and never the quote, `.privacySensitive()` (4.3).
30. **iPad column and selection loosely specified.** *Accepted, all four.* One stacking rule; first pin before first Needs Attention person; an auto-selection is cleared when the window goes narrow; the sidebar group stays put.
31. **Windows details.** *Accepted.* Pane width, not window width (700 px; the default window gives 740); a stated face grid; `docs/PARITY.md` rows change in the same commit.

**Clutter and hierarchy**

32. **The person's name is barely a title.** *Accepted.* `.title.bold` (28 pt), today's size. With neutral monograms the tab carries one hue with meaning (pink).
33. **Wrong numbers.** *Accepted.* 127 pt tiles; 6 of 6 against 3½ of 5; the contrast table; History's real counts; gift origin as "small"; rows are 56 pt, the shared minimum and the Lists figure (the earlier 60 is gone); the face badge is the shared `CountBadge` with a neutral tone.
34. **"Things to Remember" will show duplicates.** *Accepted.* The app shows a fact once, preferring the saved note; the brain stops writing a learned fact that equals an existing note.

The twelve things the critique said not to touch are unchanged: the tab's job, "a button does its word", the honest count, events listed once, four labelled circles with one accent, the Gifts sheet and a plain Message view, Merge behind a confirmation, the bottom bar, additive brain fields with identifiers kept, Windows honesty, the empty and error states, and Option B as a fair fork.

---

## 7. Mockup brief

For a designer drawing static boards. Everything needed is in this section. Draw exactly what is listed; where the list is silent, leave the space empty.

### 7.0 Common to every board

**Data.** Demo data only: Sarah (wife, has a photo), Family group (a group chat), Nick (brother-in-law, no photo), Dr. Lee’s office (missed a call 36 minutes ago). Today is Saturday, December 26; the clock reads 9:41. Sarah's photo is the CI placeholder portrait (a pale silhouette on a peach gradient); use it or any neutral portrait. Type apostrophes as ’ in app-made strings ("Dr. Lee’s office", "Sarah’s birthday") and curly quotes around texts.

**Type (iOS).** SF Pro. Sizes at the default text size: page title 34 bold · person name 28 bold (34 bold on iPad) · section header 20 semibold · row title 17 regular · meta 15 regular · button label 15 semibold · face name and action label 13 (medium / regular) · badge 11 bold. Line heights: 34→41, 28→34, 20→25, 17→22, 15→20, 13→18.

**Colours.** Roles, with suggested hex:

| Role | Light | Dark |
|---|---|---|
| Page | `#F2F2F7` | `#000000` |
| Card | `#FFFFFF` | `#1C1C1E` |
| Primary text | `#000000` | `#FFFFFF` |
| Meta text (second lines, counts, captions): system secondary | `#8A8A8E` | `#98989F` |
| Separator inside cards (0.33 pt) | `#C6C6C8` | `#38383A` |
| Chevron | `#C4C4C7` | `#5A5A5E` |
| Neutral fill (capsule buttons, neutral tiles, neutral circles) | `#EFEFF0` | `#323236` |
| Accent (Message circle, selected tab, toolbar symbols) | `#0088FF` | `#0091FF` |
| Link ink ("Show All 7", "Edit", "Add Idea") | `#0066CC` | `#4DA3FF` |
| Teal ink ("You promised", promise ring) | `#007A87` | `#40C8E0` |
| Orange stroke (waiting ring) | `#D97800` | `#FF9F0A` |
| Red ink ("Earlier today", "2 days late", late ring) | `#D70015` | `#FF6961` |
| Pink ink (gift glyph, gift ring) | `#D30F45` | `#FF6482` |
| Pink wash (gift tile) | `#FFE0E6` | `#4A1522` |
| Monogram disc (white initials) | `#6C6C70` | `#636366` |
| Face badge | fill `#000000`, digit `#FFFFFF`, 2 pt ring in the page colour | fill `#FFFFFF`, digit `#000000` |
| Tab-bar badge on the gear (unchanged) | `#FF3B30`, white digit | same |

**Shapes.** Cards: radius 24, no stroke, no shadow. Capsule buttons: 34 tall, fully rounded. Icon tiles: 30 × 30, radius 10. Rings: 24 diameter, 2 pt stroke, no fill. Glass (toolbar circles and the bottom bar only): Liquid Glass, regular. Never put glass on a card or row.

**The bottom bar (iPhone).** Expanded: a glass capsule at x 20, y 782, 250 × 56, holding four icons in 58 × 44 slots (6 pt inset): `calendar.day.timeline.left`, `person.2.fill`, `square.grid.2x2.fill`, `gearshape.fill` (with its red "2" badge, as today). The selected one is accent on a 58 × 44 capsule of primary at 10 %. A separate glass circle at x 326, y 782, 56 × 56, with `plus` (22 semibold, accent). Collapsed: one glass circle at x 20, y 782, 56 × 56, with `person.2.fill` in accent, and the same + circle. **Nothing is drawn behind either piece**: no gradient, no fade, no solid block. Whatever list content is at that height is drawn in full and shows through the glass and in the gap.

### 7.1 Board 1 — iPhone People (light)

Canvas 402 × 874, page colour.

| # | Element | x | y | w × h | Detail |
|---|---|---|---|---|---|
| 1 | Status bar | 0 | 0 | 402 × 54 | "9:41", signal, Wi-Fi, battery, primary |
| 2 | Title "People" | 16 | 64 | — × 41 | 34 bold, primary |
| 3 | Glass circle | 286 | 62 | 44 × 44 | `magnifyingglass`, 20 medium, accent |
| 4 | Glass circle | 342 | 62 | 44 × 44 | `person.badge.plus`, 20 medium, accent |
| 5 | Face: photo of Sarah | 27 | 118 | 64 × 64 | circle |
| 6 | Badge "2" | 75 | 116 | 20 × 20 | on the photo's top-right edge; 11 bold |
| 7 | Name "Sarah" | centred on x 59 | 188 | — × 18 | 13 medium, primary |
| 8 | Face: group disc | 122 | 118 | 64 × 64 | monogram disc; white `person.3.fill`, 27 pt |
| 9 | Name "Family group" | centred on x 154 | 188 | — × 18 | 13 medium, one line |
| 10 | Header "Needs Attention" | 32 | 230 | — × 25 | 20 semibold; then "2" 8 pt to its right, 15 regular, meta |
| 11 | Card | 16 | 263 | 370 × 112 | two 56 pt rows; separator at y 319 from x 80 to x 386 |
| 12 | Row 1 avatar "DL" | 32 | 273 | 36 × 36 | monogram disc, white "DL" 14 semibold rounded |
| 13 | Row 1 title "Call back Dr. Lee’s office" | 80 | 269 | — × 22 | 17 regular, primary, one line |
| 14 | Row 1 meta "Missed call · 36 min ago" | 80 | 293 | — × 20 | 15 regular, meta |
| 15 | Row 1 button "Call" | 310 | 274 | 60 × 34 | neutral fill capsule; 15 semibold, primary |
| 16 | Row 2 avatar: Sarah's photo | 32 | 329 | 36 × 36 | no badge |
| 17 | Row 2 title "Sarah’s birthday in 9 days" | 80 | 325 | — × 22 | 17 regular, one line |
| 18 | Row 2 meta "Jan 4" | 80 | 349 | — × 20 | 15 regular, meta |
| 19 | Row 2 button "Gifts" | 304 | 330 | 66 × 34 | neutral fill capsule; 15 semibold, primary |
| 20 | Header "Everyone Else" | 32 | 399 | — × 25 | 20 semibold, no count |
| 21 | Card | 16 | 432 | 370 × 112 | two 56 pt rows; separator at y 488 |
| 22 | Row 1 avatar "DL" | 32 | 442 | 36 × 36 | monogram disc |
| 23 | Row 1 title "Dr. Lee’s office" | 80 | 438 | — × 22 | 17 regular |
| 24 | Row 1 caption "Provider" | 80 | 462 | — × 20 | 15 regular, meta |
| 25 | Row 1 trailing "1 open" | right edge at x 350 | 450 | — × 20 | 15 regular, meta |
| 26 | Row 1 chevron | 358 | 453 | 12 × 14 | `chevron.right`, 13 semibold, chevron colour |
| 27 | Row 2 avatar "N" | 32 | 498 | 36 × 36 | monogram disc |
| 28 | Row 2 title "Nick" | 80 | 494 | — × 22 | 17 regular |
| 29 | Row 2 caption "Brother-in-law" | 80 | 518 | — × 20 | 15 regular, meta |
| 30 | Row 2 chevron | 358 | 509 | 12 × 14 | as 26 |
| 31 | Empty page | 0 | 544 | 402 × 238 | page colour only |
| 32 | Bottom bar, expanded | 20 / 326 | 782 | 250 × 56 / 56 × 56 | People selected (7.0) |
| 33 | Home indicator | 134 | 861 | 134 × 5 | system |

**Must not appear:** a search field; the headers "Family", "Group chats", "Also Mentioned"; a pink or tinted button; a blue count badge; a time under a face; a small coloured badge on a row avatar; coloured or gradient monograms; the word "Mentioned"; a "Birthdays & Dates" row (second batch); any "…"; any fade, gradient or solid block above or behind the bottom bar.

**Dark version of this board:** same geometry, Dark column of the colour table.

**Before (against `08-people.png`), the five most visible differences:**
1. The search field is gone from the page, and "People" shares its row with two buttons; content starts at y 118, not y 236.
2. Sarah's face moves to the top with Family group beside her; the "Family" header and the "21 min ago" line are gone, and her badge is black "2", not blue "11".
3. Needs Attention has two rows, and its buttons are quiet grey capsules ("Call", "Gifts"); the pink "Gifts" pill and the little gift badge on her photo are gone.
4. "Group chats" and "Also Mentioned" are replaced by one "Everyone Else" card; Nick's caption is the whole phrase "Brother-in-law", not "brother-in-law (Sarah's brother) · men…".
5. Nothing fades out at the bottom; every row is whole, and there is clear page above the bar.

### 7.2 Board 2 — iPhone, secondary screen: Sarah's page scrolled, bar collapsed

This is the board that shows content scrolling beneath the bar. Canvas 402 × 874, page colour. The page is scrolled so that "About" is the first header in view.

| # | Element | x | y | w × h | Detail |
|---|---|---|---|---|---|
| 1 | Status bar | 0 | 0 | 402 × 54 | as board 1 |
| 2 | Back circle | 16 | 62 | 44 × 44 | glass; system back chevron, primary |
| 3 | Bar title | centred on x 201 | 74 | — × 20 | 20 pt photo of Sarah, 6 pt gap, "Sarah" 17 semibold |
| 4 | More circle | 342 | 62 | 44 × 44 | glass; `ellipsis`, accent |
| 5 | Top edge | 0 | 0 | 402 × 110 | the system's own soft blur over whatever has scrolled up; draw nothing of your own |
| 6 | Header "About" | 32 | 126 | — × 25 | 20 semibold |
| 7 | Header action "Edit" | right edge at x 370 | 129 | — × 20 | 15 medium, link ink |
| 8 | Card | 16 | 159 | 370 × 220 | five 44 pt rows; separators at y 203, 247, 291, 335 from x 32 |
| 9 | Row "Loves the outdoors and good coffee." | 32 | 170 | — × 22 | 17 regular, primary |
| 10 | Row "Relationship" / "Wife" | 32 / right edge 370 | 214 | — × 22 | label 17 primary; value 17 meta |
| 11 | Row "Birthday" / "Jan 4" | 32 / right edge 370 | 258 | — × 22 | same |
| 12 | Row "Keep in Touch" / "Off" | 32 / right edge 354 | 302 | — × 22 | same, then `chevron.up.chevron.down` 12 pt, chevron colour, at x 358 |
| 13 | Row "Add a Date" | 32 | 346 | — × 22 | `plus` 15 semibold + "Add a Date" 17 regular, both link ink |
| 14 | Header "Things to Remember" | 32 | 403 | — × 25 | 20 semibold; count "1", meta |
| 15 | Card | 16 | 436 | 370 × 88 | two 44 pt rows; separator at y 480 |
| 16 | Row "Ring size 6" | 32 | 447 | — × 22 | 17 regular; then a small `sparkle` (11 bold, accent) 4 pt after the text |
| 17 | Row "Add" | 32 | 491 | — × 22 | `plus` + "Add", link ink |
| 18 | Header "Saved" | 32 | 548 | — × 25 | 20 semibold; count "1", meta |
| 19 | Card | 16 | 581 | 370 × 56 | one row |
| 20 | Tile | 35 | 594 | 30 × 30 | neutral fill; `bookmark.fill` 15 semibold, primary |
| 21 | Title "Taqueria El Sol on Main St" | 80 | 587 | — × 22 | 17 regular |
| 22 | Meta "Places to try" | 80 | 611 | — × 20 | 15 regular, meta |
| 23 | Header "History" | 32 | 661 | — × 25 | 20 semibold, no count |
| 24 | Card | 16 | 694 | 370 × runs off the canvas | top corners rounded; bottom not visible |
| 25 | Day caption "Today" | 32 | 702 | — × 20 | 15 semibold, meta |
| 26 | History row 1 tile | 35 | 754 | 30 × 30 | neutral fill; `bubble.left.fill` 14, meta colour |
| 27 | Row 1 title, two lines: “Alex's brother is really into fly / fishing now” | 80 | 736 | 270 × 44 | 17 regular, primary, in curly quotes |
| 28 | Row 1 meta "2:27 PM · Added Loves fly fishing" | 80 | 782 | — × 20 | 15 regular, meta; a small accent `sparkle` before "Added" |
| 29 | Row 1 chevron | 358 | 762 | 12 × 14 | chevron colour |
| 30 | Separator | 80 | 808 | to x 386 | |
| 31 | History row 2: “The gutters are overflowing again” / "2:22 PM · Added Clean the gutters" | 80 | 814 | 270 × — | same styles; let the quote wrap if it needs to; cut off by the canvas edge |
| 32 | Bottom bar, **collapsed** | 20 / 326 | 782 | 56 × 56 / 56 × 56 | People icon circle at the left, + at the right (7.0) |
| 33 | Home indicator | 134 | 861 | 134 × 5 | |

Rows 28 to 31 pass beneath and between the two glass circles and stay fully drawn; that is the point of the board.

**Must not appear:** a row called "Gift Ideas" inside About; an "ⓘ" icon beside "Ring size 6"; lower-case "wife"; "Updated 16 min ago"; teal sparkle circles; rows reading "Added · 2:32 PM"; the four-icon bar; any fade or block behind the circles; any "…".

**Before (against `10-person-scrolled.png` and `10b-person-timeline.png`):**
1. About is four plain label-and-value rows; the mislabelled "Gift Ideas" row, the "ⓘ" row and the grey summary at the bottom are gone (the summary is the first row, in black).
2. "Wife" has a capital; "Birthday" and "Keep in Touch" live inside About, no longer in sections of their own.
3. The eight "Added · 2:32 PM" and "Event · 2:32 PM" rows are gone; each text is one row that says what it made.
4. Tiles are quiet grey squares with grey glyphs; the teal, green and blue circles are gone.
5. The list is visible right down to the bottom of the screen, beneath the two glass circles; nothing fades.

**Optional extra board 2b — iPhone People, a fuller household.** Same canvas, title row, styles and bar as board 1. Faces at y 118, centred on x 59, 154, 248, 343: Sarah's photo with badge "2" / "Sarah"; disc "E" / "Emma"; disc "J" / "Jen"; group disc / "Family group". Header "Needs Attention" with count "5" at y 230. Card from y 263 to 497: row 1 (78 pt) Sarah's photo, title on two lines “Can you get Emma from piano / at 5?”, meta "Sarah asked · 2 h ago", button "Reply"; row 2 (56 pt) "DL", "Call back Dr. Lee’s office", "Missed call · 36 min ago", button "Call"; row 3 (56 pt) Sarah's photo, "Sarah’s birthday in 9 days", "Jan 4 · 1 gift idea", button "Gifts"; row 4 (44 pt) "Show All 5" in link ink at x 32. Header "Everyone Else" at y 521. Card from y 554 to 778, four 56 pt rows, each with a chevron: disc "G", "Grandma", "Family · Talked 3 days ago"; disc "ML", "Ms. Lee", "Piano teacher · Talked 5 days ago"; disc "DL", "Dr. Lee’s office", "Provider", trailing "1 open"; disc "N", "Nick", "Brother-in-law". The card ends at y 778, 4 pt above the expanded bar.

### 7.3 Board 3 — iPhone person page (Sarah, top)

Canvas 402 × 874, page colour.

| # | Element | x | y | w × h | Detail |
|---|---|---|---|---|---|
| 1 | Status bar | 0 | 0 | 402 × 54 | |
| 2 | Back circle | 16 | 62 | 44 × 44 | glass; system back chevron |
| 3 | More circle | 342 | 62 | 44 × 44 | glass; `ellipsis`, accent |
| 4 | Photo of Sarah | 16 | 114 | 64 × 64 | circle; no badge of any kind |
| 5 | Name "Sarah" | 94 | 118 | — × 34 | 28 bold, primary |
| 6 | Caption "Wife · Talked 21 min ago" | 94 | 154 | — × 20 | 15 regular, meta |
| 7 | Action circle 1 | 35 | 194 | 48 × 48 | accent fill; `message.fill` 20, white |
| 8 | Action circle 2 | 130 | 194 | 48 × 48 | neutral fill; `phone.fill` 20, primary |
| 9 | Action circle 3 | 224 | 194 | 48 × 48 | neutral fill; `sparkle.magnifyingglass` 20, primary |
| 10 | Action circle 4 | 319 | 194 | 48 × 48 | neutral fill; `plus` 20, primary |
| 11 | Labels "Message", "Call", "Ask", "Add" | centred under each circle (x 59, 154, 248, 343) | 246 | — × 18 | 13 regular, primary |
| 12 | Header "Between You" | 32 | 288 | — × 25 | 20 semibold; count "2", meta |
| 13 | Card | 16 | 321 | 370 × 112 | two 56 pt rows; separator at y 377 from x 80 |
| 14 | Row 1 ring | 38 | 337 | 24 × 24 | 2 pt stroke, teal ink |
| 15 | Row 1 title "Send Sarah the photos" | 80 | 327 | — × 22 | 17 regular |
| 16 | Row 1 meta "Today · You promised" | 80 | 351 | — × 20 | 15 regular; "Today · " meta, "You promised" teal ink |
| 17 | Row 2 ring | 38 | 393 | 24 × 24 | 2 pt stroke, orange stroke colour |
| 18 | Row 2 title "Babysitter answer" | 80 | 383 | — × 22 | 17 regular |
| 19 | Row 2 meta "Expected Mon, Dec 28 · Waiting" | 80 | 407 | — × 20 | 15 regular, meta |
| 20 | Header "Coming Up" | 32 | 457 | — × 25 | 20 semibold, no count |
| 21 | Card | 16 | 490 | 370 × 168 | three 56 pt rows; separators at y 546 and 602 |
| 22 | Row 1 tile | 35 | 503 | 30 × 30 | neutral fill; `calendar` 15 semibold, primary |
| 23 | Row 1 "Soccer practice" / "Today · 11:00 PM" | 80 | 496 / 520 | | 17 regular / 15 meta |
| 24 | Row 2 tile + "Dentist" / "Mon, Dec 28 · 3:30 PM" | 35 / 80 | 559 / 552 / 576 | | same styles |
| 25 | Row 3 tile | 35 | 615 | 30 × 30 | pink wash; `gift.fill` 15 semibold, pink ink |
| 26 | Row 3 "Birthday" / "Jan 4 · In 9 days" | 80 | 608 / 632 | | 17 regular / 15 meta |
| 27 | Row 3 button "Gifts" | 304 | 613 | 66 × 34 | neutral fill capsule; 15 semibold, primary |
| 28 | Header "To-Dos" | 32 | 682 | — × 25 | 20 semibold; count "7", meta |
| 29 | Card | 16 | 715 | 370 × runs off the canvas | |
| 30 | Row 1 ring + "Pack a bag for the kids" / "Earlier today" | 38 / 80 | 731 / 721 / 745 | | ring red ink; title 17 regular; meta 15, red ink |
| 31 | Row 2 ring + "Pay the water bill" / "Today · 5:00 PM" | 38 / 80 | 787 / 777 / 801 | | ring meta colour; meta 15, meta colour |
| 32 | Row 3 ring + "Pick up eggs" / "Tomorrow" | 38 / 80 | 843 / 833 / 857 | | as row 2; cut by the canvas edge |
| 33 | Bottom bar, expanded | 20 / 326 | 782 | 250 × 56 / 56 × 56 | People selected; rows 30 to 32 show through and beside it |
| 34 | Home indicator | 134 | 861 | 134 × 5 | |

**Must not appear:** a camera badge on the photo; large blue tiles; the header "Open Between You" or the number 11; green or red calendar icons; "from Contacts"; "last talked"; lower-case "wife"; "Dentist" more than once; any fade behind the bar; any "…".

**Before (against `09-person.png`):**
1. The four large blue tiles become four small circles with a word under each; only "Message" is blue.
2. "Between You 2" is the first card and starts at y 321; today the first to-do starts at y 633.
3. The header says "Between You 2", not "Open Between You 11"; everything else moves under "To-Dos 7".
4. Calendar and gift tiles are quiet (grey, and one pink); the green tiles are gone; "Birthday" has a "Gifts" button and reads "Jan 4 · In 9 days".
5. The camera badge is gone, "Wife" has a capital, and rows run on beneath the bar with no fade.

### 7.4 Board 4 — iPad People

Canvas 1210 × 834 (11-inch, landscape). Three panes: sidebar x 0–280, People column x 280–630, detail x 630–1210. The People column and the detail both use the page colour with white cards. Hairline dividers between panes.

**Sidebar (x 0–280).** As it is in `63-ipad-people.png`, with two changes: the "PEOPLE" group lists "Sarah" (20 pt photo) and "Family group" (20 pt group disc), with Sarah's row highlighted; and "Things to remember" is written whole on two lines. Top to bottom: app mark + "Second Brain"; rows "Today", "People" (selected, accent capsule, white text), "Lists", "Review" with "2", "Settings"; caption "SAVED LISTS"; "Things to remember" 1; "Places to try" 1; caption "PEOPLE"; "Sarah"; "Family group"; at the bottom the "Ask your brain" capsule with "⌘K" and the accent "Capture" capsule with `plus`.

**People column (x 280–630).**

| # | Element | x | y | w × h | Detail |
|---|---|---|---|---|---|
| 1 | Title "People" | 296 | 34 | — × 41 | 34 bold |
| 2 | Glass circles | 518 and 570 | 32 | 44 × 44 each | `magnifyingglass`, `person.badge.plus` |
| 3 | Face: Sarah | 305 | 92 | 56 × 56 | photo; **selected**: a 3 pt accent ring with a 2 pt gap around it; badge "2" on its top-right edge |
| 4 | Name "Sarah" | centred on x 333 | 154 | — × 18 | 13 medium |
| 5 | Face: Family group | 386 | 92 | 56 × 56 | group disc |
| 6 | Name "Family" / "group" | centred on x 414 | 154 | — × 36 | 13 medium, two lines |
| 7 | Header "Needs Attention" + "2" | 312 | 214 | — × 25 | 20 semibold; count meta |
| 8 | Card | 296 | 247 | 318 × 156 | two 78 pt rows; separator at y 325 from x 360 |
| 9 | Row 1: "DL" disc | 312 | 268 | 36 × 36 | |
| 10 | Row 1 title, two lines: "Call back" / "Dr. Lee’s office" | 360 | 253 | 164 × 44 | 17 regular |
| 11 | Row 1 meta "Missed call · 36 min ago" | 360 | 299 | — × 20 | 15 meta |
| 12 | Row 1 button "Call" | 538 | 269 | 60 × 34 | neutral capsule |
| 13 | Row 2: Sarah's photo; title "Sarah’s birthday" / "in 9 days"; meta "Jan 4"; button "Gifts" | 312 / 360 / 360 / 532 | 346 / 331 / 377 / 347 | | same styles; button 66 × 34 |
| 14 | Header "Everyone Else" | 312 | 427 | — × 25 | |
| 15 | Card | 296 | 460 | 318 × 112 | two 56 pt rows; separator at y 516 |
| 16 | Row 1: "DL"; "Dr. Lee’s office"; "Provider"; "1 open" + chevron | 312 / 360 / right edge 598 | 470 / 466 / 490 | | |
| 17 | Row 2: "N"; "Nick"; "Brother-in-law"; chevron | same | 526 / 522 / 546 | | |

**Detail (x 630–1210), Sarah, one column 540 wide.**

| # | Element | x | y | w × h | Detail |
|---|---|---|---|---|---|
| 18 | More circle | 1146 | 32 | 44 × 44 | glass; `ellipsis`. No back button. |
| 19 | Photo | 650 | 92 | 80 × 80 | no badge |
| 20 | Name "Sarah" | 746 | 100 | — × 41 | 34 bold |
| 21 | Caption "Wife · Talked 21 min ago" | 746 | 145 | — × 20 | 15 meta |
| 22 | Capsule "Message" | 650 | 188 | 124 × 44 | accent fill; `message.fill` + "Message", 15 semibold, white |
| 23 | Capsules "Call", "Ask", "Add" | 782, 882, 978 | 188 | 92, 88, 88 × 44 | neutral fill; `phone.fill`, `sparkle.magnifyingglass`, `plus` + word, 15 semibold, primary |
| 24 | Header "Between You" + "2" | 666 | 256 | — × 25 | |
| 25 | Card | 650 | 289 | 540 × 112 | rows as board 3 items 14–19, moved 634 to the right and 32 up |
| 26 | Header "Coming Up" | 666 | 425 | — × 25 | |
| 27 | Card | 650 | 458 | 540 × 168 | rows as board 3 items 22–27, moved 634 right and 32 up, except the "Gifts" button, whose right edge is at x 1174 |
| 28 | Header "To-Dos" + "7" | 666 | 650 | — × 25 | |
| 29 | Card | 650 | 683 | 540 × runs off the canvas | "Pack a bag for the kids" / "Earlier today"; "Pay the water bill" / "Today · 5:00 PM"; "Pick up eggs" / "Tomorrow", cut by the edge |

**Must not appear:** the empty "Pick Someone" pane; grey cards or grey headers in the People column; a back button in the detail; four wide blue tiles; a title broken as "Sarah’s birthday in" / "9 days"; a pink pill; "brother-in-law (Sarah's broth…"; "Things to reme…"; "mentioned in messages"; a two-column detail (that is for panes 700 pt and wider; draw it as a separate inset from the second sketch in 4.1 if wanted).

**Before (against `63-ipad-people.png` and `64-ipad-person.png`):**
1. Someone is selected on arrival: Sarah's page fills the right side where "Pick Someone" was, and her face carries a selection ring.
2. The People column has white cards and black headers on the page colour, like the iPhone, where it was grey on grey.
3. Faces at the top, then two cards; "Family", "Group chats" and "Also Mentioned" headers are gone, and no caption is cut.
4. In the detail, four compact capsules replace the four 127 pt blue tiles, and "Between You 2" is the first card.
5. The detail has no back button, and the sidebar's "PEOPLE" group shows the same people as the faces.

### 7.5 Board 5 — Windows People

Canvas 1280 × 800 px (the default window). Segoe UI Variable. Colours from `windows/ui/theme.slint`: window `#EFF3F7`, content layer `#F9F9F9`, card `#FFFFFF` with a 1 px `#E5E5E5` border and 8 px radius, text `#1A1A1A`, secondary text `#5D5D5D`, faint `#8A8A8A`, accent `#005FB8`, red `#C42B1C`, "You promised" `#007A87`, monogram disc `#6C6C70` with white initials. Dark: window `#202020`, layer `#272727`, card `#2D2D2D`, text `#FFFFFF`, secondary `#C8C8C8`, accent `#60CDFF`. Sentence case throughout.

| # | Element | x | y | w × h | Detail |
|---|---|---|---|---|---|
| 1 | Title bar | 0 | 0 | 1280 × 40 | app name "Second Brain"; window buttons |
| 2 | Navigation | 0 | 40 | 240 × 760 | "Today", "People" (selected: grey fill, 3 px accent bar), "Lists", "Review" with "2", "Ask"; "Settings" at the bottom. 14 px. |
| 3 | "People" | 260 | 56 | — | 20 px semibold |
| 4 | Search box | 256 | 96 | 268 × 32 | white, 1 px border, 4 px radius; "Search" 14 px secondary; "Ctrl+F" 12 px faint at the right |
| 5 | Face: Sarah | 266 | 144 | 40 × 40 | photo; 2 px accent ring (selected); badge "2": 16 px dark capsule, white 11 px digit, top right |
| 6 | "Sarah" | centred on x 286 | 190 | | 12 px |
| 7 | Face: Family group | 335 | 144 | 40 × 40 | disc with a white group glyph |
| 8 | "Family" / "group" | centred on x 355 | 190 | | 12 px, two lines |
| 9 | "Needs attention" + "2" | 256 | 238 | | 14 px semibold; count secondary |
| 10 | Card | 248 | 264 | 284 × 176 | two 88 px rows, 1 px divider between |
| 11 | Row 1: 32 px "DL" disc; "Call back Dr. Lee’s office" (14 px, wraps); "Missed call · 36 min ago" (12 px secondary); button "Done" | 260 / 304 / 460 | 276 / 274 / 312 | button 60 × 32 | standard button, bottom right of the row |
| 12 | Row 2: Sarah's photo; "Sarah’s birthday in 9 days"; "Jan 4"; button "Gifts" | same | 364 / 362 / 400 | | |
| 13 | "Everyone else" | 256 | 462 | | 14 px semibold |
| 14 | Row | 248 | 488 | 284 × 52 | 32 px "DL" disc; "Dr. Lee’s office" 14 px semibold; "Provider · 1 open" 12 px secondary |
| 15 | Row | 248 | 540 | 284 × 52 | "N" disc; "Nick"; "Brother-in-law" |
| 16 | Detail background | 540 | 40 | 740 × 760 | content layer |
| 17 | Photo | 564 | 64 | 64 × 64 | Sarah |
| 18 | "Sarah" | 644 | 66 | | 28 px semibold |
| 19 | "Wife · Talked 21 min ago" | 644 | 104 | | 14 px secondary |
| 20 | Buttons "Remind me", "Add", "⋯" | 1052, 1156, 1224 | 72 | 96, 60, 32 × 32 | standard buttons |
| 21 | Ask box | 564 | 148 | 692 × 32 | placeholder "Ask about Sarah" |
| 22 | Pivot "Overview" (selected, 2 px accent underline) and "History" | 564 | 196 | | 14 px semibold / regular |
| 23 | Left column, x 564–902: "Between you" + "2"; card with "Send Sarah the photos" / "Today · You promised" and "Babysitter answer" / "Expected Mon, Dec 28 · Waiting" (18 px rings) | 564 | 244 | 338 wide | 20 px between a card and the next heading, 8 px heading to card; rows about 52 px |
| 24 | "Coming up"; card with "Soccer practice" / "Today · 11:00 PM", "Dentist" / "Mon, Dec 28 · 3:30 PM", "Birthday" / "Jan 4 · In 9 days" + button "Gifts" | 564 | 400 | 338 wide | |
| 25 | "To-dos" + "7"; card with "Pack a bag for the kids" / "Earlier today" (red), "Pay the water bill" / "Today · 5:00 PM", "Pick up eggs" / "Tomorrow" | 564 | 608 | 338 wide | runs to the window edge |
| 26 | Right column, x 918–1256: "Gift ideas"; card with "Likes" (12 px secondary) over "Insulated water bottles · Pottery" (14 px), then "+ Add idea" (accent) | 918 | 244 | 338 wide | |
| 27 | "About" with "Edit" (accent) at the right; card: "Loves the outdoors and good coffee."; "Relationship" / "Wife"; "Birthday" / "Jan 4"; "Keep in touch" / a drop-down reading "Off"; "+ Add a date" | 918 | 376 | 338 wide | |
| 28 | "Things to remember" + "1"; card: "Ring size 6"; "+ Add" | 918 | 620 | 338 wide | |
| 29 | "Saved" + "1"; card: "Taqueria El Sol on Main St" / "Places to try" | 918 | 728 | 338 wide | may run past the window edge |

**Must not appear:** the orange "Needs attention" box; coloured initial discs; UPPERCASE section captions; a "Check in" button; a third "About" tab; lines such as "Nothing open." or "None saved yet."; the sentence about Plan my day under Keep in touch; any text ending in "…".

**Before (from the audit of the current Windows code; there is no Windows screenshot in the set):**
1. Photos appear; today every person is one initial on a coloured disc.
2. A search box and a row of pinned faces sit at the top of the column; today there is neither.
3. Needs attention is a plain white card with a button on each row; today it is an orange box with no buttons and one-line text that gets cut.
4. The detail has two tabs (Overview, History) with About as a card; today there are three tabs and every card shows a line even when it is empty.
5. "Remind me" replaces "Check in", and the explanatory sentences are gone.

---

## 8. Build notes

### 8.1 Files, by client

| Client | Files | What changes | Size |
|---|---|---|---|
| Brain | `brain/app/social.py` | Needs Attention: two new kinds (`callback`, late `promise`), the new ranking, structured fields, whole-word group matching in `_has`, `last_talked` ignoring call events, `question_short`, `between_you`, history fields | M |
| | `brain/app/people.py`, `api_v1.py` | `pinned` flag and `PUT /people/{key}/pin`, first-time pin seeding; `person_dto` fields; `with_origin=True` for gifts in `/people/{key}` (`api_v1.py:431`); `coming_up` returns every future event; older history on request; check-in endpoint accepts a "reply" wording for Windows | |
| | `brain/app/short.py` | `_cut` never appends "…" (`:133-134`) | |
| | `brain/app/calls.py` | remember the last answered or outgoing call per number, so a call counts as talking | |
| | `brain/app/profiles.py` / `learning.py` | do not write a learned fact that equals an existing note | |
| SecondBrainKit | `Models.swift`, `BrainAPI.swift`, `TitleForms.swift` | optional fields on `Person`, `PeopleAttention`, `PersonDetail` (`ComingUp.itemId`, `Moment` fields); `pin(_:)`; decoding tests | S |
| iPhone | `Screens/PeopleView.swift` | tab rebuilt: title row, face grid with the measured fallback, queue rows and verbs, one list, search state, empty and error states | L |
| | `Screens/PersonPage.swift` | page rebuilt: header, action circles, Between You, Coming Up, To-Dos, Gift Ideas, About (with dates and the Keep in Touch menu), Things to Remember (merged, de-duplicated), Saved, History; new Gifts sheet | |
| | `Screens/MessagesViews.swift` | Message page tidied; `showTrace` parameter for the Activity path | |
| | `Screens/LearningViews.swift` (`AboutSection`), `Design/Editing.swift` (`RenamePersonSheet`, `PersonPickerRow`, `EditablePhoto`), `Screens/AskView.swift` | Edit Details form; Merge Into… with confirmation; Ask header and sources | |
| | `Design/Components.swift`, `Design/Rows.swift` | shared: neutral `AvatarView`, `CountBadge` neutral tone, ink colours (`Tone.stroke`), check ring, `HeaderRow` wrap rule, the measuring helpers and the truncation probe. `AvatarView` is used on Today, Review, Ask and Settings too, so this lands with the design-system step and a screenshot of each. | |
| | `App/SecondBrainApp.swift` | shared with Today and Lists: delete the bar backdrop (`:303-314`), 68 pt clearance, bottom edge effect off | |
| iPad | `App/IPadShell.swift`, `App/AppModel.swift` | `SplitTab` auto-selection and clearing it when compact; white-card column; sidebar "PEOPLE" lists pins; Person menu in `BrainCommands`; two-column detail at 700 pt | M |
| Windows | `windows/ui/app.slint` (People, about lines 1209–1704), `windows/src/app.rs` (1085–1230), `present.rs` (424–700), `models.rs`, `api.rs` | photos, search, face grid, queue buttons, wrapping text, Overview / History, edit forms, rename / merge, neutral monogram | L |
| Widgets | none in the first batch | second batch: a new `PeopleWidget.swift` in `ios/SecondBrainWidgets`, registered in `SecondBrainWidgets.swift`; widget payload gains the top three nudges and the next date | — (M later) |
| Docs | `docs/PARITY.md` | rows 21–23 and 35 rewritten; Windows gaps (Add someone, change photo, Message / Call) listed under Gaps instead of ✅; the birthday-widget gap stays until the second batch | S |

### 8.2 New or changed API fields

All additions are optional, so older apps and older brains keep working and the saved copy `people.v2` still decodes.

| Where | Field | Notes |
|---|---|---|
| `GET /people` → `people[]` | `pinned`, `between_you`, `relationship_short`, `can_message`, `can_call` | `between_you` = promises + waiting + open call-backs + 1 if a reply is owed. `relationship_short` = text before " (" when 16 characters or fewer, else null (apps fall back to `section`). |
| `PUT /people/{key}/pin` | body `{ "pinned": true }` | stored like the keep-in-touch rhythm; seeded once |
| `attention[]` | kinds `callback`, `promise`; `days`, `late_days`, `gap_days`, `gift_count`, `date_label`, `question_short`, `item_title`, `item_short_title`, `handle`, `can_call`, `can_message` | beside today's `title` / `subtitle`, which older apps keep using. `event_id`, `item_id`, `at`, `on` are **already sent** and only need adding to the Kit and Windows models. Nudge ids: `callback:<item_id>`, `promise:<item_id>`. Older apps open the person for an unknown kind (`PeopleView.swift:173-183`). |
| `attention[].rank` | new order | date within 2 days, call-back, reply, late promise, late waiting-on, other dates, keep in touch |
| `GET /people/{key}` | `between_you`; `gifts[].origin`; `owes_reply.question_short`; `coming_up[]` beyond 30 days for events | `coming_up[].item_id` is already sent |
| `timeline[]` | text moments: `preview`, `status`; item moments: `from` (who sent the source text, null for your own); event moments: `start`; `?before=` for "Show Earlier" | grouping "what a text made" is done in the app from the `event_id` each moment already carries; no brain work for that |
| `POST /people/{key}/checkin` | `how: "reply"` | Windows "Remind me" wording |
| Second batch | `dates[]` for the year on each list person; `search_terms[]`; widget payload | |

### 8.3 Tests and screenshots

- **Brain** (`brain/tests/test_people.py`, `test_short_titles.py`, `test_api_v1.py`, `test_v2.py`): kinds and ranking; `between_you`; pin and seeding (no mentioned-only, four at most, "Jason" is not family); `last_talked` ignores a missed call; `question_short` picks the last "?" sentence and never cuts mid-sentence; no "…" from `short.py`. Then `WRITE_FIXTURES=1` to refresh `people_v2.json` and `person_v2.json` in `ios/SecondBrainKit/Tests/SecondBrainKitTests/Fixtures`.
- **Kit**: decoding tests for the new optional fields, and for payloads without them.
- **UI tests** (`ios/SecondBrainUITests/ScreenshotTests.swift:145-171, 308-320`). Kept as they are: `add-person`, `people-grid`, `attention-<kind>`, `person-menu`, `person-remove`, `person-remove-confirm`, `person-ask`, `person-add`, `person-open-all`, `person-add-date`, `person-cadence`, `about-edit`, `add-person-confirm`, `rename-field`, `person-picker`; the literal "Rename or Merge…"; the "Close" button on Ask; a face label that begins with "Sarah" and contains " open". New: `people-search`, `attention-all`, `truncated` (the probe; asserted absent).
- **Shots that change**: `08-people`, `09-person`, `10-person-scrolled`, `10b-person-timeline`, `24b-people-dark`, `38-rename-merge`, `39-ask-person`, `17-message`, `63-ipad-people` (now shows Sarah selected), `64-ipad-person`.
- **New shots**: `08b-people-under-bar` (scrolled, bar collapsed), `08c-people-large-type` (largest standard size), `08d-people-narrow` (320 pt wide), `08e-people-long-name`, `09b-person-dark`, `09c-person-large-type`, `09d-gifts-sheet`, `10c-person-nick`, `38b-merge-confirm`.
- **CI source check** for `lineLimit(`, `minimumScaleFactor(`, `truncationMode(` in the People sources.
- **Windows**: `cd windows && cargo test` for `present.rs` (captions, verbs, neutral tint); `build-windows.yml` on push.

### 8.4 Order and risk

1. Shared design-system step first (tokens, neutral avatar, bar backdrop), with Today and Lists.
2. Brain fields and fixtures, then Kit.
3. iPhone tab, then person page; iPad; Windows alongside (it is the long pole).
4. `docs/PARITY.md` in the same change.

Riskiest parts: the first set of pins (a wrong guess looks presumptuous; it is small, family-only, and one hold away from Unpin); the hidden-at-rest search field (fallback: the visible field); Windows editing parity (if it does not fit, it is written under Gaps, not left ✅); `AvatarView` being shared with four other screens.

---

## 9. Decisions for the owner

1. **How the People tab is organised.** Your pinned people as faces, then what needs you, then one list (recommended); or keep the "Family / Providers / …" sections, tightened (Option B, section 5). *Recommendation: pinned faces.* Your people stay in one fixed place, two headers replace four, and who is at the top is your choice and not a guess from a word list. The mockups should show both.
2. **Missed calls and late promises in Needs Attention.** Add them, each with a button that finishes it ("Call", "Done"), even though Today also lists them (recommended); or keep today's four kinds. *Recommendation: add both.* They are the two things you most plainly owe someone. Done in either place clears both; snoozing in People only hides it in People.
3. **Search.** A magnifying-glass button beside the title that opens search (recommended; gives 55 pt back on every visit), or the search field always showing as it does today. *Recommendation: the button.* If it does not feel right in the build, the visible field can come back without changing anything else.
4. **What ships now and what follows.** This spec as the first release, with three extras right after it: a "Birthdays & Dates" page for the whole year, a People widget (which closes the birthday-widget gap in `docs/PARITY.md`), and search that looks inside what you know about people (recommended); or all of it in one release. *Recommendation: two steps.* None of the three is what makes this better than today, and Windows already has the most catching up to do.
