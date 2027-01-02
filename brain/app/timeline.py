"""Today as one timeline: your events and reminders together, Second Brain's and your own.

Placement rules (see docs/API.md, GET /api/v1/timeline):
- events sit at their start; all-day events go in `all_day`; ended events are `past` (the app fades them)
- reminders sit at their due time; on today, open reminders that are already due (earlier days, an
  earlier time, or today with no time) are `carried` up to the now line
- reminders on another day with no time go last, as `all_day` entries ("Anytime")
- a ticked reminder sits on the day it was ticked: at its own time if it was due that day with one,
  otherwise at the time it was ticked (yours too, once ticked in the app; see External.done_records)
- Second Brain's items come from the item registry (`ours`), everything else from the Mac's snapshot,
  limited to the calendars and lists switched on in "Show on Today"
"""
from __future__ import annotations

import json
from datetime import date, datetime, time, timedelta, timezone
from typing import Any

from .config import Config
from .models import DB

OPEN = ("planned", "active")


def _dt(s: str | None, tz) -> datetime | None:
    if not s:
        return None
    d = datetime.fromisoformat(s)
    return (d if d.tzinfo else d.replace(tzinfo=tz)).astimezone(tz)


def _hhmm(s: str | None) -> time | None:
    if not s:
        return None
    h, m = s.split(":")[:2]
    return time(int(h), int(m))


class Timeline:
    def __init__(self, cfg: Config, db: DB, items, external, people, shorts=None, weather=None):
        self.cfg = cfg
        self.db = db
        self.items = items
        self.external = external
        self.people = people
        self.shorts = shorts   # short.ShortTitles: one-line titles for the Lock Screen widgets
        self.weather = weather  # weather.Weather: heads-up lines on outdoor events, move suggestions

    # ---- people ----------------------------------------------------------------------------------
    def _people_index(self) -> dict[str, dict[str, Any]]:
        out = {}
        for p in self.people.roster():
            out.setdefault(p["label"], {"key": p["key"], "label": p["label"], "photo": p.get("photo")})
        return out

    def _source_times(self, event_ids: set[str]) -> dict[str, str]:
        ids = [e for e in event_ids if e]
        if not ids:
            return {}
        rows = self.db.all(f"SELECT event_id, received_at FROM events WHERE event_id IN ({','.join('?' * len(ids))})",
                           tuple(ids))
        return {r["event_id"]: r["received_at"] for r in rows}

    # ---- entries ---------------------------------------------------------------------------------
    @staticmethod
    def _entry(**kw: Any) -> dict[str, Any]:
        base = {"id": "", "kind": "reminder", "title": "", "at": None, "start": None, "end": None, "due": None,
                "due_time": None, "all_day": False, "done": False, "late": False, "carried": False, "past": False,
                "ours": False, "item_id": None, "apple_id": None, "color": None, "calendar": None,
                "location": None, "category": None, "person": None, "origin_event_id": None, "source_at": None,
                "short_title": None, "tiny_title": None, "weather": None, "faded": False, "also_on": None}
        base.update(kw)
        return base

    def _place_reminder(self, day: date, today: date, now: datetime, due: date | None, due_time: time | None,
                        done: bool, ticked: datetime | None = None) -> dict[str, Any] | None:
        """Where a reminder goes on `day`'s timeline (None = not on this day).

        `ticked` is when one of your own reminders was ticked in the app (None = not known)."""
        tz = self.cfg.tz
        at = datetime.combine(due, due_time, tz) if due and due_time else None
        if done and ticked is not None:
            # Like Second Brain's own: on the day it was ticked, at its own time if that is this day,
            # otherwise at the time it was ticked. One with no date gets the day it was ticked, too.
            if ticked.date() != day:
                return None
            return {"at": at if (due == day and at is not None) else ticked, "carried": False, "late": False,
                    "all_day": False}
        if due is None:
            return None
        if not done and day == today and due <= today and (due < today or at is None or at < now):
            return {"at": now, "carried": True, "late": due < today or (at is not None and at < now), "all_day": False}
        if due != day:
            return None
        if at is None:
            return {"at": datetime.combine(day, time(23, 59), tz), "carried": False, "late": False, "all_day": True}
        return {"at": at, "carried": False, "late": False, "all_day": False}

    def _ours(self, day: date, today: date, now: datetime, people: dict) -> list[dict[str, Any]]:
        tz = self.cfg.tz
        start_of_day = datetime.combine(day, time(0), tz)
        rows = self.db.all("""SELECT * FROM items WHERE collection IS NULL AND (status IN ('planned','active')
                              OR (status='completed' AND completed_at >= ?))""",
                           ((start_of_day - timedelta(days=1)).astimezone(timezone.utc).isoformat(),))
        out = []
        for it in rows:
            st = json.loads(it["state"]) if isinstance(it["state"], str) else (it["state"] or {})
            person = people.get(it.get("person")) if it.get("person") not in (None, "Me") else None
            common = dict(id=f"item:{it['item_id']}", title=it["title"], ours=True, item_id=it["item_id"],
                          apple_id=it.get("apple_item_id"), location=st.get("location"),
                          category=it.get("category") or ("event" if it["kind"] == "event" else "todo"),
                          person=person, origin_event_id=it.get("origin_event_id"),
                          short_title=st.get("short_title"), _outdoor=st.get("outdoor"))
            done = it["status"] == "completed"
            if it["kind"] == "event":
                s, e = _dt(st.get("start"), tz), _dt(st.get("end"), tz)
                if not s:
                    continue
                e = e or s + timedelta(hours=1)
                if st.get("all_day"):
                    last = (e - timedelta(seconds=1)).date() if e > s else s.date()
                    if not (s.date() <= day <= max(last, s.date())):
                        continue
                elif s.date() != day:
                    continue
                cal = st.get("calendar") or st.get("list")
                out.append(self._entry(**{**common, "category": "event"}, kind="event", at=s.isoformat(),
                                       start=s.isoformat(), end=e.isoformat(), all_day=bool(st.get("all_day")),
                                       past=e <= now, calendar=cal, color=self.external.color_of("event", cal)))
                continue
            if done:
                c = _dt(it.get("completed_at"), tz)
                if not c or c.date() != day:
                    continue
            try:
                due = date.fromisoformat(st["due"]) if st.get("due") else None
                due_time = _hhmm(st.get("due_time"))
            except ValueError:
                continue
            if done:
                at = datetime.combine(day, due_time, tz) if (due == day and due_time) else _dt(it.get("completed_at"), tz)
                place = {"at": at, "carried": False, "late": False, "all_day": False}
            else:
                place = self._place_reminder(day, today, now, due, due_time, False)
            if not place:
                continue
            lst = st.get("list")
            out.append(self._entry(**common, kind="reminder", at=place["at"].isoformat(), due=st.get("due"),
                                   due_time=st.get("due_time"), all_day=place["all_day"], done=done,
                                   late=place["late"], carried=place["carried"], calendar=lst,
                                   color=self.external.color_of("reminder", lst)))
        return out

    def _theirs(self, day: date, today: date, now: datetime) -> list[dict[str, Any]]:
        tz = self.cfg.tz
        out = []
        for e in self.external.events():
            if not self.external.shown("calendar", e.get("calendar")):
                continue
            s = _dt(e["start"], tz)
            en = _dt(e.get("end"), tz) or s + timedelta(hours=1)
            if e.get("all_day"):
                last = (en - timedelta(seconds=1)).date() if en > s else s.date()
                if not (s.date() <= day <= max(last, s.date())):
                    continue
            elif s.date() != day:
                continue
            out.append(self._entry(id=f"apple:{e['id']}", kind="event", title=e.get("title") or "", at=s.isoformat(),
                                   start=s.isoformat(), end=en.isoformat(), all_day=bool(e.get("all_day")),
                                   past=en <= now, apple_id=e["id"], color=e.get("calendar_color"),
                                   calendar=e.get("calendar"), location=e.get("location"), category="event"))
        done_ids = self.external.done_ids()
        ticked = {t["apple_id"]: t for t in self.external.done_records()}
        reminders = self.external.all_reminders()
        open_ids = {r["id"] for r in reminders}
        # ticked ones the Mac has already applied are gone from its snapshot; the record still has them
        gone = [{**t, "id": k} for k, t in ticked.items()
                if k not in open_ids and (_dt(t.get("at"), tz) or now).date() == day]
        reminders += [r for r in gone if self.external.reminder(r["id"]) is None]
        for r in reminders:
            if not self.external.shown("list", r.get("list")):
                continue
            try:
                due = date.fromisoformat(r["due"]) if r.get("due") else None
                due_time = _hhmm(r.get("due_time"))
            except ValueError:
                continue
            done = r["id"] in done_ids or r["id"] not in open_ids
            when = _dt(ticked[r["id"]].get("at"), tz) if done and r["id"] in ticked else None
            place = self._place_reminder(day, today, now, due, due_time, done, when)
            if not place:
                continue
            out.append(self._entry(id=f"apple:{r['id']}", kind="reminder", title=r.get("title") or "",
                                   at=place["at"].isoformat(), due=r.get("due"), due_time=r.get("due_time"),
                                   all_day=place["all_day"], done=done, late=place["late"], carried=place["carried"],
                                   apple_id=r["id"], color=r.get("list_color"), calendar=r.get("list"),
                                   category="todo"))
        return out

    def day(self, day: date, now: datetime, today: date, *, people: dict | None = None) -> dict[str, list]:
        people = self._people_index() if people is None else people
        rows = self._ours(day, today, now, people) + self._theirs(day, today, now)
        if self.hide_duplicates():
            rows = drop_duplicates(rows)
        times = self._source_times({r["origin_event_id"] for r in rows if r["origin_event_id"]})
        if self.shorts is not None:
            self.shorts.annotate(rows)
        for r in rows:
            r["source_at"] = times.get(r["origin_event_id"]) if r["origin_event_id"] else None
        self._weather(rows)
        if day == today:
            self._fade(rows, today)
        all_day = sorted((r for r in rows if r["kind"] == "event" and r["all_day"]), key=lambda r: r["title"].lower())
        entries = [r for r in rows if not (r["kind"] == "event" and r["all_day"])]
        # events before reminders at the same minute; carried items in the order they were due
        entries.sort(key=lambda r: (r["at"] or "", 0 if r["kind"] == "event" else 1,
                                    (r["due"] or "") + (r["due_time"] or ""), r["title"].lower()))
        return {"all_day": all_day, "entries": entries}

    DUPES_KEY = "hide_calendar_duplicates"

    def hide_duplicates(self) -> bool:
        """On unless you turned it off (Show on Today → Hide duplicates)."""
        return bool(self.db.kv_get(self.DUPES_KEY, True))

    def set_hide_duplicates(self, on: bool) -> None:
        self.db.kv_set(self.DUPES_KEY, bool(on))

    def _fade(self, rows: list[dict[str, Any]], today: date) -> None:
        """Overdue to-dos tied to someone else, overdue for `rules.fade_others_days`+ days, leave the widget.

        Only a flag: Today still shows them, Wrap Up still asks about them, and the widget counts them in
        its "+N more". Your own to-dos (no person, or you) never fade.
        """
        days = self.cfg.rules.fade_others_days
        if days <= 0:
            return
        for r in rows:
            if r["kind"] != "reminder" or not r["late"] or r["done"] or not r["person"] or not r["due"]:
                continue
            label = (r["person"].get("label") if isinstance(r["person"], dict) else str(r["person"])) or ""
            if label.strip().lower() in ("me", "you", ""):
                continue
            try:
                overdue = (today - date.fromisoformat(r["due"][:10])).days
            except ValueError:
                continue
            r["faded"] = overdue >= days

    def _weather(self, rows: list[dict[str, Any]]) -> None:
        """Outdoor events get a heads-up ("70% rain at 5 PM"); reminders get move suggestions instead."""
        outdoor = [r.pop("_outdoor", None) for r in rows]
        if self.weather is None:
            return
        fc = self.weather._fc()
        if not fc:
            return
        cache = self.weather.cache()
        for r, flag in zip(rows, outdoor):
            if r["kind"] == "event" and not r["done"] and not r["past"]:
                r["weather"] = self.weather.heads_up(r["title"], r["start"], r["end"], r["all_day"],
                                                     {"outdoor": flag} if isinstance(flag, bool) else None,
                                                     fc=fc, cache=cache)

    def build(self, day: date, now: datetime, today: date) -> dict[str, Any]:
        people = self._people_index()
        got = self.day(day, now, today, people=people)
        sunday = day - timedelta(days=(day.weekday() + 1) % 7)
        week = []
        for i in range(7):
            d = sunday + timedelta(days=i)
            g = got if d == day else self.day(d, now, today, people=people)
            n = len(g["all_day"]) + sum(1 for r in g["entries"] if not r["carried"])
            week.append({"date": d.isoformat(), "count": n})
        start = datetime.combine(today, time(0), self.cfg.tz)
        added = self.db.one("""SELECT COUNT(*) n FROM items WHERE created_at >= ? AND
                               status IN ('proposed','planned','active','completed')""",
                            (start.astimezone(timezone.utc).isoformat(),))["n"]
        suggestions = []
        if self.weather is not None:
            every = self.weather.suggestions(today)
            suggestions = every if day == today else [s for s in every if s["due"][:10] == day.isoformat()]
        return {"date": day.isoformat(), "today": today.isoformat(), "now": now.isoformat(), "week": week,
                "added_today": added, "all_day": got["all_day"], "entries": got["entries"],
                "weather_suggestions": suggestions,
                # the line under Today's title and the light behind it (0.33+); null on another day
                "weather": self._today_weather(now, today) if day == today else None}

    # ---- widget ------------------------------------------------------------------------------------
    def _undated(self, people: dict) -> list[dict[str, Any]]:
        """Second Brain's open to-dos with no date at all (they never land on a day's timeline)."""
        out = []
        for it in self.db.all("""SELECT * FROM items WHERE collection IS NULL AND kind='reminder'
                                 AND status IN ('planned','active') ORDER BY created_at DESC LIMIT 60"""):
            st = json.loads(it["state"]) if isinstance(it["state"], str) else (it["state"] or {})
            if st.get("due"):
                continue
            person = people.get(it.get("person")) if it.get("person") not in (None, "Me") else None
            lst = st.get("list")
            out.append(self._entry(id=f"item:{it['item_id']}", title=it["title"], ours=True, item_id=it["item_id"],
                                   apple_id=it.get("apple_item_id"), category=it.get("category") or "todo",
                                   person=person, origin_event_id=it.get("origin_event_id"), calendar=lst,
                                   color=self.external.color_of("reminder", lst),
                                   short_title=st.get("short_title")))
        return out

    def widget(self, now: datetime, today: date) -> dict[str, Any]:
        """What the Home Screen widgets show: the rest of today's schedule and the to-dos with no time."""
        people = self._people_index()
        got = self.day(today, now, today, people=people)
        open_ = [e for e in got["entries"] if not e["done"]]
        schedule = [e for e in open_ if (e["kind"] == "event" and not e["past"])
                    or (e["kind"] == "reminder" and e["due_time"] and not e["carried"])]
        # Every reminder for today is a to-do — the ones with a time later today too (brain ≥ 0.29); timed
        # ones also stay in `schedule` for older widgets, which drop them from their to-do list.
        todos = [e for e in open_ if e["kind"] == "reminder"]
        seen = {e["id"] for e in todos}
        undated = [e for e in self._undated(people) if e["id"] not in seen]
        todos += undated
        if self.shorts is not None:
            self.shorts.annotate(undated)   # the day's rows have theirs already

        def order(e):
            timed = bool(e["due_time"]) and not e["carried"] and not e["late"]
            return (0 if e["late"] else 1, 0 if timed else 1, (e["at"] or "") if timed else "",
                    0 if e["category"] == "promise" else 1)
        # overdue first, then the rest of today by time, then promises, then the rest as they came
        todos.sort(key=order)
        overdue = sum(1 for e in todos if e["late"])
        faded = [e for e in todos if e.get("faded")]
        todos = [e for e in todos if not e.get("faded")]
        nxt = next((e for e in schedule if e["kind"] == "event" or (e["at"] or "") >= now.isoformat()), None)
        start = datetime.combine(today, time(0), self.cfg.tz).astimezone(timezone.utc).isoformat()
        done = self.db.one("""SELECT COUNT(*) n FROM items WHERE status='completed' AND completed_at >= ?
                              AND collection IS NULL""", (start,))["n"]
        done += sum(1 for e in got["entries"] if e["done"] and not e["ours"])
        return {"now": now.isoformat(), "date": today.isoformat(), "next": nxt, "schedule": schedule,
                "todos": todos, "faded": faded, "all_day": [e for e in got["all_day"] if not e["past"]],
                "weather": self._today_weather(now, today),
                "counts": {"schedule": len(schedule), "todos": len(todos), "faded": len(faded),
                           "overdue": overdue, "done_today": done}}

    def _today_weather(self, now: datetime, today: date) -> dict[str, Any] | None:
        """The widget header's "☀︎ 31°": the temperature this hour, plus today's high/low and rain."""
        fc = self.weather._fc() if self.weather is not None else None
        if not fc:
            return None
        day = next((d for d in fc.get("days", []) if d["date"] == today.isoformat()), None)
        hour = (fc.get("hourly") or {}).get(now.strftime("%Y-%m-%dT%H"))
        if not day and not hour:
            return None
        temp = hour.get("temp") if hour else None
        code = hour.get("code") if hour and hour.get("code") is not None else (day or {}).get("code")
        return {"temp": round(temp) if temp is not None else (day or {}).get("high"),
                "high": (day or {}).get("high"), "low": (day or {}).get("low"),
                "rain_pct": (day or {}).get("rain_pct", 0), "code": code,
                "summary": (day or {}).get("summary") or ""}

    def week_widget(self, now: datetime, today: date, days: int = 7) -> dict[str, Any]:
        """The iPad Week widget: today and the next six days, each with what's on it and its weather."""
        people = self._people_index()
        fc = self.weather._fc() if self.weather is not None else None
        forecast = {d["date"]: d for d in (fc or {}).get("days", [])}
        out = []
        for i in range(days):
            d = today + timedelta(days=i)
            got = self.day(d, now, today, people=people)
            entries = [e for e in got["entries"] if not e["carried"] and not (e["done"] and e["kind"] == "reminder")
                       and not (i == 0 and e["kind"] == "event" and e["past"])]
            w = forecast.get(d.isoformat())
            out.append({"date": d.isoformat(), "all_day": got["all_day"], "entries": entries,
                        "count": len(entries) + len(got["all_day"]),
                        "weather": {k: w.get(k) for k in ("date", "high", "low", "rain_pct", "code", "summary")} if w else None})
        return {"now": now.isoformat(), "date": today.isoformat(), "days": out}

    # ---- plan my day (cards) ------------------------------------------------------------------------
    DAY_START, DAY_END, SLOT_MIN = time(8, 0), time(21, 0), 30

    def plan_cards(self, now: datetime, today: date, candidates: list[dict[str, Any]]) -> dict[str, Any]:
        """Every loose to-do as a card, best first, each with a suggested time in a free gap today.

        Loose = open and not already given a time later today: Second Brain's to-dos (ranked like the
        morning picks), then your own reminders that are overdue or due today with no time.
        """
        people = self._people_index()
        got = self.day(today, now, today, people=people)
        by_item = {e["item_id"]: e for e in got["entries"] if e.get("item_id")}
        undated = {e["item_id"]: e for e in self._undated(people)}
        cards: list[dict[str, Any]] = []
        seen: set[str] = set()
        for c in candidates:
            iid = c["item_id"]
            st = c.get("state") or {}
            e = by_item.get(iid) or undated.get(iid) or self._entry(
                id=f"item:{iid}", title=c["title"], ours=True, item_id=iid, apple_id=c.get("apple_item_id"),
                category=c.get("category") or "todo", due=st.get("due"), due_time=st.get("due_time"),
                person=people.get(c.get("person")) if c.get("person") not in (None, "Me") else None,
                origin_event_id=c.get("origin_event_id"))
            if e.get("done") or (e.get("due") == today.isoformat() and e.get("due_time") and not e.get("carried")):
                continue   # done, or already has a time later today
            seen.add(e["id"])
            cards.append({"entry": e, "why": c.get("why"), "first_step": c.get("first_step")})
        for e in got["entries"]:
            if e["id"] in seen or e["kind"] != "reminder" or e["ours"] or e["done"]:
                continue
            if e["carried"] or e["late"] or (e["all_day"] and e["due"] == today.isoformat()):
                cards.append({"entry": e, "why": "overdue" if e["late"] else "today, no time yet", "first_step": None})
        social = getattr(self, "social", None)
        if social is not None and self.people is not None:   # keep in touch: "Call Mom — 18 days"
            for a in social.attention(social.annotate(self.people.roster(), now), now):
                if a["kind"] != "checkin":
                    continue
                e = self._entry(id=f"checkin:{a['key']}", title=f"Call {a['label']}", category="todo",
                                person=people.get(a["label"]))
                cards.append({"entry": e, "why": a["subtitle"], "first_step": None, "checkin_key": a["key"],
                              "nudge_id": a["id"]})
        busy = []
        for e in got["entries"]:
            if e["done"] or e["all_day"] or e["carried"]:
                continue
            s = _dt(e.get("start") or e.get("at"), self.cfg.tz)
            if not s:
                continue
            end = _dt(e.get("end"), self.cfg.tz) or s + timedelta(minutes=15)
            busy.append((s, end, e["title"] if e["kind"] == "event" else None))
        busy.sort(key=lambda b: b[0])
        for card, slot in zip(cards, self._free_slots(now, today, busy, len(cards))):
            card["suggest_at"], card["suggest_label"] = slot
        return {"date": today.isoformat(), "now": now.isoformat(), "cards": cards}

    def _free_slots(self, now: datetime, today: date, busy: list[tuple], n: int) -> list[tuple[str | None, str]]:
        """n half-hour slots in today's free gaps (8 AM–9 PM, from the next quarter hour)."""
        tz = self.cfg.tz
        start = max(now, datetime.combine(today, self.DAY_START, tz))
        start = start.replace(second=0, microsecond=0) + timedelta(minutes=(15 - start.minute % 15) % 15)
        end_of_day = datetime.combine(today, self.DAY_END, tz)
        step = timedelta(minutes=self.SLOT_MIN)
        out: list[tuple[str | None, str]] = []
        cur = start
        while len(out) < n:
            if cur + step > end_of_day:
                out.append((None, "Anytime today"))
                continue
            clash = next((b for b in busy if b[0] < cur + step and b[1] > cur), None)
            if clash:
                cur = max(cur + timedelta(minutes=15), clash[1])
                cur = cur + timedelta(minutes=(15 - cur.minute % 15) % 15)
                continue
            nxt = next((b for b in busy if b[0] >= cur + step and b[2]), None)
            label = cur.strftime("%-I:%M %p")
            if nxt and nxt[0] - (cur + step) <= timedelta(hours=2):
                label += f" · before {nxt[2]}"
            out.append((cur.isoformat(), label))
            cur += step
        return out


# ---- the same event on a family calendar and on yours ----------------------------------------------
# Someone puts "Haircut - Luca" on the family calendar; Second Brain sees the text and puts "Luca's
# haircut at Legacy Barber Shop" on yours. Today keeps yours (with "also on Family") and leaves the
# family copy out. Only clean matches: same start (or same day for all-day ones) and the same words.

_DUPE_STOP = {"the", "a", "an", "at", "to", "for", "with", "and", "of", "in", "on", "my", "our", "w", "re",
              "appt", "appointment", "event", "pickup", "pick", "up", "meet", "meeting", "-", "&"}


def _words(title: str) -> set[str]:
    import re as _re
    t = _re.sub(r"[’']s\b", "", (title or "").lower())
    out = set()
    for w in _re.split(r"[^a-z0-9]+", t):
        if len(w) < 2 or w in _DUPE_STOP:
            continue
        out.add(w[:-1] if len(w) > 3 and w.endswith("s") and not w.endswith("ss") else w)
    return out


def _place(loc: str | None) -> str:
    return " ".join((loc or "").split(",")[0].lower().split())


def same_event(ours: dict[str, Any], theirs: dict[str, Any]) -> bool:
    if ours["kind"] != "event" or theirs["kind"] != "event" or bool(ours["all_day"]) != bool(theirs["all_day"]):
        return False
    try:
        a = datetime.fromisoformat(ours["start"] or ours["at"])
        b = datetime.fromisoformat(theirs["start"] or theirs["at"])
    except (TypeError, ValueError):
        return False
    if ours["all_day"]:
        if a.date() != b.date():
            return False
        gap = 0.0
    else:
        gap = abs((a - b).total_seconds()) / 60
        if gap > 15:
            return False
    wa, wb = _words(ours["title"]), _words(theirs["title"])
    if not wa or not wb:
        return False
    shared = wa & wb
    small = min(len(wa), len(wb))
    if len(shared) < max(1, -(-small * 3 // 5)):     # most of the shorter title's words (60%, rounded up)
        return False
    pa, pb = _place(ours.get("location")), _place(theirs.get("location"))
    same_place = bool(pa and pb and (pa in pb or pb in pa))
    # two shared words are enough; one shared word ("Dentist") needs the same place or the exact same time
    return len(shared) >= 2 or same_place or (gap == 0 and small == 1)


def _also_on(keep: dict[str, Any], *cals: str | None, skip_own: bool = True) -> None:
    extra = [c for c in cals if c and not (skip_own and c == keep.get("calendar"))]
    if extra:
        keep["also_on"] = sorted(set((keep.get("also_on") or []) + extra))


def drop_duplicates(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Leave out a calendar event that's a clean duplicate of one Second Brain made, and the same event
    on two shared calendars (Family and Extended) — the fuller copy stays. The kept one lists the
    calendar(s) it's also on."""
    ours = [r for r in rows if r["ours"] and r["kind"] == "event"]
    dropped: set[int] = set()
    for r in rows:
        if not r["ours"] and r["kind"] == "event":
            twin = next((o for o in ours if same_event(o, r)), None)
            if twin is not None:
                _also_on(twin, r.get("calendar"), skip_own=False)
                dropped.add(id(r))
    # The same event on two of your shared calendars: keep the one with a place, then the longer title.
    theirs = [r for r in rows if not r["ours"] and r["kind"] == "event" and id(r) not in dropped]
    for i, a in enumerate(theirs):
        if id(a) in dropped:
            continue
        for b in theirs[i + 1:]:
            if id(b) in dropped or not a.get("calendar") or a.get("calendar") == b.get("calendar"):
                continue
            if same_event(a, b):
                keep, drop = (a, b) if _fuller(a) >= _fuller(b) else (b, a)
                _also_on(keep, drop.get("calendar"), *(drop.get("also_on") or []))
                dropped.add(id(drop))
                if drop is a:
                    break
    return [r for r in rows if id(r) not in dropped]


def _fuller(e: dict[str, Any]) -> tuple[int, int]:
    return (1 if e.get("location") else 0, len(e.get("title") or ""))
