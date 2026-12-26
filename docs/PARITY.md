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
| Focus timer | ✅ | ✅ | ➖ | ⏳ |
| Weekly review | ✅ | ✅ | ➖ | ⏳ |

## Gaps

- Widgets don't show People v2 / Lists v2 yet (a birthday or shopping-list widget isn't in this round).
- Windows: Lists needs brain ≥ 0.24 (the old Lists page is gone); there is no Message button (Windows can't send iMessage).
- Mac agent 0.12 sends Contacts birthdays/anniversaries; older agents don't, so only learned/added dates show.

- Windows: Focus timer and Weekly review aren't in the first version.
- Windows: brain-side settings (mail accounts, nightly learning, screenshots, calls, Show on Today incl. Hide duplicates, the model and its thinking level, the Assistants connector) are edited from the iPhone/iPad or the web dashboard.
- Windows has no Activity screen, so a message's model isn't shown there.
