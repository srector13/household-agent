"""People v2: who needs attention, groups, last talked, dates, keep-in-touch, and one timeline per person.

Everything here is derived from what the brain already has — your messages (both directions), the items
tied to someone, their learned profile and Contacts dates (birthdays / anniversaries from the Mac) — plus
two small things you set: a keep-in-touch rhythm per person and dates you add yourself.
"""
from __future__ import annotations

import json
import re
from datetime import date, datetime, timedelta, timezone
from functools import lru_cache
from typing import Any

from .calls import TALKED
from .gate import normalize_handle

# Matched as whole words ("Jason" is not a "son"); a trailing * is a stem ("plumb*" → plumber, plumbing).
FAMILY = ("wife", "husband", "spouse", "partner", "fiance", "fiancé", "fiancee", "fiancée", "girlfriend",
          "boyfriend", "son", "daughter", "kid", "child", "children", "mom", "mum", "mother", "dad", "father",
          "parent", "brother", "sister", "sibling", "grandma", "grandmother", "grandpa", "grandfather",
          "grandparent", "grandson", "granddaughter", "grandkid", "grandchild", "aunt", "uncle", "cousin", "niece",
          "nephew", "in-law", "in law", "stepmom", "stepdad", "stepson", "stepdaughter", "stepbrother",
          "stepsister", "family", "baby", "twin")
SCHOOL = ("teacher", "coach", "tutor", "principal", "school", "preschool", "daycare", "class", "classmate", "pta",
          "counselor", "instructor")
PROVIDERS = ("plumb*", "doctor", "dr.", "dr", "dentist", "dental", "office", "clinic", "contractor", "mechanic",
             "vet", "veterinar*", "salon", "cleaner", "cleaning", "electric*", "landscap*", "insurance", "bank",
             "pharmac*", "repair*", "service", "realtor", "agent", "lawyer", "accountant", "babysitter", "sitter",
             "nanny", "pediatric*", "orthodont*", "hvac")
FRIENDS = ("friend", "neighbor", "neighbour", "roommate", "bestie", "buddy")
GROUPS = [("family", "Family"), ("friends", "Friends"), ("school", "School & kids"), ("providers", "Providers"),
          ("groups", "Group chats"), ("other", "Others")]
# One word for a person's row when no relationship is known ("Provider"); nothing for "other".
SECTION_WORD = {"family": "Family", "friends": "Friend", "school": "School", "providers": "Provider",
                "groups": "Group chat"}
QUESTION = re.compile(r"\?\s*(?:[\U0001F300-\U0001FAFF☀-➿]\s*)*$|\?\s")
DATE_RE = re.compile(r"^\s*([^:]+?)\s*:\s*((?:\d{4}-)?\d{2}-\d{2})\s*$")
QUESTION_MAX = 80      # a question longer than this is not shown short at all
PREVIEW = 120          # about how much of a long text History shows (whole sentences)
MAX_PINS = 8
SPARE = 50             # rows read past a history page, so a page can run on to keep a text with what it made


@lru_cache(maxsize=None)
def _word(w: str) -> re.Pattern:
    core = re.escape(w.rstrip("*"))
    tail = r"\w*" if w.endswith("*") else r"(?:s|['’]s)?"
    return re.compile(rf"(?<!\w){core}{tail}(?!\w)")


def _has(text: str, words: tuple[str, ...]) -> bool:
    t = (text or "").lower()
    return any(_word(w).search(t) for w in words)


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


def capital_first(s: str) -> str:
    """"wife" → "Wife"; a first word with a capital anywhere ("iPad case") stays as typed."""
    first = s.split(" ", 1)[0] if s else ""
    return s[:1].upper() + s[1:] if first and first == first.lower() else s


def short_relationship(rel: str | None) -> str | None:
    """"brother-in-law (Sarah's brother)" → "Brother-in-law"; None when even that is long for a caption."""
    head = (rel or "").split(" (")[0].strip()
    return capital_first(head) if head and len(head) <= 16 else None


_ABBR = {"dr", "mr", "mrs", "ms", "st", "vs", "jr", "sr", "prof", "mt", "no", "etc", "e.g", "i.e", "a.m", "p.m"}
_SENT_END = re.compile(r"[.!?…]+[\"”’')\]]*(?=\s|$)")


def sentences(text: str) -> list[str]:
    """Whole sentences, in order. "Dr. Lee" and "3:30 p.m." do not end one."""
    out: list[str] = []
    for line in (text or "").splitlines():
        start = 0
        for m in _SENT_END.finditer(line):
            before = line[start:m.start()].split()
            word = before[-1].lower().lstrip("(\"“‘'") if before else ""
            if m.group().startswith(".") and not m.group().startswith("..") and (
                    word in _ABBR or (len(word) == 1 and word.isalpha() and word != "i")):
                continue
            out.append(line[start:m.end()].strip())
            start = m.end()
        if line[start:].strip():
            out.append(line[start:].strip())
    return [s for s in out if s]


def question_short(text: str | None) -> str | None:
    """The actual ask: the last sentence that ends in "?", whole. None when there is none or it is long."""
    for s in reversed(sentences(text or "")):
        if re.search(r"\?[\"”’')\]]*$", s) and any(c.isalnum() for c in s):
            return s if len(s) <= QUESTION_MAX else None
    return None


def opening(text: str | None, budget: int = PREVIEW) -> str:
    """The opening sentences of a text, whole, up to about `budget` characters; one long sentence is kept whole."""
    flat = " ".join((text or "").split())
    if len(flat) <= budget:
        return flat
    out = ""
    for s in sentences(flat):
        if out and len(out) + 1 + len(s) > budget:
            break
        out = f"{out} {s}".strip()
    return out or flat


def can_message(p: dict[str, Any]) -> bool:
    return bool(p.get("handle")) and not p.get("group")


def can_call(handle: str | None) -> bool:
    return bool(handle) and "@" not in handle and any(c.isdigit() for c in handle)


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
    PINS = "people_pins"         # labels (lowercased) in the order you pinned them; absent until first seeded
    TALKED = TALKED              # number → the last call you answered or made (written by calls.py)
    FOREVER = "9999-12-31"
    shorts = None                # set by the API: short titles for Needs Attention rows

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
        """Your newest text either way, or a call you answered or made. A missed call is not talking."""
        q = self._thread(p)
        if not q:
            return None
        row = self.db.one(f"SELECT MAX(received_at) t FROM events WHERE {q[0]} AND source != 'call'", q[1])
        best = row["t"] if row else None
        if p.get("handle"):
            talked = self.db.kv_get(self.TALKED, {}) or {}
            for v in self._variants(p["handle"]):
                if talked.get(v) and _ts(talked[v]) > _ts(best):
                    best = talked[v]
        return best

    def owes_reply(self, p: dict[str, Any], now: datetime) -> dict[str, Any] | None:
        """They asked something (ends in "?") and the newest message in your 1:1 thread is still theirs."""
        if p.get("group") or not p.get("handle"):
            return None
        q = self._thread(p)
        row = self.db.one(f"""SELECT event_id, text, is_from_me, received_at FROM events WHERE {q[0]}
                              AND source != 'call' ORDER BY received_at DESC LIMIT 1""", q[1])
        if not row or row["is_from_me"] or not QUESTION.search((row["text"] or "").strip() + " "):
            return None
        at = datetime.fromisoformat(row["received_at"])
        age = now - at
        if age < timedelta(hours=1) or age > timedelta(days=7):
            return None
        return {"event_id": row["event_id"], "text": row["text"][:240], "at": row["received_at"],
                "question_short": question_short(row["text"])}

    def callbacks(self) -> list[dict[str, Any]]:
        """Open "Call back …" reminders (made from missed calls), with the number the call came from."""
        rows = self.db.all("""SELECT i.item_id, i.title, i.person, i.created_at, i.origin_event_id,
                                     e.sender_handle, e.received_at
                              FROM items i LEFT JOIN events e ON e.event_id = i.origin_event_id
                              WHERE i.kind='reminder' AND i.status IN ('planned','active')
                              AND i.origin_event_id LIKE 'call:%' AND i.person IS NOT NULL
                              ORDER BY i.created_at DESC""")
        return [{"item_id": r["item_id"], "title": r["title"].split(" · ")[0], "person": r["person"],
                 "event_id": r["origin_event_id"], "at": r["received_at"] or r["created_at"],
                 "handle": r["sender_handle"], "can_call": can_call(r["sender_handle"])} for r in rows]

    # ---- pinned to the top -----------------------------------------------------------------------
    def pins(self) -> list[str] | None:
        """Lowercased labels in the order pinned; None until the first seeding."""
        got = self.db.kv_get(self.PINS)
        return list(got) if isinstance(got, list) else None

    def set_pin(self, label: str, pinned: bool, known: set[str] | None = None) -> list[str]:
        """Pin (at the end) or unpin. `known` = everyone's lowercased label: people who are gone stop
        counting towards the eight."""
        low = label.strip().lower()
        pins = [x for x in (self.pins() or []) if known is None or x in known]
        if not pinned:
            pins = [x for x in pins if x != low]
        elif low not in pins:   # pinning someone already pinned keeps their place
            if len(pins) >= MAX_PINS:
                raise ValueError(f"{MAX_PINS} pinned at most")
            pins.append(low)
        self.db.kv_set(self.PINS, pins)
        return pins

    def rename_pin(self, old: str, new: str) -> None:
        """A renamed person keeps their place; merged into someone already pinned, that one's place stands."""
        pins = self.pins()
        o, n = old.strip().lower(), new.strip().lower()
        if pins is None or o == n or o not in pins:
            return
        self.db.kv_set(self.PINS, [x for x in pins if x != o] if n in pins else [n if x == o else x for x in pins])

    def _seed_pins(self, people: list[dict[str, Any]]) -> list[str] | None:
        """The first pins: the family you text (four at most), topped up to three with whoever you text
        most. Never someone who is only mentioned. Waits until there is someone you text."""
        texted = [p for p in people if not p.get("mentioned") and (p.get("handle") or p.get("group"))]
        if not texted:
            return None
        picks = [p for p in texted if p.get("group_key") == "family"][:4]

        def count(p: dict[str, Any]) -> int:
            q = self._thread(p)
            return self.db.one(f"SELECT COUNT(*) n FROM events WHERE {q[0]} AND source != 'call'", q[1])["n"] if q else 0
        for p in sorted((p for p in texted if p not in picks), key=count, reverse=True):
            if len(picks) >= 3:
                break
            picks.append(p)
        pins = [p["label"].strip().lower() for p in picks]
        self.db.kv_set(self.PINS, pins)
        return pins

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

    def annotate(self, roster: list[dict[str, Any]], now: datetime, *, seed: bool = False) -> list[dict[str, Any]]:
        """`seed` (the whole roster only): choose the first pins if none were ever chosen."""
        today = now.date()
        cad = self.cadence()
        calls: dict[str, int] = {}
        for c in self.callbacks():
            calls[c["person"]] = calls.get(c["person"], 0) + 1
        out = []
        for p in roster:
            rel = self.relationship(p["label"])
            last = self.last_talked(p) or p.get("last")
            nd = self.upcoming_dates(p, today, 366)
            owes = self.owes_reply(p, now)
            group = group_for(p, rel)
            out.append({**p, "relationship": rel, "group_key": group, "last_talked": last,
                        "cadence_days": cad.get(p["label"].strip().lower()),
                        "next_date": nd[0] if nd else None, "owes_reply": owes,
                        "relationship_short": short_relationship(rel), "section_label": SECTION_WORD.get(group),
                        "can_message": can_message(p), "can_call": can_message(p) and can_call(p.get("handle")),
                        # open between you two: what you promised, what you wait on, a call to return, a question
                        "between_you": (p.get("promises", 0) + p.get("waiting", 0) + calls.get(p["label"], 0)
                                        + (1 if owes else 0))})
        pins = self.pins()
        if pins is None and seed:
            pins = self._seed_pins(out)
        order = {low: i for i, low in enumerate(pins or [])}
        for p in out:
            p["pin_order"] = order.get(p["label"].strip().lower())
            p["pinned"] = p["pin_order"] is not None
        # people you text, most recent first; then the rest, those with something open first, then A to Z
        out.sort(key=lambda p: ((1, 0 if p["between_you"] else 1, 0.0, p["label"].lower()) if p.get("mentioned")
                                else (0, 0, -_ts(p["last_talked"]), p["label"].lower())))
        return out

    def attention(self, people: list[dict[str, Any]], now: datetime) -> list[dict[str, Any]]:
        """What you owe somebody, most pressing first: a date within two days, a call to return, a question,
        a late promise, a late waiting-on, dates in the next two weeks, people you meant to keep in touch with.

        `title` / `subtitle` / `action` are whole sentences for older apps; newer ones compose their own
        from the structured fields beside them."""
        today = now.date()
        out: list[dict[str, Any]] = []
        by_label = {p["label"]: p for p in people}

        def row(p: dict[str, Any], kind: str, rank: int, order: float | str, **more: Any) -> dict[str, Any]:
            return {"kind": kind, "key": p["key"], "label": p["label"], "photo": p.get("photo"),
                    "handle": p.get("handle") if can_message(p) else None, "can_message": can_message(p),
                    "can_call": can_message(p) and can_call(p.get("handle")), "rank": rank, "_order": order, **more}

        for p in people:
            r = p["owes_reply"] if "owes_reply" in p else self.owes_reply(p, now)
            if r:
                out.append(row(p, "reply", 2, -_ts(r["at"]), title=f"{p['label']} asked you something",
                               subtitle=f"“{r['text']}”", action="Reply", event_id=r["event_id"], at=r["at"],
                               question_short=r.get("question_short")))
        for c in self.callbacks():
            p = by_label.get(c["person"])
            if p:
                a = row(p, "callback", 1, -_ts(c["at"]), title=c["title"], subtitle="Missed call", action="Call",
                        item_id=c["item_id"], event_id=c["event_id"], at=c["at"], item_title=c["title"])
                a["handle"] = c["handle"] or p.get("handle")   # the number the call came from
                a["can_call"] = can_call(a["handle"])
                out.append(a)
        for it in self.db.all("""SELECT item_id, title, person, state, category FROM items
                                 WHERE category IN ('promise','waiting') AND status IN ('planned','active')
                                 AND person IS NOT NULL"""):
            st = self.items._decode(it)["state"] if self.items else {}
            due = st.get("due")
            p = by_label.get(it["person"])
            if not p or not due or due >= today.isoformat():   # due today is not late yet
                continue
            late = (today - date.fromisoformat(due)).days
            title = it["title"].split(" · ")[0]
            days = f"{late} day{'s' if late != 1 else ''} late"
            more = {"item_id": it["item_id"], "item_title": title, "late_days": late, "due": due,
                    "item_short_title": self.shorts.for_item(title, st) if self.shorts else st.get("short_title")}
            if it["category"] == "promise":
                out.append(row(p, "promise", 3, -late, title=title, subtitle=f"{days} · You promised",
                               action="Done", **more))
            else:
                out.append(row(p, "waiting", 4, -late, title=f"{p['label']} owes you: {title}", subtitle=days,
                               action="Nudge", **more))
        for p in people:
            for d in self.upcoming_dates(p, today, 14):
                when = "today" if d["days"] == 0 else "tomorrow" if d["days"] == 1 else f"in {d['days']} days"
                gifts = self.db.one("""SELECT COUNT(*) n FROM items WHERE person=? AND collection='gift_ideas'
                                       AND status IN ('planned','active')""", (p["label"],))["n"]
                out.append(row(p, "date", 0 if d["days"] <= 2 else 5, d["on"],
                               title=f"{p['label']}’s {d['label'].lower()} {when}",
                               subtitle=datetime.fromisoformat(d["on"]).strftime("%b %-d")
                               + (f" · {gifts} gift idea{'s' if gifts != 1 else ''} saved" if gifts else ""),
                               action="Gifts", on=d["on"], days=d["days"], date_label=d["label"], gift_count=gifts))
        for p in people:
            days = p.get("cadence_days")
            if not days:
                continue
            last = p.get("last_talked")
            gap = (now - datetime.fromisoformat(last)).days if last else None
            if gap is None or gap >= days:
                out.append(row(p, "checkin", 6, -(gap if gap is not None else 10 ** 6), title=f"Call {p['label']}?",
                               subtitle=(f"{gap} days · you said every {days}" if gap is not None
                                         else f"You said every {days} days"),
                               action="Call", at=last, gap_days=gap, cadence_days=days))
        hidden = self.nudges(today)
        for a in out:
            a["id"] = self.nudge_id(a)
        out = [a for a in out if a["id"] not in hidden]
        out.sort(key=lambda a: (a["rank"], a["_order"], a["label"]))   # one kind of order per rank
        for a in out:
            del a["_order"]
        return out

    @staticmethod
    def nudge_id(a: dict[str, Any]) -> str:
        """Stable per nudge: a new question, a new year's birthday or a new late item is a new nudge."""
        who = a["label"].strip().lower()
        if a["kind"] == "reply":
            return f"reply:{a['event_id']}"
        if a["kind"] in ("waiting", "promise", "callback"):
            return f"{a['kind']}:{a['item_id']}"
        if a["kind"] == "date":
            return f"date:{who}:{a['on']}"
        return f"checkin:{who}"

    # ---- one person ------------------------------------------------------------------------------
    def timeline(self, p: dict[str, Any], limit: int = 40, before: str | None = None) -> list[dict[str, Any]]:
        return self.timeline_page(p, limit, before)[0]

    def timeline_page(self, p: dict[str, Any], limit: int = 40,
                      before: str | None = None) -> tuple[list[dict[str, Any]], bool]:
        """Messages both ways, things made from or for them, things done — newest first, and whether there
        is more. `before` (a moment's `at`) asks for the ones older than it."""
        cut = _ts(before) if before else None
        out: list[dict[str, Any]] = []
        q = self._thread(p)
        if q:
            where, args, cap = q[0], q[1], limit + SPARE
            if cut is not None:
                # texts keep their sender's offset, so the day is only a rough filter; the exact one is below
                day = (datetime.fromtimestamp(cut, timezone.utc) + timedelta(days=1)).date().isoformat()
                where, args, cap = f"{where} AND substr(received_at, 1, 10) <= ?", (*args, day), limit + 500
            for m in self.db.all(f"""SELECT event_id, text, is_from_me, received_at, status FROM events WHERE {where}
                                     ORDER BY received_at DESC LIMIT ?""", (*args, cap)):
                out.append({"kind": "sent" if m["is_from_me"] else "message", "title": m["text"][:240],
                            "at": m["received_at"], "event_id": m["event_id"], "item_id": None,
                            "preview": opening(m["text"]), "status": m["status"]})
        older, args = "", (p["label"], limit + SPARE)
        if cut is not None:   # a second's slack here too
            older = "AND i.created_at < ?"
            args = (p["label"], datetime.fromtimestamp(cut + 1, timezone.utc).isoformat(), limit + SPARE)
        for it in self.db.all(f"""SELECT i.item_id, i.title, i.kind, i.status, i.created_at, i.completed_at,
                                         i.origin_event_id, i.state, e.sender_label, e.is_from_me, e.source
                                  FROM items i LEFT JOIN events e ON e.event_id = i.origin_event_id
                                  WHERE i.person=? AND i.status IN ('planned','active','completed') {older}
                                  ORDER BY i.created_at DESC, i.rowid DESC LIMIT ?""", args):
            title = it["title"].split(" · ")[0]
            made = {"kind": "event" if it["kind"] == "event" else "added", "title": title,
                    "at": it["created_at"], "event_id": it["origin_event_id"], "item_id": it["item_id"],
                    # who sent the text it came from; nothing for what you added yourself
                    "from": None if it["is_from_me"] or it["source"] in (None, "manual") else it["sender_label"],
                    "source": it["source"]}
            if it["kind"] == "event":
                st = json.loads(it["state"] or "{}")
                made["start"], made["all_day"] = st.get("start"), bool(st.get("all_day"))
            out.append(made)
            if it["status"] == "completed" and it["completed_at"]:
                out.append({"kind": "done", "title": title, "at": it["completed_at"],
                            "event_id": None, "item_id": it["item_id"]})
        if cut is not None:
            out = [x for x in out if _ts(x["at"]) < cut]
        out.sort(key=lambda x: _ts(x["at"]), reverse=True)
        end = min(limit, len(out))
        seen = {x["event_id"] for x in out[:end] if x["event_id"]}
        # a page never ends between a text and what it made, or between two moments of the same instant
        # (the next page asks for what is older than its last one)
        while 0 < end < len(out) and ((out[end]["event_id"] and out[end]["event_id"] in seen)
                                      or _ts(out[end]["at"]) == _ts(out[end - 1]["at"])):
            if out[end]["event_id"]:
                seen.add(out[end]["event_id"])
            end += 1
        return out[:end], end < len(out)

    def coming_up(self, p: dict[str, Any], now: datetime) -> list[dict[str, Any]]:
        """Dates in the next 30 days, and every event with them that hasn't happened yet."""
        today = now.date()
        out = [{"kind": "date", "title": f"{d['label']} · {datetime.fromisoformat(d['on']).strftime('%b %-d')}",
                "on": d["on"], "days": d["days"], "detail": "from Contacts" if d["source"] == "contacts" else "from your texts",
                "date_label": d["label"]}
               for d in self.upcoming_dates(p, today, 30)]
        for it in self.db.all("""SELECT item_id, title, state FROM items WHERE person=? AND kind='event'
                                 AND status IN ('planned','active')""", (p["label"],)):
            st = self.items._decode(it)["state"] if self.items else {}
            s = st.get("start")
            if s:
                start = datetime.fromisoformat(s)
                if start.tzinfo is None:
                    start = start.replace(tzinfo=now.tzinfo)
                local = start.astimezone(now.tzinfo)
                days = (local.date() - today).days
                all_day = bool(st.get("all_day"))
                if start >= now or (all_day and days >= 0):   # an all-day event counts until its day is over
                    out.append({"kind": "event", "title": it["title"].split(" · ")[0], "on": start.isoformat(),
                                "days": days, "all_day": all_day,
                                "detail": "All day" if all_day else local.strftime(
                                    "%-I:%M %p" if days <= 1 else "%a %-I:%M %p" if days < 7 else "%b %-d, %-I:%M %p"),
                                "item_id": it["item_id"],
                                "color": (self.external.color_of("event", st.get("calendar") or st.get("list"))
                                          if self.external is not None else None)})

        def when(x: dict[str, Any]) -> float:
            d = datetime.fromisoformat(x["on"])
            return (d if d.tzinfo else d.replace(tzinfo=now.tzinfo)).timestamp()
        return sorted(out, key=when)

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
