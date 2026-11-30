"""Repeating reminders and the steps checklist under a big task."""
import json
from datetime import date, timedelta

import pytest

from conftest import AUTH, event, extraction, reminder
from test_api_v1 import save
from test_items import act, day, items, post, run_mac
from app.repeat import RepeatError, clean_rule, next_due, step

J = {"X-Requested-With": "fetch"}
WEEKLY = {"freq": "weekly", "interval": 1}


def make(client, llm, *actions, eid="imessage:r1", mac=True):
    llm.responder = lambda p: extraction(*actions)
    post(client, event_id=eid, text=f"stuff for {eid}")
    if mac:
        run_mac(client)
    return {i["title"]: i for i in items(client)}


def patch(client, item_id, **body):
    return client.patch(f"/api/v1/items/{item_id}", headers=J, json=body)


def test_rules_and_dates():
    assert clean_rule(None) is None
    assert clean_rule({"freq": "Monthly", "interval": "3"}) == {"freq": "monthly", "interval": 3}
    for bad in ({"freq": "hourly"}, {"freq": "weekly", "interval": 0}, "weekly"):
        with pytest.raises(RepeatError):
            clean_rule(bad)
    assert step(date(2026, 1, 31), {"freq": "monthly", "interval": 1}) == date(2026, 2, 28)
    assert step(date(2028, 2, 29), {"freq": "yearly", "interval": 1}) == date(2029, 2, 28)
    # late: skip ahead to today or later instead of piling up misses
    assert next_due(date(2026, 1, 1), WEEKLY, date(2026, 1, 20)) == date(2026, 1, 22)
    assert next_due(date(2026, 1, 1), WEEKLY, date(2026, 1, 2)) == date(2026, 1, 8)


def test_set_and_clear_repeat(client, llm):
    by = make(client, llm, reminder("Water the plants", due=day(1), time="09:00"))
    it = by["Water the plants"]
    r = patch(client, it["item_id"], repeat=WEEKLY)
    assert r.status_code == 200, r.text
    assert r.json()["item"]["repeat"] == WEEKLY
    save("item_repeat", r.json()["item"])
    (cmd,) = run_mac(client)
    assert cmd["op"] == "update_item" and cmd["payload"]["changes"] == {"repeat": WEEKLY}
    r = patch(client, it["item_id"], repeat=None)                       # explicit null stops it
    assert r.json()["item"]["repeat"] is None
    assert run_mac(client)[0]["payload"]["changes"] == {"repeat": None}
    r = patch(client, it["item_id"], title="Water the ferns")            # omitted = unchanged
    assert r.json()["item"]["repeat"] is None and r.json()["item"]["title"] == "Water the ferns"


def test_repeat_needs_a_reminder_and_gets_a_date(client, llm):
    by = make(client, llm, event("Soccer", f"{day(1)}T10:00", f"{day(1)}T11:00"),
              act("save_to_collection", collection="gift_ideas", title="Kindle", person="Wife"),
              reminder("Change the furnace filter"))
    assert patch(client, next(v for k, v in by.items() if k.startswith("Soccer"))["item_id"], repeat=WEEKLY).status_code == 400
    assert patch(client, by["Kindle"]["item_id"], repeat=WEEKLY).status_code == 400
    assert patch(client, by["Change the furnace filter"]["item_id"], repeat={"freq": "fortnightly"}).status_code == 400
    r = patch(client, by["Change the furnace filter"]["item_id"], repeat={"freq": "monthly", "interval": 3})
    it = r.json()["item"]
    assert it["due"] == client.app_state.daily.today().isoformat() and it["repeat"]["interval"] == 3
    assert run_mac(client)[0]["payload"]["changes"]["due"] == it["due"]


def test_pending_create_is_patched(client, llm):
    by = make(client, llm, reminder("Take out recycling", due=day(1), time="19:00"), mac=False)
    it = by["Take out recycling"]
    patch(client, it["item_id"], repeat={"freq": "weekly", "interval": 2})
    (cmd,) = run_mac(client)
    assert cmd["op"] == "create_reminder" and cmd["payload"]["repeat"] == {"freq": "weekly", "interval": 2}


def test_done_advances_and_sync_does_not_finish_it(client, llm):
    by = make(client, llm, reminder("Water the plants", due=day(1), time="09:00"))
    iid = by["Water the plants"]["item_id"]
    patch(client, iid, repeat=WEEKLY)
    run_mac(client)
    r = client.post(f"/api/items/{iid}/done", headers=J, json={"done": True}).json()
    assert r["ok"] and r["repeats"] and r["due"] == day(8) and r["status"] == "active"
    cmds = run_mac(client)
    assert [c["payload"]["changes"] for c in cmds] == [{"completed": True}]    # on time: no catch-up needed
    it = client.app_state.pipeline.items.get(iid)
    assert it["status"] == "active" and it["state"]["due"] == day(8)
    assert any(h["action"] == "done (repeats)" for h in client.app_state.pipeline.items.history(iid))
    apple = it["apple_item_id"]
    sync = lambda **kw: client.post("/api/agent/item-status", headers=AUTH,
                                    json={"items": [{"apple_item_id": apple, "kind": "reminder", **kw}]})
    sync(completed=True, due=day(1), due_time="09:00")      # the Mac hasn't caught up yet
    it = client.app_state.pipeline.items.get(iid)
    assert it["status"] == "active" and it["state"]["due"] == day(8)
    sync(completed=False, due=day(15), due_time="09:00")    # changed in Reminders: later dates are taken
    assert client.app_state.pipeline.items.get(iid)["state"]["due"] == day(15)


def test_late_repeat_catches_up_in_reminders_too(client, llm):
    by = make(client, llm, reminder("Pay the sitter", due=day(1), time="18:00"))
    iid = by["Pay the sitter"]["item_id"]
    patch(client, iid, repeat=WEEKLY)
    run_mac(client)
    db = client.app_state.db
    db.execute("UPDATE items SET state=json_set(state, '$.due', ?) WHERE item_id=?", (day(-15), iid))
    r = client.post(f"/api/items/{iid}/done", headers=J, json={}).json()
    assert date.fromisoformat(r["due"]) >= client.app_state.daily.today()
    cmds = run_mac(client)
    assert cmds[0]["payload"]["changes"] == {"completed": True}
    assert cmds[1]["payload"]["changes"] == {"due": r["due"]}
    # not repeating: done finishes it as before
    by = make(client, llm, reminder("Buy stamps", due=day(1)), eid="imessage:r2")
    sid = by["Buy stamps"]["item_id"]
    assert client.post(f"/api/items/{sid}/done", headers=J, json={}).json()["status"] == "completed"


def test_steps_checklist(client, llm):
    by = make(client, llm, reminder("Clean the garage", due=day(2)))
    iid = by["Clean the garage"]["item_id"]
    client.app_state.db.execute("UPDATE items SET state=json_set(state, '$.steps', json(?)) WHERE item_id=?",
                                (json.dumps(["Get bags", "Sort shelves", "Sweep"]), iid))
    s = lambda **b: client.post(f"/api/v1/items/{iid}/steps", headers=J, json=b)
    assert s(toggle=1).json()["item"]["steps_done"] == [1]
    assert s(toggle=0).json()["item"]["steps_done"] == [0, 1]
    assert s(toggle=0).json()["item"]["steps_done"] == [1]
    it = s(add="Donate the old bike").json()["item"]
    assert it["steps"][-1] == "Donate the old bike" and it["steps_done"] == [1]
    it = s(remove=0).json()["item"]                                   # indexes shift down
    assert it["steps"] == ["Sort shelves", "Sweep", "Donate the old bike"] and it["steps_done"] == [0]
    it = s(set=["Sweep", "Sort shelves"]).json()["item"]              # done follows the text
    assert it["steps"] == ["Sweep", "Sort shelves"] and it["steps_done"] == [1]
    it = client.get(f"/api/v1/items/{iid}", headers=J).json()["item"]
    assert it["status"] == "active"                                   # all steps done ≠ the task done
    assert s(toggle=9).status_code == 400 and s(add="  ").status_code == 400 and s().status_code == 400
    assert client.post("/api/v1/items/itm_nope/steps", headers=J, json={"toggle": 0}).status_code == 404
    save("item_steps", it)
