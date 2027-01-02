# Platform parity

What each client does. Keep this current with every feature (see `CLAUDE.md`).
✅ = shipped · ➖ = not applicable · ⏳ = planned (listed under Gaps)

| Feature | iPhone | iPad | Widgets | Windows |
|---|---|---|---|---|
| Today timeline (events, reminders, now line, week strip) | ✅ | ✅ + inspector, 2 columns | ✅ Today, Up Next | ✅ |
| Widget layout: one-line header with weather, "N more ›" in section headers, one-line to-dos, countdown | ➖ | ➖ | ✅ Today, To-Dos (all sizes incl. iPad XL) | ✅ tray panel ("N more ›") |
| Every reminder for today on the to-do list, timed ones with their time ("5:00 Pick up dry cleaning"); Schedule holds events | ➖ (Today shows the timeline) | ➖ | ✅ Today, To-Dos, Lock Screen | ✅ tray panel |
| Others' overdue to-dos fade off the widget after N days (`rules.fade_others_days`) | ✅ setting (Widgets & Share) | ✅ setting | ✅ counted in "N more" | ✅ tray panel |
| Hide family-calendar duplicates of Second Brain's events ("Also on Family") | ✅ switch in Show on Today | ✅ + inspector note | ✅ (same timeline) | ✅ "Also on Family" (switch on iPhone/iPad) |
| Week at a glance | week strip | week strip | ✅ Week (medium/large/XL) | week strip |
| Tick off / move / snooze / edit / delete (from the tap menu; no drag-to-move) | ✅ sheet | ✅ inspector + Item menu | ✅ tick | ✅ |
| Keeps the connection across reinstall | ✅ Keychain backup + paste code | ✅ | connection code | ✅ (%APPDATA%) |
| Break It Down (steps) | ✅ | ✅ | ➖ | ✅ |
| Capture (type, dictate, share) | ✅ floating + (hold to talk) + share sheet | ✅ sidebar / floating + in portrait, drag & drop | ✅ controls | ✅ Win+Shift+Space |
| Ask your brain | ✅ | ✅ ⌘K | ✅ control | ✅ Ctrl+K |
| Review queue (approvals) — swipe cards like Learned | ✅ cards (Today card, Settings → Waiting for You) | ✅ sidebar page, cards | ✅ chip | ✅ Review → Messages: one card at a time (Add → / ← Skip, edit title, "For" picker) |
| Plan Today / Wrap Up — card decks like Learned | ✅ | ✅ ⌘⇧P / ⌘⇧W | ➖ | ✅ Today → Plan today / Wrap up: one card at a time (Today → / ← Leave it, Break it down, Day & time; Done → / ← Tomorrow, Next week, No date, Delete), "Your day" summary |
| People (profiles, About, gift ideas) | ✅ | ✅ split view | ➖ | ✅ |
| People v2: Needs attention (owed replies, late promises, birthdays, keep in touch), sections | ✅ | ✅ split view | ➖ | ✅ |
| Person v2: Message/Call/Ask/Add, Coming up, Open between you, gifts given, Dates, Keep in touch, Timeline | ✅ | ✅ detail column | ➖ | ✅ tabs (Overview / Timeline / About); Check in instead of Message |
| Ask about one person | ✅ person → Ask | ✅ | ➖ | ✅ |
| Keep-in-touch cards in Plan my day; birthday heads-ups (push 2 weeks / 1 day / day of) | ✅ | ✅ | ➖ | ✅ cards; toasts from the feed |
| Snooze / dismiss what needs attention (call nudges come back next cycle; undo) | ✅ swipe / hold a row; "Not now" on the call card | ✅ same | ➖ | ✅ row menu; "Not now" on the call card |
| Short titles: full → short (≤ 21) → tiny (≤ 12), whichever fits; rules at once, model checked | ✅ edit yours (Lock Screen title) | ✅ inspector | ✅ every row on every size, Lock Screen inline/rectangular, Week, holiday chip | ✅ tray, toasts, compact rows |
| Morning notification lists short titles | ✅ | ✅ | ➖ | ✅ toast |
| Lists (smart lists, saved collections) | ✅ | ✅ split view | To-Dos | ✅ |
| Lists v2: Today/Upcoming/Waiting/Someday across everything, your Reminders lists (hide), by day/person/list | ✅ | ✅ split view | ➖ | ✅ |
| Shopping lists by aisle, quick add without duplicates, re-add checked, move to aisle (learned) | ✅ | ✅ (context menu) | ➖ | ✅ aisle cards, ⋯ menu |
| Saved things as cards (picture, who recommended, Want/Done/Loved) | ✅ | ✅ grid | ➖ | ✅ |
| Weather (heads-ups, move suggestions, forecast) | ✅ | ✅ + forecast column | ✅ event heads-up, Week | ✅ |
| Learned things: keep / ignore one at a time (wait until you decide) | ✅ card deck | ✅ inspector deck | ➖ | ✅ Review → Learned (Keep/Ignore, → / ←) |
| Remove a person (undo, Removed People list) | ✅ menu | ✅ | ➖ | ✅ person page → Remove…, Undo, Settings → Removed people |
| Notifications | APNs / feed | APNs / feed | ➖ | toasts (feed + due times) |
| Offline copy | ✅ | ✅ | ✅ last day | ✅ |
| Settings (connection, notifications, appearance) | ✅ | ✅ | connection code | ✅ (connection code) |
| Model: pick from the server's list, Thinking (Off / Low / Medium / High / Model's default) | ✅ Settings → Advanced → Model | ✅ | ➖ | ➖ (from iPhone/iPad or the web) |
| Install / update the app from the brain (signed release, docs/SIGNING.md) | ✅ Settings → App Updates | ✅ | ➖ (signed with the app) | ➖ (the .exe comes from the release) |
| Retry messages the model couldn't read | ✅ Activity banner | ✅ | ➖ | ✅ Settings card |
| Which model read a message | ✅ message detail | ✅ | ➖ | ➖ (no Activity screen) |
| Assistants & glasses (MCP connector for Muse/Claude) | ✅ Settings → Assistants & Glasses | ✅ | ➖ | ➖ (from iPhone/iPad or the web) |
| "New build ready" push opens the install prompt | ✅ | ✅ | ➖ | ➖ (shows as a toast; the .exe comes from the release) |
| Settings layout: ten rows, then Routines / What It Reads / What It Makes / Advanced one level down; short labels, no long explanations | ✅ | ✅ | ➖ | ✅ short labels (its Settings is one page) |
| A to-do with no time: due now (today or no date), or on its day at the default time, 7:00 AM (a later day) | ✅ setting (Reminders & Calendar) | ✅ | ✅ shown with its time | ✅ (setting from iPhone/iPad or the web) |
| Bottom bar: compact tabs with a separate +; shrinks to the current tab as you scroll down, back on scroll up or a tap | ✅ | ➖ (system tab bar / sidebar) | ➖ | ➖ (side navigation) |
| Redesigned Today: one timeline, whole titles (no "…"), faces, Move on every row with Undo | ✅ | ✅ two columns + inspector | ✅ whole phrases that fit, never cut off | ✅ |
| Redesigned People: pinned faces (8), Needs attention with one button each, everyone else; a person as cards + day-by-day History; pin, dates, gift ideas edited in place | ✅ | ✅ split view, one column of cards | ➖ | ✅ cards in two columns when wide |
| Redesigned Lists: tiles with overdue counts, your order, Shopping List switch, one row everywhere, ticks stay in place for two seconds | ✅ | ✅ split view | ✅ List widget | ✅ |
| Search everything open and saved | ✅ | ✅ ⌘F | ➖ | ✅ Ctrl+F |
| In Cart / Bought Earlier, aisles from eight items, "already on the list" with Add Anyway, commas add several | ✅ | ✅ | ➖ | ✅ |
| Saved things with Loved / Done; Completed page with Removed and Restore | ✅ | ✅ | ➖ | ✅ |
| List widget (pick a list; tick from the Home Screen) and Add to List control | ➖ | ✅ extra large size | ✅ small to extra large, Lock Screen | ➖ widget; "Add to Groceries" in the tray |
| Overhaul v4: one thing first (a 48 pt title and one bright panel on every screen), the 8 pt grid, seven text sizes | ✅ | ✅ | ✅ seven sizes | ✅ 40 px titles, bright panel on Today and People |
| Ambient light: Today follows the hour and the weather; People is warm; a list and a person bring their own colour | ✅ | ✅ | ✅ Automatic background only | ✅ Today, People, Lists, Settings |
| Layered glass: frosted cards, one bright panel, clear floating controls, thick sheets; solid with Reduce Transparency or Increase Contrast | ✅ | ✅ | ➖ (iOS draws the widget's own glass) | ✅ translucent cards; dialogs and menus solid |
| "What's next" panel on Today: Next · in 1 h 14 min, Now · until 5:00 PM, or "The rest of today is yours" | ✅ | ✅ beside the day | ✅ (Up Next and Today widgets already lead with it) | ✅ |
| Today's cards (to review, weather, Plan / Wrap Up) as one stack; a tap fans them out | ✅ | ➖ open, there is room | ➖ | ➖ open, there is room |
| Rows about reaching someone (a call to return, a question, keep in touch, something they owe you): round Message and Call buttons, no words | ✅ People and a person's page | ✅ | ➖ | ➖ (Windows can't call or message) |
| A question someone asked you: Dismiss or Snooze it on their page, as in Needs Attention; it leaves both | ✅ swipe or hold | ✅ swipe or hold | ➖ | ✅ ⋯ on the row |
| What it learned overnight: Edit a card and Save to keep it in your own words; ignored or kept things don't come back reworded | ✅ | ✅ | ➖ | ✅ Review → Learned |
| Focus timer | ✅ | ✅ | ➖ | ⏳ |
| Weekly review | ✅ | ✅ | ➖ | ⏳ |

## Gaps

- Widgets: no People widget yet (birthdays, who needs a reply). The List widget's ticks need a connection.
- People: there is no all-birthdays page and search doesn't look inside facts, on any client.
- Windows: ticks and adds made with no signal are not queued (iPhone and iPad queue them).
- Windows: no Pick a Date calendar, no right-click menus (the ⋯ and Move buttons do the same), no Up/Down keys in lists.
- Windows: adding someone, changing a photo, and Message / Call are on iPhone and iPad only.
- iPad: a person's cards stay in one column, and aisles are labels in one card rather than separate cards.
- iPad: an event opens a sheet rather than the inspector.
- Windows: People and Lists need brain ≥ 0.32; there is no Message button (Windows can't send iMessage).
- Mac agent 0.12 sends Contacts birthdays/anniversaries; older agents don't, so only learned/added dates show.

- Windows: Focus timer and Weekly review aren't in the first version.
- Overhaul v4, a person's photo: contact photos are stored at 256 px, so the photo behind a person's hero is
  blurred and the sharp round photo sits on it. A sharp edge-to-edge photo needs larger photos from the Mac
  agent, the brain and the app.
- Overhaul v4, Windows: a list and a person have no light of their own (the page's light shows), Lists has no
  large Today tile, and there is no photo behind a person.
- Overhaul v4, widgets: the Black and White background choices stay pure; only Automatic takes the light.
- Overhaul v4: the system's own bar buttons (back, search, add) keep Apple's 44 pt size; our own round
  buttons are 48.
- Windows: brain-side settings (mail accounts, nightly learning, screenshots, calls, Show on Today incl. Hide duplicates, the model and its thinking level, the Assistants connector) are edited from the iPhone/iPad or the web dashboard.
- Windows has no Activity screen, so a message's model isn't shown there.
