# Brain ↔ mac-agent API contract

All agent endpoints require `Authorization: Bearer <agent_token>`. Bodies are JSON
(`Content-Type: application/json`). Times are ISO-8601 with a UTC offset
(e.g. `2026-11-19T16:52:00-06:00`). Unknown fields must be ignored by both sides.

## POST /api/events

Submit one inbound message. `event_id` is the idempotency key.

```json
{
  "event_id": "imessage:48213",
  "source": "imessage",
  "sender_handle": "+17855550000",
  "sender_label": "Wife",
  "chat_id": "iMessage;-;+17855550000",
  "is_from_me": false,
  "received_at": "2026-11-19T16:52:00-06:00",
  "text": "Can you grab eggs tomorrow? We're out",
  "recent_context": ["Me: heading home soon", "Wife: ok"]
}
```

- `sender_label` is optional; the brain overrides it from its allowlist.
- `is_from_me` is optional (default `false`). For messages the user sent, the agent
  sets `sender_handle` to the other party's handle (what chat.db `handle_id` points
  at) and `is_from_me: true`.
- `recent_context`: up to ~5 previous messages in the same chat, oldest first,
  each prefixed `"Me: "` or `"<label or handle>: "`.

Response `200`:
```json
{"status": "accepted" | "duplicate" | "ignored", "event_id": "imessage:48213"}
```
`ignored` = not allowlisted (nothing stored). Any `2xx` means "consumed — advance the
checkpoint". `401` = bad token. `422` = malformed (the agent should log it and skip the
event, not retry forever). `5xx`/network error = retry later.

## GET /api/agent/commands?wait=30

Long-poll for work. Returns as soon as at least one command is available, or after
`wait` seconds (max 55) with an empty list.

```json
{"commands": [
  {
    "command_id": "cmd_01JD...",
    "event_id": "imessage:48213",
    "op": "create_reminder",
    "payload": { ... }
  }
]}
```

A delivered command is leased for 5 minutes; if no result arrives it is delivered again
(up to 5 times, then it is marked failed). The agent must therefore be idempotent (see the
`tag` field), and must execute commands **sequentially in the order returned** — a retry or
edit queues `delete_item` for the old item before the `create_*` that replaces it.

### Payloads

`create_reminder`
```json
{
  "title": "Pick up eggs",
  "list": "Groceries",
  "create_list_if_missing": true,
  "due": "2026-11-20",            // YYYY-MM-DD or null
  "due_time": null,               // "HH:MM" local or null (date-only due)
  "alert": "2026-11-20T16:00:00-06:00",  // or null = no alarm
  "notes": "From Wife: \"Can you grab eggs tomorrow? We're out\"\n[ha:imessage:48213]",
  "tag": "[ha:imessage:48213]",
  "url": null,                    // optional link, set as the item's URL (e.g. a gift idea's product page)
  "section": "Sarah",             // optional: section in `list` (a column in Reminders' column view), created if missing
  "tags": ["Sarah"],              // optional: hashtags without '#', letters/digits only
  "title_fallback": "Sarah · Kindle Paperwhite"  // optional: title used when section/tags can't be applied
}
```
`section` and `tags` need Apple's **private** ReminderKit framework (EventKit has no API for
either). The agent checks once at startup whether the needed classes/selectors exist. If they
don't, or `use_reminderkit` is false in the agent config, it creates the reminder with
`title_fallback` as its title instead. If applying fails after the reminder was created, it
renames the reminder to `title_fallback`. Either way the result is `done` with a `warning`.
`list` may be any name, including emoji and a person's name (e.g. `"🎁 Gifts for Sarah"`); it is
matched in canonical Unicode form (then case-insensitively) and created when missing if
`create_list_if_missing` is true.

`create_event`
```json
{
  "title": "Dentist",
  "calendar": "Family",
  "start": "2026-11-24T15:30:00-06:00",
  "end": "2026-11-24T16:30:00-06:00",
  "all_day": false,               // when true, use the local date parts of start/end; end is inclusive
  "location": null,
  "alert_minutes_before": 30,     // or null
  "notes": "From Wife: \"...\"\n[ha:imessage:48300]",
  "tag": "[ha:imessage:48300]",
  "url": null                     // optional
}
```

`update_item` (agent ≥ 0.3.0)
```json
{
  "apple_item_id": "x-apple-..." | null,
  "tag": "[ha:imessage:48213]",
  "kind": "reminder" | "event",
  "changes": {                    // only keys PRESENT are applied; explicit null clears the field
    "title": "Pick up eggs",
    "due": "2026-11-22" | null,   // reminders: with due_time → dueDateComponents (date-only if due_time null/absent); null removes the due date
    "due_time": "HH:MM" | null,   // alone (no "due"): changes the time on the existing due day
    "alert": "2026-11-22T16:00:00-06:00" | null,  // reminders: replaces all alarms with one absolute alarm; null removes all
    "completed": true,            // reminders: isCompleted
    "start": "ISO8601", "end": "ISO8601", "all_day": true,  // events; moving start without end keeps the length; relative alarms untouched
    "location": "..." | null,
    "url": "..." | null
  },
  "notes_append": "Updated from Me: \"I'll do it tomorrow\"" | null   // appended on a new line; [ha:] tag lines stay last
}
```
Lookup: by `apple_item_id`; if null or not found, by `tag` (same search as idempotency). Not found →
`failed` with error `"item not found"`. Malformed dates → `failed` before anything is changed.
Success → `done` with the item's identifier.

`delete_item`
```json
{"apple_item_id": "x-apple-..." | null, "kind": "reminder" | "event" | null, "tag": "[ha:imessage:48213]"}
```
`tag` is optional. If `apple_item_id` is null or not found and a tag is given, the item with that tag is
deleted (both kinds are searched when `kind` is null). The brain may send a null id with a tag when the
create has not reported back yet — commands run in order, so the create has already executed.

Idempotency: before `create_*`, search the target (all reminder lists / calendars ±1 year
around `start` or `due`) for an item whose notes contain `tag`. If found, report it as
`done` with its identifier instead of creating a duplicate. Deleting an item that no
longer exists is reported as `done`.

## POST /api/agent/commands/{command_id}/result

```json
{"status": "done" | "failed", "apple_item_id": "x-apple-..." , "error": null, "warning": null}
```
`warning` is set when the item was created but something optional didn't work, e.g.
`"ReminderKit unavailable — used title fallback"`. The status is still `done`.
`apple_item_id` = EventKit `calendarItemIdentifier`. Response `200 {"ok": true}`.
`404` = unknown command (drop it).

## POST /api/agent/heartbeat (every 60 s)

```json
{
  "agent_version": "0.1.0",
  "last_rowid": 48213,
  "fda_ok": true,
  "reminders_ok": true,
  "calendar_ok": true,
  "uptime_s": 3600,
  "buffered_events": 0,
  "allowlist_version": 7,
  "allowlist_size": 3,
  "reminderkit_ok": true,
  "contacts_ok": true,
  "photos": "granted",
  "calls_ok": true
}
```
- `allowlist_version`: `settings_version` of the allowlist the agent is filtering with, or
  `null` when it has never synced one (or sync is off).
- `allowlist_size`: number of handles + chat ids in the active prefilter.
- `reminderkit_ok`: `true` = sections + tags work on this Mac (private ReminderKit), `false` = not
  available (title fallback in use), `null` = not probed yet.
- `contacts_ok`: Contacts access granted (optional; only used for contact photos). Agents
  before 0.6.0 omit it.
- `photos` (agent ≥ 0.9): Photos access for screenshots — `granted` | `limited` | `denied` |
  `not_determined`; `null` while screenshots are off. `calls_ok`: the call history is readable
  (`null` while calls are off). The System page shows both.

Response `200 {"ok": true, "settings_version": 7}`. When `settings_version` differs from the
agent's cached `allowlist_version`, the agent refetches `GET /api/agent/config`.

## GET /api/agent/config

The brain-managed iMessage allowlist (edited on the dashboard's Settings page). The agent fetches
it at startup, whenever the heartbeat reports a new `settings_version`, and every ~10 minutes as a
fallback, and caches it in `synced_config.json` so it keeps filtering while the brain is down.

```json
{
  "settings_version": 7,
  "allow": {
    "handles": ["+17855550000", "someone@icloud.com"],
    "chat_ids": ["iMessage;+;chat123456"]
  },
  "allow_self_notes": false,
  "screenshots": {"enabled": true, "catch_up_days": 0},
  "calls": {"enabled": true, "voicemail": true}
}
```

- `screenshots` / `calls` (brain ≥ 0.19): the switches from Settings. Missing (older brain) = off.
  `catch_up_days` (0–7): on first run, or when raised, the agent also reads that many days back, once.

- Handles are normalized: emails lowercased; phone numbers `"+"` + digits, a 10-digit US number
  prefixed with `1`. The agent normalizes chat.db handles the same way before comparing.
- A message matches if its normalized handle is in `handles`, or its chat GUID or
  `chat_identifier` is in `chat_ids`. For `is_from_me` messages the handle is the other party's
  (or the chat identifier in group chats).
- The agent filters **at send time** (when draining its outbox) as well as at scan time, so
  list changes apply to events already buffered. Until a list has been synced at least once, the
  agent holds events instead of sending or dropping them. Events that don't match are dropped
  locally and the checkpoint moves past them; only the ROWID is logged.
- A `404` (brain that predates this endpoint) makes the agent fall back to its local
  `allow_handles` until the endpoint appears.

## GET /api/agent/tracked  (completion sync)

The open items the brain wants status for (≤500), plus how often to ask again.

```json
{"items": [{"apple_item_id": "x-apple-...", "kind": "reminder", "tag": "[ha:imessage:1]"}],
 "interval_s": 300}
```

The agent syncs ~30 s after startup, then every `interval_s` (clamped 60–3600, default 300), and
also 5 s after it executes commands (debounced; a burst can delay it by at most 30 s). Runs never
overlap. A `404` means the brain predates completion sync: the agent stops asking until it restarts.
Network errors just wait for the next interval.

## POST /api/agent/item-status

Batches of ≤200:

```json
{"items": [{"apple_item_id": "x-apple-...", "kind": "reminder", "exists": true,
            "completed": true, "completed_at": "2026-11-21T09:12:00-06:00",
            "title": "Pick up eggs", "due": "2026-11-21", "due_time": null,
            "start": null, "end": null}]}
```

- Lookup is by `apple_item_id`; if that fails the agent searches once by `tag`, and if found under a
  different identifier reports it under the ORIGINAL `apple_item_id` with `"found_id": "<new id>"`.
- `exists: false` is sent only when the agent could definitely have seen the item (store loaded,
  full access for that kind, neither lookup found it). Missing permission or a store error → the
  item is left out of the batch, never reported as missing.
- `completed`/`completed_at`/`due`/`due_time` are for reminders (null for events);
  `start`/`end` for events. Unset values are explicit `null`; `found_id` is omitted when unused.

Response `200 {"ok": true, "updated": n}`.

## POST /api/agent/snapshot  (full calendar picture, agent ≥ 0.6.0)

Everything on the user's calendars and reminder lists for the coming days — not only items the
brain created — so the app can show a complete "Up next" / "Coming up". Sent after every
completion-sync run that reached the brain (same cadence, including the debounced run after
commands); replaces the brain's previous snapshot.

```json
{"generated_at": "2026-11-22T08:00:00-06:00", "range_days": 7,
 "events": [{"id": "x-apple-...", "title": "Dentist", "start": "2026-11-24T09:00:00-06:00",
             "end": "2026-11-24T10:00:00-06:00", "all_day": false, "calendar": "Family",
             "calendar_color": "#FF2D55", "location": null, "ours": false}],
 "reminders": [{"id": "x-apple-...", "title": "Pick up eggs", "list": "Groceries",
                "list_color": "#34C759", "due": "2026-11-22", "due_time": "17:00",
                "priority": 0, "ours": true}],
 "calendars": [{"title": "Family", "color": "#FF9500", "kind": "event", "account": "iCloud"},
               {"title": "Groceries", "color": "#34C759", "kind": "reminder", "account": "iCloud"}]}
```

- `events`: all calendars, from now − 7 days (so the app's week strip has past days) to now + `range_days`, recurring events expanded into
  occurrences, canceled events skipped, sorted by `start`, ≤400. Occurrences of a recurring event
  share an Apple identifier, so their `id` is `"<calendarItemIdentifier>/<start>"`; one-off events
  use the plain identifier.
- `reminders`: incomplete reminders with a due date from now − 30 days (overdue) to now +
  `range_days` (sorted by due, ≤400), then incomplete reminders with **no** due date (`due: null`,
  ≤300, agent ≥ 0.7) — the brain uses those to skip duplicates ("milk" is already on Groceries). `due_time` is
  `null` for date-only reminders; `priority` is EventKit's 0 (none) / 1–9 (1 = high).
- `calendars` (agent ≥ 0.7): every calendar (`kind: "event"`) and reminder list (`kind: "reminder"`),
  even empty ones, ≤100 — the app's "Show on Today" picker and the model's list of your lists.
  `account` is the source (iCloud, Exchange…). `null` when unreadable; older agents omit it and the
  brain derives names from the items.
- `ours`: the item's notes contain a `[ha:` tag (created by Second Brain).
- Times are ISO 8601 with the Mac's local offset; colors are `#RRGGBB` (best effort, else `null`).
- A kind the agent cannot read (no permission, store not loaded) is sent as `null` = "keep what
  you had", never `[]`. If neither is readable nothing is posted.
- A `404` turns snapshots off until the agent restarts; other errors retry next run.

Response `200 {"ok": true}`.

## POST /api/agent/avatars  (contact photos, agent ≥ 0.6.0)

Names and photos from the Mac's Contacts for the synced allowlist `handles` (chat ids are not
included). Nothing else from Contacts is read or sent.

```json
{"people": [{"handle": "+17855550000", "name": "Sam Rivera",
             "image": "<base64 JPEG>", "image_hash": "3f78…(sha1 hex of the JPEG)"},
            {"handle": "someone@icloud.com", "name": null, "image": null, "image_hash": null}]}
```

Agent ≥ 0.12 may add `"birthday"` and `"anniversary"` (`"1985-03-03"`, or `"--03-03"` without a year) from the
contact; older brains ignore them.

- One entry per allowlisted handle (normalized as in `/api/agent/config`); no matching contact →
  `name`/`image`/`image_hash` are `null`. Matching: phone numbers normalized the same way, emails
  case-insensitively.
- `image`: the contact thumbnail (or the full photo downscaled), ≤256 px JPEG, ≤96 KB before base64;
  bigger → `null`.
- Sent when the allowlist changes, at startup once an allowlist is known, and every 24 h — but only
  if some handle, name or photo changed since the last successful post (the agent keeps a
  fingerprint in `avatars.json`). The full list is sent each time; it replaces the previous one.
- Without Contacts access the agent sends nothing (heartbeat `contacts_ok: false`). A `404` turns
  this off until the agent restarts.

Response `200 {"ok": true}`.

## POST /api/agent/screenshots  (agent ≥ 0.9, brain ≥ 0.19)

New screenshots from the Photos Screenshots album (synced from the iPhone by iCloud Photos), polled
every 2 minutes. The agent recognizes the text on the Mac (Vision, `.accurate` + language correction)
and drops — sends nothing about — anything under 12 characters or that looks like a password,
one-time/verification code, PIN, card number (Luhn-valid 13–19 digits), routing + account number,
or a bank/balance screen. Images never leave the Mac.

```json
{"items": [{"asset_id": "6F1C…/L0/001", "taken_at": "2026-12-02T09:14:03-06:00",
            "text": "Emma's recital is Friday at 6pm in the school gym"}]}
```

Each item becomes an event `source: "screenshot"`, `event_id: "screenshot:<sha1(asset_id)[:16]>"`,
sender "Me", subject "Screenshot", text capped at 4000, handled like a note to self (the prompt says
it's text read from a screenshot and that screen chrome is noise). A screenshot that ends up with
nothing to do keeps only a bare skipped row: its text, extraction and traces are deleted. Response
`{"ok": true, "accepted": n, "items": [{"asset_id", "event_id", "status": "accepted"|"duplicate"}]}`;
`{"ok": true, "accepted": 0, "disabled": true}` when screenshots are off.

## POST /api/agent/calls  (agent ≥ 0.9, brain ≥ 0.19)

New rows of `~/Library/Application Support/CallHistoryDB/CallHistory.storedata` (ZCALLRECORD; Core Data
dates = seconds since 2001-01-01), checked every poll; the first run starts after the newest call.

```json
{"calls": [{"id": "ZUNIQUE_ID or pk-<Z_PK>", "handle": "+15552013000", "name": "Dr. Lee's office",
            "in_contacts": true, "at": "2026-12-02T14:14:00-06:00", "answered": false, "outgoing": false,
            "duration": 0}],
 "voicemails": [{"id": "vm-4", "handle": "+15552013000", "at": "2026-12-02T14:15:10-06:00",
                 "transcript": "Hi, this is Dr. Lee's office…"}]}
```

- `name`: the contact's name when the agent has Contacts access (`in_contacts: true`), else the call
  log's cached name or null. `voicemails` is `[]` unless the Mac has a readable voicemail store.
- The brain keeps call rows for 48 h. A missed incoming call (`answered` and `outgoing` false) from
  someone known — in Contacts, a watched person, or a Contacts photo/name the agent sent — or from any
  number with ≥ 2 missed calls in 24 h becomes, `watch.calls.wait_min` (10) minutes after the latest
  one, an event `source: "call"` (`event_id: "call:<handle>:<date>"`, one per number per day) planned
  like any other: a "Call back <name or number>" to-do due now, person = the name, notes "Missed at
  2:14 PM · 2 calls" + the voicemail transcript. No model call. Skipped when, since the first missed
  call, you called them, picked up a later call from them, or they texted. An outgoing call to the
  number later ticks the open "Call back" off (`update_item` completed). Unknown one-off numbers:
  nothing.
- Response `{"ok": true, "stored": n, "completed": n, "reminded": n}` (the check also runs right away).

## Dashboard / debugging (no agent token; protect with Tailscale)

- `GET /` live feed, `GET /events/{event_id}` trace, `GET /health`, `GET /stats`
- `GET /api/health` JSON health summary
- `GET /api/stream` Server-Sent Events (`data: {"event_id": "..."}` on every change)
- `POST /api/events?sync=true` (with the agent token) processes the event before
  responding and returns the final status — handy for `curl` testing.

## App API (`/api/v1`, brain ≥ 0.9)

Used by the native iPhone app (`ios/`). Same auth as the dashboard (HTTP Basic with the dashboard
password, when one is set); no Origin header is needed. Read-only screens:

| Endpoint | Returns |
|---|---|
| `GET /api/v1/info` | app name, versions, badge count, review count, agent/model health |
| `GET /api/v1/home` | greeting, next up, today's picks, needs-you, agenda (incl. your own iCloud items), recent |
| `GET /api/v1/today` | picks, done today, today's events, tomorrow's candidates |
| `GET /api/v1/weekly` | stale cards for the weekly reset |
| `GET /api/v1/people`, `/api/v1/people/{key}` | roster with counts; one person's items and messages |
| `GET /api/v1/items?tab=todos\|collections\|history` | items (with history + origin), collections by person, next 14 days |
| `GET /api/v1/review` | messages waiting for a yes/no, with their proposals |
| `GET /api/v1/activity?q=&status=&source=` | messages, status counts |
| `GET /api/v1/events/{event_id}` | one message: trace, commands, items, what can be done |
| `GET /api/v1/system` | health, funnel, latency, 14-day chart, alerts, open commands |
| `GET /api/v1/notifications?after=ID` | the notification feed (what web push sends), for local notifications |
| `GET /api/v1/timeline?day=YYYY-MM-DD` | one day as a timeline (brain ≥ 0.11, see below) |
| `POST /api/v1/review/approve` | `{event_id, edits: {command_id: {person?, title?}}}` — approve what's held after changing a title, or who a saved item (gift idea …) is for; 409 if it isn't waiting for review or the person edit isn't on a saved item |
| `GET /api/v1/items/{id}` | one item `{item}` (with its message) |
| `PATCH /api/v1/items/{id}` | `{title?, person?, notes?}` — `person: null` unties it. Registry right away; a Mac title update is queued (or a not-yet-sent create is corrected). With `rules.person_in_title`, " · Old" in the title becomes " · New" |
| `POST /api/v1/people/{key}/rename` | `{to}` — re-ties every item about that person to `to` (merging into an existing name is fine); a watched person's allowlist label is renamed too → `{person}` |
| `POST /api/v1/people/{key}/photo` | `{photo: base64 JPEG ≤ 200 KB}` → `{person}`; `DELETE` removes it. Beats the Contacts photo, keyed by name (survives renames), served at `/avatars/pp-….jpg` |
| `GET /api/v1/me` · `POST /api/v1/me` | `{name, photo}`; POST takes `{name?, photo?, remove_photo?}`. Also in `/api/v1/info` as `me` |
| `POST /api/v1/ask` | `{question}` → `{answer, sources: [{kind: item\|message, id, title, subtitle, event_id, person}], ok}` — keyword retrieval over items (any status), saved notes, gift ideas and recent messages; your model answers in 1–3 sentences from those only. `ok: false` when the model is down (sources still returned) |
| `POST /api/capture` | `{text, via?: "share"}` — shared text is marked "Shared from iPhone" |
| `PATCH /api/v1/items/{id}` `repeat` | `{"repeat": {"freq": "daily"\|"weekly"\|"monthly"\|"yearly", "interval": 1–99}}` or `{"repeat": null}` — reminders only (400 otherwise); a reminder without a date gets today. Marking a repeating reminder done moves it to its next date (skipping ahead if late) and it stays open; Reminders advances the same reminder |
| `POST /api/v1/items/{id}/steps` | `{"toggle": i}` \| `{"add": "text"}` \| `{"remove": i}` \| `{"set": ["…"]}` → `{item}`; items carry `steps` and `steps_done` (indices). Brain only; finishing every step doesn't finish the task |
| calendar duplicates (brain ≥ 0.26) | when an event on one of your shown calendars (Family, Extended…) is a clean duplicate of an event Second Brain made — same start (±15 min; same day for all-day), most of the shorter title's words in common (two words, or one word plus the same place or the exact same time) — the timeline, widgets and week leave the calendar's copy out and the kept event carries `also_on: ["Family"]`. On by default; `GET /api/v1/sources` adds `hide_duplicates`, `PUT /api/v1/sources/duplicates {"hide": bool}` changes it (400 otherwise) and returns the sources |
| model (brain ≥ 0.27) | `GET /api/v1/llm` → `{model, thinking, levels, models, reachable, model_found, latency_ms, error}`: the model in use, how hard it thinks (`off` · `default` · `low` · `medium` · `high`) and what the OpenAI-compatible server lists at `/models` (asked live, 5 s; when it can't be reached `reachable` is false with `error`). `PUT /api/v1/llm {"model"?, "thinking"?}` saves them like any setting (`llm.model`, `llm.reasoning`; 400 on a bad level or empty name) and returns the same. Low/Medium/High send `reasoning_effort` (and `chat_template_kwargs.reasoning_effort`) and raise the floor to 2048/4096/8192 tokens and 60/120/180 s; Off sends `enable_thinking: false`; with `llm.reasoning` unset, `llm.disable_thinking` decides between Off and the model's default |
| app install (brain ≥ 0.28) | `GET /api/v1/app/build` → `{available, version, build, bundle_id, tag, published_at, latest_tag, latest_signed, install_url, page_url, problem, error, checked_at}`: the newest signed iPhone/iPad build from the latest GitHub release (`SecondBrain-v1.0.N-signed.ipa.enc`, decrypted with `app_updates.passphrase`; checked at most every 30 min), `install_url` an `itms-services://` link when the brain has it and `dashboard.public_url` is https. `problem`: `not_set_up` · `not_https` · `no_signed_build` · `error` (a failed check keeps the last good build and sets `error`). `POST /api/v1/app/build/check` checks now. iOS fetches `GET /dist/<token>/manifest.plist` and `/dist/<token>/SecondBrain.ipa` without a login (404 for a wrong token); `GET /install` is the web page. See docs/SIGNING.md |
| retry failed reads (brain ≥ 0.30) | `GET /api/v1/activity/failed?days=14` → `{count, days, last_error}`: messages the model couldn't read; `POST /api/v1/activity/retry-failed {"days"?: 1–90}` → `{ok, retried}` puts them back in the queue (oldest first, read with today's model). `GET /api/v1/activity` adds `failed_reads`. A model-server 404 / "model not found" / 401 / 403 is now treated like an outage: the message waits (attempts aren't used up) and one alert says the model isn't served; five unreadable messages in a row send one `llm_errors` alert |
| model per message (brain ≥ 0.30) | `GET /api/v1/events/{id}` adds `read_by: {model, thinking}` (from the latest read; null for older messages) |
| connector (brain ≥ 0.30) | MCP Streamable HTTP at `POST /mcp/<token>` (or `/mcp` + `Authorization: Bearer`), tools `get_day`, `list_todos`, `capture`, `add_to_list`, `complete_todo`, `ask`, `about_person` (settings `connector.enabled`, `allow_changes`, `allow_ask`, `public_url`). `GET /api/v1/connector` → `{enabled, allow_changes, allow_ask, url, needs_https, funnel_command, tools, last_used_at, last_tool, calls}`; `POST /api/v1/connector/rotate` makes a new token. See docs/CONNECTOR.md |
| calendar duplicates, family calendars (brain ≥ 0.30) | the same event on two of your shown calendars (Family and Extended) is also merged: the copy with a place (then the longer title) stays, with `also_on` naming the other |
| app update push (brain ≥ 0.30) | a new signed build (checked every 10 min) sends a `system` push "Second Brain 1.0.N is ready — tap to install." with url `/install` (the app opens the install prompt) |
| short titles (brain ≥ 0.25) | timeline/widget entries and items carry `short_title` (≤ 21 chars) and `tiny_title` (≤ 12) — null where the title already fits that size. Rules give them at once (drop filler like "remember to"/"check if"/"the", abbreviate "appointment"→"appt", "about"→"re:", keep names and the thing itself); the model rewrites them in batches every minute and its answer is only used when it fits, is shorter and uses no new words. Cached by title (`short_titles_v2`). Clients show the longest of title/short/tiny that fits. `PATCH /api/v1/items/{id}` `{short_title}` sets yours (""/null = automatic; tiny then comes from yours); items also have `short_title_mine`. A new title clears yours. The morning notification lists short titles |
| `GET /api/v1/widget` | the Home Screen widgets: `next`, the rest of today's `schedule` (events + timed reminders), `todos` (every reminder for today — overdue, timed later today (0.29+; they're also in `schedule` for older widgets), untimed today and undated — overdue first, then timed ones by time, then promises), `all_day`, `counts` {schedule, todos, overdue, done_today}; entries have the timeline's entry shape; `faded` (0.21+): overdue to-dos tied to someone else, overdue for `rules.fade_others_days`+ days (default 3, 0 = never) — left out of `todos` but counted (`counts.faded`; the widget shows "N more"); `weather` (0.21+): `{temp, high, low, rain_pct, code, summary}` or null. Timeline entries carry `faded: bool` (Today still shows them) |
| `GET /api/v1/widget/week` | the Week widget (0.20+): `date`, `days` [{date, all_day, entries (no carried items, no done reminders, today's past events dropped), count, weather {high, low, rain_pct, code, summary} \| null}] for today + 6 |
| `GET /api/v1/plan` | Plan my day as cards (0.23+): `{date, now, cards: [{entry (timeline entry shape), why, first_step, suggest_at (ISO, a free half hour today) \| null, suggest_label ("10:00 AM · before Lunch with Nick" / "Anytime today")}]}` — every loose to-do: Second Brain's ranked like the morning picks, then your own overdue / due-today-untimed reminders. Keep = reschedule / apple move to `suggest_at`; leave = no change |
| `GET /api/v1/sources` | calendars and reminder lists, and which are shown on Today |

### Today timeline (brain ≥ 0.11)

`GET /api/v1/timeline?day=` (default today, brain timezone):

```json
{"date": "2026-11-28", "today": "2026-11-28", "now": "2026-11-28T11:42:00-06:00",
 "week": [{"date": "2026-11-22", "count": 0}, "… 7 days, Sunday … Saturday"],
 "added_today": 4,
 "banner": {"count": 1, "entry": {"event": {"…": "as in /review"}, "proposals": [], "reasons": []}},
 "all_day": [Entry], "entries": [Entry]}
```

Entry: `id` (`item:<item_id>` or `apple:<apple_id>`), `kind` (`event`|`reminder`), `title`, `at`
(placement), `start`/`end` (events), `due`/`due_time` (reminders), `all_day`, `done`, `late`,
`carried`, `past`, `ours` (made by Second Brain), `item_id`, `apple_id`, `color`, `calendar`
(calendar or list name), `location`, `category` (`todo`|`promise`|`waiting`|`event`), `person`
(`{key, label, photo}`, who it came from), `origin_event_id`, `source_at` (when that message arrived).

- Events sit at `start`; all-day events are in `all_day`; ended events are `past`.
- Reminders sit at their due time. On today, open reminders already due — an earlier day, an
  earlier time, or today with no time — are `carried` with `at` = `now` (`late` when overdue).
- A reminder with no time on another day is an entry with `all_day: true` at 23:59 (shown last, "Anytime").
- Completed today: Second Brain's to-dos and reminders you ticked in the app stay with `done: true`, at the
  time they were ticked (brain ≥ 0.32.1: also your own reminders that have no date).
- Only shown calendars and lists; Second Brain's own (the default calendar, the reminder and
  waiting lists, collection lists) are always shown. `banner` is the newest message waiting for review.
- `week[].count` = items on that day (carried ones not counted).

Brain ≥ 0.19: entries also have `weather` — for outdoor events only, a heads-up like
`"70% rain at 5 PM"`, `"28° at 7 AM"`, `"97° at 2 PM"` (all-day: `"70% rain"`, `"High 97°"`), else null —
and the response has `weather` (brain ≥ 0.33; today only, else null): `{temp, high, low, rain_pct, code, summary}`, the
same object as the widget's, for the line under Today's title and the light behind it; and `weather_suggestions` (see Weather; for today: the next 7 days', for another day:
that day's). The widget's entries carry `weather` too.

### Weather (brain ≥ 0.19)

Forecast for `weather.home` from Open-Meteo (no key; °F; every 3 h, nothing without a home). The
model tags titles as outdoor or not in the background (batch `outdoor`, cached by title); an item's
own flag wins (`PATCH /api/v1/items/{id} {"outdoor": true|false|null}`; items carry `outdoor`).
Outdoor reminders (yours or Second Brain's, not repeating) due in the next 7 days on a day — or at the
due hour when timed — with rain ≥ `rain_pct` (60), a high ≤ `cold_f` (32) or ≥ `hot_f` (95) get a
suggestion to move to the nearest clear day within ±3 days (earlier first, never the past).

| Endpoint | Does |
|---|---|
| `GET /api/v1/weather` | `{enabled, home: {lat, lon, label}\|null, updated_at, days: [{date, high, low, rain_pct, code, summary}] (7, from today), suggestions: [Suggestion]}` |
| `POST /api/v1/weather/suggestions/{id} {"action": "accept"\|"dismiss"}` | accept moves the reminder (Second Brain's via reschedule, yours via the Mac like `/apple/{id}/move`, keeping its time); dismiss hides it for good (and is a learning signal) → the GET shape; 404 when gone |
| `PUT /api/v1/weather/home {"lat", "lon", "label"}` | sets home (settings `weather.home.*`) and fetches a forecast now → the GET shape; 400 on bad numbers |

Suggestion: `{id, item_id|null, apple_id|null, title, due, due_time, reason: "Rain 70% Saturday",
suggest_due: "YYYY-MM-DD", suggest_reason: "Friday — dry, 61°"}` (reasons say "today"/"tomorrow"
when they apply; cold/heat read "Cold 28° Saturday" / "Hot 97° Saturday").

### Show on Today

`GET /api/v1/sources` → `{"calendars": [Source], "lists": [Source]}`, Source =
`{"name", "color", "ours", "shown", "account", "count"}` (Second Brain's own first).
`POST /api/v1/sources {"kind": "calendar"|"list", "name": "...", "shown": false}` → the same shape.

### Your own reminders, people from Contacts

| Endpoint | Does |
|---|---|
| `POST /api/v1/apple/{apple_id}/done {"done": true\|false}` | ticks/unticks any reminder (queues `update_item` with `completed`) |
| `POST /api/v1/apple/{apple_id}/move {"due": "YYYY-MM-DD"\|null, "due_time": "HH:MM"\|null}` (null due = no date, brain ≥ 0.32) | moves any reminder (due, time, alert); the timeline moves at once → `{"ok", "status": "moved", "label"}` |
| `POST /api/v1/people {"name", "label", "handle", "photo": base64 JPEG\|null, "is_me": false}` | watch someone picked from Contacts: adds the allowlist entry (the Mac re-syncs, so their texts are read right away) and stores the photo (≤200 KB JPEG) → `{"person": Person}`; `409` if already watched |
| `DELETE /api/v1/people/{key}` | stop watching (their items stay) |

### Nightly learning (brain ≥ 0.18)

Every night at `learning.time` (default 03:00, `learning.enabled`) the brain asks your own model two things:

1. **Lessons** — from what you changed since the last run (re-tied to someone else, retitled, moved/snoozed,
   deleted, undone, skipped in review, typed a Lock Screen title, made it repeat, changed in Apple Reminders),
   it keeps ≤ 40 short house rules ("Untimed chores from Sarah are for the evening."). They go into the
   extraction prompt ("What you've learned about how I like things", prompt `extract-v8`). A learned rule seen
   once and not again for 45 days is dropped; rules you add (`source: "you"`) are never changed or dropped by the night.
2. **People profiles** — for everyone with something new (plus up to 15 empty profiles with history):
   relationship, also-called names, gift likes, facts, summary. Fields you edit are pinned (kept as-is);
   also-called names only grow. Re-tying a mentioned-only name to someone (edit, rename/merge) teaches the alias
   at once. Known names are applied to new items (`action.person` "Alex's brother" → "Nick"; "my brother (by Sarah)"
   only when Sarah says it) — trace step "Known names". Profiles also feed a "People" prompt block and Ask.

If the model is down the run records nothing new and the same corrections are tried again the next night.

| Endpoint | Does |
|---|---|
| `GET /api/v1/learning` | `{enabled, time, last_run, lessons: [{id, text, seen, first_seen, last_seen, source: "night"\|"you"}], learned_last}` — lessons most-confirmed first. `learned_last` = `{at, lessons_added: [{id, text}], lessons_revised: [{id, text}], lessons_removed: [text], profiles: [{key, label, changes: [str]}], signals}` or null |
| `POST /api/v1/learning/lessons {"text"}` | add your own rule → the GET shape; 400 if empty or longer than a sentence |
| `DELETE /api/v1/learning/lessons/{id}` | forget a rule → the GET shape; 404 if unknown |
| `POST /api/v1/learning/pending/{id} {"action": "keep"\|"ignore", "text"?}` | keep one learned thing (used from the next message on) or ignore it → the GET shape (`pending` is what still waits); 404 if already handled. Brain ≥ 0.34: `text` with keep is your own wording (the fact, like, name or rule itself: a proposal's `value`, or `text` for a new rule), and the night's wording then counts as ignored. Ignored things are not suggested again in the same **or other words** (same kind, person and field), a kept thing is not suggested again reworded, and after you answer a person's relationship or summary the night says nothing more about it for a while (45 days after ignore; 14 after keeping a summary) |
| `POST /api/v1/learning/run` | run both jobs now → the GET shape, plus `error` when your model couldn't be reached |
| `GET /api/v1/people/{key}` `profile` | `{relationship, also_called, gift_likes, facts, summary, pinned: {field: true}, updated_at}` or null |
| `PUT /api/v1/people/{key}/profile` | any of `{relationship, also_called, gift_likes, facts, summary}` → `{"profile": …}`; every field sent is pinned (null / [] clears it and pins it empty); lists must be arrays (400) |
| `GET /api/v1/info` `learned` | `{count, at}` when the last run (within 36 h) learned something new, else null; the morning notification adds "🧠 Learned N things last night" (url `/learned` when there are no picks) |

### People v2 (brain ≥ 0.24)

| Endpoint | Does |
|---|---|
| `GET /api/v1/people` | adds `attention` and `sections`. `attention`: `[{id, kind: "reply"\|"waiting"\|"date"\|"checkin", key, label, photo, title, subtitle, action, on?, rank}]` (`id` brain ≥ 0.25, for snooze/dismiss), most urgent first — they asked you something 1 h–7 days ago (last message in a 1:1 thread is theirs and ends in "?"), something you're waiting on from them is overdue, a birthday/anniversary within 14 days (with the number of gift ideas saved), or a keep-in-touch rhythm has passed. `sections`: `[{key, title}]` (family, friends, school, providers, groups, other). Each person adds `relationship`, `section`, `last_talked`, `cadence_days`, `next_date` (`{label, date, source, on, days}` or null) |
| `GET /api/v1/people/{key}` | adds `owes_reply` (`{event_id, text, at}` or null; brain ≥ 0.34: also null while its nudge `reply:<event_id>` is dismissed or snoozed with `POST /people/attention`), `coming_up` (`[{kind: "date"\|"event", title, on, days, detail}]`, next 30 days), `dates` (`[{label, date, source: "contacts"\|"learned", on, days}]`; `on`/`days` null for a one-off that has passed), `timeline` (newest first, ≤ 40: `{kind: "message"\|"sent"\|"added"\|"event"\|"done", title, at, event_id, item_id}`), `gifts_given` (`[{item_id, title, at}]`) |
| `POST /api/v1/people/attention {id, action: "snooze"\|"dismiss"\|"clear", days?: 1–365}` (brain ≥ 0.25) | hide a Needs attention entry (and its Plan my day card). `id` is the entry's `id` (`checkin:<label>`, `reply:<event_id>`, `waiting:<item_id>`, `date:<label>:<YYYY-MM-DD>`). snooze: `days` (default 1). dismiss: a keep-in-touch nudge waits one whole cycle (its cadence), anything else is gone for good. clear: show it again (undo) → `{ok, id, hidden_until}` (`"9999-12-31"` = for good, null after clear); 422 on a bad action/days |
| `PUT /api/v1/people/{key}/cadence {"days": 1–365 \| null}` | keep in touch every N days (null = off) → `{ok, cadence_days}`; 400 otherwise |
| `POST /api/v1/people/{key}/checkin {due?, due_time?, how: "call"\|"text"}` | makes "Call/Text <label>" (due today unless `due`), tied to them |
| `POST /api/v1/ask {question, person: key}` | Ask scoped to that person's items, messages and profile |
| `PUT /api/v1/people/{key}/profile` | also takes `dates: ["Anniversary: 06-14", "Surgery: 2027-01-08"]` |

Birthdays and anniversaries come from Contacts: `POST /api/agent/avatars` entries may carry `birthday` /
`anniversary` (`"1985-03-03"`, `"--03-03"` or `"03-03"`). The night's profiles can learn more dates (kept or ignored
one card at a time like the rest). Birthdays, anniversaries and dates without a year repeat every year. The morning
notification adds "🎂 Sarah’s birthday in 2 weeks — 3 gift ideas saved" at 14, 1 and 0 days. Plan my day adds
keep-in-touch cards (`checkin_key` set: swiping right calls `/checkin` instead of moving an item; `nudge_id` is the attention id, for snooze/dismiss).

### Lists v2 (brain ≥ 0.24)

| Endpoint | Does |
|---|---|
| `GET /api/v1/lists` | `{smart: [{key: today\|upcoming\|waiting\|someday, title, count}], mine: [{name, color, count, from_messages, shopping, hidden}], saved: [{key, label, count, preview: [title]}]}` — `mine` is every Apple Reminders list the Mac sees, shopping lists first and hidden ones last. Counts cover Second Brain's to-dos and your own reminders |
| `GET /api/v1/lists/smart/{key}` | `{key, entries}` — entries in the timeline-entry shape plus `list`, `from_label`, `from_at`, `aisle` |
| `GET /api/v1/lists/mine/{name}` | `{name, color, shopping, count, hidden, sections: [{title, entries}], checked: [{item_id, title, at}], aisles}` — a shopping list (name has grocer/shopping/costco/target/market/…) is grouped by aisle (a keyword map, then your corrections, then your model in the background for the rest); `checked` is what was ticked off in the last 2 days, ready to add again. 404 for an unknown list |
| `PUT /api/v1/lists/mine/{name} {hidden}` | hide / show a list on the Lists home |
| `POST /api/v1/lists/mine/{name}/items {title, force?}` | add to that list, undated, even with routing off. If something like it is already there ("2% milk" vs "Milk") → `{status: "merged", existing}` and nothing is added (send `force: true` to add anyway); else `{status, aisle}` |
| `POST /api/v1/lists/mine/{name}/aisle {title, aisle}` | move an item to another aisle; that item goes there from now on. 400 for an unknown aisle |
| `GET /api/v1/lists/saved/{key}` | `{key, label, cards: [{item_id, title, url, image, site, link_title, who, person, quote, at, status, notes}]}` — picture/site/title come from the link's Open Graph tags (fetched with a short timeout, cached); `who` is who sent it; `status` want/done/loved |
| `POST /api/v1/items/{id}/saved_status {status}` | `want` / `done` / `loved` on a saved thing; 400 otherwise |

### Today, People and Lists redesign (brain ≥ 0.32)

| Endpoint | Does |
|---|---|
| `GET /api/v1/move-options?apple_id=&due_time=` | the Move menu for a reminder that is not an item: `{now, due_time, options: [{key, label, sub, due, due_time}]}`, keys `later` `tonight` `tomorrow` `weekend` `nextweek`, only the ones that make sense now (on a Sunday there is no `nextweek`: it is tomorrow). Tomorrow and Next week keep the to-do's own time, from `apple_id` or `due_time`; 400 on a bad time |
| `PUT /api/v1/people/{key}/pin {pinned: bool}` | pin to the top of People (eight at most), in the order pinned → `{ok, pinned, pins: [key]}`; 400 when full |
| `GET /api/v1/people/{key}/timeline?before=&limit=` | older history: moments before `before` (a moment's `at`), 20 by default, 100 at most → `{timeline, more}` |
| `GET /api/v1/lists` | adds `done_today`; each of `mine` adds `title` (the name to show) and `system` (Second Brain's own waiting list, hidden at first); smart lists add `overdue` and, for Waiting on, `people`; saved collections add `tracks_status` |
| `GET /api/v1/lists/all` | everything open in one payload, for searching on the device: `{entries, saved, events, review}` |
| `PUT /api/v1/lists/order {names: [name]}` | the order of your lists; shopping lists stay first as a group, unnamed ones follow A–Z → `{ok, names}` |
| `PUT /api/v1/lists/mine/{name} {hidden?, shopping?}` | `shopping` true / false is your choice and beats the guess from the name (now whole words only); null goes back to the guess → `{ok, hidden, shopping}` |
| `GET /api/v1/lists/mine/{name}` | `checked` also holds your own reminders ticked in the app (`apple_id` instead of `item_id`), and `today` says which were ticked today |
| `GET /api/v1/items?tab=history&apple=1` | the Completed page: adds your own reminders ticked in the app, newest first |

Ask sources can also be `kind: "profile"` (`id: "profile:<label>"`, title "About <label>").

Routing and duplicates (`rules.route_to_lists`, `rules.skip_duplicates`, both on by default): the
model sees your own reminder lists and may put a to-do in one ("milk" → Groceries, only if that list
exists); a to-do already open in any list, or an event already on a calendar that day within 30
minutes with a similar title, is skipped and the reason shows in the message's trace.

Actions reuse the dashboard's endpoints: `/api/items/{id}/{done|snooze|reschedule|delete|restore|breakdown}`,
`/api/items/{id}/snooze-options`, `/api/focus/{id}`, `/api/focus/timer`, `/api/weekly/...`,
`/api/today/{repick|morning|evening|tomorrow}`, `/api/capture`, `/api/external/{apple_id}/done` (older; use `/api/v1/apple/…`),
`/actions/{approve|reject|undo|retry|reprocess}/{event_id}` (send `X-Requested-With: fetch` for JSON),
and `/api/settings` (GET / PATCH). Shapes are pinned by `brain/tests/test_api_v1.py`, which saves sample
responses that the Swift tests decode.
