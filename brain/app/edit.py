"""Editing from the app: an item's title or who it's tied to, and renaming/merging people.

Each change is applied to the item registry right away and, when the item already lives in Apple
Reminders/Calendar, a Mac `update_item` is queued for the title. A create that hasn't reached the
Mac yet is patched in place instead.
"""
from __future__ import annotations

from typing import Any

UNSET: Any = object()
OPEN_CREATE = ("pending", "held")


class EditError(ValueError):
    pass


def pending_kind_reminder(payload: dict) -> bool:
    return "due" in payload or "list" in payload


class Editor:
    def __init__(self, cfg, db, items, people, settings, quick):
        self.cfg, self.db, self.items, self.people, self.settings, self.quick = cfg, db, items, people, settings, quick
        self.profiles = None   # profiles.Profiles: re-ties teach aliases, renames move profiles

    # ---- items ------------------------------------------------------------------------------------
    def _retitle_for(self, title: str, old: str | None, new: str | None) -> str:
        """"Call the plumber · Alex's brother" → "Call the plumber · Nick" (only when names go in titles)."""
        if not self.cfg.rules.person_in_title or not old:
            return title
        suffix = f" · {old}"
        if not title.endswith(suffix):
            return title
        base = title[: -len(suffix)]
        return f"{base} · {new}" if new and new != "Me" else base

    def edit_item(self, item_id: str, *, title: str | None = None, person: Any = UNSET,
                  notes: str | None = None, repeat: Any = UNSET, why: str = "edited in the app") -> dict[str, Any]:
        it = self.items.get(item_id)
        if not it:
            raise EditError("unknown item")
        if repeat is not UNSET:
            self._set_repeat(it, repeat)
            it = self.items.get(item_id)
            if title is None and person is UNSET and notes is None:
                return it
        old_title, old_person = it["title"], it.get("person")
        new_title = (title or "").strip() or old_title
        if len(new_title) > 300:
            raise EditError("that title is too long")
        new_person = old_person
        if person is not UNSET:
            new_person = (person or "").strip() or None
            if title is None:
                new_title = self._retitle_for(new_title, old_person, new_person)
        fields: dict[str, Any] = {}
        changes: dict[str, Any] = {}
        state = dict(it["state"] or {})
        if new_title != old_title:
            fields["title"] = new_title
            changes["title"] = new_title
            state.pop("short_title", None)   # a new title gets a new short one
        if new_person != old_person:
            fields["person"] = new_person
            changes["person"] = new_person
        if notes is not None and notes.strip() != (state.get("my_notes") or ""):
            state["my_notes"] = notes.strip() or None
            changes["notes"] = state["my_notes"]
        if not changes:
            return self.items.get(item_id)
        if ("title" in changes or "person" in changes) and (state.get("title_fallback") or state.get("section")):
            # What Reminders shows when it can't do sections/tags ("Nick · Lego set"). The Mac can't move a
            # reminder to another section (column) yet, so a grouped collection item keeps its old section
            # in Reminders; the registry, People and the app follow the new person.
            state["title_fallback"] = (f"{new_person} · {new_title}" if new_person and new_person != "Me" else None)
        fields["state"] = state
        self._sync_apple(it, new_title if "title" in changes else None, changes.get("notes"), why,
                         person=changes["person"] if "person" in changes else UNSET)
        self.items.update(item_id, **fields)
        self.items.log(item_id, None, "edited", {"via": "app", "changes": changes,
                                                 "before": {"title": old_title, "person": old_person}, "why": why})
        if self.profiles is not None and "person" in changes and old_person and new_person:
            self.profiles.learn_retie(old_person, new_person)
        return self.items.get(item_id)

    def _sync_apple(self, it: dict, title: str | None, notes: str | None, why: str, person: Any = UNSET) -> None:
        if title is None and notes is None and person is UNSET:
            return
        pending = self.db.one(f"""SELECT command_id, payload FROM commands WHERE item_id=? AND status IN
                                  ({','.join('?' * len(OPEN_CREATE))}) AND op IN ('create_reminder','create_event')
                                  ORDER BY created_at DESC LIMIT 1""", (it["item_id"], *OPEN_CREATE))
        if pending:  # not in Apple yet: change what will be created
            import json
            p = pending["payload"] if isinstance(pending["payload"], dict) else json.loads(pending["payload"])
            if title is not None:
                p["title"] = title
            if person is not UNSET and pending_kind_reminder(p):
                # Not created yet, so it can still go to the right person's section/#tag (and list).
                from .planner import _organize
                who = person if person and person != "Me" else None
                col = self.cfg.collection(it.get("collection")) if it.get("collection") else None
                if col and "{person}" in col.list:
                    p["list"] = col.list.format(person=person or "Me")
                p = _organize(self.cfg, p, who, section=bool(p.get("section")) or bool(col and col.group_by_person and who))
            elif title is not None and p.get("title_fallback") and it.get("person"):
                p["title_fallback"] = f"{it['person']} · {title}"
            if notes:
                p["notes"] = (p.get("notes") or "") + f"\n📝 {notes}"
            self.db.update_command(pending["command_id"], payload=json.dumps(p))
            return
        if title is None and notes is None:
            return  # only the person changed: that lives in the registry (and the title suffix, if any)
        if not it.get("apple_item_id") or it["status"] in ("cancelled", "undone", "rejected", "deleted", "failed"):
            return  # nothing in Apple to change
        changes = {"title": title} if title is not None else {}
        self.quick._queue(it, "update_item", {"changes": changes, "notes_append": f"📝 {notes}" if notes else None},
                          "update", {"previous": {"title": it["title"]}, "why": why, "title": title or it["title"],
                                     "applied": True})

    # ---- repeat -----------------------------------------------------------------------------------
    def _set_repeat(self, it: dict, rule: Any) -> None:
        """Make a reminder repeat (or stop). Repeating needs a due date: none → today."""
        from datetime import datetime
        import json
        from .repeat import RepeatError, clean_rule
        if it["kind"] != "reminder" or it.get("collection"):
            raise EditError("only reminders can repeat")
        try:
            rule = clean_rule(rule)
        except RepeatError as e:
            raise EditError(str(e)) from None
        state = dict(it["state"] or {})
        if (state.get("repeat") or None) == rule:
            return
        changes: dict[str, Any] = {"repeat": rule}
        state["repeat"] = rule
        if rule and not state.get("due"):
            state["due"] = datetime.now(self.cfg.tz).date().isoformat()
            changes["due"] = state["due"]
        pending = self.db.one(f"""SELECT command_id, payload FROM commands WHERE item_id=? AND status IN
                                  ({','.join('?' * len(OPEN_CREATE))}) AND op='create_reminder'
                                  ORDER BY created_at DESC LIMIT 1""", (it["item_id"], *OPEN_CREATE))
        if pending:  # not in Reminders yet: create it repeating
            p = pending["payload"] if isinstance(pending["payload"], dict) else json.loads(pending["payload"])
            p["repeat"] = rule
            if "due" in changes:
                p["due"] = changes["due"]
            self.db.update_command(pending["command_id"], payload=json.dumps(p))
        elif it.get("apple_item_id") and it["status"] in ("planned", "active"):
            self.quick._queue(it, "update_item", {"changes": changes, "notes_append": None}, "update",
                              {"previous": {"repeat": (it["state"] or {}).get("repeat")}, "why": "repeat changed",
                               "title": it["title"], "applied": True})
        self.items.update(it["item_id"], state=state)
        self.items.log(it["item_id"], None, "edited", {"via": "app", "changes": changes})

    # ---- steps ------------------------------------------------------------------------------------
    def steps(self, item_id: str, *, toggle: int | None = None, add: str | None = None, remove: int | None = None,
              set_to: list[str] | None = None) -> dict[str, Any]:
        """The checklist under a big task (brain only; the Apple notes keep the original list)."""
        it = self.items.get(item_id)
        if not it:
            raise EditError("unknown item")
        state = dict(it["state"] or {})
        steps = [str(s) for s in (state.get("steps") or [])]
        done = sorted({int(i) for i in (state.get("steps_done") or []) if isinstance(i, int) and 0 <= i < len(steps)})
        if set_to is not None:
            new = [s.strip()[:200] for s in set_to if s and s.strip()][:30]
            keep = {steps[i] for i in done}
            steps, done = new, [i for i, s in enumerate(new) if s in keep]
        elif add is not None:
            text = add.strip()[:200]
            if not text:
                raise EditError("type a step")
            if len(steps) >= 30:
                raise EditError("that's plenty of steps")
            steps.append(text)
        elif remove is not None:
            if not 0 <= remove < len(steps):
                raise EditError("no such step")
            steps.pop(remove)
            done = [i - 1 if i > remove else i for i in done if i != remove]
        elif toggle is not None:
            if not 0 <= toggle < len(steps):
                raise EditError("no such step")
            done = sorted(set(done) ^ {toggle})
        else:
            raise EditError("send toggle, add, remove or set")
        state["steps"], state["steps_done"] = steps, done
        self.items.update(item_id, state=state)
        return self.items.get(item_id)

    # ---- people -----------------------------------------------------------------------------------
    def rename_person(self, key: str, to: str) -> dict[str, Any]:
        """Re-tie everything about one person to another name ("Alex's brother" → "Nick"). Merging into
        someone who already exists is the point; a watched person's allowlist label is renamed too."""
        to = (to or "").strip()
        if not to:
            raise EditError("give a name")
        if len(to) > 80:
            raise EditError("that name is too long")
        p = self.people.find(key)
        if not p:
            raise EditError("unknown person")
        old = p["label"]
        if old != to:
            for row in self.db.all("SELECT item_id FROM items WHERE person=?", (old,)):
                self.edit_item(row["item_id"], person=to, why=f"renamed {old} → {to}")
            if p.get("handle") or p.get("chat_id"):
                rows = [e.model_dump(mode="json") for e in self.cfg.watch.imessage.allow]
                for r in rows:
                    if (p.get("handle") and r.get("handle") == p["handle"]) or (p.get("chat_id") and r.get("chat_id") == p["chat_id"]):
                        r["label"] = to
                self.settings.update({"watch": {"imessage": {"allow": rows}}})
            self.people.move_photo(old, to)
            if self.profiles is not None:
                self.profiles.move(old, to, alias=not (p.get("handle") or p.get("chat_id")))
            self.people._cache = None
        return self.person_named(to)

    def person_named(self, label: str) -> dict[str, Any]:
        low = label.strip().lower()
        if low in ("me", "myself"):
            me = self.db.kv_get("me", {}) or {}
            return {"key": "me", "label": "Me", "handle": None, "group": False,
                    "photo": self.people.photo_override("me"), "contact_name": me.get("name"), "mentioned": False,
                    "last": None, "promises": 0, "waiting": 0, "gifts": 0, "facts": 0, "todos": 0}
        for r in self.people.roster():
            if r["label"].strip().lower() == low:
                return r
        raise EditError("unknown person")
