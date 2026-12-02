"""Weather for outdoor plans: a forecast for home, outdoor tagging, and what to do about bad days.

- The forecast comes from Open-Meteo (free, no key) every 3 hours for `weather.home`; nothing is fetched
  until home has a latitude and longitude. A failed fetch keeps the last forecast.
- Which reminders and events happen outdoors ("Mow the lawn", "Soccer practice") is decided by the model
  in the background, a batch of titles at a time, cached by title (like short titles). An item's
  `outdoor` flag (PATCH /api/v1/items/{id}) always wins.
- An outdoor reminder in the next 7 days that lands on a rainy, freezing or very hot day gets a
  suggestion to move it to the nearest clear day (±3 days, earlier first, never the past). Dismissed
  suggestions stay dismissed. Outdoor events get a heads-up line on the timeline instead.
"""
from __future__ import annotations

import hashlib
import json
import logging
import os
import re
from datetime import date, datetime, time, timedelta, timezone
from typing import Any, Awaitable, Callable

from .short import key as title_key

log = logging.getLogger("brain.weather")

URL = os.environ.get("HA_WEATHER_URL") or "https://api.open-meteo.com/v1/forecast"  # override: tests / devhost
REFRESH = timedelta(hours=3)
HORIZON_DAYS = 7
BATCH = 20
CACHE_KEY = "outdoor_titles"
CACHE_SIZE = 4000
FORECAST_KEY = "weather_forecast"
DISMISSED_KEY = "weather_dismissed"

SCHEMA = {"type": "object", "additionalProperties": False, "required": ["titles"],
          "properties": {"titles": {"type": "array", "maxItems": BATCH, "items": {
              "type": "object", "additionalProperties": False, "required": ["n", "outdoor"],
              "properties": {"n": {"type": "integer"}, "outdoor": {"type": "boolean"}}}}}}

PROMPT = (
    "For each reminder or calendar event title, say whether it is done OUTDOORS so that rain, freezing cold or "
    "extreme heat would get in the way. Yes: yard work (mow the lawn, rake leaves, weed the garden), washing the "
    "car, outdoor sports and practices, picnics, hikes, the beach, a park or the zoo, painting the fence, cleaning "
    "the gutters, a bike ride, an outdoor market. No: errands inside stores, appointments, calls, emails, chores "
    "inside the house, school, work meetings, restaurants, movies, anything unclear. Reply as JSON: "
    "{\"titles\": [{\"n\": 1, \"outdoor\": true}]} with one entry per title, using the same numbers.")

# WMO weather codes → a few words
CODES = [((0,), "Clear"), ((1,), "Mostly clear"), ((2,), "Partly cloudy"), ((3,), "Cloudy"), ((45, 48), "Fog"),
         ((51, 53, 55, 56, 57), "Drizzle"), ((61, 63, 65, 66, 67), "Rain"), ((71, 73, 75, 77), "Snow"),
         ((80, 81, 82), "Showers"), ((85, 86), "Snow showers"), ((95, 96, 99), "Thunderstorms")]


def summary_for(code: int | None) -> str:
    for codes, text in CODES:
        if code in codes:
            return text
    return "—"


Fetcher = Callable[[float, float], Awaitable[dict[str, Any]]]


async def open_meteo(lat: float, lon: float) -> dict[str, Any]:
    import httpx
    params = {"latitude": lat, "longitude": lon,
              "hourly": "temperature_2m,precipitation_probability,weathercode",
              "daily": "weathercode,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
              "temperature_unit": "fahrenheit", "timezone": "auto", "forecast_days": 8}
    async with httpx.AsyncClient(timeout=10) as client:
        r = await client.get(URL, params=params)
        r.raise_for_status()
        return r.json()


def _num(v: Any) -> float | None:
    try:
        return None if v is None else float(v)
    except (TypeError, ValueError):
        return None


def parse(raw: dict[str, Any]) -> dict[str, Any]:
    """Open-Meteo JSON → {hourly: {"YYYY-MM-DDTHH": {temp, rain, code}}, days: [...]} (local times, °F)."""
    hourly: dict[str, dict[str, Any]] = {}
    h = raw.get("hourly") or {}
    for i, t in enumerate(h.get("time") or []):
        def at(name: str):
            vals = h.get(name) or []
            return vals[i] if i < len(vals) else None
        hourly[str(t)[:13]] = {"temp": _num(at("temperature_2m")), "rain": _num(at("precipitation_probability")),
                               "code": at("weathercode")}
    days = []
    d = raw.get("daily") or {}
    for i, t in enumerate(d.get("time") or []):
        def at(name: str):
            vals = d.get(name) or []
            return vals[i] if i < len(vals) else None
        day = str(t)[:10]
        rain = _num(at("precipitation_probability_max"))
        hours = [v for k, v in hourly.items() if k.startswith(day)]
        if rain is None and hours:
            rain = max((v["rain"] or 0) for v in hours)
        high, low = _num(at("temperature_2m_max")), _num(at("temperature_2m_min"))
        if high is None and hours:
            high = max((v["temp"] for v in hours if v["temp"] is not None), default=None)
        if low is None and hours:
            low = min((v["temp"] for v in hours if v["temp"] is not None), default=None)
        code = at("weathercode")
        days.append({"date": day, "high": round(high) if high is not None else None,
                     "low": round(low) if low is not None else None,
                     "rain_pct": int(round(rain)) if rain is not None else 0,
                     "code": int(code) if code is not None else None, "summary": summary_for(code)})
    return {"hourly": hourly, "days": days}


def _hour_label(t: time) -> str:
    return datetime.combine(date(2000, 1, 1), t).strftime("%-I %p") if t.minute == 0 else \
        datetime.combine(date(2000, 1, 1), t).strftime("%-I:%M %p")


class Weather:
    def __init__(self, cfg, db, items, external, llm, *, fetcher: Fetcher | None = None, quick=None,
                 wake: Callable[[], Awaitable[Any]] | None = None):
        self.cfg = cfg
        self.db = db
        self.items = items
        self.external = external
        self.llm = llm
        self.fetcher = fetcher or open_meteo
        self.quick = quick     # quick.Quick: moves Second Brain's own reminders
        self.wake = wake       # wakes the Mac's command poll after a move
        self._memo: dict[str, bool] | None = None

    # ---- forecast -----------------------------------------------------------------------------------
    def forecast(self) -> dict[str, Any] | None:
        return self.db.kv_get(FORECAST_KEY)

    def _home(self) -> tuple[float, float] | None:
        h = self.cfg.weather.home
        return (h.lat, h.lon) if h.is_set else None

    def stale(self, now: datetime | None = None) -> bool:
        home = self._home()
        if not home:
            return False
        fc = self.forecast()
        if not fc or (fc.get("lat"), fc.get("lon")) != home:
            return True
        tried = fc.get("tried_at") or fc.get("fetched_at")
        now = now or datetime.now(timezone.utc)
        return not tried or now - datetime.fromisoformat(tried) >= REFRESH

    async def refresh(self, *, force: bool = False) -> bool:
        """Fetch a new forecast if it's due (every 3 h, or right away when home moved)."""
        home = self._home()
        if not home or not self.cfg.weather.enabled or not (force or self.stale()):
            return False
        now = datetime.now(timezone.utc).isoformat()
        old = self.forecast() or {}
        try:
            parsed = parse(await self.fetcher(*home))
            if not parsed["days"]:
                raise ValueError("no daily forecast in the reply")
        except Exception as e:  # noqa: BLE001 — keep the last forecast, try again in 3 h
            log.info("weather: fetch failed (%r)", e)
            if (old.get("lat"), old.get("lon")) == home:
                self.db.kv_set(FORECAST_KEY, {**old, "tried_at": now, "error": str(e)[:200]})
            else:  # home moved: the old place's forecast is no use, but don't retry every minute
                self.db.kv_set(FORECAST_KEY, {"lat": home[0], "lon": home[1], "tried_at": now,
                                              "error": str(e)[:200], "hourly": {}, "days": []})
            return False
        self.db.kv_set(FORECAST_KEY, {"lat": home[0], "lon": home[1], "fetched_at": now, "tried_at": now,
                                      **parsed})
        return True

    def _fc(self) -> dict[str, Any] | None:
        fc = self.forecast()
        home = self._home()
        if not fc or not home or (fc.get("lat"), fc.get("lon")) != home or not fc.get("days"):
            return None
        return fc

    async def tick(self) -> None:
        if not self.cfg.weather.enabled:
            return
        await self.refresh()
        if self._home():
            await self.tag()

    # ---- outdoor tagging ------------------------------------------------------------------------------
    def cache(self) -> dict[str, bool]:
        if self._memo is None:
            self._memo = self.db.kv_get(CACHE_KEY, {}) or {}
        return self._memo

    def is_outdoor(self, title: str | None, state: dict | None = None, cache: dict | None = None) -> bool:
        st = state or {}
        if isinstance(st.get("outdoor"), bool):
            return st["outdoor"]
        return bool((cache if cache is not None else self.cache()).get(title_key(title or "")))

    def _candidates(self) -> list[tuple[str, dict | None]]:
        """(title, state) of open reminders/events of ours, and your own reminders/events in the snapshot."""
        out: list[tuple[str, dict | None]] = []
        for r in self.db.all("""SELECT title, state FROM items WHERE collection IS NULL
                                AND status IN ('proposed','planned','active')
                                AND (category IS NULL OR category IN ('todo','event'))
                                ORDER BY updated_at DESC LIMIT 500"""):
            st = json.loads(r["state"]) if isinstance(r["state"], str) else (r["state"] or {})
            out.append((r["title"], st))
        if self.external is not None:
            out += [(r.get("title") or "", None) for r in self.external.reminders()]
            out += [(e.get("title") or "", None) for e in self.external.events()]
        return out

    def pending(self, limit: int = BATCH) -> list[str]:
        cache = self.cache()
        out, seen = [], set()
        for title, st in self._candidates():
            k = title_key(title)
            if not k or k in cache or k in seen or isinstance((st or {}).get("outdoor"), bool):
                continue
            seen.add(k)
            out.append(title.strip())
            if len(out) >= limit:
                break
        return out

    async def tag(self) -> int:
        """One batch of titles through the model. Returns how many were tagged."""
        titles = self.pending()
        if not titles or not hasattr(self.llm, "complete_json"):
            return 0
        listing = "\n".join(f"{i}. {t}" for i, t in enumerate(titles, 1))
        messages = [{"role": "system", "content": PROMPT}, {"role": "user", "content": listing}]
        try:
            raw = await self.llm.complete_json(messages, SCHEMA, "outdoor")
            got = json.loads(re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S))
        except Exception as e:  # noqa: BLE001 — try again next time
            log.info("outdoor tagging: model unavailable (%r)", e)
            return 0
        cache = dict(self.cache())
        n = 0
        for row in got.get("titles", []) if isinstance(got, dict) else []:
            try:
                full = titles[int(row["n"]) - 1]
            except (KeyError, ValueError, IndexError, TypeError):
                continue
            cache[title_key(full)] = bool(row.get("outdoor"))
            n += 1
        for full in titles:   # skipped by the model: indoors, so they don't come back every minute
            cache.setdefault(title_key(full), False)
        if len(cache) > CACHE_SIZE:
            cache = dict(list(cache.items())[-CACHE_SIZE:])
        self._memo = cache
        self.db.kv_set(CACHE_KEY, cache)
        return n

    # ---- judging a day / an hour -------------------------------------------------------------------
    def _bad_day(self, day: dict[str, Any]) -> str | None:
        w = self.cfg.weather
        if day.get("rain_pct", 0) >= w.rain_pct:
            return "rain"
        if day.get("high") is not None and day["high"] <= w.cold_f:
            return "cold"
        if day.get("high") is not None and day["high"] >= w.hot_f:
            return "hot"
        return None

    def _bad_hour(self, h: dict[str, Any]) -> str | None:
        w = self.cfg.weather
        if (h.get("rain") or 0) >= w.rain_pct:
            return "rain"
        if h.get("temp") is not None and h["temp"] <= w.cold_f:
            return "cold"
        if h.get("temp") is not None and h["temp"] >= w.hot_f:
            return "hot"
        return None

    @staticmethod
    def _day_name(d: date, today: date) -> str:
        if d == today:
            return "today"
        if d == today + timedelta(days=1):
            return "tomorrow"
        return d.strftime("%A")

    def _reason(self, kind: str, d: date, today: date, *, pct: float | None, temp: float | None) -> str:
        name = self._day_name(d, today)
        if kind == "rain":
            return f"Rain {int(round(pct or 0))}% {name}"
        return f"{'Cold' if kind == 'cold' else 'Hot'} {int(round(temp or 0))}° {name}"

    # ---- suggestions for reminders ------------------------------------------------------------------
    def _targets(self, today: date) -> list[dict[str, Any]]:
        """Open outdoor reminders (ours + yours) due in the next 7 days."""
        horizon = today + timedelta(days=HORIZON_DAYS - 1)
        cache = self.cache()
        out = []
        for it in self.db.all("""SELECT * FROM items WHERE collection IS NULL AND kind='reminder'
                                 AND status IN ('planned','active') AND (category IS NULL OR category='todo')"""):
            st = json.loads(it["state"]) if isinstance(it["state"], str) else (it["state"] or {})
            if not st.get("due") or st.get("repeat") or not self.is_outdoor(it["title"], st, cache):
                continue
            out.append({"item_id": it["item_id"], "apple_id": None, "title": it["title"], "due": st["due"],
                        "due_time": st.get("due_time")})
        if self.external is not None:
            for r in self.external.reminders():
                if r.get("due") and self.is_outdoor(r.get("title"), None, cache):
                    out.append({"item_id": None, "apple_id": r["id"], "title": r.get("title") or "",
                                "due": r["due"], "due_time": r.get("due_time")})
        res = []
        for t in out:
            try:
                d = date.fromisoformat(t["due"][:10])
            except ValueError:
                continue
            if today <= d <= horizon:
                res.append({**t, "date": d})
        return res

    @staticmethod
    def suggestion_id(target: str, due: str) -> str:
        return "wx_" + hashlib.sha1(f"{target}|{due}".encode()).hexdigest()[:12]

    def dismissed(self) -> list[str]:
        return list(self.db.kv_get(DISMISSED_KEY, []) or [])

    def suggestions(self, today: date | None = None) -> list[dict[str, Any]]:
        if not self.cfg.weather.enabled:
            return []
        fc = self._fc()
        if not fc:
            return []
        today = today or datetime.now(self.cfg.tz).date()
        days = {d["date"]: d for d in fc["days"]}
        hourly = fc.get("hourly") or {}
        dismissed = set(self.dismissed())
        out = []
        for t in self._targets(today):
            d: date = t["date"]
            day = days.get(d.isoformat())
            if not day:
                continue
            at = None
            try:
                at = time.fromisoformat(t["due_time"]) if t.get("due_time") else None
            except ValueError:
                pass
            if at:
                h = hourly.get(f"{d.isoformat()}T{at.hour:02d}") or {}
                kind = self._bad_hour(h)
                pct, temp = h.get("rain"), h.get("temp")
            else:
                kind = self._bad_day(day)
                pct, temp = day.get("rain_pct"), day.get("high")
            if not kind:
                continue
            sid = self.suggestion_id(t["item_id"] or f"apple:{t['apple_id']}", d.isoformat())
            if sid in dismissed:
                continue
            alt = self._clear_day(d, today, at, days, hourly)
            if not alt:
                continue
            alt_day = days[alt.isoformat()]
            dry = "dry" if alt_day.get("rain_pct", 0) < 20 else f"{alt_day.get('rain_pct', 0)}% rain"
            out.append({
                "id": sid, "item_id": t["item_id"], "apple_id": t["apple_id"], "title": t["title"],
                "due": t["due"], "due_time": t.get("due_time"),
                "reason": self._reason(kind, d, today, pct=pct, temp=temp),
                "suggest_due": alt.isoformat(),
                "suggest_reason": f"{self._day_name(alt, today).capitalize()} — {dry}, {alt_day.get('high')}°",
            })
        out.sort(key=lambda s: (s["due"], s["due_time"] or "", s["title"].lower()))
        return out

    def _clear_day(self, d: date, today: date, at: time | None, days: dict, hourly: dict) -> date | None:
        for off in (-1, 1, -2, 2, -3, 3):
            alt = d + timedelta(days=off)
            if alt < today:
                continue
            day = days.get(alt.isoformat())
            if not day:
                continue
            if self._bad_day(day):
                continue
            if at:
                if alt == today and datetime.combine(alt, at, self.cfg.tz) <= datetime.now(self.cfg.tz):
                    continue
                if self._bad_hour(hourly.get(f"{alt.isoformat()}T{at.hour:02d}") or {}):
                    continue
            return alt
        return None

    async def act(self, sid: str, action: str, today: date | None = None) -> dict[str, Any]:
        """accept: move the reminder to the suggested day; dismiss: keep it where it is (and remember)."""
        if action not in ("accept", "dismiss"):
            raise ValueError("action must be accept or dismiss")
        s = next((x for x in self.suggestions(today) if x["id"] == sid), None)
        if not s:
            raise LookupError("that suggestion is gone (already moved, dismissed, or the forecast changed)")
        if action == "dismiss":
            self.db.kv_set(DISMISSED_KEY, (self.dismissed() + [sid])[-300:])
            if s["item_id"]:   # a learning signal: you kept it there despite the forecast
                self.items.log(s["item_id"], None, "weather_kept", {"via": "app", "reason": s["reason"],
                                                                    "due": s["due"]})
            return {"status": "dismissed"}
        if s["item_id"]:
            if not self.quick:
                raise RuntimeError("can't move reminders here")
            self.quick.reschedule(s["item_id"], s["suggest_due"], s.get("due_time"),
                                  why=f"moved for the weather ({s['reason']})")
        else:
            t = time.fromisoformat(s["due_time"]) if s.get("due_time") else None
            d = date.fromisoformat(s["suggest_due"])
            alert = datetime.combine(d, t or time.fromisoformat(self.cfg.rules.default_alert_time),
                                     self.cfg.tz).isoformat()
            self.db.insert_command(f"app:{datetime.now(self.cfg.tz).date().isoformat()}", "update_item",
                                   {"apple_item_id": s["apple_id"], "tag": None, "kind": "reminder",
                                    "changes": {"due": d.isoformat(), "due_time": s.get("due_time"), "alert": alert},
                                    "notes_append": None},
                                   "pending", purpose="update",
                                   meta={"why": f"moved for the weather ({s['reason']})", "external": True})
            self.external.patch_reminder(s["apple_id"], due=d.isoformat(), due_time=s.get("due_time"))
            if self.wake:
                await self.wake()
        return {"status": "moved", "due": s["suggest_due"]}

    # ---- heads-up for events ----------------------------------------------------------------------
    def heads_up(self, title: str, start: str | None, end: str | None, all_day: bool,
                 state: dict | None = None, *, fc: dict | None = None, cache: dict | None = None) -> str | None:
        """"70% rain at 5 PM" / "28° at 7 AM" / "97° at 2 PM" for an outdoor event, else None."""
        if not self.cfg.weather.enabled or not start:
            return None
        fc = fc if fc is not None else self._fc()
        if not fc or not self.is_outdoor(title, state, cache):
            return None
        tz = self.cfg.tz
        s = datetime.fromisoformat(start)
        s = (s if s.tzinfo else s.replace(tzinfo=tz)).astimezone(tz)
        w = self.cfg.weather
        if all_day:
            day = next((d for d in fc["days"] if d["date"] == s.date().isoformat()), None)
            kind = self._bad_day(day) if day else None
            if kind == "rain":
                return f"{day['rain_pct']}% rain"
            if kind == "cold":
                return f"High {day['high']}°"
            if kind == "hot":
                return f"High {day['high']}°"
            return None
        e = datetime.fromisoformat(end) if end else s + timedelta(hours=1)
        e = (e if e.tzinfo else e.replace(tzinfo=tz)).astimezone(tz)
        hours = []
        t = s.replace(minute=0, second=0, microsecond=0)
        while t < max(e, s + timedelta(minutes=1)) and len(hours) < 6:
            h = (fc.get("hourly") or {}).get(t.strftime("%Y-%m-%dT%H"))
            if h:
                hours.append((max(t, s), h))
            t += timedelta(hours=1)
        if not hours:
            return None
        wet = [(t, h) for t, h in hours if (h.get("rain") or 0) >= w.rain_pct]
        if wet:
            t, h = max(wet, key=lambda x: x[1]["rain"])
            return f"{int(round(h['rain']))}% rain at {_hour_label(t.time())}"
        temps = [(t, h) for t, h in hours if h.get("temp") is not None]
        cold = [(t, h) for t, h in temps if h["temp"] <= w.cold_f]
        if cold:
            t, h = min(cold, key=lambda x: x[1]["temp"])
            return f"{int(round(h['temp']))}° at {_hour_label(t.time())}"
        hot = [(t, h) for t, h in temps if h["temp"] >= w.hot_f]
        if hot:
            t, h = max(hot, key=lambda x: x[1]["temp"])
            return f"{int(round(h['temp']))}° at {_hour_label(t.time())}"
        return None

    # ---- API shape -----------------------------------------------------------------------------------
    def info(self, today: date | None = None) -> dict[str, Any]:
        h = self.cfg.weather.home
        fc = self._fc()
        today = today or datetime.now(self.cfg.tz).date()
        days = [d for d in (fc or {}).get("days", []) if d["date"] >= today.isoformat()][:HORIZON_DAYS]
        return {"enabled": self.cfg.weather.enabled,
                "home": {"lat": h.lat, "lon": h.lon, "label": h.label} if h.is_set else None,
                "updated_at": (fc or {}).get("fetched_at"),
                "days": days, "suggestions": self.suggestions(today)}
