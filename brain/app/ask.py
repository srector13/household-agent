"""Ask your brain: a plain question answered from what Second Brain has saved.

Retrieval is simple keyword scoring (with prefix matching for plurals and verb forms) over items of
any status, saved notes and gift ideas, and recent messages. The best ~25 snippets go to your own
model, which answers in a sentence or three using only those snippets.
"""
from __future__ import annotations

import json
import logging
import re
from datetime import datetime
from typing import Any

log = logging.getLogger("brain.ask")

STOP = set("""a an the and or but if of to in on at for from with about into by is are was were be been being am do does
did doing have has had what whats what's when where who whom whose which why how i me my mine we us our you your it its
this that these those there here any some all can could would should will shall may might must not no yes please tell
know remember remind again ever last next did get got thing things stuff anything something""".split())
ASK_SCHEMA = {"type": "object", "additionalProperties": False, "required": ["answer", "used"],
              "properties": {"answer": {"type": "string"},
                             "used": {"type": "array", "items": {"type": "integer"}, "maxItems": 8}}}
MAX_SNIPPETS = 25
MAX_SOURCES = 6


def tokens(text: str) -> list[str]:
    words = re.findall(r"[a-z0-9][a-z0-9'’]*", (text or "").lower())
    out = []
    for w in words:
        w = w.replace("’", "'").removesuffix("'s")
        if w and w not in STOP and len(w) > 1:
            out.append(w)
    return out


def _stem(w: str) -> str:
    for suf in ("ing", "ies", "es", "ed", "s"):
        if len(w) > 4 and w.endswith(suf):
            return w[: -len(suf)]
    return w


def score(q: list[str], fields: list[tuple[str, float]]) -> float:
    """Weighted keyword hits: exact word, or the same stem (size/sizes, birthday/birthdays)."""
    total = 0.0
    for text, weight in fields:
        words = set(tokens(text))
        stems = {_stem(w) for w in words}
        for t in q:
            if t in words:
                total += weight
            elif _stem(t) in stems or (len(t) >= 4 and any(w.startswith(t) for w in words)):
                total += weight * 0.6
    return total


class Asker:
    profiles = None   # set by the app: what the nightly job knows about each person

    def __init__(self, cfg, db, items, people, llm, collection_label):
        self.cfg, self.db, self.items, self.people, self.llm = cfg, db, items, people, llm
        self.collection_label = collection_label

    # ---- retrieval -----------------------------------------------------------------------------
    def _people_in(self, question: str) -> set[str]:
        low = question.lower()
        names = set()
        for p in self.people.roster():
            label = p["label"]
            if label and re.search(r"\b" + re.escape(label.lower()) + r"\b", low):
                names.add(label)
        if self.profiles is not None:   # "my wife", "Alex's brother": who the profiles say that is
            labels = {p["label"].strip().lower(): p["label"] for p in self.people.roster()}
            for key, prof in self.profiles.all().items():
                label = labels.get(key)
                if label and any(re.search(r"\b" + re.escape(t.lower()) + r"\b", low) for t in self._terms(prof)):
                    names.add(label)
        return names

    @staticmethod
    def _terms(prof: dict | None) -> list[str]:
        """What else a person is called: their aliases and who they are to you ("brother-in-law")."""
        from .profiles import split_alias
        if not prof:
            return []
        terms = [split_alias(a)[0] for a in prof.get("also_called") or []]
        rel = (prof.get("relationship") or "").split("(")[0].strip()
        if rel and len(rel) <= 30:
            terms.append(rel)
        return [t for t in terms if t]

    def snippets(self, question: str, person: str | None = None) -> list[dict[str, Any]]:
        """`person` (from a person's page): only what's about them — their items, their messages, their profile."""
        who = self._people_in(question) | ({person} if person else set())
        q = tokens(question)
        # A name in the question narrows things down; the other words decide what's relevant.
        name_words = {w for n in who for w in tokens(n)}
        if self.profiles is not None:   # "my brother-in-law" names Nick; it isn't what the question is about
            name_words |= {w for n in who for t in self._terms(self.profiles.get(n)) for w in tokens(t)}
        rest = [t for t in q if t not in name_words]
        q = rest or q
        found: list[dict[str, Any]] = []
        rows = self.db.all("""SELECT * FROM items WHERE status NOT IN ('rejected','failed')
                              ORDER BY updated_at DESC LIMIT 3000""")
        for i, r in enumerate(rows):
            it = self.items._decode(r)
            st = it.get("state") or {}
            col = self.collection_label(it.get("collection")) if it.get("collection") else None
            s = score(q, [(it["title"], 3), (it.get("person") or "", 2.5), (col or "", 2), (st.get("notes") or "", 0.5),
                          (st.get("my_notes") or "", 1.5), (st.get("url") or "", 0.5), (st.get("list") or "", 1)])
            if rest and s <= 0:
                continue  # about the right person, but not about this
            if it.get("person") in who:
                s += 1.5 if rest else 4
            if s <= 0:
                continue
            s += max(0.0, 1.0 - i / 1500)  # a little for recent
            found.append({"score": s, "kind": "item", "id": it["item_id"], "title": it["title"],
                          "subtitle": self._describe(it, col), "event_id": it.get("origin_event_id"),
                          "person": it.get("person") if it.get("person") != "Me" else None,
                          "text": self._snippet_text(it, col)})
        msgs = self.db.all("""SELECT event_id, text, subject, sender_label, is_from_me, received_at FROM events
                              WHERE text != '' ORDER BY id DESC LIMIT 500""")
        for i, m in enumerate(msgs):
            who_said = "Me" if m["is_from_me"] else (m["sender_label"] or "someone")
            s = score(q, [(m["text"] or "", 1.2), (m["subject"] or "", 1.5), (who_said, 1.5)])
            if rest and s <= 1.5 and who_said in who and not score(q, [(m["text"] or "", 1)]):
                continue
            if who_said in who:
                s += 1 if rest else 2
            if s <= 0:
                continue
            s += max(0.0, 0.5 - i / 1000)
            when = _day(m["received_at"])
            text = " ".join((m["text"] or "").split())[:400]
            found.append({"score": s, "kind": "message", "id": m["event_id"],
                          "title": text[:90] + ("…" if len(text) > 90 else ""),
                          "subtitle": f"{who_said} · {when}" if when else who_said, "event_id": m["event_id"],
                          "person": None if who_said == "Me" else who_said,
                          "text": f"Message from {who_said} on {when}: “{text}”"})
        if self.profiles is not None:   # who they are, what they like: the nightly profile
            for label in who:
                txt = self.profiles.text(label)
                if txt:
                    found.append({"score": 6.0, "kind": "profile", "id": f"profile:{label}", "title": f"About {label}",
                                  "subtitle": None, "event_id": None, "person": label,
                                  "text": f"About {label}: {txt}"})
        found.sort(key=lambda x: -x["score"])
        if person:
            found = [f for f in found if f.get("person") == person]
        return found[:MAX_SNIPPETS]

    def _describe(self, it: dict, col: str | None) -> str | None:
        st = it.get("state") or {}
        parts = []
        if col:
            parts.append(col)
        elif it["kind"] == "event" and st.get("start"):
            parts.append(_day(st["start"], with_time=True))
        elif st.get("due"):
            parts.append("due " + _day(st["due"]))
        if it.get("person") and it["person"] != "Me":
            parts.append(it["person"])
        if it["status"] == "completed":
            parts.append("done")
        return " · ".join(p for p in parts if p) or None

    def _snippet_text(self, it: dict, col: str | None) -> str:
        st = it.get("state") or {}
        kind = col or ("Event" if it["kind"] == "event" else {"promise": "Promise", "waiting": "Waiting on"}.get(
            it.get("category") or "", "To-do"))
        bits = [f"{kind}: {it['title']}"]
        if it.get("person") and it["person"] != "Me":
            bits.append(f"(about {it['person']})")
        if it["kind"] == "event" and st.get("start"):
            bits.append(f"on {_day(st['start'], with_time=True)}" + (f" at {st['location']}" if st.get("location") else ""))
        elif st.get("due"):
            bits.append(f"due {_day(st['due'])}" + (f" {st['due_time']}" if st.get("due_time") else ""))
        if st.get("url"):
            bits.append(st["url"])
        if st.get("my_notes"):
            bits.append(f"note: {st['my_notes']}")
        bits.append({"completed": "[done]", "cancelled": "[cancelled]", "undone": "[undone]"}.get(it["status"], ""))
        return " ".join(b for b in bits if b)

    # ---- answer ----------------------------------------------------------------------------------
    async def ask(self, question: str, person: str | None = None) -> dict[str, Any]:
        found = self.snippets(question, person)
        if not found:
            return {"ok": True, "answer": "I don't have anything saved about that yet.", "sources": []}
        today = datetime.now(self.cfg.tz).strftime("%A, %B %-d, %Y")
        notes = "\n".join(f"[{i}] {f['text']}" for i, f in enumerate(found, 1))
        messages = [
            {"role": "system", "content": (
                "You are the user's second brain: a memory of their reminders, events, saved notes, gift ideas and "
                "messages. Answer their question in one to three short, friendly sentences, using ONLY the notes "
                "below. Quote specifics (names, dates, sizes, places) exactly. If the notes don't answer it, say you "
                "don't have that saved — never guess. Don't mention the notes or their numbers in the answer. "
                "In `used`, list the numbers of the notes your answer actually relies on ([] if none). "
                f"Today is {today}. Reply as JSON: {{\"answer\": \"...\", \"used\": [1, 3]}}")},
            {"role": "user", "content": f"Notes:\n{notes}\n\nQuestion: {question.strip()}"},
        ]
        try:
            if hasattr(self.llm, "complete_json"):
                raw = await self.llm.complete_json(messages, ASK_SCHEMA, "answer")
            else:
                raw = await self.llm.complete(messages)
            answer, used = _parse_answer(raw), _parse_used(raw)
        except Exception as e:  # noqa: BLE001 — the model being down shouldn't hide what we found
            log.warning("ask failed: %r", e)
            return {"ok": False, "sources": _public(found[:3]),
                    "answer": "I can't reach your model right now, but these look related:"}
        if used is None:   # an older model reply without `used`: the best few saved items, no stray messages
            picked = [f for f in found if f["kind"] == "item"][:3]
        else:              # exactly what the answer relied on, in the model's order
            picked = [found[n - 1] for n in dict.fromkeys(used) if 1 <= n <= len(found)]
        return {"ok": True, "answer": answer or "I don't have that saved.", "sources": _public(picked[:MAX_SOURCES])}


def _public(found: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return [{k: f[k] for k in ("kind", "id", "title", "subtitle", "event_id", "person")} for f in found]


def _parse_used(raw: str) -> list[int] | None:
    raw = re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S).strip()
    try:
        obj = json.loads(raw)
    except ValueError:
        return None
    if not isinstance(obj, dict) or not isinstance(obj.get("used"), list):
        return None
    return [n for n in obj["used"] if isinstance(n, int)]


def _parse_answer(raw: str) -> str:
    raw = re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S).strip()
    try:
        obj = json.loads(raw)
        if isinstance(obj, dict) and isinstance(obj.get("answer"), str):
            return obj["answer"].strip()
    except ValueError:
        pass
    return raw.strip().strip('"')


def _day(s: str | None, with_time: bool = False) -> str:
    if not s:
        return ""
    try:
        d = datetime.fromisoformat(s)
    except ValueError:
        return s
    if with_time and (d.hour or d.minute):
        return d.strftime("%a %b %-d, %-I:%M %p")
    return d.strftime("%a %b %-d, %Y")
