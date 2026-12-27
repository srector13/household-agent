"""Missed calls → "Call back …" reminders.

The Mac agent reads the call history (synced from the iPhone) and posts new calls here. A missed incoming
call becomes a reminder after `watch.calls.wait_min` minutes when the caller is someone you know (in
Contacts, or someone you watch) or called at least twice in 24 hours — unless, in the meantime, you
called them, picked up a later call from them, or they texted. Several missed calls from the same number
make one reminder (one per number per day). Calling them back later ticks the reminder off.

Unknown one-off numbers produce nothing; call rows are kept for two days only (to count repeat callers).
The reminder goes through the normal planner as an event with source "call", so it shows in Activity
and on the timeline, can be undone, and is skipped when the same reminder already exists.
"""
from __future__ import annotations

import logging
import re
from datetime import datetime, timedelta, timezone
from typing import Any

from pydantic import BaseModel, Field

from .gate import normalize_handle
from .models import utcnow
from .schemas import Action, Event, Extraction

log = logging.getLogger("brain.calls")

SCHEMA = """
CREATE TABLE IF NOT EXISTS calls (
    id TEXT PRIMARY KEY,
    handle TEXT NOT NULL,
    name TEXT,
    in_contacts INTEGER NOT NULL DEFAULT 0,
    at TEXT NOT NULL,
    answered INTEGER NOT NULL DEFAULT 0,
    outgoing INTEGER NOT NULL DEFAULT 0,
    duration REAL NOT NULL DEFAULT 0,
    state TEXT NOT NULL,            -- missed calls: pending | reminded | skipped; other calls: seen
    note TEXT,
    created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_calls_handle ON calls(handle, at);
CREATE INDEX IF NOT EXISTS idx_calls_state ON calls(state);
CREATE TABLE IF NOT EXISTS voicemails (
    id TEXT PRIMARY KEY,
    handle TEXT NOT NULL,
    at TEXT NOT NULL,
    transcript TEXT,
    created_at TEXT NOT NULL
);
"""

KEEP = timedelta(hours=48)
WINDOW = timedelta(hours=24)
TALKED = "calls_talked"     # number → the last call you answered or made; outlives the 48-hour log (People's "Talked …")
TALKED_MAX = 500


class CallIn(BaseModel):
    id: str = Field(min_length=1, max_length=200)
    handle: str = Field("", max_length=200)
    name: str | None = Field(None, max_length=200)
    in_contacts: bool = False        # the Mac matched the number to a contact card
    at: datetime
    answered: bool = False
    outgoing: bool = False
    duration: float = 0


class VoicemailIn(BaseModel):
    id: str = Field(min_length=1, max_length=200)
    handle: str = Field("", max_length=200)
    at: datetime
    transcript: str | None = Field(None, max_length=4000)


class CallReport(BaseModel):
    calls: list[CallIn] = Field(default_factory=list, max_length=500)
    voicemails: list[VoicemailIn] = Field(default_factory=list, max_length=200)


def pretty_number(handle: str) -> str:
    d = re.sub(r"\D", "", handle or "")
    if len(d) == 11 and d.startswith("1"):
        d = d[1:]
    if len(d) == 10:
        return f"({d[:3]}) {d[3:6]}-{d[6:]}"
    return handle or "Unknown number"


def _utc(dt: datetime, tz) -> datetime:
    return (dt if dt.tzinfo else dt.replace(tzinfo=tz)).astimezone(timezone.utc)


class Calls:
    def __init__(self, cfg, db, pipeline, people=None):
        self.cfg = cfg
        self.db = db
        self.pipeline = pipeline
        self.people = people
        with db.lock:
            db.conn.executescript(SCHEMA)

    # ---- what the Mac sends ---------------------------------------------------------------------
    async def report(self, rep: CallReport) -> dict[str, Any]:
        tz = self.cfg.tz
        stored = 0
        callbacks: list[tuple[str, str]] = []
        talked: dict[str, str] = {}
        for c in rep.calls:
            h = normalize_handle(c.handle)
            if not h:
                continue
            at = _utc(c.at, tz).isoformat()
            missed = not c.answered and not c.outgoing
            if not missed and at > talked.get(h, ""):
                talked[h] = at
            cur = self.db.execute(
                """INSERT OR IGNORE INTO calls (id, handle, name, in_contacts, at, answered, outgoing, duration,
                   state, created_at) VALUES (?,?,?,?,?,?,?,?,?,?)""",
                (c.id, h, (c.name or "").strip() or None, int(c.in_contacts), at, int(c.answered), int(c.outgoing),
                 float(c.duration or 0), "pending" if missed else "seen", utcnow()))
            if cur.rowcount:
                stored += 1
                if c.outgoing:
                    callbacks.append((h, at))
        for v in rep.voicemails:
            h = normalize_handle(v.handle)
            if h and self.cfg.watch.calls.voicemail:
                self.db.execute("""INSERT OR IGNORE INTO voicemails (id, handle, at, transcript, created_at)
                                   VALUES (?,?,?,?,?)""",
                                (v.id, h, _utc(v.at, tz).isoformat(), (v.transcript or "").strip() or None,
                                 utcnow()))
        self._remember_talked(talked)
        done = 0
        for h, at in callbacks:
            done += await self.called_back(h, at)
        # calls that already waited long enough (the Mac was asleep, or caught up) don't wait for the next minute
        reminded = await self.tick() if stored else 0
        return {"stored": stored, "completed": done, "reminded": reminded}

    def _remember_talked(self, talked: dict[str, str]) -> None:
        if not talked:
            return
        known = dict(self.db.kv_get(TALKED, {}) or {})
        for h, at in talked.items():
            if at > known.get(h, ""):
                known[h] = at
        if len(known) > TALKED_MAX:
            known = dict(sorted(known.items(), key=lambda kv: kv[1])[-TALKED_MAX:])
        self.db.kv_set(TALKED, known)

    # ---- deciding ---------------------------------------------------------------------------------
    def _allow_label(self, handle: str) -> str | None:
        for a in self.cfg.watch.imessage.allow:
            if a.enabled and a.handle and normalize_handle(a.handle) == handle and not a.is_me:
                return a.label or a.handle
        return None

    def _name(self, handle: str, rows: list[dict]) -> tuple[str, bool]:
        """(name to show, known?) — known = in Contacts or someone you watch."""
        label = self._allow_label(handle)
        if label:
            return label, True
        contact = self.people.contact_name(handle) if self.people else None
        if contact:
            return contact, True
        in_contacts = any(r["in_contacts"] for r in rows)
        named = next((r["name"] for r in reversed(rows) if r["name"]), None)
        return (named or pretty_number(handle)), in_contacts

    def _heard_from(self, handle: str, since: str) -> str | None:
        """Why a missed call no longer needs a reminder (you talked since), or None."""
        row = self.db.one("""SELECT outgoing FROM calls WHERE handle=? AND at > ? AND (outgoing=1 OR answered=1)
                             ORDER BY at LIMIT 1""", (handle, since))
        if row:
            return "you called them" if row["outgoing"] else "you talked on a later call"
        start = datetime.fromisoformat(since)
        for e in self.db.all("""SELECT sender_handle, received_at FROM events WHERE is_from_me=0
                                AND source='imessage' ORDER BY id DESC LIMIT 300"""):
            # received_at is stored with the sender's offset: compare as datetimes, not strings
            if normalize_handle(e["sender_handle"] or "") == handle and datetime.fromisoformat(e["received_at"]) > start:
                return "they texted"
        return None

    def _voicemail(self, handle: str, since: str) -> str | None:
        if not self.cfg.watch.calls.voicemail:
            return None
        start = (datetime.fromisoformat(since) - timedelta(minutes=5)).isoformat()
        row = self.db.one("""SELECT transcript FROM voicemails WHERE handle=? AND at >= ? AND transcript IS NOT NULL
                             ORDER BY at DESC LIMIT 1""", (handle, start))
        return row["transcript"] if row else None

    def _mark(self, ids: list[str], state: str, note: str | None = None) -> None:
        for i in ids:
            self.db.execute("UPDATE calls SET state=?, note=? WHERE id=?", (state, note, i))

    async def tick(self, now: datetime | None = None) -> int:
        """Turn missed calls that waited long enough into reminders. Returns how many were made."""
        now = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
        self.db.execute("DELETE FROM calls WHERE at < ? AND state != 'pending'", ((now - KEEP).isoformat(),))
        self.db.execute("DELETE FROM voicemails WHERE at < ?", ((now - KEEP).isoformat(),))
        if not self.cfg.watch.calls.enabled:
            return 0
        wait = timedelta(minutes=self.cfg.watch.calls.wait_min)
        pending: dict[str, list[dict]] = {}
        for r in self.db.all("SELECT * FROM calls WHERE state='pending' ORDER BY at"):
            pending.setdefault(r["handle"], []).append(r)
        made = 0
        for handle, rows in pending.items():
            first, last = rows[0]["at"], rows[-1]["at"]
            ids = [r["id"] for r in rows]
            if now - datetime.fromisoformat(last) < wait:
                continue
            why = self._heard_from(handle, first)
            if why:
                self._mark(ids, "skipped", why)
                continue
            recent = self.db.all("""SELECT * FROM calls WHERE handle=? AND answered=0 AND outgoing=0 AND at >= ?
                                    ORDER BY at""",
                                 (handle, (datetime.fromisoformat(last) - WINDOW).isoformat()))
            name, known = self._name(handle, recent)
            if not known and len(recent) < 2:
                if now - datetime.fromisoformat(first) > WINDOW:
                    self._mark(ids, "skipped", "unknown number, called once")
                continue   # maybe they call again
            await self._remind(handle, name, rows, len(recent))
            self._mark(ids, "reminded")
            made += 1
        return made

    async def _remind(self, handle: str, name: str, rows: list[dict], count: int) -> None:
        tz = self.cfg.tz
        last = datetime.fromisoformat(rows[-1]["at"]).astimezone(tz)
        first = datetime.fromisoformat(rows[0]["at"]).astimezone(tz)
        times = ", ".join(sorted({datetime.fromisoformat(r["at"]).astimezone(tz).strftime("%-I:%M %p")
                                  for r in rows}, key=lambda s: datetime.strptime(s, "%I:%M %p")))
        vm = self._voicemail(handle, rows[0]["at"])
        text = f"Missed call from {name} at {times}" + (f" ({count} calls today)" if count > 1 else "")
        if vm:
            text += f"\nVoicemail: {vm}"
        now = datetime.now(tz)
        notes = f"Missed at {first.strftime('%-I:%M %p')}" + (f" · {count} calls" if count > 1 else "")
        if vm:
            notes += f"\nVoicemail: “{vm[:1500]}”"
        ex = Extraction(actionable=True, confidence=1.0, reasoning_brief="missed call",
                        actions=[Action(type="create_reminder", title=f"Call back {name}",
                                        due_date=now.date().isoformat(), due_time=now.strftime("%H:%M"),
                                        notes=notes, source_quote=text[:200])])
        ev = Event(event_id=f"call:{handle}:{last.date().isoformat()}", source="call", sender_handle=handle,
                   sender_label=name, is_from_me=False, received_at=last, text=text[:4000])
        res = await self.pipeline.ingest_preset(ev, ex, {"calls": len(rows), "voicemail": bool(vm)})
        log.info("missed call from %s → %s", name, res.get("result") or res.get("status"))

    # ---- you called back --------------------------------------------------------------------------------
    async def called_back(self, handle: str, at: str) -> int:
        """Tick off open "Call back" reminders for this number made before the call."""
        items = self.pipeline.items
        n = 0
        for it in self.db.all("""SELECT item_id FROM items WHERE kind='reminder' AND status IN ('planned','active')
                                 AND origin_event_id LIKE ? AND created_at < ?""",
                              (f"call:{handle}:%", at)):
            item = items.get(it["item_id"])
            if not item:
                continue
            self.db.insert_command(f"call:{handle}:done", "update_item",
                                   {"apple_item_id": item.get("apple_item_id"), "tag": item["tag"],
                                    "kind": "reminder", "changes": {"completed": True}, "notes_append": None},
                                   "pending", item_id=item["item_id"], purpose="complete",
                                   meta={"previous": {"completed": False}, "why": "you called them back",
                                         "title": item["title"], "applied": True})
            items.update(item["item_id"], status="completed", completed_at=datetime.now(timezone.utc).isoformat())
            items.log(item["item_id"], None, "completed", {"via": "call"})
            n += 1
        if n:
            await self.pipeline.queue.wake()
            self.pipeline.bus.publish({"type": "items"})
        return n

    def status(self) -> dict[str, Any]:
        r = self.db.one("SELECT COUNT(*) n, MAX(created_at) last FROM calls")
        return {"enabled": self.cfg.watch.calls.enabled, "recent": r["n"], "last_report": r["last"],
                "pending": self.db.one("SELECT COUNT(*) n FROM calls WHERE state='pending'")["n"]}
