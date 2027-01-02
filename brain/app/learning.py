"""Nightly learning: house rules from your corrections, and people profiles.

Each night (learning.time, default 03:00) it looks at what Second Brain made and what you changed since
the last run — re-tied to someone else, renamed, moved, deleted, skipped in review — and asks your own model
to keep a short list of plain-English lessons ("Untimed chores from Sarah are for the evening."). Lessons go
into the extraction prompt from the next message on. Then it updates the profile of everyone with something
new (profiles.py). If the model is down, nothing is lost: the same corrections are looked at the next night.
"""
from __future__ import annotations

import json
import logging
import re
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

from .profiles import alike

log = logging.getLogger("brain.learning")

MAX_LESSONS = 40
MAX_SIGNALS = 150
DECAY_DAYS = 45
MAX_ADDS = 5

OPS_SCHEMA = {
    "type": "object", "additionalProperties": False,
    "required": ["add", "reinforce", "revise", "remove"],
    "properties": {
        "add": {"type": "array", "maxItems": MAX_ADDS, "items": {
            "type": "object", "additionalProperties": False, "required": ["text"],
            "properties": {"text": {"type": "string"}}}},
        "reinforce": {"type": "array", "items": {"type": "string"}},
        "revise": {"type": "array", "items": {
            "type": "object", "additionalProperties": False, "required": ["id", "text"],
            "properties": {"id": {"type": "string"}, "text": {"type": "string"}}}},
        "remove": {"type": "array", "items": {"type": "string"}},
    },
}

PROMPT = (
    "You keep a short list of house rules for an assistant that reads my text messages and emails and turns them "
    "into reminders, calendar events and saved notes. Below are the corrections I made since yesterday (what the "
    "assistant made, and what I changed it to), and the current rules.\n"
    "Return operations on the rules:\n"
    "- add: a NEW rule only when the corrections show a clear preference (one strong correction is enough, e.g. I "
    "deleted every reminder made from store receipts). At most 5.\n"
    "- reinforce: ids of rules the corrections confirm again.\n"
    "- revise: a rule that needs refining (id + new text).\n"
    "- remove: ids of rules the corrections contradict.\n"
    "Rules are short imperative sentences in plain English about HOW I like things done: times, lists, titles, "
    "what to skip, how to word things (\"Untimed chores from Sarah are for the evening.\", \"Don't make reminders "
    "from store receipts.\", \"Gift ideas from Sarah are usually for someone she mentions, not for her.\"). Never "
    "write rules about who someone is or what a person is called — that is tracked elsewhere. A rule must be "
    "general: never a rule about one message, one day or one item, and never a restatement of a rule already on the "
    "list in other words. Rules I rejected are listed too: never add those again, reworded or not. If nothing is "
    "worth learning, return empty lists. Reply as JSON.")

CORRECTIONS = ("edited", "rescheduled", "snoozed", "cancelled", "undone", "rejected", "deleted", "weather_kept")


def _short(s: Any, n: int = 80) -> str:
    t = " ".join(str(s or "").split())
    return t if len(t) <= n else t[: n - 1] + "…"


def _when(due: str | None, t: str | None) -> str:
    if not due and not t:
        return "no date"
    return " ".join(x for x in (due, t) if x)


class Learning:
    def __init__(self, cfg, db, items, profiles, llm, push=None):
        self.cfg = cfg
        self.db = db
        self.items = items
        self.profiles = profiles
        self.llm = llm
        self.push = push

    # ---- what you changed ----------------------------------------------------------------------
    def since(self) -> str:
        return self.db.kv_get("learning_since") or (datetime.now(timezone.utc) - timedelta(days=1)).isoformat()

    def signals(self, since: str | None = None) -> list[str]:
        since = since or self.since()
        rows = self.db.all(f"""SELECT l.action, l.detail, l.at, l.event_id, i.title, i.person, i.kind, i.category,
                                      i.collection, i.origin_event_id, i.state
                               FROM item_log l JOIN items i ON i.item_id = l.item_id
                               WHERE l.at > ? AND l.action IN ({','.join('?' * len(CORRECTIONS))})
                               ORDER BY l.id DESC LIMIT ?""", (since, *CORRECTIONS, MAX_SIGNALS * 2))
        out: list[str] = []
        quotes: dict[str, str] = {}
        for r in rows:
            d = r["detail"]
            if isinstance(d, str):
                try:
                    d = json.loads(d)
                except ValueError:
                    d = {}
            d = d or {}
            s = self._signal(r, d, quotes)
            if s and s not in out:
                out.append(s[:300])
            if len(out) >= MAX_SIGNALS:
                break
        return out

    def _quote(self, event_id: str | None, cache: dict[str, str]) -> str:
        if not event_id:
            return ""
        if event_id not in cache:
            ev = self.db.one("SELECT text, sender_label, is_from_me FROM events WHERE event_id=?", (event_id,))
            cache[event_id] = (f" (from {'me' if ev['is_from_me'] else ev['sender_label'] or 'someone'}: "
                               f"“{_short(ev['text'], 90)}”)") if ev else ""
        return cache[event_id]

    def _signal(self, r: dict, d: dict, quotes: dict[str, str]) -> str | None:
        a = r["action"]
        title = _short(r["title"])
        src = self._quote(r["origin_event_id"], quotes)
        what = "event" if r["kind"] == "event" else ("gift idea" if r["collection"] == "gift_ideas"
                                                    else "saved note" if r["collection"] else "reminder")
        if a == "edited":
            ch, before = d.get("changes") or {}, d.get("before") or {}
            if d.get("via") == "Reminders":
                return f"changed in Apple Reminders: {what} “{title}” → {_short(json.dumps(ch, ensure_ascii=False), 120)}"
            bits = []
            if "title" in ch and before.get("title") and before["title"] != ch["title"]:
                bits.append(f"retitled “{_short(before['title'])}” → “{_short(ch['title'])}”")
            if "person" in ch and (before.get("person") or ch.get("person")):
                bits.append(f"re-tied {what} “{title}” from {before.get('person') or 'no one'} to {ch.get('person') or 'no one'}")
            if "short_title" in ch:
                bits.append(f"typed a Lock Screen title for “{title}”: “{_short(ch['short_title'], 30)}”")
            if "repeat" in ch:
                bits.append(f"made “{title}” repeat: {ch['repeat']}")
            if "outdoor" in ch:
                bits.append(f"marked “{title}” as {'an outdoor' if ch['outdoor'] else 'not an outdoor'} thing"
                            if ch["outdoor"] is not None else f"let the model decide if “{title}” is outdoors")
            return ("; ".join(bits) + src) if bits else None
        if a in ("rescheduled", "snoozed"):
            ch, before = d.get("changes") or {}, d.get("before") or {}
            if "start" in ch:
                return f"moved {what} “{title}” from {before.get('start') or '?'} to {ch['start']}{src}"
            old = _when(before.get("due"), before.get("due_time"))
            new = _when(ch.get("due"), ch.get("due_time"))
            verb = "snoozed" if a == "snoozed" else "moved"
            return f"{verb} {what} “{title}” from {old} to {new}{src}" if old != new else None
        if a in ("cancelled", "deleted"):
            if d.get("via") == "Reminders":
                return f"deleted in Apple Reminders: {what} “{title}”{src}"
            if d.get("via") != "app":
                return None
            return f"deleted {what} “{title}”{src}"
        if a == "rejected":
            return f"skipped in review: {what} “{title}”{src}"
        if a == "weather_kept":
            return f"kept {what} “{title}” on {d.get('due') or 'its day'} despite the forecast ({d.get('reason')})"
        if a == "undone":
            return f"undid {what} “{title}”{src}"
        return None

    # ---- lessons -------------------------------------------------------------------------------
    def lessons(self) -> list[dict[str, Any]]:
        return list(self.db.kv_get("lessons", []) or [])

    def _save(self, lessons: list[dict[str, Any]]) -> None:
        self.db.kv_set("lessons", lessons)

    def add_lesson(self, text: str, source: str = "you") -> dict[str, Any]:
        text = " ".join((text or "").split())
        if not text:
            raise ValueError("write the rule first")
        if len(text) > 240:
            raise ValueError("keep it to a sentence")
        now = datetime.now(timezone.utc).isoformat()
        ls = self.lessons()
        same = next((l for l in ls if l["text"].lower() == text.lower()), None)
        if same:
            same["seen"] += 1
            same["last_seen"] = now
            self._save(ls)
            return same
        new = {"id": "L" + uuid.uuid4().hex[:8], "text": text, "seen": 1, "first_seen": now, "last_seen": now,
               "source": source}
        ls.append(new)
        self._save(self._cap(ls))
        return new

    def delete_lesson(self, lesson_id: str) -> bool:
        ls = self.lessons()
        keep = [l for l in ls if l["id"] != lesson_id]
        self._save(keep)
        return len(keep) != len(ls)

    def apply_ops(self, ops: dict[str, Any], now: datetime | None = None) -> dict[str, Any]:
        now_s = (now or datetime.now(timezone.utc)).isoformat()
        ls = self.lessons()
        by = {l["id"]: l for l in ls}
        added, revised, removed = [], [], []
        for rid in ops.get("remove") or []:
            if rid in by and by[rid].get("source") != "you":
                removed.append(by.pop(rid)["text"])
        for rid in ops.get("reinforce") or []:
            if rid in by:
                by[rid]["seen"] += 1
                by[rid]["last_seen"] = now_s
        for rv in ops.get("revise") or []:
            t = " ".join(str(rv.get("text") or "").split())[:240]
            if rv.get("id") in by and t and by[rv["id"]].get("source") != "you":
                by[rv["id"]].update(text=t, last_seen=now_s, seen=by[rv["id"]]["seen"] + 1)
                revised.append({"id": rv["id"], "text": t})
        existing = {l["text"].lower() for l in by.values()}
        for ad in (ops.get("add") or [])[:MAX_ADDS]:
            t = " ".join(str(ad.get("text") or "").split())[:240]
            if t and t.lower() not in existing:
                new = {"id": "L" + uuid.uuid4().hex[:8], "text": t, "seen": 1, "first_seen": now_s,
                       "last_seen": now_s, "source": "night"}
                by[new["id"]] = new
                existing.add(t.lower())
                added.append({"id": new["id"], "text": t})
        self._save(self._cap(list(by.values())))
        return {"lessons_added": added, "lessons_revised": revised, "lessons_removed": removed}

    def decay(self, now: datetime | None = None) -> list[str]:
        """A night lesson seen once and never again in 45 days goes; yours stay."""
        now = now or datetime.now(timezone.utc)
        keep, gone = [], []
        for l in self.lessons():
            old = now - datetime.fromisoformat(l["last_seen"]) > timedelta(days=DECAY_DAYS)
            if l.get("source") != "you" and l["seen"] <= 1 and old:
                gone.append(l["text"])
            else:
                keep.append(l)
        self._save(keep)
        return gone

    @staticmethod
    def _cap(ls: list[dict[str, Any]]) -> list[dict[str, Any]]:
        if len(ls) <= MAX_LESSONS:
            return ls
        mine = [l for l in ls if l.get("source") == "you"]
        night = sorted((l for l in ls if l.get("source") != "you"), key=lambda l: (l["seen"], l["last_seen"]),
                       reverse=True)
        keep_ids = {l["id"] for l in mine} | {l["id"] for l in night[:max(0, MAX_LESSONS - len(mine))]}
        return [l for l in ls if l["id"] in keep_ids]

    # ---- proposals: what the night learned waits for you (keep / ignore), one thing at a time ----
    PENDING = "learned_pending"
    DISMISSED = "learned_dismissed"
    QUIET = "learned_quiet"
    # After you answer what the night said about who someone is or their one-line summary, it says no more
    # about that for a while: a summary can always be worded another way.
    QUIET_DAYS = {"keep": 14, "ignore": 45}

    def pending(self) -> list[dict[str, Any]]:
        return list(self.db.kv_get(self.PENDING, []) or [])

    def _save_pending(self, ps: list[dict[str, Any]]) -> None:
        self.db.kv_set(self.PENDING, ps)

    @staticmethod
    def fingerprint(p: dict[str, Any]) -> str:
        who = ((p.get("person") or {}).get("label") or "").strip().lower()
        what = " ".join(str(p.get("value") or p.get("text") or "").split()).lower()
        return f"{p.get('kind')}|{who}|{p.get('field') or ''}|{p.get('lesson_id') or ''}|{what}"

    @staticmethod
    def _parts(fp: str) -> tuple[str, str, str, str, str]:
        """A fingerprint back into (kind, who, field, lesson id, what)."""
        kind, who, field, lesson_id, what = (fp.split("|", 4) + [""] * 5)[:5]
        return kind, who, field, lesson_id, what

    @classmethod
    def same_thing(cls, a: str, b: str) -> bool:
        """Two fingerprints that say one thing: the same kind, person and field, in the same or other words."""
        if a == b:
            return True
        x, y = cls._parts(a), cls._parts(b)
        if x[:3] != y[:3]:
            return False
        if x[0] == "lesson_drop":
            return x[3] == y[3]
        if x[0] == "person" and x[2] in ("also_called", "dates"):
            return x[4] == y[4]          # a name or a date is only itself
        return alike(x[4], y[4])

    def dismissed(self) -> list[str]:
        return list(self.db.kv_get(self.DISMISSED, []) or [])

    def rejected_about(self, label: str) -> list[str]:
        """What you ignored about one person, as they were worded, for the model."""
        low = label.strip().lower()
        return [what for kind, who, _, _, what in map(self._parts, self.dismissed()) if kind == "person" and who == low and what]

    def _quiet(self, now: datetime | None = None) -> dict[str, str]:
        today = (now or datetime.now(timezone.utc)).date().isoformat()
        return {k: v for k, v in (self.db.kv_get(self.QUIET, {}) or {}).items() if v > today}

    def _hush(self, p: dict[str, Any], action: str) -> None:
        if p.get("kind") != "person" or p.get("field") not in ("relationship", "summary"):
            return
        if action == "keep" and p["field"] == "relationship":
            return   # a kept relationship may still be corrected the next night
        quiet = self._quiet()
        until = datetime.now(timezone.utc).date() + timedelta(days=self.QUIET_DAYS[action])
        quiet[f"{((p.get('person') or {}).get('label') or '').strip().lower()}|{p['field']}"] = until.isoformat()
        self.db.kv_set(self.QUIET, quiet)

    def propose(self, proposals: list[dict[str, Any]], at: str) -> list[dict[str, Any]]:
        """Queue new proposals. Skips ones already waiting or that you ignored before, in the same or other
        words; a newer relationship or summary for someone replaces the one still waiting (no pile of
        rewrites), and is not suggested at all for a while after you answered the last one."""
        queue = self.pending()
        dismissed = self.dismissed()
        quiet = self._quiet()
        added = []
        for p in proposals:
            p = {"id": "LP" + uuid.uuid4().hex[:10], "at": at, "detail": None, "person": None, "field": None,
                 "value": None, "lesson_id": None, **p}
            fp = self.fingerprint(p)
            if any(self.same_thing(fp, d) for d in dismissed) or any(self.same_thing(fp, self.fingerprint(q)) for q in queue):
                continue
            if p["kind"] == "person" and f"{((p['person'] or {}).get('label') or '').strip().lower()}|{p['field']}" in quiet:
                continue
            if p["kind"] == "person" and p["field"] in ("relationship", "summary"):
                who = (p["person"] or {}).get("label", "").lower()
                queue = [q for q in queue if not (q["kind"] == "person" and q.get("field") == p["field"]
                                                  and (q.get("person") or {}).get("label", "").lower() == who)]
            queue.append(p)
            added.append(p)
        self._save_pending(queue)
        return added

    def act(self, proposal_id: str, action: str, text: str | None = None) -> bool:
        """keep → it's applied (used from the next message on); ignore → dropped and never suggested again,
        in those words or others. `text` with keep is your own wording: that is what's kept, and the night's
        wording counts as ignored."""
        if action not in ("keep", "ignore"):
            raise ValueError("action must be keep or ignore")
        queue = self.pending()
        p = next((q for q in queue if q["id"] == proposal_id), None)
        if not p:
            return False
        mine = " ".join((text or "").split())[:240]
        edited = action == "keep" and bool(mine) and p["kind"] != "lesson_drop" and mine != self.editable(p)
        if action == "ignore" or edited:
            self.db.kv_set(self.DISMISSED, [*self.dismissed(), self.fingerprint(p)][-800:])
        if action == "keep":
            self._apply(self._reworded(p, mine) if edited else p)
        self._hush(p, action)
        self._save_pending([q for q in queue if q["id"] != proposal_id])
        return True

    @staticmethod
    def editable(p: dict[str, Any]) -> str | None:
        """The words of a proposal you may change before keeping it (None: there is nothing to reword)."""
        if p.get("kind") == "lesson_drop":
            return None
        return p.get("value") if p.get("kind") in ("person", "lesson_change") else p.get("text")

    @staticmethod
    def _reworded(p: dict[str, Any], mine: str) -> dict[str, Any]:
        q = dict(p)
        if q["kind"] == "lesson":
            q["text"] = mine
        else:
            q["value"] = mine
        return q

    def _apply(self, p: dict[str, Any]) -> None:
        kind = p["kind"]
        if kind == "lesson":
            self.add_lesson(p["text"], source="night")
        elif kind == "lesson_change":
            self.apply_ops({"revise": [{"id": p["lesson_id"], "text": p["value"]}]})
        elif kind == "lesson_drop":
            self.apply_ops({"remove": [p["lesson_id"]]})
        elif kind == "person" and self.profiles:
            self.profiles.accept(p)

    def drop_person(self, label: str) -> None:
        """Someone was removed: what was waiting about them goes too."""
        low = label.strip().lower()
        self._save_pending([q for q in self.pending()
                            if (q.get("person") or {}).get("label", "").strip().lower() != low])

    def propose_ops(self, ops: dict[str, Any], now: datetime | None = None) -> dict[str, Any]:
        """The model's lesson ops become proposals; only "seen again" (reinforce) applies on its own."""
        now_s = (now or datetime.now(timezone.utc)).isoformat()
        if ops.get("reinforce"):
            self.apply_ops({"reinforce": ops["reinforce"]}, now)
        by = {l["id"]: l for l in self.lessons()}
        props = []
        for ad in (ops.get("add") or [])[:MAX_ADDS]:
            t = " ".join(str(ad.get("text") or "").split())[:240]
            # a rule the list already has, in these words or others, is not new
            if t and not any(alike(t, l["text"]) for l in by.values()):
                props.append({"kind": "lesson", "text": t, "detail": "A new house rule, from what you changed lately"})
        for rv in ops.get("revise") or []:
            t = " ".join(str(rv.get("text") or "").split())[:240]
            old = by.get(rv.get("id"))
            if old and t and old.get("source") != "you" and not alike(t, old["text"]):
                props.append({"kind": "lesson_change", "text": t, "value": t, "lesson_id": old["id"],
                              "detail": f"Instead of: “{old['text']}”"})
        for rid in ops.get("remove") or []:
            old = by.get(rid)
            if old and old.get("source") != "you":
                props.append({"kind": "lesson_drop", "text": old["text"], "lesson_id": rid,
                              "detail": "Stop using this rule — your changes don't back it up any more"})
        added = self.propose(props, now_s)
        return {"lessons_added": [{"id": p["id"], "text": p["text"]} for p in added if p["kind"] == "lesson"],
                "lessons_revised": [{"id": p["lesson_id"], "text": p["text"]} for p in added if p["kind"] == "lesson_change"],
                "lessons_removed": [p["text"] for p in added if p["kind"] == "lesson_drop"],
                "proposed": len(added)}

    async def learn_lessons(self, signals: list[str], now: datetime) -> dict[str, Any]:
        current = "\n".join(f"[{l['id']}] {l['text']} (seen {l['seen']}×)" for l in self.lessons()) or "(none yet)"
        no = [what for kind, _, _, _, what in map(self._parts, self.dismissed()) if kind == "lesson" and what][-30:]
        rejected = ("\n\nRules I rejected (never add these again, reworded or not):\n"
                    + "\n".join(f"- {r}" for r in no)) if no else ""
        messages = [{"role": "system", "content": PROMPT},
                    {"role": "user", "content": "Current rules:\n" + current + rejected + "\n\nMy corrections:\n"
                                                + "\n".join(f"- {s}" for s in signals)}]
        raw = await self.llm.complete_json(messages, OPS_SCHEMA, "lessons")
        ops = json.loads(re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S))
        return self.propose_ops(ops if isinstance(ops, dict) else {}, now)

    # ---- the prompt block ----------------------------------------------------------------------
    def memory_block(self) -> str:
        """Lessons and people for the extraction prompt; empty when there's nothing learned yet."""
        parts = []
        ls = sorted(self.lessons(), key=lambda l: -l["seen"])
        if ls:
            parts.append("## What you've learned about how I like things\n" + "\n".join(f"- {l['text']}" for l in ls))
        people = self.profiles.people_block() if self.profiles else ""
        if people:
            parts.append("## People\n" + people)
        return ("\n\n".join(parts) + "\n\n") if parts else ""

    # ---- the nightly run -----------------------------------------------------------------------
    async def run(self, now: datetime | None = None) -> dict[str, Any]:
        """Both jobs. Returns what changed (also saved as learned_last); `error` when the model was down."""
        now = now or datetime.now(timezone.utc)
        since = self.since()
        sigs = self.signals(since)
        out: dict[str, Any] = {"at": now.isoformat(), "lessons_added": [], "lessons_revised": [],
                               "lessons_removed": [], "profiles": [], "signals": len(sigs), "proposed": 0}
        error = None
        if not hasattr(self.llm, "complete_json"):
            error = "the model client can't do this"
        if sigs and not error:
            try:
                out.update(await self.learn_lessons(sigs, now))
            except Exception as e:  # noqa: BLE001 — try again tomorrow with the same corrections
                log.warning("learning: lessons failed: %r", e)
                error = f"couldn't reach your model ({e})"
        self.decay(now)   # housekeeping, not something learned
        if self.profiles and not error:
            waiting = {(q.get("person") or {}).get("label", "").lower() for q in self.pending()}
            for p in self.profiles.due_people(since, skip_backfill=waiting):
                try:
                    props = await self.profiles.update_person(p, since, sigs, self.rejected_about(p["label"]))
                except Exception as e:  # noqa: BLE001
                    log.warning("learning: profile %s failed: %r", p["label"], e)
                    error = f"couldn't reach your model ({e})"
                    break
                added = self.propose(props, now.isoformat())
                out["proposed"] += len(added)
                if added:
                    out["profiles"].append({"key": p["key"], "label": p["label"], "changes": [a["text"] for a in added][:6]})
        self.db.kv_set("learning_last", now.astimezone(self.cfg.tz).date().isoformat())
        self.db.kv_set("learning_ran_at", now.isoformat())
        if not error:
            self.db.kv_set("learning_since", now.isoformat())   # model down → the same corrections next night
        self.db.kv_set("learned_last", out)
        if error:
            out["error"] = error
        log.info("learning: %d signal(s), +%d lesson(s), %d profile(s)%s", len(sigs), len(out["lessons_added"]),
                 len(out["profiles"]), f" — {error}" if error else "")
        return out

    async def tick(self, now: datetime | None = None) -> bool:
        """Run once a day at or after learning.time (local)."""
        if not self.cfg.learning.enabled:
            return False
        now = now or datetime.now(timezone.utc)
        local = now.astimezone(self.cfg.tz)
        if local.strftime("%H:%M") < self.cfg.learning.time:
            return False
        if self.db.kv_get("learning_last") == local.date().isoformat():
            return False
        await self.run(now)
        return True

    # ---- views ---------------------------------------------------------------------------------
    def last(self) -> dict[str, Any] | None:
        return self.db.kv_get("learned_last")

    def learned_count(self, last: dict | None = None) -> int:
        """How many new things the last run proposed."""
        last = last if last is not None else self.last()
        if not last:
            return 0
        if "proposed" in last:
            return int(last["proposed"] or 0)
        return len(last.get("lessons_added") or []) + len(last.get("lessons_revised") or []) + \
            sum(len(p.get("changes") or []) for p in last.get("profiles") or [])

    def badge(self, now: datetime | None = None) -> dict[str, Any] | None:
        """For the app's card: everything learned that's still waiting for keep / ignore (they don't expire)."""
        ps = self.pending()
        if not ps:
            return None
        return {"count": len(ps), "at": max(p["at"] for p in ps)}

    def new_last_night(self, now: datetime | None = None) -> int:
        """For the morning notification: how many the last run added, if it ran in the last ~36 hours."""
        last = self.last()
        if not last or not last.get("at"):
            return 0
        if (now or datetime.now(timezone.utc)) - datetime.fromisoformat(last["at"]) > timedelta(hours=36):
            return 0
        return min(self.learned_count(last), len(self.pending()))

    def view(self) -> dict[str, Any]:
        return {"enabled": self.cfg.learning.enabled, "time": self.cfg.learning.time,
                "last_run": self.db.kv_get("learning_ran_at"),
                "lessons": sorted(self.lessons(), key=lambda l: (-l["seen"], l["first_seen"])),
                "learned_last": self.last(),
                "pending": self.pending_view()}

    def pending_view(self) -> list[dict[str, Any]]:
        """Oldest first, with each person's current photo and key (they may have been renamed since)."""
        roster = {p["label"].lower(): p for p in self.profiles.people.roster()} if self.profiles and self.profiles.people else {}
        out = []
        for p in sorted(self.pending(), key=lambda q: q["at"]):
            q = dict(p)
            if q.get("person"):
                hit = roster.get(q["person"].get("label", "").lower())
                q["person"] = {"key": hit["key"] if hit else q["person"].get("key"),
                               "label": hit["label"] if hit else q["person"].get("label"),
                               "photo": hit.get("photo") if hit else None}
            out.append(q)
        return out
