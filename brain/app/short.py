"""Short titles for the Lock Screen, small widgets and anywhere else a line is tight.

Every long title gets two shorter forms that keep what makes it recognisable — the object, the place, a
name — and drop the filler:

  short (≤ 21): "Call the plumber about the sink" → "Call plumber re: sink"   (a Lock Screen line, small widgets)
  tiny  (≤ 12): "Call the plumber about the sink" → "Plumber sink"            (inline Lock Screen, narrow columns)

Clients show the longest of title / short / tiny that actually fits the space (SwiftUI's ViewThatFits),
so a title is only ever shortened when it would otherwise be cut off.

Two sources, so it never misses:
  1. Rules (instant, no model): drop filler ("remember to", "check if", "the", "and stuff"), abbreviate
     ("appointment" → "appt", "about" → "re:"), then cut at a word. Used until the model has answered, and
     whenever its answer doesn't pass the checks.
  2. The model, in the background, a batch at a time. Its answer is checked: it must fit, must not be the
     same as the title, and must only use words from the title (or the usual abbreviations) — no invented
     words. A short title that fails falls back to the rules.

They're cached by the full title, so Second Brain's items and your own Apple reminders/events share them.
A short title you type in Edit is kept on the item and always wins; changing the title makes a new one.
"""
from __future__ import annotations

import json
import logging
import re
from typing import Any

log = logging.getLogger("brain.short")

MAX = 21            # a Lock Screen widget line ("Look for Luca's Cream" fits)
TINY = 12           # inline Lock Screen next to a time, circular, narrow week columns
BATCH = 20
CACHE_KEY = "short_titles_v2"   # v1 allowed 24 characters and invented words; start over
CACHE_SIZE = 4000

SCHEMA = {"type": "object", "additionalProperties": False, "required": ["titles"],
          "properties": {"titles": {"type": "array", "maxItems": BATCH, "items": {
              "type": "object", "additionalProperties": False, "required": ["n", "short", "tiny"],
              "properties": {"n": {"type": "integer"}, "short": {"type": "string"},
                             "tiny": {"type": "string"}}}}}}

PROMPT = (
    "Shorten each reminder or event title for tiny phone widgets. Give two versions:\n"
    "- short: at most 21 characters\n"
    "- tiny: at most 12 characters\n"
    "Keep what makes it recognisable — the thing, the place, and any person's name — and drop filler verbs "
    "('check', 'look for', 'remember to', 'make sure'), articles and 'and stuff'. Use only words from the title; "
    "common abbreviations are fine (appt, bday, Dr, re:, &, w/, info, mtg). Never add new words or change the "
    "meaning. Keep the capitalisation of names. Examples:\n"
    "'Check rattling noise in the car' → short 'Car rattling noise', tiny 'Car noise'\n"
    "'Call the plumber about the sink · Sarah' → short 'Call plumber re: sink', tiny 'Plumber sink'\n"
    "'Check if sweater is for Luca today' → short 'Sweater for Luca?', tiny 'Luca sweater'\n"
    "'Dentist appointment for Emma at 3' → short 'Emma dentist appt 3', tiny 'Emma dentist'\n"
    "Reply as JSON: {\"titles\": [{\"n\": 1, \"short\": \"...\", \"tiny\": \"...\"}]} with one entry per title, "
    "using the same numbers.")


def key(title: str) -> str:
    return " ".join((title or "").lower().split())


def needs_short(title: str | None) -> bool:
    return bool(title) and len(title.strip()) > MAX


def needs_tiny(title: str | None) -> bool:
    return bool(title) and len(title.strip()) > TINY


# ---- the rules -----------------------------------------------------------------------------------

_LEADS = re.compile(
    r"^(?:(?:please|pls|ok|okay)\s+)?(?:remember to|don'?t forget to|make sure (?:to|you|that)?|need to|have to|"
    r"try to|go ahead and|gotta|let'?s|can you|could you)\s+", re.I)
_CHECK = re.compile(r"^(?:double[- ])?check(?:\s+(?:if|whether|that|on|in on))?\s+(?=\S+\s+\S)", re.I)
_LOOK = re.compile(r"^look (?:for|into|at)\s+(?=\S)", re.I)
_PHRASES = [(re.compile(p, re.I), r) for p, r in [
    (r"\s+(?:and|&)\s+(?:stuff|things|everything|whatnot|so on)(?: like that)?\b", ""),
    (r"\bpick up\b", "get"), (r"\bin the morning\b", "AM"), (r"\bin the afternoon\b", "PM"),
    (r"\bthis (?:morning|afternoon|evening)\b", ""), (r"\bas soon as possible\b", "ASAP"),
]]
ABBREV = {"appointment": "appt", "appointments": "appts", "birthday": "bday", "doctor": "Dr", "doctors": "Dr",
          "doctor's": "Dr", "tomorrow": "tmrw", "about": "re:", "regarding": "re:", "and": "&", "with": "w/",
          "information": "info", "meeting": "mtg", "minutes": "min", "prescription": "Rx", "medicine": "meds",
          "medication": "meds", "package": "pkg", "number": "#", "versus": "vs", "before": "by", "without": "w/o",
          "something": "sth", "dentist's": "dentist"}
_FILLER = {"the", "a", "an", "my", "our", "your", "some", "just", "really", "also", "today", "maybe", "probably",
           "again", "out", "stuff", "things", "please"}
_GLUE = {"is", "are", "was", "be", "to", "of", "for", "in", "on", "at", "from", "if", "whether", "that", "this",
         "it", "re:", "by", "into", "about", "up", "&", "w/", "or", "so", "then", "there"}
_VERBS = {"check", "look", "make", "get", "grab", "find", "go", "do", "take", "bring", "remember", "see", "try",
          "put", "need", "set", "start", "have"}
_ALLOWED_NEW = set(ABBREV.values()) | {"re", "w", "am", "pm", "asap", "?", "-", "+", "/", "·", "vs", "etc",
                                       "mins", "hr", "hrs", "wk", "mo", "dr.", "mom", "dad"}


def _fits(s: str, budget: int) -> bool:
    return len(s) <= budget


def _tidy(s: str) -> str:
    s = re.sub(r"\s+", " ", s).strip(" ,.;:-–—·…")
    s = re.sub(r"\s+([?!,])", r"\1", s)
    return s


def _cap(s: str) -> str:
    return s[:1].upper() + s[1:] if s else s


def _words(s: str) -> list[str]:
    return s.split()


def _drop(s: str, words: set[str], keep_first: bool = False) -> str:
    ws = _words(s)
    out = [w for i, w in enumerate(ws) if (keep_first and i == 0) or w.lower().strip(",.") not in words]
    return " ".join(out) if out else s


def _cut(s: str, budget: int) -> str:
    """At a word, and never ending on a dangling 'for' / 're:' / '&'. Nothing when even the first word is
    too long: a word is never cut, so no form ever ends in "…"."""
    if _fits(s, budget):
        return s
    ws = _words(s)
    while ws and len(" ".join(ws)) > budget:
        ws.pop()
    while len(ws) > 1 and ws[-1].lower() in _GLUE | _FILLER:
        ws.pop()
    return " ".join(ws)


_ACTIONS = _VERBS | {"call", "send", "pay", "buy", "book", "schedule", "order", "return", "renew", "pack", "clean",
                     "fix", "email", "text", "pick", "drop", "ask", "tell", "write", "sign", "fill", "cancel", "move",
                     "plan", "finish", "submit", "review", "update", "print", "mail", "wash", "change", "reply"}


_WHEN = {"tmrw", "tomorrow", "tonight", "morning", "afternoon", "evening", "am", "pm", "asap", "now", "later",
         "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "week", "weekend"}


def _pick(s: str, budget: int) -> str:
    """For the tiny form: the words that say the most, in their order — names, the last word (usually the
    thing), longer nouns — rather than just the first few. "Renew passport trip Mexico" → "Trip Mexico"."""
    ws = [w for w in _words(s) if any(c.isalnum() for c in w) and w.lower() not in _GLUE | _FILLER]
    if not ws:
        return _cut(s, budget)
    ws = ws[:10]
    weight = []
    named = any(w[:1].isupper() for w in ws[1:])   # "Arsenal - AFC Bournemouth": the first word is a name too
    for i, w in enumerate(ws):
        lw = w.lower()
        x = 1.0 + min(len(w), 9) / 12
        if not w.replace("'", "").replace("’", "").isalpha() or lw in _WHEN:
            x = -0.5        # "3:30", "(4-1)", "tmrw": the widget shows when anyway (only if nothing else fits)
        elif lw in _ACTIONS:
            x -= 0.8        # "Call", "Renew": the least telling part when space is this short
        else:
            if w[:1].isupper() and (i > 0 or named):
                # a name; in "Blue Door Cafe" only the first word counts fully, so a person's name wins
                x += 1 if i > 1 and ws[i - 1][:1].isupper() else 3
            if i == 0:
                x += 1.2    # "Soccer practice": the first word usually says which one
            if i == len(ws) - 1:
                x += 1      # "… the sink": the thing itself
        weight.append(x)
    best, best_score = None, -1.0
    for mask in range(1, 1 << len(ws)):
        chosen = [w for i, w in enumerate(ws) if mask >> i & 1]
        text = " ".join(chosen)
        if len(text) > budget:
            continue
        score = sum(weight[i] for i in range(len(ws)) if mask >> i & 1)
        if score > best_score:
            best, best_score = text, score
    return best or _cut(s, budget)


def compress(title: str, budget: int = MAX) -> str:
    """The rule-based short form; returns the title (tidied) when it already fits, and "" when no whole
    words fit (one very long word)."""
    full = _tidy(" ".join((title or "").split()))
    if _fits(full, budget):
        return full
    main, _, person = full.partition(" · ")
    s = main

    def done(x: str) -> str | None:
        x = _cap(_tidy(x))
        if person and _fits(f"{x} · {person}", budget):
            return f"{x} · {person}"
        return x if _fits(x, budget) else None

    steps = [
        lambda x: _LEADS.sub("", x),
        lambda x: _CHECK.sub("", x),
        lambda x: _LOOK.sub("", x),
        lambda x: _apply_phrases(x),
        lambda x: _drop(x, _FILLER),
        lambda x: _AT_TIME.sub("", x),      # widgets show the time next to it anyway
        lambda x: " ".join(ABBREV.get(w.lower(), w) for w in _words(x)),
        *[(lambda x, n=n: _drop_glue_from_end(x, n)) for n in range(1, 4)],
        lambda x: _drop(x, _GLUE, keep_first=False),
        lambda x: _drop(x, _VERBS) if len(_words(x)) > 2 else x,
    ]
    for step in steps:
        s = _tidy(step(s)) or s
        got = done(s)
        if got:
            return got
    s = _tidy(s)
    if budget <= TINY:
        return _cap(_pick(s, budget))
    cut = _cut(s, budget)
    if not cut:   # the first word alone is too long: the words that do fit, or nothing
        return _cap(_pick(s, budget))
    lost = [w for w in _words(s)[len(_words(cut)):] if w.lower() not in _GLUE | _FILLER and any(c.isalpha() for c in w)]
    # "Arsenal - AFC Bournemouth (4-1)": cutting at the end would lose the other team; keep the telling words
    return _cap(_pick(s, budget) if len(lost) >= 2 or any(w[:1].isupper() for w in lost) else cut)


_AT_TIME = re.compile(r"\s+(?:at|@|by|around)?\s*\d{1,2}(?::\d\d)?\s*(?:am|pm|a\.m\.|p\.m\.)?(?=\s|$)", re.I)


def _drop_glue_from_end(s: str, n: int) -> str:
    """Drop the last n little words ("at", "for") first, so "Get Emma from school" keeps its "from"."""
    ws = _words(s)
    idx = [i for i, w in enumerate(ws) if i > 0 and w.lower() in _GLUE][-n:]
    return " ".join(w for i, w in enumerate(ws) if i not in idx)


def _apply_phrases(s: str) -> str:
    for rx, rep in _PHRASES:
        s = rx.sub(rep, s)
    return s


# ---- checking what the model wrote ----------------------------------------------------------------

def _norm(w: str) -> str:
    w = w.lower().strip("\"'“”‘’.,;:!?()[]")
    for suf in ("'s", "’s", "'", "’"):
        if w.endswith(suf):
            w = w[: -len(suf)]
    return w


def _known(word: str, original: set[str]) -> bool:
    w = _norm(word)
    if not w or not any(c.isalnum() for c in w) or w in original or w in _ALLOWED_NEW:
        return True
    if w.isdigit():
        return w in original
    for o in original:
        # plural / tense / clipped forms: "kid"↔"kids", "info"↔"information", "Tues"↔"Tuesday"
        if len(w) >= 3 and (o.startswith(w) or w.startswith(o) and len(o) >= 3):
            return True
        if len(w) >= 4 and len(o) >= 4 and w[:4] == o[:4]:
            return True
    return False


def clean(short: str, full: str, budget: int = MAX) -> str | None:
    """The model's short title if it passes; None if it's empty, not shorter, too long or makes words up."""
    s = _tidy(" ".join((short or "").strip().strip('"“”').split()))
    if not s or key(s) == key(full) or len(s) >= len(full.strip()):
        return None
    original = {_norm(w) for w in full.split()} | {_norm(ABBREV.get(_norm(w), "")) for w in full.split()}
    if not all(_known(w, original) for w in s.split()):
        return None
    if not _fits(s, budget):
        return None   # cutting the model's answer loses the end; the rules do better
    return s


class ShortTitles:
    def __init__(self, cfg, db, external, llm):
        self.cfg = cfg
        self.db = db
        self.external = external
        self.llm = llm
        self._memo: dict[str, dict] | None = None

    # ---- lookup --------------------------------------------------------------------------------
    def cache(self) -> dict[str, dict]:
        if self._memo is None:
            self._memo = self.db.kv_get(CACHE_KEY, {}) or {}
        return self._memo

    def _save(self, cache: dict[str, dict]) -> None:
        self._memo = cache
        self.db.kv_set(CACHE_KEY, cache)

    def forms(self, title: str, state: dict | None = None, cache: dict | None = None) -> tuple[str | None, str | None]:
        """(short, tiny) to show; None where the title already fits that size.

        Yours (from Edit) wins for short; tiny is then yours if it fits, else yours shortened by the rules.
        Otherwise the model's (checked) answer, else the rules — so a long title is never left without one."""
        mine = (state or {}).get("short_title")
        title = (title or "").strip()
        if mine:
            return mine, (None if not needs_tiny(mine) else compress(mine, TINY) or None)
        if not needs_tiny(title):
            return None, None
        got = (cache if cache is not None else self.cache()).get(key(title)) or {}
        short = None
        if needs_short(title):
            short = got.get("s") or compress(title, MAX)
            if not short or key(short) == key(title):
                short = None
        tiny = got.get("t") or compress(short or title, TINY)
        return short, (tiny if tiny and key(tiny) != key(title) else None)

    def for_item(self, title: str, state: dict | None, cache: dict | None = None) -> str | None:
        """The short title (≤ 21) to show; None = the title fits."""
        return self.forms(title, state, cache)[0]

    def tiny_for(self, title: str, state: dict | None, cache: dict | None = None) -> str | None:
        return self.forms(title, state, cache)[1]

    def annotate(self, rows: list[dict], cache: dict | None = None) -> None:
        """Fill short_title / tiny_title on timeline-shaped rows (keeps a short title already there)."""
        cache = self.cache() if cache is None else cache
        for r in rows:
            mine = {"short_title": r.get("short_title")} if r.get("short_title") else None
            s, t = self.forms(r.get("title") or "", mine, cache)
            r["short_title"], r["tiny_title"] = s, t

    # ---- generating ----------------------------------------------------------------------------
    def pending(self, limit: int = BATCH) -> list[str]:
        """Long titles the model hasn't shortened yet: open items first, then your own reminders and events."""
        cache = self.cache()
        out: list[str] = []
        seen: set[str] = set()

        def add(title: str | None):
            k = key(title or "")
            if needs_tiny(title) and k not in cache and k not in seen:
                seen.add(k)
                out.append(title.strip())

        for r in self.db.all("""SELECT title, state FROM items WHERE status IN ('proposed','planned','active')
                                ORDER BY updated_at DESC LIMIT 500"""):
            st = json.loads(r["state"]) if isinstance(r["state"], str) else (r["state"] or {})
            if not st.get("short_title"):
                add(r["title"])
            if len(out) >= limit:
                return out
        if self.external is not None:
            for r in self.external.all_reminders():
                add(r.get("title"))
                if len(out) >= limit:
                    return out
            for e in self.external.events():
                add(e.get("title"))
                if len(out) >= limit:
                    return out
        return out

    async def run(self) -> int:
        """One batch. Returns how many the model shortened (0 when nothing's waiting or the model is down)."""
        titles = self.pending()
        if not titles or not hasattr(self.llm, "complete_json"):
            return 0
        listing = "\n".join(f"{i}. {t}" for i, t in enumerate(titles, 1))
        messages = [{"role": "system", "content": PROMPT}, {"role": "user", "content": listing}]
        try:
            raw = await self.llm.complete_json(messages, SCHEMA, "short_titles")
            got = json.loads(re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S))
        except Exception as e:  # noqa: BLE001 — the rules cover it meanwhile; try again next time
            log.info("short titles: model unavailable (%r)", e)
            return 0
        cache = dict(self.cache())
        wrote = 0
        for row in got.get("titles", []) if isinstance(got, dict) else []:
            try:
                full = titles[int(row["n"]) - 1]
            except (KeyError, ValueError, IndexError, TypeError):
                continue
            s = clean(str(row.get("short") or ""), full, MAX) if needs_short(full) else None
            t = clean(str(row.get("tiny") or ""), full, TINY)
            entry = {"s": s, "t": t}
            if s or t:
                wrote += 1
            cache[key(full)] = entry   # a None form means "use the rules" — they're computed when shown
        # Titles the model skipped: the rules answer, so they don't come back every minute.
        for full in titles:
            cache.setdefault(key(full), {"s": None, "t": None})
        if len(cache) > CACHE_SIZE:
            cache = dict(list(cache.items())[-CACHE_SIZE:])
        self._save(cache)
        return wrote

    def forget(self, title: str) -> None:
        cache = dict(self.cache())
        if cache.pop(key(title), None) is not None:
            self._save(cache)

    def stats(self) -> dict[str, Any]:
        return {"cached": len(self.cache()), "waiting": len(self.pending(limit=500))}
