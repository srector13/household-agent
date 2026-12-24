"""Second Brain as an MCP connector (brain ≥ 0.30): Meta's Muse (and your glasses), Claude, or any assistant
that takes a remote MCP server can read your day, add things and ask about what's saved.

Streamable HTTP, stateless, JSON responses: `POST /mcp/<token>` (or `POST /mcp` with
`Authorization: Bearer <token>`). The token is the only key — the dashboard password isn't involved and
the connector reaches nothing else of the brain. Tools call the brain's own /api/v1 in-process, so they
behave exactly like the app.

To reach it from the internet (Muse connects from Meta's cloud), publish only this path with Tailscale
Funnel on its own port — see docs/CONNECTOR.md.

Settings (connector.*): enabled, allow_changes (capture / add to a list / tick off), allow_ask (Ask and
people). Reading the day and the to-do list is always on while it's enabled.
"""
from __future__ import annotations

import json
import re
import secrets
from datetime import date, datetime, timedelta
from typing import Any, Awaitable, Callable
from urllib.parse import quote

from . import __version__

PROTOCOLS = ("2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05")
TOKEN_KEY, USE_KEY = "connector_token", "connector_use"

Call = Callable[..., Awaitable[tuple[int, Any]]]   # call(method, path, json=None) -> (status, body)


class ToolError(Exception):
    """Shown to the assistant as the tool's answer (isError), not a protocol error."""


def _schema(props: dict[str, Any] | None = None, required: list[str] | None = None) -> dict[str, Any]:
    return {"type": "object", "properties": props or {}, "required": required or [], "additionalProperties": False}


TOOLS: list[dict[str, Any]] = [
    {"name": "get_day", "scope": "read", "title": "What's on my day",
     "description": "The user's day from Second Brain: events with times and places, reminders (overdue first, "
                    "then by time) and to-dos with no time. Use for 'what's on my day', 'what's next', "
                    "'what do I have tomorrow'.",
     "inputSchema": _schema({"day": {"type": "string", "description": "today (default), tomorrow, or YYYY-MM-DD"}}),
     "annotations": {"readOnlyHint": True, "openWorldHint": False}},
    {"name": "list_todos", "scope": "read", "title": "Open to-dos",
     "description": "Every open reminder for today plus loose to-dos with no date, each with its id.",
     "inputSchema": _schema(), "annotations": {"readOnlyHint": True, "openWorldHint": False}},
    {"name": "capture", "scope": "changes", "title": "Tell Second Brain",
     "description": "Hand Second Brain something to remember, exactly as the user said it — 'remind me to call "
                    "the plumber tomorrow at 9', 'dentist for Emma Friday at 3', 'Nick wants a Kindle for his "
                    "birthday'. It turns it into reminders, events or notes with its usual rules; unsure ones wait "
                    "for the user's review.",
     "inputSchema": _schema({"text": {"type": "string", "description": "What the user said, in their words"}},
                            ["text"]),
     "annotations": {"readOnlyHint": False, "destructiveHint": False, "openWorldHint": False}},
    {"name": "add_to_list", "scope": "changes", "title": "Add to a list",
     "description": "Add items to one of the user's Reminders lists (e.g. Groceries). Items already on the list "
                    "are skipped.",
     "inputSchema": _schema({"list": {"type": "string", "description": "List name, e.g. Groceries"},
                             "items": {"type": "array", "items": {"type": "string"}, "minItems": 1}},
                            ["list", "items"]),
     "annotations": {"readOnlyHint": False, "destructiveHint": False, "openWorldHint": False}},
    {"name": "complete_todo", "scope": "changes", "title": "Tick off a to-do",
     "description": "Mark one open to-do done, by its id from list_todos or by (part of) its title. If several "
                    "match, nothing is changed and the matches are returned to choose from.",
     "inputSchema": _schema({"todo": {"type": "string", "description": "The to-do's id or words from its title"}},
                            ["todo"]),
     "annotations": {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": True, "openWorldHint": False}},
    {"name": "ask", "scope": "ask", "title": "Ask Second Brain",
     "description": "Answer a question from what Second Brain has saved — messages, notes, gift ideas, people's "
                    "details ('what size ring does my wife wear', 'what did Nick ask me about').",
     "inputSchema": _schema({"question": {"type": "string"},
                             "person": {"type": "string", "description": "Optional: limit to one person"}},
                            ["question"]),
     "annotations": {"readOnlyHint": True, "openWorldHint": False}},
    {"name": "about_person", "scope": "ask", "title": "About a person",
     "description": "What Second Brain knows about someone: relationship, upcoming dates (birthdays), what the user "
                    "promised them, what they're waiting on, open to-dos for them.",
     "inputSchema": _schema({"name": {"type": "string"}}, ["name"]),
     "annotations": {"readOnlyHint": True, "openWorldHint": False}},
]


def _time(iso: str | None) -> str:
    try:
        return datetime.fromisoformat(iso).strftime("%-I:%M %p") if iso else ""
    except ValueError:
        return ""


def _hhmm(s: str | None) -> str:
    try:
        return datetime.strptime(s, "%H:%M").strftime("%-I:%M %p") if s else ""
    except ValueError:
        return ""


def _words(s: str) -> set[str]:
    return {w for w in re.findall(r"[a-z0-9']+", s.lower()) if len(w) > 1}


class Connector:
    def __init__(self, cfg, db, call: Call):
        self.cfg, self.db, self.call = cfg, db, call

    # ---- access ---------------------------------------------------------------------------------
    def token(self) -> str:
        t = self.db.kv_get(TOKEN_KEY)
        if not t:
            t = secrets.token_urlsafe(24)
            self.db.kv_set(TOKEN_KEY, t)
        return t

    def rotate(self) -> str:
        self.db.kv_set(TOKEN_KEY, None)
        return self.token()

    def allows(self, token: str | None) -> bool:
        return bool(self.cfg.connector.enabled and token and secrets.compare_digest(token, self.token()))

    def public_base(self) -> str | None:
        """Where Muse reaches it: connector.public_url, else the brain's https name on port 8443 (Funnel)."""
        if self.cfg.connector.public_url:
            return self.cfg.connector.public_url.rstrip("/")
        pub = (self.cfg.dashboard.public_url or "").rstrip("/")
        if pub.startswith("https://"):
            host = pub[len("https://"):].split("/")[0].split(":")[0]
            return f"https://{host}:8443"
        return None

    def status(self) -> dict[str, Any]:
        base = self.public_base()
        use = self.db.kv_get(USE_KEY) or {}
        return {
            "enabled": self.cfg.connector.enabled, "allow_changes": self.cfg.connector.allow_changes,
            "allow_ask": self.cfg.connector.allow_ask,
            "url": f"{base}/mcp/{self.token()}" if base else None,
            "needs_https": base is None,
            "funnel_command": "tailscale funnel --bg --https=8443 --set-path=/mcp http://127.0.0.1:8080/mcp",
            "tools": [t["title"] for t in self.tools()],
            "last_used_at": use.get("at"), "last_tool": use.get("tool"), "calls": use.get("calls", 0),
        }

    def tools(self) -> list[dict[str, Any]]:
        c = self.cfg.connector
        ok = {"read"} | ({"changes"} if c.allow_changes else set()) | ({"ask"} if c.allow_ask else set())
        return [t for t in TOOLS if t["scope"] in ok]

    # ---- JSON-RPC ---------------------------------------------------------------------------------
    async def handle(self, msg: Any) -> Any:
        """One JSON-RPC message (or a batch) → the response(s); None for notifications."""
        if isinstance(msg, list):
            out = [r for r in [await self.handle(m) for m in msg] if r is not None]
            return out or None
        if not isinstance(msg, dict) or msg.get("jsonrpc") != "2.0" or not isinstance(msg.get("method"), str):
            return _error(None if not isinstance(msg, dict) else msg.get("id"), -32600, "Invalid request")
        mid, method, params = msg.get("id"), msg["method"], msg.get("params") or {}
        if "id" not in msg:   # a notification (initialized, cancelled…): nothing to answer
            return None
        try:
            if method == "initialize":
                want = params.get("protocolVersion")
                return _ok(mid, {
                    "protocolVersion": want if want in PROTOCOLS else PROTOCOLS[0],
                    "capabilities": {"tools": {"listChanged": False}},
                    "serverInfo": {"name": "second-brain", "title": self.cfg.dashboard.app_name, "version": __version__},
                    "instructions": "Second Brain is the user's household assistant: their calendar, reminders, "
                                    "lists and what they've saved from messages. Answer briefly — the user may be "
                                    "listening on glasses.",
                })
            if method == "ping":
                return _ok(mid, {})
            if method == "tools/list":
                return _ok(mid, {"tools": [{k: v for k, v in t.items() if k != "scope"} for t in self.tools()]})
            if method == "tools/call":
                return _ok(mid, await self._call_tool(params.get("name"), params.get("arguments") or {}))
            if method in ("resources/list", "prompts/list"):
                return _ok(mid, {method.split("/")[0]: []})
            return _error(mid, -32601, f"Method not found: {method}")
        except Exception as e:  # noqa: BLE001 — never leak a stack trace to the client
            return _error(mid, -32603, f"Internal error: {type(e).__name__}")

    async def _call_tool(self, name: Any, args: dict[str, Any]) -> dict[str, Any]:
        tool = next((t for t in self.tools() if t["name"] == name), None)
        if tool is None:
            return _text(f"Unknown or turned-off tool: {name}", error=True)
        use = self.db.kv_get(USE_KEY) or {}
        self.db.kv_set(USE_KEY, {"at": datetime.now(self.cfg.tz).isoformat(), "tool": name,
                                 "calls": int(use.get("calls", 0)) + 1})
        try:
            return _text(await getattr(self, f"t_{name}")(**args))
        except ToolError as e:
            return _text(str(e), error=True)
        except TypeError:
            return _text(f"Wrong arguments for {name}.", error=True)

    async def _get(self, path: str) -> Any:
        status, body = await self.call("GET", path)
        if status >= 400:
            raise ToolError(_detail(body) or f"Second Brain answered {status}.")
        return body

    async def _post(self, path: str, body: dict[str, Any]) -> Any:
        status, out = await self.call("POST", path, body)
        if status >= 400:
            raise ToolError(_detail(out) or f"Second Brain answered {status}.")
        return out

    # ---- tools ------------------------------------------------------------------------------------
    async def t_get_day(self, day: str = "today") -> str:
        today = datetime.now(self.cfg.tz).date()
        d = (day or "today").strip().lower()
        try:
            when = today if d == "today" else today + timedelta(days=1) if d == "tomorrow" else date.fromisoformat(d)
        except ValueError:
            raise ToolError("day must be today, tomorrow or YYYY-MM-DD") from None
        t = await self._get(f"/api/v1/timeline?day={when.isoformat()}")
        head = when.strftime("%A, %B %-d")
        lines: list[str] = []
        for e in t.get("all_day") or []:
            lines.append(f"• All day: {e['title']}")
        for e in t.get("entries") or []:
            if e.get("done"):
                continue
            if e["kind"] == "event":
                if e.get("past"):
                    continue
                where = f" ({e['location'].split(',')[0]})" if e.get("location") else ""
                lines.append(f"• {_time(e.get('start'))} {e['title']}{where}")
            elif e.get("late"):
                lines.append(f"• Overdue: {e['title']}")
            elif e.get("due_time") and not e.get("carried"):
                lines.append(f"• {_hhmm(e['due_time'])} {e['title']} (reminder)")
            else:
                lines.append(f"• Anytime: {e['title']}")
        if not lines:
            return f"{head}: nothing on the calendar or reminders."
        return f"{head}:\n" + "\n".join(lines)

    async def t_list_todos(self) -> str:
        w = await self._get("/api/v1/widget")
        todos = w.get("todos") or []
        if not todos:
            return "No open to-dos."
        rows = []
        for e in todos:
            when = "overdue" if e.get("late") else _hhmm(e.get("due_time")) if e.get("due_time") and not e.get("carried") else ""
            rows.append(f"• {e['title']}" + (f" — {when}" if when else "") + f"  [id: {e['id']}]")
        more = (w.get("counts") or {}).get("faded") or 0
        return "\n".join(rows) + (f"\n(+{more} older ones others are handling)" if more else "")

    async def t_capture(self, text: str) -> str:
        text = " ".join(str(text).split())
        if not text:
            raise ToolError("Nothing to capture.")
        r = await self._post("/api/capture", {"text": text, "sync": True})
        result = r.get("result") or r.get("status")
        if result == "needs_review":
            return f"Got it — “{text}” is waiting for your review in Second Brain."
        if result == "skipped":
            return f"Second Brain didn't find anything to do in “{text}”."
        return f"Got it — Second Brain is adding “{text}”."

    async def t_add_to_list(self, list: str, items: list[str]) -> str:  # noqa: A002 — the tool's argument name
        overview = await self._get("/api/v1/lists")
        names = [m["name"] for m in overview.get("mine") or []]
        want = str(list).strip().lower()
        name = next((n for n in names if n.lower() == want), None) or next(
            (n for n in names if want in n.lower() or n.lower() in want), None)
        if not name:
            raise ToolError(f"There's no list called {list}. Lists: {', '.join(names) or 'none'}.")
        added, already = [], []
        for it in items or []:
            it = " ".join(str(it).split())
            if not it:
                continue
            r = await self._post(f"/api/v1/lists/mine/{quote(name, safe='')}/items", {"title": it})
            (already if r.get("status") == "merged" else added).append(it)
        parts = []
        if added:
            parts.append(f"Added {', '.join(added)} to {name}.")
        if already:
            parts.append(f"Already on {name}: {', '.join(already)}.")
        return " ".join(parts) or "Nothing to add."

    async def t_complete_todo(self, todo: str) -> str:
        w = await self._get("/api/v1/widget")
        todos = (w.get("todos") or []) + (w.get("faded") or [])
        q = str(todo).strip()
        hit = [e for e in todos if e["id"] == q]
        if not hit:
            words = _words(q)
            scored = [(len(words & _words(e["title"])), e) for e in todos]
            best = max((s for s, _ in scored), default=0)
            hit = [e for s, e in scored if best and s == best and s >= max(1, (len(words) + 1) // 2)]
        if not hit:
            raise ToolError(f"No open to-do matches “{q}”.")
        if len(hit) > 1:
            raise ToolError("Several match — which one? " + "; ".join(f"{e['title']} [id: {e['id']}]" for e in hit[:5]))
        e = hit[0]
        if e.get("item_id"):
            await self._post(f"/api/items/{quote(e['item_id'], safe='')}/done", {})
        elif e.get("apple_id"):
            await self._post(f"/api/v1/apple/{quote(e['apple_id'], safe='')}/done", {"done": True})
        else:
            raise ToolError("That one can't be ticked off from here.")
        return f"Done: {e['title']}."

    async def t_ask(self, question: str, person: str | None = None) -> str:
        body: dict[str, Any] = {"question": str(question)}
        if person:
            body["person"] = str(person)
        r = await self._post("/api/v1/ask", body)
        return r.get("answer") or "Second Brain doesn't have anything saved about that."

    async def t_about_person(self, name: str) -> str:
        roster = (await self._get("/api/v1/people")).get("people") or []
        want = str(name).strip().lower()
        p = next((x for x in roster if x["label"].lower() == want), None) or next(
            (x for x in roster if want in x["label"].lower() or want in (x.get("contact_name") or "").lower()), None)
        if not p:
            raise ToolError(f"Second Brain doesn't know anyone called {name}.")
        d = await self._get(f"/api/v1/people/{quote(p['key'], safe='')}")
        prof = d.get("profile") or {}
        out = [p["label"] + (f" — {prof['relationship']}" if prof.get("relationship") else "")]
        if prof.get("summary"):
            out.append(prof["summary"])
        for dt in (d.get("coming_up") or [])[:3]:
            out.append(f"Coming up: {dt.get('title')}")
        for key, title in (("promises", "You promised"), ("waiting", "Waiting on them"), ("todos", "To-dos")):
            items = [i["title"].split(" · ")[0] for i in (d.get(key) or [])[:4]]
            if items:
                out.append(f"{title}: {'; '.join(items)}")
        if prof.get("gift_likes"):
            out.append("Gift ideas: " + ", ".join(prof["gift_likes"][:5]))
        return "\n".join(out)


def _ok(mid: Any, result: dict[str, Any]) -> dict[str, Any]:
    return {"jsonrpc": "2.0", "id": mid, "result": result}


def _error(mid: Any, code: int, message: str) -> dict[str, Any]:
    return {"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}}


def _text(text: str, error: bool = False) -> dict[str, Any]:
    return {"content": [{"type": "text", "text": text}], "isError": error}


def _detail(body: Any) -> str | None:
    if isinstance(body, dict):
        return body.get("detail") or body.get("error")
    return None


def parse(raw: bytes) -> Any:
    try:
        return json.loads(raw or b"null")
    except ValueError:
        return None
