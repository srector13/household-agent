"""Lists v2: every list in one place.

- Smart lists across Second Brain's to-dos and your own Reminders: Today, Upcoming, Waiting on, Someday.
- Your Reminders lists (Groceries, Household …) from the Mac's snapshot, with Second Brain's items in them;
  add (no duplicates), tick off, re-add, hide a list. Shopping lists are grouped by aisle — a keyword map
  first, your model for the rest, and your corrections win from then on.
- Saved things (collections) as cards: a picture and title from the link, who recommended it, and
  Want / Done / Loved.
- Rules every client shares live here: what a shopping list is (whole words in its name, or your own
  choice), what Someday counts (no date and not shopping), the order of your lists (never by count),
  Second Brain's own waiting list starting hidden, and what was ticked today.
"""
from __future__ import annotations

import asyncio
import json
import logging
import re
from datetime import date, datetime, time, timedelta, timezone
from html import unescape
from typing import Any
from urllib.parse import urlparse

from .external import _canon
from .social import _ts

log = logging.getLogger("brain.lists")

AISLES = ["Produce", "Bakery", "Dairy & eggs", "Meat & seafood", "Deli", "Frozen", "Pantry", "Snacks", "Drinks",
          "Household", "Personal care", "Baby", "Pets", "Pharmacy", "Other"]
KEYWORDS: dict[str, tuple[str, ...]] = {
    "Produce": ("apple", "banana", "avocado", "lemon", "lime", "lettuce", "spinach", "tomato", "onion", "garlic",
                "potato", "carrot", "pepper", "berries", "berry", "grape", "orange", "cucumber", "broccoli", "celery",
                "kale", "herb", "cilantro", "basil", "mushroom", "fruit", "salad", "zucchini", "squash", "corn",
                "peach", "pear", "melon", "mango", "ginger", "scallion"),
    "Bakery": ("bread", "bagel", "bun", "roll", "tortilla", "muffin", "croissant", "cake", "baguette", "pita"),
    "Dairy & eggs": ("milk", "egg", "cheese", "yogurt", "butter", "cream", "creamer", "sour cream", "cottage"),
    "Meat & seafood": ("chicken", "beef", "pork", "steak", "ground", "turkey", "bacon", "sausage", "salmon",
                       "shrimp", "fish", "ham", "lamb", "tuna steak"),
    "Deli": ("deli", "salami", "prosciutto", "hummus", "rotisserie"),
    "Frozen": ("frozen", "ice cream", "popsicle", "pizza", "waffles", "ice"),
    "Pantry": ("rice", "pasta", "flour", "sugar", "oil", "vinegar", "sauce", "beans", "cereal", "oat", "soup",
               "spice", "salt", "honey", "peanut butter", "jam", "coffee", "tea", "broth", "can ", "canned", "syrup",
               "baking", "noodle", "quinoa", "salsa", "ketchup", "mustard", "mayo"),
    "Snacks": ("chips", "crackers", "cookies", "pretzel", "popcorn", "nuts", "granola", "candy", "chocolate",
               "snack", "bar"),
    "Drinks": ("juice", "soda", "water", "sparkling", "beer", "wine", "kombucha", "lemonade", "seltzer"),
    "Household": ("paper towel", "toilet paper", "trash bag", "detergent", "dish", "sponge", "foil", "plastic wrap",
                  "ziploc", "napkin", "cleaner", "bleach", "light bulb", "batteries", "battery", "candle", "filter"),
    "Personal care": ("shampoo", "conditioner", "soap", "toothpaste", "toothbrush", "deodorant", "lotion", "razor",
                      "floss", "sunscreen", "tissues"),
    "Baby": ("diaper", "wipes", "formula", "baby"),
    "Pets": ("dog", "cat", "litter", "pet", "kibble", "treats"),
    "Pharmacy": ("vitamin", "medicine", "tylenol", "advil", "ibuprofen", "allergy", "bandaid", "band-aid"),
}
SHOPPING = ("grocery", "groceries", "grocer", "shopping", "costco", "target", "trader", "whole foods", "aldi",
            "kroger", "safeway", "store", "market", "supermarket", "walmart", "publix", "heb", "h-e-b", "sam's",
            "sams", "wegmans", "food")
_SHOPPING = re.compile(r"(?<!\w)(?:" + "|".join(re.escape(w) for w in SHOPPING) + r")s?(?!\w)")
STATUSES = ("want", "done", "loved")
NO_STATUS = ("about_person",)   # facts about people: nothing to tick or love
PREVIEW_KEY = "link_previews"
QUOTE_MAX = 70                  # two lines of a saved row


def norm(title: str) -> str:
    """For duplicates: "2% milk", "Milk (organic)", "milks" → "milk"."""
    t = (title or "").lower()
    t = re.sub(r"\(.*?\)", " ", t)
    t = re.sub(r"\b(\d+%|\d+|x\d+|organic|fresh|large|small|some|more|a|an|the|of|pack|bag|box|dozen|lb|lbs|oz)\b", " ", t)
    t = re.sub(r"[^a-z ]+", " ", t)
    words = [w[:-1] if len(w) > 3 and w.endswith("s") and not w.endswith("ss") else w for w in t.split()]
    return " ".join(words)


def aisle_by_keyword(title: str) -> str | None:
    t = f" {title.lower()} "
    for aisle, words in KEYWORDS.items():
        if any(w in t for w in words):
            return aisle
    return None


def is_shopping(name: str) -> bool:
    """The guess from a list's name, by whole words: "Farmers market" is one, "Marketing" is not."""
    return bool(_SHOPPING.search((name or "").lower().replace("’", "'")))


_LINK = re.compile(r"(?:https?://|www\.)\S+", re.I)
_ABBREV = {"dr", "mr", "mrs", "ms", "st", "vs", "etc", "jr", "sr", "no", "e.g", "i.e", "a.m", "p.m"}


def _sentences(text: str) -> list[str]:
    """Split after . ! ? — but not after "Dr." or an initial."""
    out, start = [], 0
    for m in re.finditer(r"[.!?]+[\"'”’)\]]*\s+", text):
        last = text[start:m.start()].split()[-1].lower() if text[start:m.start()].split() else ""
        if text[m.start()] == "." and (last in _ABBREV or len(last) == 1):
            continue
        out.append(text[start:m.end()].strip())
        start = m.end()
    if text[start:].strip():
        out.append(text[start:].strip())
    return out


def quote_short(text: str | None, budget: int = QUOTE_MAX) -> str | None:
    """A quote that can be shown whole: the opening sentence or sentences of a message, links removed,
    `budget` characters at most. None when even the first sentence is longer, so nothing is ever cut."""
    plain = " ".join(_LINK.sub(" ", text or "").split()).rstrip(" :-–—(").strip()
    out = ""
    for s in _sentences(plain):
        nxt = f"{out} {s}".strip()
        if len(nxt) > budget:
            break
        out = nxt
    return out or None


class Lists:
    HIDDEN = "lists_hidden"
    SHOWN = "lists_shown"          # Second Brain's own lists start hidden; these were switched on
    SHOPPING = "lists_shopping"    # your own choice per list; it beats the guess from the name
    ORDER = "lists_order"
    AISLE_CACHE = "aisle_cache"
    AISLE_YOURS = "aisle_overrides"

    def __init__(self, cfg, db, items, external, people, timeline=None, llm=None, fetch=None):
        self.cfg = cfg
        self.db = db
        self.items = items
        self.external = external
        self.people = people
        self.timeline = timeline
        self.llm = llm
        self._fetch = fetch          # tests: async (url) -> html | None

    # ---- entries in one shape (the timeline's), for Second Brain's items and your reminders ----------
    def _people(self) -> dict[str, dict]:
        return self.timeline._people_index() if self.timeline else {}

    def _ours(self, people: dict, today: date) -> list[dict[str, Any]]:
        from .timeline import Timeline
        out = []
        for r in self.db.all("""SELECT * FROM items WHERE kind='reminder' AND collection IS NULL
                                AND status IN ('planned','active')"""):
            it = self.items._decode(r)
            st = it["state"]
            ev = self.db.one("SELECT sender_label, is_from_me, received_at, source FROM events WHERE event_id=?",
                             (it.get("origin_event_id"),)) if it.get("origin_event_id") else None
            frm = None
            if ev and not ev["is_from_me"] and ev["source"] in ("imessage", "mail", "screenshot", "call"):
                frm = ("Mail" if ev["source"] == "mail" else ev["sender_label"]) or "a message"
            out.append(Timeline._entry(
                id=f"item:{it['item_id']}", title=it["title"], ours=True, item_id=it["item_id"],
                short_title=st.get("short_title"), notes=st.get("my_notes"), url=st.get("url"),
                apple_id=it.get("apple_item_id"), list=st.get("list"), due=st.get("due"), due_time=st.get("due_time"),
                late=bool(st.get("due") and st["due"] < today.isoformat()),
                category=it.get("category") or "todo", origin_event_id=it.get("origin_event_id"),
                person=people.get(it.get("person")) if it.get("person") not in (None, "Me") else None,
                color=self.external.color_of("reminder", st.get("list")) if self.external else None,
                from_label=frm, from_at=ev["received_at"] if frm else None, aisle=None))
        return out

    def _theirs(self, today: date) -> list[dict[str, Any]]:
        from .timeline import Timeline
        return [Timeline._entry(id=f"apple:{r['id']}", title=r["title"], apple_id=r["id"], list=r.get("list"),
                                due=r.get("due"), due_time=r.get("due_time"), color=r.get("list_color"),
                                late=bool(r.get("due") and r["due"] < today.isoformat()), category="todo",
                                from_label=None, from_at=None, aisle=None, notes=None, url=None)
                for r in (self.external.reminders() if self.external else [])]

    def _all_open(self, today: date | None = None) -> list[dict[str, Any]]:
        today = today or datetime.now(self.cfg.tz).date()
        rows = self._ours(self._people(), today) + self._theirs(today)
        shorts = getattr(self.timeline, "shorts", None)
        if shorts is not None:
            shorts.annotate(rows)   # a long title's short forms, so a row never has to cut it
        return rows

    def everything(self, today: date) -> list[dict[str, Any]]:
        """Every open to-do, soonest first, for the search each client runs on the device."""
        return sorted(self._all_open(today), key=_by_due)

    def _day_start(self, day: date) -> float:
        return datetime.combine(day, time.min, self.cfg.tz).timestamp()

    def _completed_since(self, since: float, only: str = "") -> list[dict[str, Any]]:
        """Second Brain's items ticked at or after `since`. A tick made on the Mac is stored with the Mac's
        offset and one made here in UTC, so the text comparison is a rough cut and the time decides."""
        rough = (datetime.fromtimestamp(since, timezone.utc) - timedelta(days=1)).isoformat()
        rows = self.db.all(f"""SELECT item_id, title, state, completed_at FROM items WHERE status='completed'
                               {only} AND completed_at >= ?""", (rough,))
        return [r for r in rows if _ts(r["completed_at"]) >= since]

    # ---- the overview ---------------------------------------------------------------------------------
    def hidden(self) -> set[str]:
        return {n.lower() for n in (self.db.kv_get(self.HIDDEN, []) or [])}

    def is_system(self, name: str) -> bool:
        """Second Brain's own waiting list: the Waiting On smart list already shows what is on it."""
        return _canon(name) == _canon(self.cfg.rules.waiting_list)

    def title_of(self, name: str) -> str:
        """The name to show. Only Second Brain's own list loses its leading emoji ("⏳ Waiting on")."""
        return (re.sub(r"^[\W_]+", "", name) or name) if self.is_system(name) else name

    def is_hidden(self, name: str, hidden: set[str] | None = None) -> bool:
        if name.lower() in (self.hidden() if hidden is None else hidden):
            return True
        return self.is_system(name) and name.lower() not in {n.lower() for n in self.db.kv_get(self.SHOWN, []) or []}

    def set_hidden(self, name: str, hidden: bool) -> None:
        h = [n for n in (self.db.kv_get(self.HIDDEN, []) or []) if n.lower() != name.lower()]
        shown = [n for n in (self.db.kv_get(self.SHOWN, []) or []) if n.lower() != name.lower()]
        if hidden:
            h.append(name)
        elif self.is_system(name):
            shown.append(name)
        self.db.kv_set(self.HIDDEN, h)
        self.db.kv_set(self.SHOWN, shown)

    def _choices(self) -> dict[str, bool]:
        return dict(self.db.kv_get(self.SHOPPING, {}) or {})

    def shopping_of(self, name: str | None, choices: dict[str, bool] | None = None) -> bool:
        """Your choice for this list if you made one, else the guess from its name."""
        mine = (self._choices() if choices is None else choices).get((name or "").lower())
        return mine if isinstance(mine, bool) else is_shopping(name or "")

    def set_shopping(self, name: str, shopping: bool | None) -> None:
        """True / False = your choice; None = back to the guess from the name."""
        c = self._choices()
        c.pop(name.lower(), None)
        if shopping is not None:
            c[name.lower()] = shopping
        self.db.kv_set(self.SHOPPING, c)

    def order(self) -> list[str]:
        return list(self.db.kv_get(self.ORDER, []) or [])

    def set_order(self, names: list[str]) -> list[str]:
        out: list[str] = []
        for n in names:
            n = n.strip()
            if n and n.lower() not in {x.lower() for x in out}:
                out.append(n)
        self.db.kv_set(self.ORDER, out)
        return out

    def done_today(self, today: date) -> int:
        """Ticked today in Second Brain: its own items, and your reminders ticked in the app."""
        start = self._day_start(today)
        mine = self.external.done_records() if self.external else []
        return len(self._completed_since(start)) + sum(1 for r in mine if _ts(r.get("at")) >= start)

    def smart(self, today: date) -> dict[str, list[dict[str, Any]]]:
        t = today.isoformat()
        buckets: dict[str, list] = {"today": [], "upcoming": [], "waiting": [], "someday": []}
        choices = self._choices()
        for e in self._all_open(today):
            if e["category"] == "waiting":
                buckets["waiting"].append(e)
            elif not e["due"]:
                # groceries are not "someday"; one with a date still shows in Today or Upcoming
                if not self.shopping_of(e["list"], choices):
                    buckets["someday"].append(e)
            elif e["due"] <= t:
                buckets["today"].append(e)
            else:
                buckets["upcoming"].append(e)
        for k in buckets:
            buckets[k].sort(key=_by_due)
        return buckets

    def overview(self, today: date, collections: list[dict[str, Any]]) -> dict[str, Any]:
        smart = self.smart(today)
        titles = {"today": "Today", "upcoming": "Upcoming", "waiting": "Waiting On", "someday": "Someday"}
        hidden = self.hidden()
        choices = self._choices()
        rank = {n.lower(): i for i, n in enumerate(self.order())}
        everything = self._all_open(today)
        mine = []
        for c in (self.external.catalog() if self.external else []):
            if c["kind"] != "reminder":
                continue
            name = c["title"]
            inside = [e for e in everything if (e["list"] or "").lower() == name.lower()]
            mine.append({"name": name, "color": c.get("color"), "count": len(inside),
                         "from_messages": sum(1 for e in inside if e["from_label"]),
                         "shopping": self.shopping_of(name, choices), "hidden": self.is_hidden(name, hidden),
                         "system": self.is_system(name), "title": self.title_of(name)})
        # shopping lists first, then the order you set (A–Z until you do); never by how much is on them
        mine.sort(key=lambda m: (m["hidden"], not m["shopping"], rank.get(m["name"].lower(), len(rank)),
                                 m["title"].lower()))

        def faces(entries: list[dict]) -> list[dict]:
            out: list[dict] = []
            for e in entries:
                if e["person"] and e["person"] not in out:
                    out.append(e["person"])
            return out[:2]
        return {"smart": [{"key": k, "title": titles[k], "count": len(v), "overdue": sum(1 for e in v if e["late"]),
                           "people": faces(v) if k == "waiting" else []} for k, v in smart.items()],
                "mine": mine, "saved": collections, "done_today": self.done_today(today)}

    # ---- one of your lists --------------------------------------------------------------------------
    def aisle_of(self, title: str) -> str:
        key = norm(title) or title.lower()
        yours = self.db.kv_get(self.AISLE_YOURS, {}) or {}
        if key in yours:
            return yours[key]
        hit = aisle_by_keyword(title)
        if hit:
            return hit
        return (self.db.kv_get(self.AISLE_CACHE, {}) or {}).get(key) or "Other"

    def set_aisle(self, title: str, aisle: str) -> None:
        if aisle not in AISLES:
            raise ValueError(f"aisle must be one of: {', '.join(AISLES)}")
        yours = self.db.kv_get(self.AISLE_YOURS, {}) or {}
        yours[norm(title) or title.lower()] = aisle
        self.db.kv_set(self.AISLE_YOURS, yours)

    def detail(self, name: str, today: date) -> dict[str, Any] | None:
        cat = next((c for c in (self.external.catalog() if self.external else [])
                    if c["kind"] == "reminder" and c["title"].lower() == name.lower()), None)
        if not cat:
            return None
        name = cat["title"]
        inside = [e for e in self._all_open(today) if (e["list"] or "").lower() == name.lower()]
        shopping = self.shopping_of(name)
        sections: list[dict[str, Any]] = []
        if shopping:
            by: dict[str, list] = {}
            for e in inside:
                e["aisle"] = self.aisle_of(e["title"])
                by.setdefault(e["aisle"], []).append(e)
            for a in AISLES:
                if by.get(a):
                    sections.append({"title": a, "entries": sorted(by[a], key=lambda e: e["title"].lower())})
        elif inside:
            sections.append({"title": None, "entries": sorted(inside, key=lambda e: (
                (e["due"] or "9999") + (e["due_time"] or ""), e["title"].lower()))})
        since, start = self._day_start(today - timedelta(days=2)), self._day_start(today)
        checked = [{"item_id": r["item_id"], "apple_id": None, "title": r["title"].split(" · ")[0],
                    "at": r["completed_at"]}
                   for r in self._completed_since(since, "AND kind='reminder'")
                   if (json.loads(r["state"] or "{}").get("list") or "").lower() == name.lower()]
        # your own reminders ticked in the app (one ticked in Reminders itself leaves no record)
        checked += [{"item_id": None, "apple_id": r["apple_id"], "title": r.get("title") or "", "at": r["at"]}
                    for r in (self.external.done_records() if self.external else [])
                    if (r.get("list") or "").lower() == name.lower() and _ts(r.get("at")) >= since]
        checked = sorted(checked, key=lambda c: _ts(c["at"]), reverse=True)[:30]
        for c in checked:
            c["today"] = _ts(c["at"]) >= start   # "In Cart" today, "Bought Earlier" before
        return {"name": name, "title": self.title_of(name), "color": cat.get("color"), "shopping": shopping,
                "system": self.is_system(name), "count": len(inside), "hidden": self.is_hidden(name),
                "sections": sections, "checked": checked, "aisles": AISLES if shopping else []}

    def duplicate_of(self, name: str, title: str) -> dict[str, Any] | None:
        key = norm(title)
        if not key:
            return None
        for e in self._all_open():
            if (e["list"] or "").lower() == name.lower():
                other = norm(e["title"])
                if other == key or (len(key) > 3 and (f" {key} " in f" {other} " or f" {other} " in f" {key} ")):
                    return e
        return None

    def classify_soon(self) -> None:
        if getattr(self, "_classifying", None) and not self._classifying.done():
            return
        try:
            self._classifying = asyncio.get_running_loop().create_task(self.classify())
        except RuntimeError:
            pass

    async def classify(self, limit: int = 40) -> int:
        """Background: your model sorts shopping items the keyword map didn't know into aisles."""
        if self.llm is None or not hasattr(self.llm, "complete_json"):
            return 0
        cache = self.db.kv_get(self.AISLE_CACHE, {}) or {}
        yours = self.db.kv_get(self.AISLE_YOURS, {}) or {}
        todo = []
        choices = self._choices()
        for e in self._all_open():
            if not self.shopping_of(e["list"], choices):
                continue
            k = norm(e["title"]) or e["title"].lower()
            if k in cache or k in yours or aisle_by_keyword(e["title"]):
                continue
            todo.append((k, e["title"]))
        todo = list(dict(todo).items())[:limit]
        if not todo:
            return 0
        schema = {"type": "object", "additionalProperties": False, "required": ["aisles"],
                  "properties": {"aisles": {"type": "array", "items": {"type": "string", "enum": AISLES}}}}
        msgs = [{"role": "system", "content": "Put each grocery/shopping item in the store aisle it's usually found "
                                              f"in. Aisles: {', '.join(AISLES)}. Reply with JSON {{\"aisles\": [...]}} "
                                              "in the same order as the items."},
                {"role": "user", "content": "\n".join(f"{i + 1}. {t}" for i, (_, t) in enumerate(todo))}]
        try:
            raw = await self.llm.complete_json(msgs, schema, "aisles")
            got = json.loads(re.sub(r"<think>.*?</think>", "", raw or "", flags=re.S)).get("aisles") or []
        except Exception as e:  # noqa: BLE001 — "Other" until next time
            log.warning("aisles: %r", e)
            return 0
        for (k, _), a in zip(todo, got):
            if a in AISLES:
                cache[k] = a
        self.db.kv_set(self.AISLE_CACHE, cache)
        return len(got)

    # ---- saved things as cards ------------------------------------------------------------------------
    def previews(self) -> dict[str, dict]:
        return dict(self.db.kv_get(PREVIEW_KEY, {}) or {})

    async def fill_previews(self, urls: list[str], budget: float = 4.0, max_new: int = 6) -> None:
        """Title, picture and site for links (Open Graph), cached; a slow site just gets no picture."""
        have = self.previews()
        todo = [u for u in dict.fromkeys(urls) if u and u.startswith("http") and u not in have][:max_new]
        if not todo:
            return

        async def one(u: str) -> tuple[str, dict]:
            try:
                html = await (self._fetch(u) if self._fetch else _get(u))
            except Exception:  # noqa: BLE001
                html = None
            return u, parse_og(html or "", u)
        try:
            got = await asyncio.wait_for(asyncio.gather(*(one(u) for u in todo)), timeout=budget)
        except asyncio.TimeoutError:
            got = []
        for u, meta in got:
            have[u] = meta
        self.db.kv_set(PREVIEW_KEY, dict(list(have.items())[-800:]))

    def saved_cards(self, key: str, people: dict | None = None) -> list[dict[str, Any]]:
        prev = self.previews()
        people = self._people() if people is None else people
        label = next((c.label for c in self.cfg.collections if c.key == key), key)
        out = []
        for r in self.db.all("""SELECT * FROM items WHERE collection=? AND status IN ('planned','active')
                                ORDER BY created_at DESC LIMIT 200""", (key,)):
            it = self.items._decode(r)
            st = it["state"]
            url = st.get("url")
            meta = prev.get(url or "", {})
            ev = self.db.one("SELECT sender_label, is_from_me, text, received_at FROM events WHERE event_id=?",
                             (it.get("origin_event_id"),)) if it.get("origin_event_id") else None
            who = None if not ev or ev["is_from_me"] else ev["sender_label"]
            quote = " ".join((ev["text"] or "").split())[:140] if ev else None
            out.append({"item_id": it["item_id"], "title": it["title"].split(" · ")[0], "url": url,
                        "image": meta.get("image"), "site": meta.get("site") or (urlparse(url).netloc.removeprefix("www.")
                                                                               if url else None),
                        "link_title": meta.get("title"), "who": who, "person": it.get("person"),
                        "quote": quote, "at": it["created_at"], "status": st.get("saved_status") or "want",
                        "notes": st.get("my_notes"),
                        # who sent it and who it is for, with their photos (None = not one of your people)
                        "who_ref": people.get(who) if who else None,
                        "person_ref": people.get(it.get("person")) if it.get("person") not in (None, "Me") else None,
                        "quote_short": quote_short(ev["text"]) if ev else None,
                        "collection": key, "collection_label": label})
        return out

    def all_saved(self) -> list[dict[str, Any]]:
        people = self._people()
        return [c for col in self.cfg.collections for c in self.saved_cards(col.key, people)]


def _by_due(e: dict[str, Any]) -> tuple[str, str]:
    return (e["due"] or "9999") + (e["due_time"] or "99:99"), e["title"].lower()


def parse_og(html: str, url: str) -> dict[str, str | None]:
    def meta(*names: str) -> str | None:
        for n in names:
            m = re.search(r'<meta[^>]+(?:property|name)=["\']' + re.escape(n) + r'["\'][^>]*content=["\']([^"\']+)',
                          html, re.I) or re.search(r'<meta[^>]+content=["\']([^"\']+)["\'][^>]*(?:property|name)=["\']'
                                                   + re.escape(n) + r'["\']', html, re.I)
            if m:
                return unescape(m.group(1)).strip()
        return None
    title = meta("og:title", "twitter:title")
    if not title:
        m = re.search(r"<title[^>]*>(.*?)</title>", html, re.I | re.S)
        title = unescape(m.group(1)).strip()[:200] if m else None
    image = meta("og:image", "twitter:image")
    if image and image.startswith("/"):
        p = urlparse(url)
        image = f"{p.scheme}://{p.netloc}{image}"
    return {"title": title, "image": image, "site": meta("og:site_name") or urlparse(url).netloc.removeprefix("www.")}


async def _get(url: str) -> str | None:
    import httpx
    async with httpx.AsyncClient(timeout=4, follow_redirects=True,
                                 headers={"User-Agent": "Mozilla/5.0 (link preview)"}) as c:
        r = await c.get(url)
        if r.status_code != 200 or "html" not in r.headers.get("content-type", ""):
            return None
        return r.text[:300_000]
