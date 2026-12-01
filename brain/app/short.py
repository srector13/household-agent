"""Short titles for the Lock Screen and small widgets, where a line fits ~20 characters.

"Check rattling noise in the car" → "Rattling car noise". The model writes them in the background,
a batch at a time, for every open item and every reminder/event of yours on the Mac with a long
title (backfilling what's already there). They're cached by the full title, so Second Brain's
items and your own Apple reminders share them, and a title only costs one call. A short title you
type in Edit is kept on the item and always wins; changing the title makes a new one.
"""
from __future__ import annotations

import json
import logging
import re
from typing import Any

log = logging.getLogger("brain.short")

MAX = 21            # what fits on one Lock Screen widget line ("Look for Luca's Cream" fits)
HARD_MAX = 24       # the model may go slightly over; anything longer is trimmed at a word
BATCH = 20
CACHE_KEY = "short_titles"
CACHE_SIZE = 4000

SCHEMA = {"type": "object", "additionalProperties": False, "required": ["titles"],
          "properties": {"titles": {"type": "array", "maxItems": BATCH, "items": {
              "type": "object", "additionalProperties": False, "required": ["n", "short"],
              "properties": {"n": {"type": "integer"}, "short": {"type": "string"}}}}}}

PROMPT = (
    "Shorten each reminder or event title so it fits a tiny lock-screen widget: at most 20 characters. "
    "Keep what makes it recognizable — the object, the place, a name if it matters — and drop filler verbs "
    "('check', 'look for', 'remember to', 'make sure to') and articles. Title case is not needed; keep the "
    "original's capitalization of names. Never add words that weren't there. Examples: "
    "'Check rattling noise in the car' → 'Car rattling noise'; 'Look for Luca's Cream' → 'Luca's cream'; "
    "'Get kids clothes out for tomorrow' → 'Kids' clothes out'; 'Call the plumber about the sink · Sarah' → "
    "'Plumber re: sink'. Reply as JSON: {\"titles\": [{\"n\": 1, \"short\": \"...\"}]} with one entry per title, "
    "using the same numbers.")


def key(title: str) -> str:
    return " ".join((title or "").lower().split())


def needs_short(title: str | None) -> bool:
    return bool(title) and len(title.strip()) > MAX


def clean(short: str, full: str) -> str | None:
    s = " ".join((short or "").strip().strip('"“”').split())
    if not s or key(s) == key(full):
        return None
    if len(s) > HARD_MAX:
        cut = s[:HARD_MAX + 1].rsplit(" ", 1)[0]
        s = cut if len(cut) >= 6 else s[:HARD_MAX]
    return s.rstrip(" ,.;:-·")


class ShortTitles:
    def __init__(self, cfg, db, external, llm):
        self.cfg = cfg
        self.db = db
        self.external = external
        self.llm = llm
        self._memo: dict[str, str] | None = None

    # ---- lookup --------------------------------------------------------------------------------
    def cache(self) -> dict[str, str]:
        if self._memo is None:
            self._memo = self.db.kv_get(CACHE_KEY, {}) or {}
        return self._memo

    def _save(self, cache: dict[str, str]) -> None:
        self._memo = cache
        self.db.kv_set(CACHE_KEY, cache)

    def for_item(self, title: str, state: dict | None, cache: dict[str, str] | None = None) -> str | None:
        """The short title to show: yours (from Edit) first, then the generated one; None = the title fits."""
        mine = (state or {}).get("short_title")
        if mine:
            return mine
        if not needs_short(title):
            return None
        return (cache if cache is not None else self.cache()).get(key(title))

    # ---- generating ----------------------------------------------------------------------------
    def pending(self, limit: int = BATCH) -> list[str]:
        """Long titles with no short one yet: open items first, then your own reminders and events."""
        cache = self.cache()
        out: list[str] = []
        seen: set[str] = set()

        def add(title: str | None):
            k = key(title or "")
            if needs_short(title) and k not in cache and k not in seen:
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
        """One batch. Returns how many were written (0 when nothing's waiting or the model is down)."""
        titles = self.pending()
        if not titles or not hasattr(self.llm, "complete_json"):
            return 0
        listing = "\n".join(f"{i}. {t}" for i, t in enumerate(titles, 1))
        messages = [{"role": "system", "content": PROMPT}, {"role": "user", "content": listing}]
        try:
            raw = await self.llm.complete_json(messages, SCHEMA, "short_titles")
            got = json.loads(re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S))
        except Exception as e:  # noqa: BLE001 — try again next time
            log.info("short titles: model unavailable (%r)", e)
            return 0
        cache = dict(self.cache())
        wrote = 0
        for row in got.get("titles", []) if isinstance(got, dict) else []:
            try:
                full = titles[int(row["n"]) - 1]
            except (KeyError, ValueError, IndexError, TypeError):
                continue
            s = clean(str(row.get("short") or ""), full)
            if s:
                cache[key(full)] = s
                wrote += 1
        # Titles the model skipped get a word-boundary trim, so they don't come back every minute.
        for full in titles:
            if key(full) not in cache:
                cache[key(full)] = clean(full, "") or full[:MAX]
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
