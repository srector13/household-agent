"""People v2: who needs attention, groups, last talked, dates, keep-in-touch, and one timeline per person.

Everything here is derived from what the brain already has — your messages (both directions), the items
tied to someone, their learned profile and Contacts dates (birthdays / anniversaries from the Mac) — plus
two small things you set: a keep-in-touch rhythm per person and dates you add yourself.
"""
from __future__ import annotations

import re
from datetime import date, datetime, timedelta, timezone
from typing import Any

from .gate import normalize_handle

FAMILY = ("wife", "husband", "spouse", "partner", "son", "daughter", "kid", "child", "mom", "mother", "dad", "father",
          "brother", "sister", "grandma", "grandmother", "grandpa", "grandfather", "aunt", "uncle", "cousin", "niece",
          "nephew", "in-law", "in law", "stepmom", "stepdad", "stepson", "stepdaughter", "family", "baby", "twin")
SCHOOL = ("teacher", "coach", "tutor", "principal", "school", "daycare", "class", "pta", "counselor", "instructor")
PROVIDERS = ("plumb", "doctor", "dr.", "dentist", "dental", "office", "clinic", "contractor", "mechanic", "vet",
             "salon", "cleaner", "electric", "landscap", "insurance", "bank", "pharmacy", "repair", "service",
             "realtor", "agent", "lawyer", "accountant", "babysitter", "nanny", "pediatric", "orthodont", "hvac")
FRIENDS = ("friend", "neighbor", "neighbour", "roommate", "bestie", "buddy")
GROUPS = [("family", "Family"), ("friends", "Friends"), ("school", "School & kids"), ("providers", "Providers"),
          ("groups", "Group chats"), ("other", "Others")]
QUESTION = re.compile(r"\?\s*(?:[\U0001F300-\U0001FAFF☀-➿]\s*)*$|\?\s")
DATE_RE = re.compile(r"^\s*([^:]+?)\s*:\s*((?:\d{4}-)?\d{2}-\d{2})\s*$")


def _has(text: str, words: tuple[str, ...]) -> bool:
    t = (text or "").lower()
    return any(w in t for w in words)


def group_for(p: dict[str, Any], relationship: str | None) -> str:
    if p.get("group"):
        return "groups"
    rel = relationship or ""
    if _has(rel, FAMILY) or _has(p["label"], FAMILY):   # "Mom", "Wife" as the name itself
        return "family"
    if _has(rel, SCHOOL) or _has(p["label"], ("coach", "teacher", "school")):
        return "school"
    if _has(rel, PROVIDERS) or _has(p["label"], PROVIDERS):
        return "providers"
    if _has(rel, FRIENDS):
        return "friends"
    return "other"


def parse_date(s: str | None) -> tuple[int | None, int, int] | None:
    """"2026-12-14" / "12-14" / "--12-14" → (year or None, month, day)."""
    if not s:
        return None
    s = s.strip().lstrip("-")
    parts = s.split("-")
    try:
        if len(parts) == 3:
            return int(parts[0]), int(parts[1]), int(parts[2])
        if len(parts) == 2:
            return None, int(parts[0]), int(parts[1])
    except ValueError:
        return None
    return None


YEARLY = ("birthday", "anniversary", "bday", "wedding")


def next_occurrence(s: str, today: date, label: str = "") -> date | None:
    """The next time a date comes round. Birthdays and anniversaries (and dates without a year) repeat every
    year; a full date for anything else ("surgery: 2026-12-03") happens once."""
    p = parse_date(s)
    if not p:
        return None
    y, m, d = p
    try:
        if y and not _has(label, YEARLY):
            one = date(y, m, d)
            return one if one >= today else None
        cand = date(today.year, m, d)
        if cand < today:
            cand = date(today.year + 1, m, d)
        return cand
    except ValueError:   # Feb 29 in a non-leap year
        return date(today.year, m, 28) if m == 2 else None


class Social:
    """Reads people's threads and items; keeps two small settings: keep-in-touch rhythm and your dates."""
    CADENCE = "people_cadence"
    NUDGES = "people_nudges"     # nudge id → hidden until (YYYY-MM-DD)
    FOREVER = "9999-12-31"

    def __init__(self, cfg, db, people, items=None, profiles=None, external=None):
        self.cfg = cfg
        self.db = db
        self.people = people
        self.items = items
        self.profiles = profiles
        self.external = external

    # ---- threads ---------------------------------------------------------------------------------
    @staticmethod
    def _variants(handle: str) -> list[str]:
        h = normalize_handle(handle)
        out = {h, h.lstrip("+")}
        if h.startswith("+1"):
            out.add(h[2:])
        return [v for v in out if v]

    def _thread(self, p: dict[str, Any]) -> tuple[str, tuple] | None:
        """Their messages and yours, in the 1:1 (or group) chat."""
        if p.get("chat_id"):
            return "chat_id = ?", (p["chat_id"],)
        if p.get("handle"):
            vs = self._variants(p["handle"])
            qs = ",".join("?" * len(vs))
            return f"(sender_handle IN ({qs}) OR chat_id IN ({qs}))", (*vs, *vs)
        return None

    def last_talked(self, p: dict[str, Any]) -> str | None:
        q = self._thread(p)
        if not q:
            return None
        row = self.db.one(f"SELECT MAX(received_at) t FROM events WHERE {q[0]}", q[1])
        return row["t"] if row else None

    def owes_reply(self, p: dict[str, Any], now: datetime) -> dict[str, Any] | None:
        """They asked something (ends in "?") and the newest message in your 1:1 thread is still theirs."""
        if p.get("group") or not p.get("handle"):
            return None
        q = self._thread(p)
        row = self.db.one(f"""SELECT event_id, text, is_from_me, received_at FROM events WHERE {q[0]}
                              ORDER BY received_at DESC LIMIT 1""", q[1])
        if not row or row["is_from_me"] or not QUESTION.search((row["text"] or "").strip() + " "):
            return None
        at = datetime.fromisoformat(row["received_at"])
        age = now - at
        if age < timedelta(hours=1) or age > timedelta(days=7):
            return None
        return {"event_id": row["event_id"], "text": row["text"][:240], "at": row["received_at"]}

    # ---- settings you make -----------------------------------------------------------------------
    def cadence(self) -> dict[str, int]:
        return dict(self.db.kv_get(self.CADENCE, {}) or {})

    def set_cadence(self, label: str, days: int | None) -> None:
        c = self.cadence()
        if days:
            c[label.strip().lower()] = int(days)
        else:
            c.pop(label.strip().lower(), None)
        self.db.kv_set(self.CADENCE, c)

    # ---- snooze / dismiss what needs attention ---------------------------------------------------
    def nudges(self, today: date) -> dict[str, str]:
        return {k: v for k, v in (self.db.kv_get(self.NUDGES, {}) or {}).items() if v > today.isoformat()}

    def set_nudge(self, nudge_id: str, action: str, today: date, *, days: int | None = None,
                  cadence: int | None = None) -> str | None:
        """snooze: hide for `days`. dismiss: a keep-in-touch nudge waits a whole new cycle (you said every N
        days, so N days from now); anything else (a reply, a date, a late waiting-on) is gone for good.
        clear: show it again. Returns the date it's hidden until (None after clear)."""
        n = self.nudges(today)   # also drops the expired ones
        if action == "clear":
            n.pop(nudge_id, None)
            until = None
        elif action == "snooze":
            until = (today + timedelta(days=max(1, min(int(days or 1), 365)))).isoformat()
        elif action == "dismiss":
            until = ((today + timedelta(days=cadence)).isoformat() if nudge_id.startswith("checkin:") and cadence
                     else self.FOREVER)
        else:
            raise ValueError(action)
        if until:
            n[nudge_id] = until
        self.db.kv_set(self.NUDGES, n)
        return until

    # ---- dates -----------------------------------------------------------------------------------
    def dates(self, p: dict[str, Any]) -> list[dict[str, Any]]:
        """Birthday / anniversary from Contacts, plus dates it learned (kept by you) or you added."""
        out: list[dict[str, Any]] = []
        if p.get("handle"):
            av = self.people.contact_dates(p["handle"]) if hasattr(self.people, "contact_dates") else {}
            for k, label in (("birthday", "Birthday"), ("anniversary", "Anniversary")):
                if av.get(k):
                    out.append({"label": label, "date": av[k].lstrip("-"), "source": "contacts"})
        prof = self.profiles.get(p["label"]) if self.profiles else None
        for raw in (prof or {}).get("dates", []) or []:
            m = DATE_RE.match(raw)
            if m and not any(d["label"].lower() == m.group(1).strip().lower() for d in out):
                out.append({"label": m.group(1).strip().capitalize(), "date": m.group(2), "source": "learned"})
        return out

    def dated(self, p: dict[str, Any], today: date) -> list[dict[str, Any]]:
        """Every date with when it next comes round (on/days are null for a one-off that's passed)."""
        out = []
        for d in self.dates(p):
            nxt = next_occurrence(d["date"], today, d["label"])
            out.append({**d, "on": nxt.isoformat() if nxt else None, "days": (nxt - today).days if nxt else None})
        return sorted(out, key=lambda d: (d["days"] is None, d["days"] or 0))

    def upcoming_dates(self, p: dict[str, Any], today: date, within: int) -> list[dict[str, Any]]:
        out = []
        for d in self.dates(p):
            nxt = next_occurrence(d["date"], today, d["label"])
            if nxt and (nxt - today).days <= within:
                out.append({**d, "on": nxt.isoformat(), "days": (nxt - today).days})
        return sorted(out, key=lambda d: d["days"])

    # ---- the list --------------------------------------------------------------------------------
    def relationship(self, label: str) -> str | None:
        prof = self.profiles.get(label) if self.profiles else None
        return (prof or {}).get("relationship")

    def annotate(self, roster: list[dict[str, Any]], now: datetime) -> list[dict[str, Any]]:
        today = now.date()
        cad = self.cadence()
        out = []
        for p in roster:
            rel = self.relationship(p["label"])
            last = self.last_talked(p) or p.get("last")
            nd = self.upcoming_dates(p, today, 366)
            out.append({**p, "relationship": rel, "group_key": group_for(p, rel), "last_talked": last,
                        "cadence_days": cad.get(p["label"].strip().lower()),
                        "next_date": nd[0] if nd else None})
        return out

    def attention(self, people: list[dict[str, Any]], now: datetime) -> list[dict[str, Any]]:
        """Reply owed → overdue waiting-ons → dates in the next 14 days → people you meant to keep in touch with."""
        today = now.date()
        out: list[dict[str, Any]] = []
        for p in people:
            r = self.owes_reply(p, now)
            if r:
                out.append({"kind": "reply", "key": p["key"], "label": p["label"], "photo": p.get("photo"),
                            "title": f"{p['label']} asked you something", "subtitle": f"“{r['text']}”",
                            "action": "Reply", "event_id": r["event_id"], "at": r["at"], "rank": 0})
        for it in self.db.all("""SELECT item_id, title, person, state FROM items WHERE category='waiting'
                                 AND status IN ('planned','active') AND person IS NOT NULL"""):
            st = self.items._decode(it)["state"] if self.items else {}
            due = st.get("due")
            if due and due < today.isoformat():
                p = next((x for x in people if x["label"] == it["person"]), None)
                if p:
                    late = (today - date.fromisoformat(due)).days
                    out.append({"kind": "waiting", "key": p["key"], "label": p["label"], "photo": p.get("photo"),
                                "title": f"{p['label']} owes you: {it['title'].split(' · ')[0]}",
                                "subtitle": f"{late} day{'s' if late != 1 else ''} late", "action": "Nudge",
                                "item_id": it["item_id"], "rank": 1})
        for p in people:
            for d in self.upcoming_dates(p, today, 14):
                when = "today" if d["days"] == 0 else "tomorrow" if d["days"] == 1 else f"in {d['days']} days"
                gifts = self.db.one("""SELECT COUNT(*) n FROM items WHERE person=? AND collection='gift_ideas'
                                       AND status IN ('planned','active')""", (p["label"],))["n"]
                out.append({"kind": "date", "key": p["key"], "label": p["label"], "photo": p.get("photo"),
                            "title": f"{p['label']}’s {d['label'].lower()} {when}",
                            "subtitle": datetime.fromisoformat(d["on"]).strftime("%b %-d")
                                        + (f" · {gifts} gift idea{'s' if gifts != 1 else ''} saved" if gifts else ""),
                            "action": "Gifts", "on": d["on"], "rank": 2})
        for p in people:
            days = p.get("cadence_days")
            if not days:
                continue
            last = p.get("last_talked")
            gap = (now - datetime.fromisoformat(last)).days if last else None
            if gap is None or gap >= days:
                out.append({"kind": "checkin", "key": p["key"], "label": p["label"], "photo": p.get("photo"),
                            "title": f"Call {p['label']}?",
                            "subtitle": (f"{gap} days · you said every {days}" if gap is not None
                                         else f"You said every {days} days"),
                            "action": "Call", "rank": 3})
        hidden = self.nudges(today)
        for a in out:
            a["id"] = self.nudge_id(a)
        out = [a for a in out if a["id"] not in hidden]
        out.sort(key=lambda a: (a["rank"], a.get("on") or "", a["label"]))
        return out

    @staticmethod
    def nudge_id(a: dict[str, Any]) -> str:
        """Stable per nudge: a new question, a new year's birthday or a new late item is a new nudge."""
        who = a["label"].strip().lower()
        if a["kind"] == "reply":
            return f"reply:{a['event_id']}"
        if a["kind"] == "waiting":
            return f"waiting:{a['item_id']}"
        if a["kind"] == "date":
            return f"date:{who}:{a['on']}"
        return f"checkin:{who}"

    # ---- one person ------------------------------------------------------------------------------
    def timeline(self, p: dict[str, Any], limit: int = 40) -> list[dict[str, Any]]:
        """Messages both ways, things made from or for them, things done — newest first."""
        out: list[dict[str, Any]] = []
        q = self._thread(p)
        if q:
            for m in self.db.all(f"""SELECT event_id, text, is_from_me, received_at FROM events WHERE {q[0]}
                                     ORDER BY received_at DESC LIMIT ?""", (*q[1], limit)):
                out.append({"kind": "sent" if m["is_from_me"] else "message", "title": m["text"][:240],
                            "at": m["received_at"], "event_id": m["event_id"], "item_id": None})
        for it in self.db.all("""SELECT item_id, title, kind, status, created_at, completed_at, origin_event_id
                                 FROM items WHERE person=? AND status IN ('planned','active','completed')
                                 ORDER BY created_at DESC LIMIT ?""", (p["label"], limit)):
            out.append({"kind": "event" if it["kind"] == "event" else "added", "title": it["title"].split(" · ")[0],
                        "at": it["created_at"], "event_id": it["origin_event_id"], "item_id": it["item_id"]})
            if it["status"] == "completed" and it["completed_at"]:
                out.append({"kind": "done", "title": it["title"].split(" · ")[0], "at": it["completed_at"],
                            "event_id": None, "item_id": it["item_id"]})
        out.sort(key=lambda x: _ts(x["at"]), reverse=True)
        return out[:limit]

    def coming_up(self, p: dict[str, Any], now: datetime) -> list[dict[str, Any]]:
        """Dates in the next 30 days and events with them that haven't happened yet."""
        today = now.date()
        out = [{"kind": "date", "title": f"{d['label']} · {datetime.fromisoformat(d['on']).strftime('%b %-d')}",
                "on": d["on"], "days": d["days"], "detail": "from Contacts" if d["source"] == "contacts" else "from your texts"}
               for d in self.upcoming_dates(p, today, 30)]
        for it in self.db.all("""SELECT item_id, title, state FROM items WHERE person=? AND kind='event'
                                 AND status IN ('planned','active')""", (p["label"],)):
            st = self.items._decode(it)["state"] if self.items else {}
            s = st.get("start")
            if s:
                start = datetime.fromisoformat(s)
                if start.tzinfo is None:
                    start = start.replace(tzinfo=now.tzinfo)
                if now <= start <= now + timedelta(days=30):
                    out.append({"kind": "event", "title": it["title"].split(" · ")[0], "on": start.isoformat(),
                                "days": (start.date() - today).days,
                                "detail": start.astimezone(now.tzinfo).strftime(
                                    "%-I:%M %p" if (start.date() - today).days <= 1 else "%a %-I:%M %p"),
                                "item_id": it["item_id"]})
        return sorted(out, key=lambda x: x["on"])

    def gifts_given(self, label: str) -> list[dict[str, Any]]:
        return self.db.all("""SELECT item_id, title, completed_at FROM items WHERE person=? AND collection='gift_ideas'
                              AND status='completed' ORDER BY completed_at DESC LIMIT 20""", (label,))


def _ts(s: str | None) -> float:
    if not s:
        return 0.0
    try:
        d = datetime.fromisoformat(s)
        if d.tzinfo is None:
            d = d.replace(tzinfo=timezone.utc)
        return d.timestamp()
    except ValueError:
        return 0.0
