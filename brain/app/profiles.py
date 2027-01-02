"""People profiles: who someone is to you, what others call them, what they like as gifts, facts.

Built every night on your own model from the old profile plus what happened (their messages, items tied to
them, your corrections). Used three ways: a "People:" block in the extraction prompt, deterministic aliases
("Alex's brother" → Nick) applied to every new item, and Ask. Fields you edit are pinned: the night job
keeps them as they are.
"""
from __future__ import annotations

import json
import logging
import re
from datetime import datetime, timezone
from typing import Any

from .models import DB, utcnow

log = logging.getLogger("brain.profiles")

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS person_profiles (
    label TEXT PRIMARY KEY,      -- the person's label, lowercased
    data TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
"""
FIELDS = ("relationship", "also_called", "gift_likes", "facts", "summary", "dates")
LISTS = ("also_called", "gift_likes", "facts", "dates")
CAP = 12
NIGHTLY_MAX = 15
# How many new likes, facts, names or dates one night may suggest about one person.
NEW_PER_FIELD = 3

PROFILE_SCHEMA = {
    "type": "object", "additionalProperties": False,
    "required": ["relationship", "also_called", "gift_likes", "facts", "summary", "dates"],
    "properties": {
        "relationship": {"type": ["string", "null"]},
        "also_called": {"type": "array", "items": {"type": "string"}, "maxItems": CAP},
        "gift_likes": {"type": "array", "items": {"type": "string"}, "maxItems": CAP},
        "facts": {"type": "array", "items": {"type": "string"}, "maxItems": CAP},
        "summary": {"type": ["string", "null"]},
        "dates": {"type": "array", "items": {"type": "string"}, "maxItems": CAP},
    },
}

PROMPT = (
    "You keep a short profile of one person in the user's life, for an assistant that turns their messages into "
    "reminders, events and gift ideas. Update the profile using ONLY the evidence below plus the old profile. "
    "Fields:\n"
    "- relationship: who this person is to the user, in a few words (\"wife\", \"brother-in-law (Sarah's brother)\", "
    "\"Emma's soccer coach\"); null if unknown.\n"
    "- also_called: other names messages use for this person (\"Alex's brother\", \"my brother\"); add \"(by X)\" when "
    "only X calls them that (\"my brother (by Sarah)\"). Include names the user re-tied to this person.\n"
    "- gift_likes: kinds of things they like as gifts (\"insulated water bottles\", \"pottery\").\n"
    "- facts: short durable facts worth remembering (sizes, allergies, birthdays, favorites).\n"
    "- summary: one sentence about them, or null.\n"
    "- dates: important dates for this person that messages mention, as \"label: MM-DD\" for yearly ones "
    "(\"anniversary: 12-14\", \"birthday: 03-03\") or \"label: YYYY-MM-DD\" for one-off ones "
    "(\"surgery: 2026-12-03\"). Only dates actually stated.\n"
    "Keep what the old profile says, word for word, unless the evidence contradicts it: do not reword an entry "
    "or the summary just to say the same thing differently. Never guess; leave things out when unsure. "
    "Only lasting things about the person belong here. Leave out: plans, errands and one-off events (\"is coming "
    "over Saturday\", \"asked about lunch\"), what they did or said today, moods, anything about the user rather "
    "than this person, the relationship said again as a fact, and anything you would have to infer. A gift like "
    "needs them (or someone who knows them) to have said they like or want it. If the evidence lists things the "
    "user rejected, never include those or the same thing in other words. "
    "Lists hold at most 12 short entries. Reply with the whole profile as JSON."
)


def _empty() -> dict[str, Any]:
    return {"relationship": None, "also_called": [], "gift_likes": [], "facts": [], "summary": None, "dates": [],
            "pinned": {}}


def _dedupe(xs: list[str], cap: int = CAP) -> list[str]:
    out, seen = [], set()
    for x in xs or []:
        x = " ".join(str(x).split()).strip(" .")
        if x and x.lower() not in seen:
            seen.add(x.lower())
            out.append(x)
    return out[:cap]


def same_fact(a: str, b: str) -> bool:
    """"Ring size 6." and "ring size 6" are one fact."""
    def norm(x: str) -> str:
        return re.sub(r"[^\w]+", " ", x.lower()).strip()
    return bool(norm(a)) and norm(a) == norm(b)


_FILLER = {"a", "an", "the", "is", "are", "was", "to", "of", "for", "and", "or", "in", "on", "at", "with", "that", "this",
           "it", "its", "as", "by", "be", "from", "she", "he", "they", "her", "his", "their", "your", "you", "my", "me",
           "user", "users", "really", "very", "also", "usually", "often", "always", "about", "some", "any", "has", "have"}


def _tokens(text: str) -> set[str]:
    out = set()
    plain = re.sub(r"n[’']t\b", " not", (text or "").lower())   # "don't" and "do not" are the same words
    for w in re.sub(r"[^\w]+", " ", plain).split():
        if w in _FILLER:
            continue
        for end in ("ing", "ies", "es", "ed", "s"):   # "likes" / "liked" / "liking" are one word here
            if len(w) > len(end) + 2 and w.endswith(end):
                w = w[: -len(end)]
                break
        out.add(w)
    return out


def alike(a: str, b: str) -> bool:
    """The same thing said another way: "Loves the outdoors and good coffee." and "She loves coffee and the
    outdoors". Used so something you kept or ignored isn't suggested again in different words."""
    if same_fact(a, b):
        return True
    x, y = _tokens(a), _tokens(b)
    if not x or not y:
        return False
    both = len(x & y)
    if both / len(x | y) >= 0.6:
        return True
    small = min(len(x), len(y))
    return small >= 3 and both / small >= 0.8   # one says all of the other, and a little more


def split_alias(alias: str) -> tuple[str, str | None]:
    """'my brother (by Sarah)' → ('my brother', 'Sarah')."""
    m = re.fullmatch(r"\s*(.+?)\s*\(by ([^)]+)\)\s*", alias or "")
    if m:
        return m.group(1).strip(), m.group(2).strip()
    return (alias or "").strip(), None


class Profiles:
    def __init__(self, cfg, db: DB, people, llm=None):
        self.cfg = cfg
        self.db = db
        self.people = people
        self.llm = llm
        with db.lock:
            db.conn.executescript(SCHEMA_SQL)

    # ---- storage -------------------------------------------------------------------------------
    def get(self, label: str | None) -> dict[str, Any] | None:
        if not label:
            return None
        row = self.db.one("SELECT data, updated_at FROM person_profiles WHERE label=?", (label.strip().lower(),))
        if not row:
            return None
        data = {**_empty(), **json.loads(row["data"])}
        data["updated_at"] = row["updated_at"]
        return data

    def put(self, label: str, data: dict[str, Any]) -> dict[str, Any]:
        clean = {k: data.get(k) for k in (*FIELDS, "pinned")}
        for k in LISTS:
            clean[k] = _dedupe(clean.get(k) or [])
        clean["pinned"] = {k: True for k, v in (data.get("pinned") or {}).items() if v and k in FIELDS}
        for k in ("relationship", "summary"):
            clean[k] = (" ".join(str(clean[k]).split()) or None) if clean.get(k) else None
        self.db.execute("""INSERT INTO person_profiles (label, data, updated_at) VALUES (?,?,?)
                           ON CONFLICT(label) DO UPDATE SET data=excluded.data, updated_at=excluded.updated_at""",
                        (label.strip().lower(), json.dumps(clean), utcnow()))
        return self.get(label) or clean

    def delete(self, label: str) -> dict[str, Any] | None:
        """Removes someone's profile; returns it (so removing a person can be undone)."""
        old = self.get(label)
        self.db.execute("DELETE FROM person_profiles WHERE label=?", (label.strip().lower(),))
        return old

    def all(self) -> dict[str, dict[str, Any]]:
        out = {}
        for r in self.db.all("SELECT label, data, updated_at FROM person_profiles"):
            out[r["label"]] = {**_empty(), **json.loads(r["data"]), "updated_at": r["updated_at"]}
        return out

    def is_empty(self, p: dict | None) -> bool:
        return not p or not any(p.get(k) for k in FIELDS)

    def notes(self, label: str) -> list[str]:
        """What you saved under Things to Remember for them; a learned fact that repeats one is not written."""
        return [r["title"].split(" · ")[0] for r in self.db.all(
            """SELECT title FROM items WHERE person=? AND collection='about_person'
               AND status IN ('planned','active')""", (label,))]

    # ---- your edits (pinned) -------------------------------------------------------------------
    def set_fields(self, label: str, fields: dict[str, Any]) -> dict[str, Any]:
        """Fields you send become pinned (the night job keeps them); null / [] clears and pins as empty."""
        p = self.get(label) or _empty()
        for k, v in fields.items():
            if k not in FIELDS:
                continue
            if k in LISTS:
                p[k] = _dedupe([str(x) for x in (v or [])])
            else:
                p[k] = (str(v).strip() or None) if v is not None else None
            p.setdefault("pinned", {})[k] = True
        return self.put(label, p)

    # ---- instant learning ----------------------------------------------------------------------
    def add_alias(self, label: str, alias: str) -> None:
        alias = " ".join((alias or "").split())
        if not alias or alias.lower() == label.strip().lower() or alias.lower() in ("me", "someone"):
            return
        p = self.get(label) or _empty()
        if alias.lower() in {split_alias(a)[0].lower() for a in p["also_called"]}:
            return
        p["also_called"] = _dedupe([*p["also_called"], alias])
        self.put(label, p)

    def learn_retie(self, old: str, new: str) -> None:
        """Re-tying the last item of a mentioned-only name to someone teaches an alias ("Alex's brother" → Nick).
        A name you still use elsewhere, or someone whose texts you watch, isn't an alias."""
        if not old or not new or old.strip().lower() == new.strip().lower() or new == "Me":
            return
        if self._watched(old) or self.db.one("SELECT 1 FROM items WHERE person=? LIMIT 1", (old,)):
            return
        self.add_alias(new, old)

    def move(self, old: str, new: str, *, alias: bool = True) -> None:
        """Rename/merge: the old profile folds into the new one; the old name becomes an alias."""
        src = self.get(old)
        if old.strip().lower() == new.strip().lower():
            return
        dst = self.get(new) or _empty()
        if src:
            for k in LISTS:
                if not dst["pinned"].get(k):
                    dst[k] = _dedupe([*dst[k], *src[k]])
            for k in ("relationship", "summary"):
                if not dst.get(k) and src.get(k):
                    dst[k] = src[k]
            self.db.execute("DELETE FROM person_profiles WHERE label=?", (old.strip().lower(),))
        if alias:
            dst["also_called"] = _dedupe([*dst["also_called"], old])
        self.put(new, dst)

    def _watched(self, label: str) -> bool:
        low = label.strip().lower()
        return any(e.label and e.label.strip().lower() == low for e in self.cfg.watch.imessage.allow)

    # ---- using them ----------------------------------------------------------------------------
    def aliases(self) -> list[tuple[str, str | None, str]]:
        """(alias lowercased, only when said by, canonical label)."""
        out = []
        labels = {p["label"].strip().lower(): p["label"] for p in self.people.roster()} if self.people else {}
        for low, p in self.all().items():
            canonical = labels.get(low) or low.title()
            for a in p["also_called"]:
                name, by = split_alias(a)
                if name:
                    out.append((name.lower(), by.lower() if by else None, canonical))
        return out

    def resolve(self, person: str | None, sender: str | None) -> str | None:
        """An alias becomes the person's real label; anything else comes back unchanged."""
        if not person:
            return person
        low = " ".join(person.split()).lower()
        snd = (sender or "").strip().lower()
        removed = self.people.removed_labels() if self.people and hasattr(self.people, "removed_labels") else set()
        for name, by, canonical in self.aliases():
            if name == low and (by is None or by == snd):
                return None if canonical.strip().lower() in removed else canonical
        # someone you removed: the brain stops tying new things to them
        return None if low in removed else person

    def apply_aliases(self, ex, sender: str | None):
        """Rewrite action.person values that are known aliases. Returns (extraction, [(from, to)])."""
        changed = []
        actions = []
        for a in ex.actions:
            if a.person:
                to = self.resolve(a.person, sender)
                if to != a.person:
                    changed.append((a.person, to))
                    a = a.model_copy(update={"person": to})
            actions.append(a)
        if not changed:
            return ex, []
        return ex.model_copy(update={"actions": actions}), changed

    def people_block(self) -> str:
        lines = []
        labels = {p["label"].strip().lower(): p["label"] for p in self.people.roster()} if self.people else {}
        for low, p in sorted(self.all().items()):
            if not (p.get("relationship") or p.get("also_called")):
                continue
            name = labels.get(low) or low.title()
            bits = [f"your {p['relationship']}" if p.get("relationship") else None]
            if p.get("also_called"):
                bits.append("also called " + ", ".join(f"“{a}”" for a in p["also_called"][:6]))
            lines.append(f"- {name} — " + "; ".join(b for b in bits if b))
        return "\n".join(lines[:40])

    def text(self, label: str) -> str | None:
        """The profile as a sentence or two, for Ask."""
        p = self.get(label)
        if self.is_empty(p):
            return None
        bits = []
        if p.get("relationship"):
            bits.append(f"{label} is your {p['relationship']}.")
        if p.get("summary"):
            bits.append(p["summary"])
        if p.get("also_called"):
            bits.append("Also called " + ", ".join(p["also_called"]) + ".")
        if p.get("gift_likes"):
            bits.append("Likes as gifts: " + ", ".join(p["gift_likes"]) + ".")
        if p.get("facts"):
            bits.append("Facts: " + "; ".join(p["facts"]) + ".")
        return " ".join(bits)

    # ---- the night job -------------------------------------------------------------------------
    def evidence(self, person: dict, since: str, signals: list[str]) -> str:
        label = person["label"]
        lines = []
        q = self.people._messages_sql(person) if self.people else None
        if q:
            for m in self.db.all(f"""SELECT text, is_from_me, received_at FROM events WHERE {q[0]}
                                     ORDER BY id DESC LIMIT 25""", q[1]):
                who = "Me" if m["is_from_me"] else label
                lines.append(f"Message ({who}): “{' '.join((m['text'] or '').split())[:240]}”")
        mentions = self.db.all("""SELECT text, sender_label FROM events WHERE text LIKE ? ORDER BY id DESC LIMIT 10""",
                               (f"%{label}%",))
        for m in mentions:
            lines.append(f"Mentioned by {m['sender_label'] or 'someone'}: “{' '.join((m['text'] or '').split())[:200]}”")
        for it in self.db.all("""SELECT title, collection, category, status FROM items WHERE person=?
                                 ORDER BY created_at DESC LIMIT 30""", (label,)):
            kind = {"gift_ideas": "Gift idea", "about_person": "Saved fact"}.get(it["collection"] or "", None) \
                or {"promise": "Promise", "waiting": "Waiting on"}.get(it["category"] or "", "Item")
            lines.append(f"{kind}: {it['title']}" + (" [deleted]" if it["status"] in ("cancelled", "deleted") else ""))
        for s in signals:
            if label.lower() in s.lower():
                lines.append(f"Your correction: {s}")
        return "\n".join(lines[:80])

    def due_people(self, since: str, skip_backfill: set[str] | None = None) -> list[dict]:
        """People with something new since the last run, then empty profiles with history (backfill)."""
        if not self.people:
            return []
        active, backfill = [], []
        for p in self.people.roster():
            if p.get("group") or p["label"] in ("Me", "someone"):
                continue
            new = _after(p.get("last"), since) or self.db.one(
                "SELECT 1 FROM items WHERE person=? AND (created_at > ? OR updated_at > ?) LIMIT 1",
                (p["label"], since, since))
            if new:
                active.append(p)
            elif p["label"].lower() not in (skip_backfill or set()) and self.is_empty(self.get(p["label"])) and self.db.one(
                    "SELECT 1 FROM items WHERE person=? LIMIT 1", (p["label"],)):
                backfill.append(p)
        return (active + backfill)[:NIGHTLY_MAX]

    def merge(self, label: str, old: dict | None, new: dict) -> tuple[dict, list[str]]:
        """Keep pinned fields; aliases only grow (the night job can't drop one you taught it)."""
        old = old or _empty()
        pinned = old.get("pinned") or {}
        out = {**old}
        changes: list[str] = []
        for k in ("relationship", "summary"):
            v = (new.get(k) or None)
            if pinned.get(k):
                continue
            if v and v != old.get(k):
                out[k] = v
                if k == "relationship":
                    changes.append(f"{label} is your {v}")
        for k in LISTS:
            if pinned.get(k):
                continue
            incoming = _dedupe([str(x) for x in (new.get(k) or [])])
            merged = _dedupe([*old.get(k, []), *incoming]) if k == "also_called" else _dedupe(incoming or old.get(k, []))
            added = [x for x in merged if x.lower() not in {y.lower() for y in old.get(k, [])}]
            out[k] = merged
            label_k = {"also_called": "also called", "gift_likes": "likes", "facts": "remember", "dates": "date"}[k]
            changes += [f"{label_k} “{x}”" for x in added[:3]]
        return out, changes

    def proposals(self, person: dict, old: dict | None, new: dict) -> list[dict[str, Any]]:
        """What the night thinks is new about someone, one fact per proposal (pinned fields are left alone).
        Something the profile already says in other words is not new."""
        label = person["label"]
        old = old or _empty()
        pinned = old.get("pinned") or {}
        who = {"key": person.get("key"), "label": label}
        out: list[dict[str, Any]] = []
        rel = " ".join(str(new.get("relationship") or "").split()) or None
        if rel and not pinned.get("relationship") and not alike(rel, old.get("relationship") or ""):
            out.append({"kind": "person", "person": who, "field": "relationship", "value": rel,
                        "text": f"{label} is your {rel}"})
        summ = " ".join(str(new.get("summary") or "").split()) or None
        if summ and not pinned.get("summary") and not alike(summ, old.get("summary") or ""):
            out.append({"kind": "person", "person": who, "field": "summary", "value": summ,
                        "text": f"About {label}: {summ}"})
        words = {"also_called": "{label} is also called “{x}”", "gift_likes": "{label} likes {x}",
                 "facts": "About {label}: {x}", "dates": "{label}: {x}"}
        notes = self.notes(label)
        for k in LISTS:
            if pinned.get(k):
                continue
            have = {split_alias(y)[0].lower() if k == "also_called" else y.lower() for y in old.get(k, [])}
            fresh = 0
            for x in _dedupe([str(v) for v in (new.get(k) or [])]):
                key = split_alias(x)[0].lower() if k == "also_called" else x.lower()
                if k == "facts" and any(alike(x, n) for n in notes):
                    continue
                # names and dates are compared as written; likes and facts by what they say
                if k in ("gift_likes", "facts") and any(alike(x, y) for y in old.get(k, [])):
                    continue
                if key and key not in have and key != label.lower() and fresh < NEW_PER_FIELD:
                    fresh += 1
                    out.append({"kind": "person", "person": who, "field": k, "value": x,
                                "text": words[k].format(label=label, x=x)})
        return out

    def accept(self, p: dict[str, Any]) -> dict[str, Any]:
        """You kept one learned fact: add it to the person's profile (not pinned; the night can refine it)."""
        label = (p.get("person") or {}).get("label") or ""
        if self.people:
            hit = next((r for r in self.people.roster() if r["key"] == (p.get("person") or {}).get("key")), None)
            label = hit["label"] if hit else label
        prof = self.get(label) or _empty()
        k, v = p.get("field"), p.get("value")
        if k == "facts" and any(same_fact(str(v), n) for n in self.notes(label)):
            return prof
        if k in LISTS:
            prof[k] = _dedupe([*prof.get(k, []), str(v)])
        elif k in ("relationship", "summary"):
            prof[k] = v
        return self.put(label, prof)

    async def update_person(self, person: dict, since: str, signals: list[str],
                            rejected: list[str] | None = None) -> list[dict[str, Any]]:
        """Asks the model for this person's profile and returns what's new as proposals (nothing is saved).
        `rejected` is what you ignored about them before: the model is told not to bring it back."""
        label = person["label"]
        old = self.get(label)
        ev = self.evidence(person, since, signals)
        if not ev and self.is_empty(old):
            return []
        current = {k: (old or _empty()).get(k) for k in FIELDS}
        no = ("\n\nRejected by the user (never include these, or the same thing in other words):\n"
              + "\n".join(f"- {r}" for r in rejected[:30])) if rejected else ""
        messages = [{"role": "system", "content": PROMPT},
                    {"role": "user", "content": f"Person: {label}\nOld profile: {json.dumps(current, ensure_ascii=False)}\n\n"
                                                f"Evidence:\n{ev or '(nothing new)'}{no}"}]
        raw = await self.llm.complete_json(messages, PROFILE_SCHEMA, "profile")
        new = json.loads(re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S))
        if not isinstance(new, dict):
            return []
        return self.proposals(person, old, new)


def iso(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).isoformat()


def _after(a: str | None, b: str) -> bool:
    try:
        return bool(a) and datetime.fromisoformat(a) > datetime.fromisoformat(b)
    except (TypeError, ValueError):
        return False
