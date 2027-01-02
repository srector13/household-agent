"""JSON API for the native iPhone app (/api/v1/...).

The web dashboard renders HTML on the server; the app needs the same screens as data. Every
endpoint returns small, flat, stable shapes (no internal rows), so the Swift side can decode them
strictly. Actions reuse the existing endpoints (/api/items/..., /actions/..., /api/today/...).
"""
from __future__ import annotations

import asyncio
import json
from datetime import date, datetime, time, timedelta, timezone
from typing import Any, Callable

import base64
import hashlib

from fastapi import APIRouter, Body, Depends, HTTPException
from pydantic import BaseModel, Field

from .gate import normalize_handle
from .config import MAIL_PROVIDERS, MailAccount
from .pipeline import ActionError
from .people import AvatarIn, AvatarReport
from .settings import SettingsError
from .timeline import Timeline

from . import __version__
from . import models as m
from . import views
from .home import home as build_home


def _why(e: Exception) -> str:
    """The human part of a pydantic validation error."""
    errs = getattr(e, "errors", None)
    if callable(errs):
        try:
            return str(errs()[0]["msg"]).removeprefix("Value error, ")
        except Exception:  # noqa: BLE001
            pass
    return str(e)


class MailAccountIn(BaseModel):
    provider: str = "other"
    name: str | None = None
    username: str = Field(min_length=3, max_length=200)
    password: str | None = Field(None, max_length=200)
    host: str | None = None
    port: int | None = None
    folders: list[str] | None = None
    test: bool = True                       # log in once before saving


class MailAccountPatch(BaseModel):
    enabled: bool | None = None
    name: str | None = None
    password: str | None = None
    folders: list[str] | None = None


class ItemPatch(BaseModel):
    title: str | None = Field(None, max_length=300)
    person: str | None = Field(None, max_length=80)
    notes: str | None = Field(None, max_length=2000)
    repeat: dict | None = None          # {"freq", "interval"}; explicit null = stop repeating
    short_title: str | None = Field(None, max_length=40)   # for the Lock Screen widgets; ""/null = automatic
    outdoor: bool | None = None         # weather-sensitive? null = let the model decide


class StepsBody(BaseModel):
    toggle: int | None = None
    add: str | None = Field(None, max_length=200)
    remove: int | None = None
    set: list[str] | None = Field(None, max_length=30)


class RenameBody(BaseModel):
    to: str = Field(min_length=1, max_length=80)


class PhotoBody(BaseModel):
    photo: str = Field(min_length=8, max_length=400_000)


class MeBody(BaseModel):
    name: str | None = Field(None, max_length=80)
    photo: str | None = Field(None, max_length=400_000)
    remove_photo: bool = False


class AskBody(BaseModel):
    question: str = Field(min_length=1, max_length=500)
    person: str | None = None     # a person's key: answer only from what's about them


class ListAddBody(BaseModel):
    title: str = Field(..., min_length=1, max_length=200)
    force: bool = False             # add even though it looks like one that's already there


class AisleBody(BaseModel):
    title: str = Field(..., min_length=1)
    aisle: str


CHECKIN_VERB = {"call": "Call", "text": "Text", "reply": "Reply to"}


class CheckinBody(BaseModel):
    due: str | None = None          # YYYY-MM-DD (default today)
    due_time: str | None = None     # HH:MM (default: none)
    how: str = "call"               # call | text | reply


class NudgeBody(BaseModel):
    id: str = Field(..., min_length=3, max_length=200)   # the attention entry's "id" (e.g. "checkin:mom")
    action: str = Field(..., pattern="^(snooze|dismiss|clear)$")
    days: int | None = Field(None, ge=1, le=365)          # snooze only (default 1)


class APNsDevice(BaseModel):
    token: str = Field(min_length=32, max_length=400)
    bundle_id: str = Field(min_length=3, max_length=200)
    env: str = "production"
    name: str | None = None


class ProposalEdit(BaseModel):
    person: str | None = Field(None, max_length=80)
    title: str | None = Field(None, max_length=300)


class ApproveBody(BaseModel):
    event_id: str
    edits: dict[str, ProposalEdit] = Field(default_factory=dict)


class SourceToggle(BaseModel):
    kind: str = Field(pattern="^(calendar|list)$")
    name: str = Field(min_length=1, max_length=200)
    shown: bool


class AppleDone(BaseModel):
    done: bool = True


class AppleMove(BaseModel):
    due: str | None = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")   # None = no date
    due_time: str | None = Field(default=None, pattern=r"^\d{1,2}:\d{2}$")


class NewPerson(BaseModel):
    name: str | None = Field(default=None, max_length=120)
    label: str = Field(min_length=1, max_length=60)
    handle: str = Field(min_length=3, max_length=120)
    photo: str | None = Field(default=None, max_length=400_000)   # base64 JPEG
    is_me: bool = False

STATUS_LABEL = {
    m.DONE: "Done", m.QUEUED: "Queued", m.RECEIVED: "Processing", m.SKIPPED: "Skipped",
    m.NEEDS_REVIEW: "Needs review", m.FAILED: "Failed", m.REJECTED: "Rejected", m.UNDOING: "Undoing",
    m.UNDONE: "Undone",
}
STEP_LABEL = {
    "ingest": "Received", "allowlist": "Allowlist", "gate": "Gate", "extract": "LLM extraction",
    "extract_error": "LLM error", "plan": "Planner", "queue": "Queued for Mac", "command_sent": "Sent to Mac",
    "command_result": "Mac result", "review": "Review", "aliases": "Known names", "undo": "Undo", "retry": "Retry", "edit": "Edited",
}


_PROPOSAL_NOUN = {"create_reminder": "a to-do", "create_event": "an event"}


def _unsure(proposals: list[dict[str, Any]]) -> str:
    """"confidence 0.55 < 0.75", said plainly for what is being proposed."""
    nouns = set()
    for p in proposals:
        if p.get("collection_key") == "gift_ideas":
            nouns.add("a gift idea")
        elif p.get("collection_key"):
            nouns.add("something to save")
        else:
            nouns.add(_PROPOSAL_NOUN.get(p.get("op") or "", ""))
    noun = nouns.pop() if len(nouns) == 1 else ""
    return f"Not sure this is {noun}" if noun else "Not sure about this one"


_REASON_WORDS = (("check who this gift is for", "Check who this gift is for"),
                 ("is in the past", "The date is in the past"),
                 ("actions in one message", "A lot in one message"),
                 ("invalid date/time", "Couldn’t read the date"),
                 ("invalid start/end", "Couldn’t read the time"),
                 ("event has no start", "No start time"),
                 ("unknown or disabled collection", "Not sure where to save this"),
                 ("refers to an item I can't find", "Can’t find what this changes"))


def reasons_text(reasons: list[str], proposals: list[dict[str, Any]]) -> str | None:
    """Why a message is waiting for review, in plain words for every client ("Not sure this is a to-do").

    The planner's own wording ("confidence 0.55 < 0.75", "Kindle: check who this gift is for") stays in
    `reasons` for the Activity trace; this is what a card shows. None when there is nothing to say."""
    out: list[str] = []
    for r in reasons:
        r = (r or "").strip()
        if not r:
            continue
        if r.startswith("confidence "):
            said = _unsure(proposals)
        else:
            said = next((words for mark, words in _REASON_WORDS if mark in r), r[:1].upper() + r[1:])
        if said not in out:
            out.append(said)
    return " · ".join(out) or None


def _iso(v: Any) -> str | None:
    if v is None:
        return None
    if isinstance(v, datetime):
        return v.isoformat()
    return str(v)


def _plain(v: Any) -> Any:
    """Round-trip through JSON so datetimes etc. become strings."""
    return json.loads(json.dumps(v, default=str))


def build_router(*, cfg, db, pipeline, daily, health, queue, external, people, weekly, focus, quick, shorts=None,
                 learning=None, profiles=None, weather=None,
                 settings, push, dash_auth: Callable, badge_count: Callable[[], int],
                 wake: Callable | None = None, bus=None, state=None, dist=None) -> APIRouter:
    r = APIRouter(prefix="/api/v1", dependencies=[Depends(dash_auth)])

    def mail_check(acct):
        from . import mail
        return mail.check_account(acct)
    items = pipeline.items
    timeline_builder = Timeline(cfg, db, items, external, people, shorts, weather)
    from .social import GROUPS, Social, _ts
    social = Social(cfg, db, people, items, profiles, external)
    social.shorts = shorts         # short titles on Needs Attention rows
    daily.social = social          # birthday heads-ups in the morning
    daily.shorts = shorts          # short titles so the morning notification fits more on the Lock Screen
    timeline_builder.social = social   # keep-in-touch cards in Plan my day
    from .lists import NO_STATUS, STATUSES, Lists
    lists = Lists(cfg, db, items, external, people, timeline_builder, getattr(pipeline, "llm", None))
    if state is not None:
        state.lists, state.social = lists, social

    def collection_label(key: str | None) -> str | None:
        if not key:
            return None
        c = next((c for c in cfg.collections if c.key == key), None)
        return c.label if c else key

    # ---- shapes ---------------------------------------------------------------------------------
    def item_dto(it: dict[str, Any] | None, *, with_log: bool = False, with_origin: bool = False) -> dict | None:
        if not it:
            return None
        st = it.get("state") or {}
        if isinstance(st, str):
            st = json.loads(st)
        out = {
            "id": it["item_id"], "title": it["title"], "kind": it["kind"],
            "category": it.get("category") or ("collection" if it.get("collection") else it["kind"] == "event" and "event" or "todo"),
            "collection": it.get("collection"), "collection_label": collection_label(it.get("collection")),
            "person": it.get("person") if it.get("person") not in ("Me",) else None,
            "status": it["status"],
            "due": st.get("due"), "due_time": st.get("due_time"),
            "start": st.get("start"), "end": st.get("end"), "all_day": bool(st.get("all_day")),
            "location": st.get("location"), "list": st.get("list") or st.get("calendar"),
            "section": st.get("section"), "tags": st.get("tags") or [], "url": st.get("url"),
            "first_step": st.get("first_step"), "steps": st.get("steps") or [],
            "steps_done": st.get("steps_done") or [], "repeat": st.get("repeat"),
            "notes": st.get("notes"), "my_notes": st.get("my_notes"),
            "short_title": shorts.for_item(it["title"], st) if shorts else st.get("short_title"),
            "tiny_title": shorts.tiny_for(it["title"], st) if shorts else None,
            "short_title_mine": bool(st.get("short_title")),
            "outdoor": (weather.is_outdoor(it["title"], st) if weather is not None
                        else st.get("outdoor") if isinstance(st.get("outdoor"), bool) else None),
            "origin_event_id": it.get("origin_event_id"),
            "created_at": it.get("created_at"), "updated_at": it.get("updated_at"),
            "completed_at": it.get("completed_at"),
        }
        if with_origin:
            ev = db.one("SELECT text, sender_label, received_at, is_from_me FROM events WHERE event_id=?",
                        (it.get("origin_event_id"),))
            out["origin"] = {"text": ev["text"], "sender": ev["sender_label"], "from_me": bool(ev["is_from_me"]),
                             "at": ev["received_at"]} if ev else None
        if with_log:
            out["log"] = [{"action": h["action"], "at": h["at"], "event_id": h["event_id"],
                           "detail": _describe_log(h["detail"])} for h in items.history(it["item_id"])]
        return out

    def apple_done_dto(r: dict[str, Any]) -> dict[str, Any]:
        """One of your own reminders that was ticked in the app, in an item's shape for Completed.
        `apple_id` says it is not one of Second Brain's: un-tick it with POST /apple/{id}/done."""
        short, tiny = shorts.forms(r.get("title") or "") if shorts else (None, None)
        return {"id": f"apple:{r['apple_id']}", "apple_id": r["apple_id"], "title": r.get("title") or "",
                "kind": "reminder", "category": "todo", "collection": None, "collection_label": None, "person": None,
                "status": "completed", "due": r.get("due"), "due_time": r.get("due_time"), "start": None, "end": None,
                "all_day": False, "location": None, "list": r.get("list"), "section": None, "tags": [], "url": None,
                "first_step": None, "steps": [], "steps_done": [], "repeat": None, "notes": None, "my_notes": None,
                "short_title": short, "tiny_title": tiny, "short_title_mine": False, "outdoor": None,
                "origin_event_id": None, "created_at": None, "updated_at": r.get("at"), "completed_at": r.get("at"),
                "origin": None, "log": []}

    def _describe_log(detail: Any) -> str | None:
        if not detail:
            return None
        if isinstance(detail, dict):
            if detail.get("changes"):
                return ", ".join(f"{k}: {v}" for k, v in detail["changes"].items() if k != "alert")
            if detail.get("via"):
                return f"via {detail['via']}"
            if detail.get("error"):
                return str(detail["error"])
            if detail.get("minutes"):
                return f"{detail['minutes']} min"
        return None

    def event_dto(e: dict[str, Any]) -> dict[str, Any]:
        ex = e.get("extraction")
        if isinstance(ex, str):
            ex = json.loads(ex) if ex else None
        actions = [{"type": a.get("type"), "title": a.get("title") or ""} for a in (ex or {}).get("actions", [])]
        return {
            "id": e["event_id"], "source": e["source"], "sender": e.get("sender_label") or e.get("sender_handle"),
            "sender_handle": e.get("sender_handle"), "from_me": bool(e.get("is_from_me")),
            "text": e["text"], "subject": e.get("subject"), "received_at": e["received_at"],
            "status": e["status"], "status_label": STATUS_LABEL.get(e["status"], e["status"]),
            "reason": e.get("reason"), "confidence": e.get("confidence"), "actions": actions,
            "photo": people.avatar_url(e.get("sender_handle")) or people.photo_for_label(e.get("sender_label")),
        }

    def agenda_dto(u: dict[str, Any]) -> dict[str, Any]:
        return {"title": u["title"], "when": _iso(u["when"]), "all_day": bool(u.get("all_day")),
                "kind": u.get("kind", "reminder"), "where": u.get("where"), "who": u.get("who"),
                "location": u.get("location"), "item_id": u.get("item_id"), "event_id": u.get("event_id"),
                "external": bool(u.get("external")), "apple_id": u.get("apple_id"), "color": u.get("color"),
                "late": bool(u.get("late"))}

    def person_dto(p: dict[str, Any]) -> dict[str, Any]:
        if "group_key" not in p and p.get("key") != "me":   # straight from the roster (after a rename, a new photo)
            p = social.annotate([p], datetime.now(cfg.tz))[0]
        return {"key": p["key"], "label": p["label"], "handle": p.get("handle"), "group": bool(p.get("group")),
                "photo": p.get("photo"), "contact_name": p.get("contact_name"), "mentioned": bool(p.get("mentioned")),
                "last": p.get("last"), "promises": p.get("promises", 0), "waiting": p.get("waiting", 0),
                "gifts": p.get("gifts", 0), "facts": p.get("facts", 0), "todos": p.get("todos", 0),
                # People v2 (0.24)
                "relationship": p.get("relationship"), "section": p.get("group_key"),
                "last_talked": p.get("last_talked"), "cadence_days": p.get("cadence_days"),
                "next_date": p.get("next_date"),
                # People v3 (0.32)
                "pinned": bool(p.get("pinned")), "pin_order": p.get("pin_order"),
                "between_you": p.get("between_you", 0), "relationship_short": p.get("relationship_short"),
                "section_label": p.get("section_label"), "can_message": bool(p.get("can_message")),
                "can_call": bool(p.get("can_call"))}

    def proposals(e: dict[str, Any]) -> list[dict[str, Any]]:
        out = []
        for c in db.commands_for_event(e["event_id"]):
            if c["generation"] != e["generation"] or c["status"] != "held":
                continue
            p, meta = c["payload"], c["meta"] or {}
            out.append({"command_id": c["command_id"], "op": c["op"],
                        "title": p.get("title") or meta.get("title") or "item",
                        "due": p.get("due"), "due_time": p.get("due_time"), "start": p.get("start"),
                        "all_day": bool(p.get("all_day")), "list": p.get("list") or p.get("calendar"),
                        "collection": collection_label(meta.get("collection")),
                        "collection_key": meta.get("collection"),
                        "person": meta.get("person") or (items.get(c["item_id"]) or {}).get("person"),
                        "summary": meta.get("summary"), "short_title": None, "tiny_title": None})
        if shorts is not None:
            shorts.annotate(out)
        return out

    def review_reasons(e: dict[str, Any]) -> list[str]:
        for t in reversed(db.get_trace(e["event_id"])):
            if t["step"] == "plan" and t["data"]:
                return list(t["data"].get("review_reasons") or [])
        return [e["reason"]] if e.get("reason") else []

    def review_entry(e: dict[str, Any]) -> dict[str, Any]:
        props, why = proposals(e), review_reasons(e)
        return {"event": event_dto(e), "proposals": props, "reasons": why, "reasons_text": reasons_text(why, props)}

    # ---- endpoints ------------------------------------------------------------------------------
    @r.get("/info")
    async def info():
        snap = health.snapshot(queue.depth())
        return {"app_name": cfg.dashboard.app_name, "version": __version__, "timezone": cfg.timezone,
                "now": datetime.now(cfg.tz).isoformat(), "badge": badge_count(),
                "review_count": db.one("SELECT COUNT(*) n FROM events WHERE status=?", (m.NEEDS_REVIEW,))["n"],
                "agent_online": bool(snap["agent"].get("online")), "llm_ok": bool(snap["llm"].get("reachable")),
                "public_url": cfg.dashboard.public_url or None,
                "morning_time": cfg.daily.morning_time, "evening_time": cfg.daily.evening_time,
                "apns": push.apns.configured, "me": me_dto(),
                "learned": learning.badge() if learning else None}

    @r.get("/home")
    async def home():
        h = build_home(db, cfg, daily, items, health.snapshot(queue.depth()), external)
        att = h["attention"]
        nxt = h["next"]
        picks = []
        for p in h["picks"]:
            it = items.get(p["item_id"])
            picks.append({"item_id": p["item_id"], "title": (it or {}).get("title") or p.get("title", ""),
                          "why": p.get("why"), "first_step": p.get("first_step"), "status": p["status"],
                          "kind": p["kind"], "category": (it or {}).get("category"),
                          "snoozed_to": p.get("snoozed_to")})
        return {
            "greeting": h["greeting"], "now": h["now"].isoformat(), "done_today": h["done_today"],
            "problems": h["problems"],
            "next": {"kind": nxt["kind"], "title": nxt["title"], "at": _iso(nxt["at"]), "end": _iso(nxt.get("end")),
                     "ongoing": nxt["ongoing"], "in": nxt["in"], "where": nxt.get("where"),
                     "event_id": nxt.get("event_id"), "item_id": nxt.get("item_id"), "color": nxt.get("color")}
            if nxt else None,
            "picks": picks, "picks_left": h["picks_left"],
            "before_morning": h["before_morning"], "evening": h["evening"], "morning_time": cfg.daily.morning_time,
            "attention": {
                "reviews": [{"event": event_dto(x["e"]), "titles": x["titles"]} for x in att["reviews"]],
                "followups": [item_dto(i) for i in att["followups"]],
                "late": [item_dto(i) for i in att["late"]],
                "failed": att["failed"], "count": att["count"],
            },
            "agenda": [agenda_dto(u) for u in h["agenda"]],
            "recent": [{"verb": x["verb"], "title": x["title"], "person": x["person"] if x["person"] != "Me" else None,
                        "kind": x["kind"], "category": x["category"], "collection": x["collection"],
                        "at": x["at"], "via": x["via"], "event_id": x["event_id"]} for x in h["recent"]],
            "weekly_count": len(weekly.stale()) if weekly.due() else 0,
        }

    @r.get("/today")
    async def today():
        day = daily.today()
        plan = daily.plan(day)
        picks = []
        for p in plan.get("picks", []):
            it = items.get(p["item_id"])
            picks.append({"item_id": p["item_id"], "title": (it or {}).get("title") or p.get("title", ""),
                          "why": p.get("why"), "first_step": p.get("first_step"),
                          "status": it["status"] if it else "gone", "kind": (it or {}).get("kind", "reminder"),
                          "category": (it or {}).get("category"), "snoozed_to": p.get("snoozed_to")})
        tomorrow = daily.plan(day + timedelta(days=1))
        chosen = tomorrow.get("preselected") or [s["item_id"] for s in tomorrow.get("suggested", [])]
        events = []
        for e in daily.events_on(day):
            st = e.get("state") or {}
            events.append({"title": e.get("title"), "start": st.get("start"), "end": st.get("end"),
                           "all_day": bool(st.get("all_day")), "where": st.get("location") or st.get("calendar"),
                           "external": not e.get("item_id") or bool(e.get("external"))})
        cands = []
        for c in daily.candidates(datetime.now(cfg.tz), limit=15):
            d = item_dto(c)
            d.update(why=c.get("why"), first_step=c.get("first_step") or d["first_step"])
            cands.append(d)
        return {"date": day.isoformat(), "summary": plan.get("summary"), "picks": picks,
                "done": [item_dto(i) for i in daily.done_on(day)], "events": events, "candidates": cands,
                "tomorrow_chosen": chosen, "tomorrow_locked": bool(tomorrow.get("preselected")),
                "morning_time": cfg.daily.morning_time, "evening_time": cfg.daily.evening_time,
                "evening_done": bool(plan.get("evening_at"))}

    @r.get("/plan")
    async def plan_cards():
        """Plan my day as cards: every loose to-do, best first, each with a suggested free time today."""
        now = datetime.now(cfg.tz)
        out = timeline_builder.plan_cards(now, daily.today(), daily.candidates(now, limit=500))
        return _plain(out)

    @r.get("/weekly")
    async def weekly_cards():
        return {"cards": weekly.stale(), "last": weekly.last(), "due": weekly.due()}

    @r.get("/people")
    async def people_list():
        """Everyone, annotated (relationship, section, last talked, next date), plus who needs attention."""
        now = datetime.now(cfg.tz)
        ppl = social.annotate(people.roster(), now, seed=True)
        return {"people": [person_dto(p) for p in ppl], "attention": social.attention(ppl, now),
                "sections": [{"key": k, "title": t} for k, t in GROUPS]}

    @r.get("/people/removed")
    async def people_removed():
        return {"removed": [{"label": r["label"], "key": r.get("key"), "at": r.get("at"), "watched": r.get("watched", False),
                             "untied": len(r.get("untied") or [])}
                            for r in sorted(people.removed(), key=lambda r: r.get("at") or "", reverse=True)]}

    @r.get("/people/{key}")
    async def person(key: str):
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        d = people.detail(p, items)
        now = datetime.now(cfg.tz)
        p = social.annotate([p], now)[0]
        moments, more = social.timeline_page(p)
        calls = [c for c in social.callbacks() if c["person"] == p["label"]]
        called = {c["item_id"] for c in calls}
        # every other open to-do: dated ones first, soonest first; then the undated, newest first
        rest = [i for i in d["todos"] if i["kind"] != "event" and i["item_id"] not in called]
        rest.sort(key=lambda i: (0, i["state"].get("due"), i["state"].get("due_time") or "") if i["state"].get("due")
                  else (1, "", ""))
        # a question you dismissed or snoozed in Needs Attention is not owed on their page either
        owed = p["owes_reply"]
        if owed and f"reply:{owed['event_id']}" in social.nudges(now.date()):
            owed = None
        extra = {"owes_reply": owed, "coming_up": social.coming_up(p, now),
                 "dates": social.dated(p, datetime.now(cfg.tz).date()), "timeline": moments, "timeline_more": more,
                 "gifts_given": [{"item_id": g["item_id"], "title": g["title"].split(" · ")[0], "at": g["completed_at"]}
                                 for g in social.gifts_given(p["label"])],
                 "callbacks": [{"item": item_dto(items.get(c["item_id"])), "at": c["at"], "handle": c["handle"],
                                "can_call": c["can_call"]} for c in calls],
                 "open_todos": [item_dto(i) for i in rest]}
        d["gifts"] = [item_dto(i, with_origin=True) for i in d["gifts"]]   # "Sarah said · Today"
        return {"person": person_dto(p), "profile": profile_dto(p["label"]), **extra, "gifts": d["gifts"],
                **{k: [item_dto(i) for i in d[k]] for k in ("promises", "waiting", "todos", "facts", "other", "done")},
                "messages": [{"event_id": x["event_id"], "text": x["text"], "from_me": bool(x["is_from_me"]),
                              "at": x["received_at"], "status": x["status"]} for x in reversed(d["messages"])]}

    @r.get("/people/{key}/timeline")
    async def person_timeline(key: str, before: str | None = None, limit: int = 20):
        """Older history ("Show Earlier"): the moments before `before`, a moment's `at`."""
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        if before:
            before = before.replace(" ", "+")   # a "+00:00" offset that was not escaped in the query
            try:
                datetime.fromisoformat(before)
            except ValueError:
                raise HTTPException(400, "before must be a timestamp") from None
        moments, more = social.timeline_page(p, max(1, min(limit, 100)), before)
        return {"timeline": moments, "more": more}

    @r.get("/items")
    async def items_list(tab: str = "todos", apple: bool = False):
        """`apple=1` (history only) adds your own reminders ticked in the app, and puts the newest first.
        Asked for, because those rows are not items: an older client would try to open them as one."""
        counts = {
            "todos": len(items.listing(statuses=("proposed", "planned", "active"), collection=None)),
            "collections": len(items.listing(statuses=("planned", "active"), collection=True)),
            "history": len(items.listing(statuses=("completed", "cancelled", "undone", "rejected", "failed", "deleted"))),
        }
        groups: list[dict[str, Any]] = []
        rows: list[dict] = []
        if tab == "collections":
            by: dict[str, dict[str, list]] = {}
            for it in items.listing(statuses=("planned", "active"), collection=True):
                by.setdefault(it["collection"], {}).setdefault(it["person"] or "Unassigned", []).append(
                    item_dto(it, with_origin=True))
            groups = [{"key": k, "label": collection_label(k), "people": [{"person": p, "items": v} for p, v in ps.items()]}
                      for k, ps in by.items()]
        elif tab == "history":
            rows = [item_dto(i, with_log=True, with_origin=True) for i in items.listing(
                statuses=("completed", "cancelled", "undone", "rejected", "failed", "deleted"), limit=200)]
            if apple:
                rows += [apple_done_dto(x) for x in external.done_records()]
                rows.sort(key=lambda i: _ts(i.get("completed_at") or i.get("updated_at")), reverse=True)
        else:
            tab = "todos"
            rows = [item_dto(i, with_log=True, with_origin=True)
                    for i in items.listing(statuses=("proposed", "planned", "active"), collection=None)]
        return {"tab": tab, "counts": counts, "items": rows, "groups": groups,
                "upcoming": [agenda_dto(u) for u in views.upcoming(db, cfg, 14)]}

    @r.get("/review")
    async def review():
        return {"items": [review_entry(e) for e in db.recent_events(limit=200, status=m.NEEDS_REVIEW)]}

    @r.get("/activity")
    async def activity(q: str | None = None, status: str | None = None, source: str | None = None, limit: int = 150):
        evs = views.search_events(db, q=q, status=status or None, source=source or None, limit=min(limit, 500))
        return {"events": [event_dto(e) for e in evs], "counts": views.status_counts(db),
                "failed_reads": len(pipeline.failed_reads(14)),
                "statuses": [{"key": k, "label": v} for k, v in STATUS_LABEL.items()]}

    @r.get("/activity/failed")
    async def failed_reads(days: int = 14):
        """Messages the model couldn't read in the last `days` (they can be read again)."""
        rows = pipeline.failed_reads(max(1, min(days, 90)))
        return {"count": len(rows), "days": days, "last_error": rows[-1]["last_error"] if rows else None}

    @r.post("/activity/retry-failed")
    async def retry_failed(body: dict = Body(default={})):
        """Read them all again with today's model; returns how many went back in the queue."""
        days = body.get("days", 14)
        if not isinstance(days, int) or not 1 <= days <= 90:
            raise HTTPException(400, "days must be 1–90")
        n = await pipeline.retry_failed(days)
        if bus and n:
            bus.publish({"type": "snapshot"})
        return {"ok": True, "retried": n}

    @r.get("/events/{event_id:path}")
    async def event_detail(event_id: str):
        ev = db.get_event(event_id)
        if not ev:
            raise HTTPException(404, "unknown event")
        cmds = db.commands_for_event(event_id)
        gen = [c for c in cmds if c["generation"] == ev["generation"]]
        can = {
            "approve": ev["status"] == m.NEEDS_REVIEW and any(c["status"] == "held" for c in gen),
            "reject": ev["status"] == m.NEEDS_REVIEW,
            "undo": any(c["status"] == "done" and not c["undo_of"] for c in gen) and ev["status"] not in (m.UNDONE, m.UNDOING),
            "retry": ev["status"] not in (m.UNDOING,),
        }
        trace = [{"step": t["step"], "label": STEP_LABEL.get(t["step"], t["step"]), "summary": _trace_summary(t["step"], t["data"]),
                  "duration_ms": t["duration_ms"], "at": t["created_at"]} for t in db.get_trace(event_id)]
        commands = [{"command_id": c["command_id"], "op": c["op"], "status": c["status"], "purpose": c.get("purpose"),
                     "title": c["payload"].get("title") or (c["meta"] or {}).get("title"), "error": c["error"],
                     "undo": bool(c["undo_of"]), "generation": c["generation"], "item_id": c.get("item_id")}
                    for c in cmds]
        its = [item_dto(i) for i in db.all("SELECT * FROM items WHERE origin_event_id=? ORDER BY seq", (event_id,))
               for i in [items._decode(i)]]
        ex = ev["extraction"]
        # Which model read it (brain ≥ 0.30 records it with every read).
        read = next((t["data"] for t in reversed(db.get_trace(event_id)) if t["step"] in ("extract", "extract_error")
                     and isinstance(t["data"], dict) and t["data"].get("model")), None)
        read_by = {"model": read["model"], "thinking": read.get("thinking")} if read else None
        return {"event": event_dto(ev), "context": ev["recent_context"], "can": can, "trace": trace, "read_by": read_by,
                "commands": commands, "items": its, "proposals": proposals(ev), "reasons": review_reasons(ev)
                if ev["status"] == m.NEEDS_REVIEW else [],
                "reasoning": (ex or {}).get("reasoning_brief"), "prompt_version": ev.get("prompt_version"),
                "extraction": json.dumps(ex or {"actionable": True, "actions": [], "confidence": 1.0,
                                                 "reasoning_brief": "added manually"}, indent=2, ensure_ascii=False),
                "last_error": ev.get("last_error")}

    @r.get("/system")
    async def system():
        snap = health.snapshot(queue.depth())
        ov = views.overview(db, cfg, snap)
        return _plain({
            "version": __version__, "health": snap, "today": ov["today"], "review": ov["review"],
            "failed_24h": ov["failed_24h"], "funnel": ov["funnel"], "latency": ov["latency"], "daily": ov["daily"],
            "alerts": db.all("SELECT kind, message, delivered, created_at FROM alerts ORDER BY id DESC LIMIT 30"),
            "commands": [{"command_id": c["command_id"], "op": c["op"], "status": c["status"],
                          "title": c["payload"].get("title"), "sender": c.get("sender_label"), "created_at": c["created_at"]}
                         for c in views.open_commands(db)],
            "last_backup": db.kv_get("last_backup"), "db": views.db_info(db), "settings_version": settings.version,
            "push_devices": len(push.devices()),
        })

    @r.get("/notifications")
    async def notifications(after: int = 0, limit: int = 30):
        """What the brain would notify about (the same feed web push uses), for the app's local notifications."""
        rows = db.all("""SELECT id, kind, title, body, url, at FROM push_log WHERE id > ?
                         AND (skipped IS NULL OR skipped = 'no devices') ORDER BY id DESC LIMIT ?""",
                      (after, max(1, min(limit, 100))))
        last = db.one("SELECT MAX(id) n FROM push_log")["n"] or 0
        return {"items": list(reversed(rows)), "last_id": last, "badge": badge_count()}

    # ---- timeline (Today) ---------------------------------------------------------------------
    @r.get("/timeline")
    async def timeline(day: str | None = None):
        today = daily.today()
        try:
            d = date.fromisoformat(day) if day else today
        except ValueError:
            raise HTTPException(400, "day must be YYYY-MM-DD") from None
        out = timeline_builder.build(d, datetime.now(cfg.tz), today)
        first = db.recent_events(limit=200, status=m.NEEDS_REVIEW)
        out["banner"] = {"count": len(first), "entry": review_entry(first[0])} if first else None
        return _plain(out)

    @r.get("/move-options")
    async def move_options(apple_id: str | None = None, due_time: str | None = None):
        """The Move presets with no item: for your own reminders, which have no snooze-options of their own.

        The same rule as /api/items/{id}/snooze-options. Tomorrow and Next week keep the to-do's own time
        when it has one: pass `apple_id` (looked up in the Mac's snapshot) or `due_time` ("HH:MM")."""
        own = due_time or ((external.reminder(apple_id) or {}).get("due_time") if apple_id else None)
        try:
            opts = quick.move_options(item={"state": {"due_time": own}} if own else None)
        except ValueError:
            if due_time:
                raise HTTPException(400, "due_time must be HH:MM") from None
            own, opts = None, quick.move_options()
        return {"now": datetime.now(cfg.tz).isoformat(), "due_time": own, "options": opts}

    @r.get("/widget")
    async def widget():
        """The Home Screen widgets: the rest of today's schedule, plus to-dos with no time or no date."""
        out = timeline_builder.widget(datetime.now(cfg.tz), daily.today())
        out["review"] = db.one("SELECT COUNT(*) n FROM events WHERE status=?", (m.NEEDS_REVIEW,))["n"]
        return _plain(out)

    @r.get("/widget/week")
    async def widget_week():
        """The iPad Week widget: seven days, each with its events, timed reminders and weather."""
        return _plain(timeline_builder.week_widget(datetime.now(cfg.tz), daily.today()))

    @r.post("/review/approve")
    async def approve_with_edits(body: ApproveBody):
        """Add what's waiting for review, optionally after changing who a gift idea is for or a title."""
        try:
            await pipeline.approve(body.event_id, {k: v.model_dump(exclude_none=True) for k, v in body.edits.items()})
        except ActionError as e:
            raise HTTPException(409, str(e)) from None
        if bus:
            bus.publish({"type": "status"})
        return {"ok": True, "status": "approved"}

    # ---- editing: items and people -------------------------------------------------------------------
    from .ask import Asker
    from .edit import UNSET, EditError, Editor
    editor = Editor(cfg, db, items, people, settings, quick)
    editor.profiles = profiles
    asker = Asker(cfg, db, items, people, pipeline.llm, collection_label)
    asker.profiles = profiles

    @r.get("/items/{item_id}")
    async def item_get(item_id: str):
        it = items.get(item_id)
        if not it:
            raise HTTPException(404, "unknown item")
        return {"item": item_dto(it, with_origin=True)}

    @r.patch("/items/{item_id}")
    async def item_edit(item_id: str, body: ItemPatch):
        sent = body.model_fields_set
        try:
            it = editor.edit_item(item_id, title=body.title, notes=body.notes,
                                  person=body.person if "person" in sent else UNSET,
                                  repeat=body.repeat if "repeat" in sent else UNSET)
            if "short_title" in sent:   # yours wins over the generated one; empty = back to automatic
                st = dict(it["state"] or {})
                st["short_title"] = " ".join((body.short_title or "").split()) or None
                items.update(item_id, state=st)
                items.log(item_id, None, "edited", {"via": "app", "changes": {"short_title": st["short_title"]},
                                                    "before": {"title": it["title"], "person": it.get("person")}})
                it = items.get(item_id)
            if "outdoor" in sent:       # yours wins over the model's guess; null = back to automatic
                st = dict(it["state"] or {})
                before = st.get("outdoor")
                st["outdoor"] = body.outdoor
                if body.outdoor is None:
                    st.pop("outdoor")
                items.update(item_id, state=st)
                if before != body.outdoor:
                    items.log(item_id, None, "edited", {"via": "app", "changes": {"outdoor": body.outdoor},
                                                        "before": {"title": it["title"], "outdoor": before}})
                it = items.get(item_id)
        except EditError as e:
            raise HTTPException(404 if "unknown" in str(e) else 400, str(e)) from None
        if wake:
            await wake()
        if bus:
            bus.publish({"type": "items"})
        return {"item": item_dto(it, with_origin=True)}

    @r.post("/items/{item_id}/steps")
    async def item_steps(item_id: str, body: StepsBody):
        try:
            it = editor.steps(item_id, toggle=body.toggle, add=body.add, remove=body.remove, set_to=body.set)
        except EditError as e:
            raise HTTPException(404 if "unknown" in str(e) else 400, str(e)) from None
        if bus:
            bus.publish({"type": "items"})
        return {"item": item_dto(it, with_origin=True)}

    @r.post("/people/{key}/rename")
    async def person_rename(key: str, body: RenameBody):
        was = people.find(key)
        try:
            p = editor.rename_person(key, body.to)
        except EditError as e:
            raise HTTPException(404 if "unknown" in str(e) else 400, str(e)) from None
        except SettingsError as e:
            raise HTTPException(400, str(e)) from None
        if was:
            social.rename_pin(was["label"], p["label"])
        if wake:
            await wake()
        if bus:
            bus.publish({"type": "items"})
        return {"person": person_dto(p)}

    @r.post("/people/{key}/photo")
    async def person_photo(key: str, body: PhotoBody):
        p = people.find(key) if key != "me" else None
        if not p:
            raise HTTPException(404, "unknown person")
        try:
            people.set_photo(p["label"], people.decode_jpeg(body.photo))
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        return {"person": person_dto(editor.person_named(p["label"]))}

    @r.delete("/people/{key}/photo")
    async def person_photo_remove(key: str):
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        people.set_photo(p["label"], None)
        return {"person": person_dto(editor.person_named(p["label"]))}

    # ---- you ----------------------------------------------------------------------------------------
    def me_dto() -> dict[str, Any]:
        me = db.kv_get("me", {}) or {}
        return {"name": me.get("name"), "photo": people.photo_override("me")}

    @r.get("/me")
    async def me_get():
        return me_dto()

    @r.post("/me")
    async def me_set(body: MeBody):
        if "name" in body.model_fields_set:
            me = db.kv_get("me", {}) or {}
            me["name"] = (body.name or "").strip() or None
            db.kv_set("me", me)
        if body.remove_photo:
            people.set_photo("me", None)
        elif body.photo:
            try:
                people.set_photo("me", people.decode_jpeg(body.photo))
            except ValueError as e:
                raise HTTPException(400, str(e)) from None
        return me_dto()

    # ---- ask your brain ---------------------------------------------------------------------------
    @r.post("/ask")
    async def ask(body: AskBody):
        label = None
        if body.person:
            p = people.find(body.person)
            if not p:
                raise HTTPException(404, "unknown person")
            label = p["label"]
        return _plain(await asker.ask(body.question, label))

    # ---- nightly learning: lessons + people profiles ---------------------------------------------
    def profile_dto(label: str) -> dict[str, Any] | None:
        if profiles is None:
            return None
        p = profiles.get(label)
        if not p:
            return None
        return {"relationship": p.get("relationship"), "also_called": p.get("also_called") or [],
                "gift_likes": p.get("gift_likes") or [], "facts": p.get("facts") or [], "summary": p.get("summary"),
                "dates": p.get("dates") or [], "pinned": p.get("pinned") or {}, "updated_at": p.get("updated_at")}

    # ---- weather ------------------------------------------------------------------------------------
    def _weather():
        if weather is None:
            raise HTTPException(404, "weather isn't set up")
        return weather

    @r.get("/weather")
    async def weather_view():
        return _plain(_weather().info(daily.today()))

    @r.post("/weather/suggestions/{sid}")
    async def weather_suggestion(sid: str, body: dict = Body(...)):
        try:
            await _weather().act(sid, str(body.get("action") or ""), daily.today())
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        except LookupError as e:
            raise HTTPException(404, str(e)) from None
        if bus:
            bus.publish({"type": "items"})
        return _plain(weather.info(daily.today()))

    @r.put("/weather/home")
    async def weather_home(body: dict = Body(...)):
        try:
            lat, lon = float(body["lat"]), float(body["lon"])
        except (KeyError, TypeError, ValueError):
            raise HTTPException(400, "send lat and lon as numbers") from None
        label = (str(body.get("label") or "").strip() or None)
        try:
            settings.update({"weather": {"home": {"lat": lat, "lon": lon, "label": label}}})
        except SettingsError as e:
            raise HTTPException(400, str(e)) from None
        await _weather().refresh()
        return _plain(weather.info(daily.today()))

    def _learning():
        if learning is None:
            raise HTTPException(404, "learning isn't set up")
        return learning

    @r.get("/learning")
    async def learning_view():
        return _plain(_learning().view())

    @r.delete("/learning/lessons/{lesson_id}")
    async def learning_delete(lesson_id: str):
        if not _learning().delete_lesson(lesson_id):
            raise HTTPException(404, "unknown lesson")
        return _plain(learning.view())

    @r.post("/learning/lessons")
    async def learning_add(body: dict = Body(...)):
        try:
            _learning().add_lesson(str(body.get("text") or ""), source="you")
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        return _plain(learning.view())

    @r.post("/learning/pending/{proposal_id}")
    async def learning_pending(proposal_id: str, body: dict = Body(...)):
        """Keep (it's used from the next message on) or ignore (never suggested again) one learned thing.
        `text` with keep is your own wording of it (brain ≥ 0.34)."""
        try:
            text = body.get("text")
            ok = _learning().act(proposal_id, str(body.get("action") or ""), str(text) if isinstance(text, str) else None)
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        if not ok:
            raise HTTPException(404, "already handled")
        if bus:
            bus.publish({"type": "status"})
        return _plain(learning.view())

    @r.post("/learning/run")
    async def learning_run():
        got = await _learning().run()
        out = learning.view()
        if got.get("error"):
            out["error"] = got["error"]
        return _plain(out)

    @r.put("/people/{key}/profile")
    async def person_profile(key: str, body: dict = Body(...)):
        if profiles is None:
            raise HTTPException(404, "profiles aren't set up")
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        fields = {k: v for k, v in body.items() if k in ("relationship", "also_called", "gift_likes", "facts", "summary", "dates")}
        for k in ("also_called", "gift_likes", "facts"):
            if k in fields and fields[k] is not None and not isinstance(fields[k], list):
                raise HTTPException(400, f"{k} must be a list")
        profiles.set_fields(p["label"], fields)
        return {"profile": profile_dto(p["label"])}

    # ---- native push (Apple) ----------------------------------------------------------------------
    @r.get("/push/apns")
    async def apns_status():
        return {"configured": push.apns.configured,
                "devices": [{**d, "token": d["token"][:8] + "…"} for d in push.apns.devices()]}

    @r.post("/push/apns")
    async def apns_register(body: APNsDevice):
        try:
            push.apns.register(body.token, body.bundle_id, body.env, body.name)
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        return {"ok": True, "configured": push.apns.configured}

    @r.delete("/push/apns/{token}")
    async def apns_unregister(token: str):
        push.apns.unregister(token)
        return {"ok": True}

    # ---- mail accounts (iCloud, Gmail, …) -------------------------------------------------------
    def _accounts_raw() -> list[dict[str, Any]]:
        return [a.model_dump(mode="json") for a in cfg.watch.mail.accounts]

    def _account_dto(a) -> dict[str, Any]:
        st = (health.mail_status or {}).get("accounts", {}).get(a.id) or {}
        return {"id": a.id, "name": a.name, "provider": a.provider, "username": a.username, "host": a.host,
                "port": a.port, "folders": a.folders, "enabled": a.enabled, "has_password": bool(a.password),
                "state": st.get("state") if cfg.watch.mail.enabled and a.enabled else "off", "error": st.get("error")}

    def _mail_out() -> dict[str, Any]:
        mc = cfg.watch.mail
        skipped = list(reversed(db.kv_get("mail_skipped", []) or []))[:30]
        return {"enabled": mc.enabled, "accounts": [_account_dto(a) for a in mc.accounts],
                "read_all": mc.read_all, "skip_marketing": mc.skip_marketing,
                "allow_senders": mc.allow_senders, "block_senders": mc.block_senders, "skipped": skipped,
                "providers": [{"key": k, **v} for k, v in MAIL_PROVIDERS.items()]}

    def _save_accounts(rows: list[dict[str, Any]], **extra: Any) -> None:
        try:
            settings.update({"watch": {"mail": {"accounts": rows, **extra}}})
        except SettingsError as e:
            raise HTTPException(400, str(e)) from None

    @r.get("/mail")
    async def mail_accounts():
        return _mail_out()

    @r.post("/mail/accounts")
    async def add_mail_account(body: MailAccountIn):
        try:
            acct = MailAccount(provider=body.provider if body.provider in ("icloud", "gmail") else "other",
                               name=body.name or "", username=body.username, password=body.password,
                               host=(body.host or "").strip(), port=body.port or 993,
                               folders=body.folders or ["INBOX"])
        except ValueError as e:
            raise HTTPException(400, _why(e)) from None
        if not acct.password:
            raise HTTPException(400, "Add an app-specific password for this account.")
        if any(a.id == acct.id for a in cfg.watch.mail.accounts):
            raise HTTPException(409, f"{acct.username} is already added")
        if body.test:
            got = await asyncio.to_thread(mail_check, acct)
            if not got["ok"]:
                raise HTTPException(400, got["error"])
        _save_accounts(_accounts_raw() + [acct.model_dump(mode="json")], enabled=True)
        return _mail_out()

    @r.patch("/mail/accounts/{account_id}")
    async def edit_mail_account(account_id: str, body: MailAccountPatch):
        rows = _accounts_raw()
        row = next((a for a in rows if a["id"] == account_id), None)
        if not row:
            raise HTTPException(404, "unknown mail account")
        for k, v in body.model_dump(exclude_none=True).items():
            row[k] = v
        if body.password:
            got = await asyncio.to_thread(mail_check, MailAccount(**row))
            if not got["ok"]:
                raise HTTPException(400, got["error"])
        _save_accounts(rows)
        return _mail_out()

    @r.delete("/mail/accounts/{account_id}")
    async def remove_mail_account(account_id: str):
        rows = _accounts_raw()
        if not any(a["id"] == account_id for a in rows):
            raise HTTPException(404, "unknown mail account")
        _save_accounts([a for a in rows if a["id"] != account_id])
        return _mail_out()

    @r.post("/mail/sender")
    async def mail_sender(body: dict = Body(...)):
        """From "Recently skipped": always read this sender, or never read it."""
        sender = str(body.get("sender") or "").strip().lower()
        to = body.get("list")
        if not sender or to not in ("always", "never"):
            raise HTTPException(400, "send {sender, list: always|never}")
        mc = cfg.watch.mail
        allow = [p for p in mc.allow_senders if p.lower() != sender]
        block = [p for p in mc.block_senders if p.lower() != sender]
        (allow if to == "always" else block).append(sender)
        try:
            settings.update({"watch": {"mail": {"allow_senders": allow, "block_senders": block}}})
        except SettingsError as e:
            raise HTTPException(400, str(e)) from None
        db.kv_set("mail_skipped", [x for x in db.kv_get("mail_skipped", []) or [] if x.get("sender") != sender])
        return _mail_out()

    @r.post("/mail/test")
    async def test_mail_account(body: MailAccountIn):
        try:
            acct = MailAccount(provider=body.provider if body.provider in ("icloud", "gmail") else "other",
                               username=body.username, password=body.password, host=(body.host or "").strip(),
                               port=body.port or 993, folders=body.folders or ["INBOX"])
        except ValueError as e:
            raise HTTPException(400, _why(e)) from None
        if not acct.password:  # testing a saved account: use its password
            saved = next((a for a in cfg.watch.mail.accounts if a.id == acct.id), None)
            acct.password = saved.password if saved else None
        return await asyncio.to_thread(mail_check, acct)

    # ---- calendars & lists shown on Today ---------------------------------------------------------
    def _sources() -> dict[str, Any]:
        return {**external.sources(), "hide_duplicates": timeline_builder.hide_duplicates()}

    @r.get("/sources")
    async def sources():
        return _sources()

    @r.post("/sources")
    async def set_source(body: SourceToggle):
        external.set_shown(body.kind, body.name, body.shown)
        if bus:
            bus.publish({"type": "snapshot"})
        return _sources()

    @r.put("/sources/duplicates")
    async def set_hide_duplicates(body: dict = Body(...)):
        """{"hide": bool}: leave out a family-calendar event that's a clean duplicate of one Second Brain made."""
        if not isinstance(body.get("hide"), bool):
            raise HTTPException(400, "hide must be true or false")
        timeline_builder.set_hide_duplicates(body["hide"])
        if bus:
            bus.publish({"type": "snapshot"})
        return _sources()

    # ---- the MCP connector (brain ≥ 0.30) ----------------------------------------------------
    @r.get("/connector")
    async def connector_status():
        """Muse/Claude connector: on/off, what it may do, its private URL and when it was last used."""
        c = getattr(state, "connector", None)
        if c is None:
            raise HTTPException(404)
        return c.status()

    @r.post("/connector/rotate")
    async def connector_rotate():
        """A new private URL; the old one stops working (re-add the connector in Muse)."""
        c = getattr(state, "connector", None)
        if c is None:
            raise HTTPException(404)
        c.rotate()
        return c.status()

    # ---- installing the app (signed by the release pipeline, brain ≥ 0.28) ---------------------
    @r.get("/app/build")
    async def app_build():
        """The newest signed iPhone/iPad build the brain can install, and why not when it can't."""
        if dist is None:
            raise HTTPException(404)
        return await dist.check()

    @r.post("/app/build/check")
    async def app_build_check():
        if dist is None:
            raise HTTPException(404)
        return await dist.check(force=True)

    # ---- the model ------------------------------------------------------------------------------
    LEVELS = ["off", "default", "low", "medium", "high"]

    async def _llm_view() -> dict:
        """The model in use, how hard it thinks, and what the server offers (asked live, 5 s timeout)."""
        llm = pipeline.llm
        out = {"model": cfg.llm.model, "thinking": cfg.llm.thinking, "levels": LEVELS, "models": [],
               "reachable": False, "model_found": None, "latency_ms": None, "error": None}
        try:
            if hasattr(llm, "list_models"):
                models, ms = await llm.list_models()
            else:
                models, ms = [cfg.llm.model], await llm.ping()
        except Exception as e:  # noqa: BLE001 — shown in the app
            out["error"] = (str(e) or type(e).__name__)[:300]
            return out
        out.update(models=sorted(models, key=str.lower), reachable=True, latency_ms=round(ms),
                   model_found=cfg.llm.model in models)
        return out

    @r.get("/llm")
    async def get_llm():
        return await _llm_view()

    @r.put("/llm")
    async def set_llm(body: dict = Body(...)):
        """{"model"?: str, "thinking"?: off|default|low|medium|high} — saved like any other setting."""
        patch: dict = {}
        if "model" in body:
            m = body["model"]
            if not isinstance(m, str) or not m.strip():
                raise HTTPException(400, "model must be a name")
            patch["model"] = m.strip()
        if "thinking" in body:
            if body["thinking"] not in LEVELS:
                raise HTTPException(400, "thinking must be one of " + ", ".join(LEVELS))
            patch["reasoning"] = body["thinking"]
        if not patch:
            raise HTTPException(400, "nothing to change")
        try:
            settings.update({"llm": patch})
        except SettingsError as e:
            raise HTTPException(422, str(e)) from e
        return await _llm_view()

    # ---- your own reminders (not made by Second Brain) ----------------------------------------
    async def _queue_apple(apple_id: str, changes: dict, purpose: str, why: str) -> None:
        db.insert_command(f"app:{daily.today().isoformat()}", "update_item",
                          {"apple_item_id": apple_id, "tag": None, "kind": "reminder", "changes": changes,
                           "notes_append": None},
                          "pending", purpose=purpose, meta={"why": why, "external": True})
        if wake:
            await wake()
        if bus:
            bus.publish({"type": "snapshot"})

    @r.post("/apple/{apple_id:path}/done")
    async def apple_done(apple_id: str, body: AppleDone = Body(default_factory=AppleDone)):
        await _queue_apple(apple_id, {"completed": body.done}, "complete" if body.done else "update",
                           "ticked in the app" if body.done else "unticked in the app")
        external.mark_done(apple_id, body.done)
        return {"ok": True, "status": "completed" if body.done else "open"}

    @r.post("/apple/{apple_id:path}/move")
    async def apple_move(apple_id: str, body: AppleMove):
        try:
            d = date.fromisoformat(body.due) if body.due else None
            hh, mm = (int(x) for x in body.due_time.split(":")) if body.due_time else (None, None)
            t = time(hh, mm) if body.due_time else None
        except ValueError:
            raise HTTPException(400, "bad date or time") from None
        if d is None and t is not None:
            d = daily.today()   # a time with no day means today, as for Second Brain's own
        due_time = t.strftime("%H:%M") if t else None
        alert = (datetime.combine(d, t or time.fromisoformat(cfg.rules.default_alert_time), cfg.tz).isoformat()
                 if d else None)
        due = d.isoformat() if d else None
        await _queue_apple(apple_id, {"due": due, "due_time": due_time, "alert": alert}, "update", "moved in the app")
        external.patch_reminder(apple_id, due=due, due_time=due_time)
        label = (d.strftime("%a %b %-d") + (f", {t.strftime('%-I:%M %p')}" if t else "")) if d else "No date"
        return {"ok": True, "status": "moved", "label": label}

    # ---- people from Contacts --------------------------------------------------------------------
    def _allow_rows() -> list[dict]:
        return [a.model_dump(mode="json") for a in cfg.watch.imessage.allow]

    @r.post("/people")
    async def add_person(body: NewPerson):
        h = normalize_handle(body.handle)
        rows = _allow_rows()
        hit = next((a for a in rows if a.get("handle") and normalize_handle(a["handle"]) == h), None)
        if hit and hit.get("enabled", True):
            raise HTTPException(409, "already watching")
        if hit:
            hit.update(enabled=True, label=body.label.strip(), is_me=body.is_me)
        else:
            rows.append({"handle": body.handle.strip(), "chat_id": None, "label": body.label.strip(),
                         "enabled": True, "is_me": body.is_me})
        try:
            settings.update({"watch": {"imessage": {"allow": rows}}})
        except SettingsError as e:
            raise HTTPException(400, str(e)) from None
        photo = None
        if body.photo:
            try:
                raw = base64.b64decode(body.photo, validate=True)
                photo = (body.photo, hashlib.sha1(raw).hexdigest()[:16])
            except ValueError:
                photo = None
        people.store_avatars(AvatarReport(people=[AvatarIn(
            handle=body.handle, name=(body.name or "").strip() or None,
            image=photo[0] if photo else None, image_hash=photo[1] if photo else None)]))
        p = next((p for p in people.roster() if p.get("handle") and normalize_handle(p["handle"]) == h), None)
        if not p:  # "me" isn't in the roster; describe it anyway
            p = {"key": "h-me", "label": body.label, "handle": body.handle, "group": False,
                 "photo": people.avatar_url(body.handle), "contact_name": body.name}
        return {"person": person_dto(p)}

    def _same_person(p: dict, a: dict) -> bool:
        return bool((p.get("handle") and a.get("handle") and normalize_handle(a["handle"]) == normalize_handle(p["handle"]))
                    or (p.get("chat_id") and a.get("chat_id") == p["chat_id"]))

    @r.delete("/people/{key}")
    async def remove_person(key: str):
        """Removes anyone from People — someone you watch or a name the brain picked up. Nothing is deleted:
        their open items stay (no longer tied to them), the profile is set aside, and new messages stop
        tying things to them. POST /people/restore undoes it."""
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        label = p["label"]
        rows = _allow_rows()
        mine = [a for a in rows if _same_person(p, a)]
        if mine:
            try:
                settings.update({"watch": {"imessage": {"allow": [a for a in rows if not _same_person(p, a)]}}})
            except SettingsError as e:
                raise HTTPException(400, str(e)) from None
        untied = [r["item_id"] for r in db.all("SELECT item_id FROM items WHERE person=? AND status IN ('proposed','planned','active')",
                                                (label,))]
        for iid in untied:
            db.execute("UPDATE items SET person=NULL, updated_at=? WHERE item_id=?", (m.utcnow(), iid))
        prof = profiles.delete(label) if profiles is not None else None
        if learning is not None:
            learning.drop_person(label)
        rec = {"label": label, "key": key, "at": m.utcnow(), "watched": bool(mine), "allow": mine,
               "untied": untied, "profile": prof, "photo": p.get("photo")}
        people.add_removed(rec)
        if bus:
            bus.publish({"type": "items"})
        return {"ok": True, "status": "removed",
                "removed": {"label": label, "key": key, "watched": bool(mine), "untied": len(untied)}}

    # ---- Lists v2 -----------------------------------------------------------------------------------
    def saved_overview() -> list[dict[str, Any]]:
        out = []
        for c in cfg.collections:
            rows = db.all("""SELECT title, state FROM items WHERE collection=? AND status IN ('planned','active')
                             ORDER BY created_at DESC""", (c.key,))
            out.append({"key": c.key, "label": c.label, "count": len(rows),
                        "preview": [r["title"].split(" · ")[0] for r in rows[:3]],
                        "tracks_status": c.key not in NO_STATUS})
        return out

    @r.get("/lists")
    async def lists_overview():
        """Smart lists, your Reminders lists and your saved things, for the Lists home."""
        today = datetime.now(cfg.tz).date()
        return lists.overview(today, saved_overview())

    @r.get("/lists/all")
    async def lists_all():
        """Everything open in one payload, which each client keeps and searches on the device: every open
        to-do (Second Brain's and your own reminders), every saved thing, Second Brain's events, and what
        is waiting for review."""
        today = datetime.now(cfg.tz).date()
        return _plain({
            "entries": lists.everything(today), "saved": lists.all_saved(),
            "events": [item_dto(i, with_origin=True)
                       for i in items.listing(statuses=("planned", "active"), collection=None) if i["kind"] == "event"],
            "review": [item_dto(i, with_origin=True) for i in items.listing(statuses=("proposed",))]})

    @r.put("/lists/order")
    async def lists_order(body: dict = Body(...)):
        """The order of your lists on the Lists home. Shopping lists stay first as a group; a list that
        is not named comes after the ones that are, A–Z."""
        names = body.get("names")
        if not isinstance(names, list) or not all(isinstance(n, str) and n.strip() for n in names):
            raise HTTPException(400, "names must be a list of list names")
        names = lists.set_order(names)
        if bus:
            bus.publish({"type": "items"})
        return {"ok": True, "names": names}

    @r.get("/lists/smart/{key}")
    async def lists_smart(key: str):
        today = datetime.now(cfg.tz).date()
        got = lists.smart(today)
        if key not in got:
            raise HTTPException(404, "unknown smart list")
        return {"key": key, "entries": _plain(got[key])}

    @r.get("/lists/mine/{name}")
    async def lists_mine(name: str):
        d = lists.detail(name, datetime.now(cfg.tz).date())
        if d is None:
            raise HTTPException(404, "no such list")
        if d["shopping"] and any(e.get("aisle") == "Other" for sec in d["sections"] for e in sec["entries"]):
            lists.classify_soon()   # your model sorts the ones the keyword map didn't know; next load has them
        return _plain(d)

    @r.put("/lists/mine/{name}")
    async def lists_hide(name: str, body: dict = Body(...)):
        """`hidden`: hide or show a list. `shopping`: true / false is your choice for this list and beats
        the guess from its name; null goes back to the guess. Either or both."""
        if "shopping" not in body and not isinstance(body.get("hidden"), bool):
            raise HTTPException(400, "hidden must be true or false")
        if "hidden" in body and not isinstance(body["hidden"], bool):
            raise HTTPException(400, "hidden must be true or false")
        if body.get("shopping") is not None and not isinstance(body["shopping"], bool):
            raise HTTPException(400, "shopping must be true, false or null")
        if "hidden" in body:
            lists.set_hidden(name, body["hidden"])
        if "shopping" in body:
            lists.set_shopping(name, body["shopping"])
            if bus:
                bus.publish({"type": "items"})
        return {"ok": True, "hidden": lists.is_hidden(name), "shopping": lists.shopping_of(name)}

    @r.post("/lists/mine/{name}/items")
    async def lists_add(name: str, body: ListAddBody):
        """Add to one of your lists — unless it's already there ("2% milk" when "Milk" is on it)."""
        d = lists.detail(name, datetime.now(cfg.tz).date())
        if d is None:
            raise HTTPException(404, "no such list")
        title = " ".join(body.title.split())
        if not body.force:
            dup = lists.duplicate_of(d["name"], title)
            if dup:
                return {"ok": True, "status": "merged", "existing": _plain(dup)}
        from .schemas import Action, Event, Extraction
        now = datetime.now(cfg.tz)
        ex = Extraction(actionable=True, confidence=1.0, reasoning_brief="added to a list",
                        actions=[Action(type="create_reminder", title=title, list=d["name"], source_quote=title)])
        ev = Event(event_id=f"listadd:{now.strftime('%Y%m%d%H%M%S%f')}", source="manual", sender_label="Me",
                   is_from_me=True, received_at=now, text=f"Add {title} to {d['name']}")
        res = await pipeline.ingest_preset(ev, ex, {"list": d["name"]})
        if bus:
            bus.publish({"type": "items"})
        return {"ok": True, "status": res.get("result") or res.get("status"),
                "aisle": lists.aisle_of(title) if d["shopping"] else None}

    @r.post("/lists/mine/{name}/aisle")
    async def lists_aisle(name: str, body: AisleBody):
        """Move an item to another aisle; it goes there from now on."""
        try:
            lists.set_aisle(body.title, body.aisle)
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        return {"ok": True}

    @r.get("/lists/saved/{key}")
    async def lists_saved(key: str):
        c = next((c for c in cfg.collections if c.key == key), None)
        if not c:
            raise HTTPException(404, "unknown collection")
        cards = lists.saved_cards(key)
        await lists.fill_previews([x["url"] for x in cards if x["url"]])
        return {"key": key, "label": c.label, "tracks_status": key not in NO_STATUS,
                "cards": _plain(lists.saved_cards(key))}

    @r.post("/items/{item_id}/saved_status")
    async def saved_status(item_id: str, body: dict = Body(...)):
        """Want / Done / Loved on a saved thing."""
        it = items.get(item_id)
        if not it or not it.get("collection"):
            raise HTTPException(404, "not a saved thing")
        status = body.get("status")
        if status not in STATUSES:
            raise HTTPException(400, f"status must be one of: {', '.join(STATUSES)}")
        st = dict(it.get("state") or {})
        st["saved_status"] = status
        items.update(item_id, state=st)
        items.log(item_id, None, "saved_status", {"status": status})
        return {"ok": True, "status": status}

    @r.put("/people/{key}/cadence")
    async def person_cadence(key: str, body: dict = Body(...)):
        """Keep in touch: every N days (null = off). Shows up in Needs attention and Plan my day when it's due."""
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        days = body.get("days")
        if isinstance(days, float) and days.is_integer():
            days = int(days)
        if days is not None and (not isinstance(days, int) or isinstance(days, bool) or not 1 <= days <= 365):
            raise HTTPException(400, "days must be 1–365 or null")
        social.set_cadence(p["label"], days)
        return {"ok": True, "cadence_days": days}

    @r.put("/people/{key}/pin")
    async def person_pin(key: str, body: dict = Body(...)):
        """Pin someone to the top of People (eight at most) or unpin them. They stay in the order pinned."""
        roster = people.roster()
        p = next((x for x in roster if x["key"] == key), None)
        if not p:
            raise HTTPException(404, "unknown person")
        pinned = body.get("pinned")
        if not isinstance(pinned, bool):
            raise HTTPException(400, "pinned must be true or false")
        keys = {x["label"].strip().lower(): x["key"] for x in roster}
        try:
            pins = social.set_pin(p["label"], pinned, set(keys))
        except ValueError as e:
            raise HTTPException(400, str(e)) from None
        return {"ok": True, "pinned": pinned, "pins": [keys[x] for x in pins]}

    @r.post("/people/attention")
    async def people_attention_nudge(body: NudgeBody):
        """Snooze or dismiss something in Needs attention (and its Plan my day card). Dismissing a
        keep-in-touch nudge waits one whole cycle; anything else is gone for good. "clear" brings it back."""
        now = datetime.now(cfg.tz)
        cadence = None
        if body.id.startswith("checkin:"):
            cadence = social.cadence().get(body.id.split(":", 1)[1])
        until = social.set_nudge(body.id, body.action, now.date(), days=body.days, cadence=cadence)
        return {"ok": True, "id": body.id, "hidden_until": until}

    @r.post("/people/{key}/checkin")
    async def person_checkin(key: str, body: CheckinBody):
        """Make the "Call Mom" reminder (from a keep-in-touch card)."""
        p = people.find(key)
        if not p:
            raise HTTPException(404, "unknown person")
        from .schemas import Action, Event, Extraction
        now = datetime.now(cfg.tz)
        title = f"{CHECKIN_VERB.get(body.how, 'Call')} {p['label']}"
        ex = Extraction(actionable=True, confidence=1.0, reasoning_brief="keep in touch",
                        actions=[Action(type="create_reminder", title=title, person=p["label"],
                                        due_date=body.due or now.date().isoformat(), due_time=body.due_time,
                                        notes="Keep in touch", source_quote=title)])
        ev = Event(event_id=f"checkin:{p['key']}:{now.strftime('%Y%m%d%H%M%S')}", source="manual",
                   sender_label="Me", is_from_me=True, received_at=now, text=title)
        res = await pipeline.ingest_preset(ev, ex, {"checkin": p["label"]})
        db.execute("UPDATE items SET person=? WHERE origin_event_id=?", (p["label"], ev.event_id))   # on their page
        if bus:
            bus.publish({"type": "items"})
        return {"ok": True, "status": res.get("status") or res.get("result")}

    @r.post("/people/restore")
    async def person_restore(body: dict = Body(...)):
        """Undo a removal: they're back in People, watched again if they were, with their items and profile."""
        rec = people.pop_removed(str(body.get("label") or ""))
        if not rec:
            raise HTTPException(404, "not someone you removed")
        if rec.get("allow"):
            rows = _allow_rows()
            for a in rec["allow"]:
                if not any(_same_person({"handle": a.get("handle"), "chat_id": a.get("chat_id")}, b) for b in rows):
                    rows.append(a)
            try:
                settings.update({"watch": {"imessage": {"allow": rows}}})
            except SettingsError as e:
                raise HTTPException(400, str(e)) from None
        for iid in rec.get("untied") or []:
            db.execute("UPDATE items SET person=?, updated_at=? WHERE item_id=? AND person IS NULL",
                       (rec["label"], m.utcnow(), iid))
        if rec.get("profile") and profiles is not None:
            profiles.put(rec["label"], rec["profile"])
        if bus:
            bus.publish({"type": "items"})
        p = next((x for x in people.roster() if x["label"].strip().lower() == rec["label"].strip().lower()), None)
        return {"ok": True, "person": person_dto(p) if p else None}

    return r


def _trace_summary(step: str, d: Any) -> str | None:
    d = d or {}
    try:
        if step == "gate":
            return "passed" if d.get("decision") == "pass" else str(d.get("reason", "")).replace("_", " ")
        if step == "extract":
            p = d.get("parsed") or {}
            n = len(p.get("actions") or [])
            s = f"{n} action{'s' if n != 1 else ''} · {round((p.get('confidence') or 0) * 100)}%"
            if d.get("open_items"):
                s += f" · saw {len(d['open_items'])} open item{'s' if len(d['open_items']) != 1 else ''}"
            return s
        if step == "plan":
            n = len(d.get("commands") or [])
            s = f"{n} command{'s' if n != 1 else ''}"
            if d.get("review_reasons"):
                s += " · review: " + "; ".join(d["review_reasons"])
            if d.get("skipped"):
                s += f" · {len(d['skipped'])} skipped"
            return s
        if step in ("command_sent", "command_result"):
            s = str(d.get("op", "")).replace("_", " ")
            if d.get("status"):
                s += f" · {d['status']}"
            if d.get("error"):
                s += f" · {d['error']}"
            return s
        if step == "aliases":
            return ", ".join(f"{c['from']} → {c['to']}" for c in d.get("changed") or [])
        if step == "allowlist":
            return d.get("label")
        if step == "review":
            return d.get("decision")
        if step == "extract_error":
            return str(d.get("error") or "")[:200]
    except Exception:  # noqa: BLE001 — a summary must never break the page
        return None
    return None
