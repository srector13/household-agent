"""People v2 (needs attention, sections, dates, keep in touch, ask about someone, timeline) and
Lists v2 (smart lists, your Reminders lists with aisles and no duplicates, saved things as cards)."""
import asyncio
from datetime import datetime, timedelta

from conftest import AUTH, TZ, extraction, make_cfg, reminder
from test_api_v1 import save
from test_items import act, day, post, run_mac
from test_timeline import CATALOG, snapshot

J = {"X-Requested-With": "fetch"}


def g(client, url):
    r = client.get(url, headers=J)
    assert r.status_code == 200, r.text
    return r.json()


def today():
    return datetime.now(TZ).date()


def mmdd(days):
    return (today() + timedelta(days=days)).strftime("%m-%d")


# ---- People v2 -------------------------------------------------------------------------------------
def test_birthday_from_contacts_shows_in_attention_and_person(client, llm):
    r = client.post("/api/agent/avatars", headers=AUTH, json={"people": [
        {"handle": "+17855550000", "name": "Sarah Smith", "birthday": f"1985-{mmdd(5)}"}]})
    assert r.status_code == 200, r.text
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Kindle",
                                             person="Wife", source_quote="Kindle"))
    post(client, event_id="imessage:g1", text="I want a Kindle")
    run_mac(client)

    d = g(client, "/api/v1/people")
    wife = next(p for p in d["people"] if p["label"] == "Wife")
    assert wife["section"] == "family"
    assert wife["next_date"]["label"] == "Birthday" and wife["next_date"]["days"] == 5
    att = [a for a in d["attention"] if a["kind"] == "date"]
    assert att and att[0]["label"] == "Wife" and "1 gift idea" in att[0]["subtitle"]
    assert [s["key"] for s in d["sections"]][0] == "family"
    save("people_v2", d)

    p = g(client, f"/api/v1/people/{wife['key']}")
    assert any(x["label"] == "Birthday" for x in p["dates"])
    assert any(c["kind"] == "date" for c in p["coming_up"])
    assert isinstance(p["timeline"], list) and p["timeline"]
    assert p["owes_reply"] is None or isinstance(p["owes_reply"], dict)
    save("person_v2", p)


def test_profile_dates_and_one_off_dates(client):
    key = g(client, "/api/v1/people")["people"][0]["key"]
    r = client.put(f"/api/v1/people/{key}/profile", headers=J,
                   json={"dates": [f"Anniversary: {mmdd(1)}", f"Surgery: {(today() - timedelta(days=3)).isoformat()}"]})
    assert r.status_code == 200, r.text
    dates = g(client, f"/api/v1/people/{key}")["dates"]
    by = {x["label"]: x for x in dates}
    assert by["Anniversary"]["days"] == 1
    assert by["Surgery"]["on"] is None   # a one-off in the past doesn't come back


def test_owes_reply_and_waiting_in_attention(client, llm):
    llm.responder = lambda p: extraction()
    post(client, event_id="imessage:q1", text="Are you free Saturday for dinner?",
         received_at=(datetime.now(TZ) - timedelta(hours=3)).isoformat())
    d = g(client, "/api/v1/people")
    assert any(a["kind"] == "reply" and a["label"] == "Wife" for a in d["attention"])
    key = next(p["key"] for p in d["people"] if p["label"] == "Wife")
    owes = g(client, f"/api/v1/people/{key}")["owes_reply"]
    assert owes and "Saturday" in owes["text"]
    # dismissed (you answered some other way): gone from Needs Attention and from their page; Undo brings it back
    nudge = "reply:" + owes["event_id"]
    assert client.post("/api/v1/people/attention", headers=J, json={"id": nudge, "action": "dismiss"}).status_code == 200
    assert not any(a["kind"] == "reply" for a in g(client, "/api/v1/people")["attention"])
    assert g(client, f"/api/v1/people/{key}")["owes_reply"] is None
    client.post("/api/v1/people/attention", headers=J, json={"id": nudge, "action": "clear"})
    assert g(client, f"/api/v1/people/{key}")["owes_reply"]["event_id"] == owes["event_id"]


def test_keep_in_touch_cadence_and_checkin(client, llm):
    key = g(client, "/api/v1/people")["people"][0]["key"]
    assert client.put(f"/api/v1/people/{key}/cadence", headers=J, json={"days": 0}).status_code == 400
    r = client.put(f"/api/v1/people/{key}/cadence", headers=J, json={"days": 7})
    assert r.status_code == 200 and r.json()["cadence_days"] == 7
    d = g(client, "/api/v1/people")
    wife = next(p for p in d["people"] if p["key"] == key)
    assert wife["cadence_days"] == 7
    assert any(a["kind"] == "checkin" for a in d["attention"])   # never talked → due
    cards = g(client, "/api/v1/plan")
    assert any(c.get("checkin_key") == key for c in cards["cards"])
    r = client.post(f"/api/v1/people/{key}/checkin", headers=J, json={"how": "text"})
    assert r.status_code == 200, r.text
    cmd = run_mac(client)[0]
    assert cmd["op"] == "create_reminder" and cmd["payload"]["title"].startswith("Text Wife")
    assert cmd["payload"]["due"] == today().isoformat()
    client.put(f"/api/v1/people/{key}/cadence", headers=J, json={"days": None})
    assert g(client, "/api/v1/people")["people"][0]["cadence_days"] is None


def test_ask_about_one_person(client, llm):
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Kindle",
                                             person="Wife", source_quote="Kindle"))
    post(client, event_id="imessage:a1", text="I want a Kindle")
    run_mac(client)
    seen = {}

    def answer(name, messages):
        seen["prompt"] = messages[-1]["content"]
        return {"answer": "A Kindle.", "sources": []}
    llm.json_responder = answer
    key = g(client, "/api/v1/people")["people"][0]["key"]
    r = client.post("/api/v1/ask", headers=J, json={"question": "gift ideas?", "person": key})
    assert r.status_code == 200, r.text
    assert "Kindle" in seen["prompt"]


# ---- Lists v2 --------------------------------------------------------------------------------------
MORE = [   # on top of the usual four: three more for Work, and two with no date that are not groceries
    {"id": "R-exp", "title": "Submit expense report", "list": "Work", "due": day(0), "due_time": "17:00"},
    {"id": "R-deck", "title": "Finish the deck", "list": "Work", "due": day(3)},
    {"id": "R-inv", "title": "Send the invoice", "list": "Work", "due": day(5)},
    {"id": "R-gutters", "title": "Clean the gutters", "list": "Household"},
    {"id": "R-bike", "title": "Fix the bike", "list": "Household"},
]


def more(client, extra=(), drop=(), **over):
    """The usual snapshot plus MORE (and `extra`, without the ids in `drop`)."""
    base = [{"id": "R-reg", "title": "Renew car registration", "list": "Work", "list_color": "#8E8E93",
             "due": day(1), "due_time": "13:00"},
            {"id": "R-late", "title": "Return library books", "list": "Groceries", "due": day(-2)},
            {"id": "R-milk", "title": "Milk", "list": "Groceries", "list_color": "#FF9500"},
            {"id": "R-eggs", "title": "Eggs", "list": "Groceries", "list_color": "#FF9500"}]
    return snapshot(client, reminders=[r for r in base + MORE + list(extra) if r["id"] not in drop], **over)


def test_lists_overview_smart_and_mine(client, llm):
    more(client)
    llm.responder = lambda p: extraction(reminder("Call the plumber", due=day(0), time="15:00"),
                                         act("waiting_on", title="Wife sends the invoice", person="Wife"))
    post(client, event_id="imessage:l1", text="call the plumber at 3, I will send the invoice")
    run_mac(client)
    d = g(client, "/api/v1/lists")
    smart = {s["key"]: s for s in d["smart"]}
    assert smart["today"]["count"] == 3      # the plumber, the expense report, library books (overdue)
    assert smart["today"]["overdue"] == 1    # "1 overdue" on the Today tile
    assert smart["upcoming"]["count"] == 3 and smart["upcoming"]["overdue"] == 0
    # Someday is what has no date and is not a grocery: the gutters and the bike, not Milk and Eggs
    assert smart["someday"]["count"] == 2
    someday = [e["title"] for e in g(client, "/api/v1/lists/smart/someday")["entries"]]
    assert someday == ["Clean the gutters", "Fix the bike"]
    # faces on the Waiting On tile, and only there
    assert smart["waiting"]["count"] == 1
    assert [p["label"] for p in smart["waiting"]["people"]] == ["Wife"]
    assert {"key", "label", "photo"} <= set(smart["waiting"]["people"][0])
    assert all(smart[k]["people"] == [] for k in ("today", "upcoming", "someday"))

    mine = {m["name"]: m for m in d["mine"]}
    assert mine["Groceries"]["shopping"] and mine["Groceries"]["count"] == 3
    # shopping lists first, then A–Z: Work has more on it than Household and still comes after it
    assert mine["Work"]["count"] > mine["Household"]["count"]
    assert [m["name"] for m in d["mine"]] == ["Groceries", "Household", "Work", "⏳ Waiting on"]
    # Second Brain's own waiting list is the Waiting On tile again: it starts hidden, without its emoji
    own = mine["⏳ Waiting on"]
    assert own["system"] and own["hidden"] and own["title"] == "Waiting on" and own["count"] == 1
    assert not mine["Groceries"]["system"] and mine["Groceries"]["title"] == "Groceries"
    assert any(s["key"] == "gift_ideas" for s in d["saved"])
    saved = {s["key"]: s for s in d["saved"]}
    assert saved["someday"]["label"] == "Ideas"            # one Someday in the app: the smart list
    assert saved["places"]["tracks_status"] and not saved["about_person"]["tracks_status"]
    assert d["done_today"] == 0
    save("lists_v2", d)
    today_ = g(client, "/api/v1/lists/smart/today")["entries"]
    # a grocery with a date is still due: it stays in Today
    assert [e["title"] for e in today_] == ["Return library books", "Call the plumber", "Submit expense report"]
    assert today_[0]["list"] == "Groceries" and today_[0]["late"]
    assert client.get("/api/v1/lists/smart/nope", headers=J).status_code == 404


def test_grocery_list_aisles_add_dedupe_and_hide(client, llm):
    snapshot(client)
    d = g(client, "/api/v1/lists/mine/groceries")
    assert d["name"] == "Groceries" and d["shopping"]
    aisles = {e["title"]: e["aisle"] for s in d["sections"] for e in s["entries"]}
    assert aisles["Milk"] == "Dairy & eggs" and aisles["Eggs"] == "Dairy & eggs"

    # "2% milk" is already there as "Milk"
    r = client.post("/api/v1/lists/mine/Groceries/items", headers=J, json={"title": "2% Milk"})
    assert r.json()["status"] == "merged" and r.json()["existing"]["title"] == "Milk"
    # a new one goes to Groceries with no due date, even with routing off
    r = client.post("/api/v1/lists/mine/Groceries/items", headers=J, json={"title": "Bananas"})
    assert r.status_code == 200, r.text and r.json()["aisle"] == "Produce"
    cmd = run_mac(client)[0]
    assert cmd["payload"]["list"] == "Groceries" and cmd["payload"]["due"] is None
    d = g(client, "/api/v1/lists/mine/Groceries")
    produce = next(s for s in d["sections"] if s["title"] == "Produce")
    assert [e["title"] for e in produce["entries"]] == ["Bananas"]
    save("list_detail", d)

    # move something to another aisle; it stays there
    assert client.post("/api/v1/lists/mine/Groceries/aisle", headers=J,
                       json={"title": "Bananas", "aisle": "Nope"}).status_code == 400
    client.post("/api/v1/lists/mine/Groceries/aisle", headers=J, json={"title": "bananas", "aisle": "Snacks"})
    d = g(client, "/api/v1/lists/mine/Groceries")
    assert any(s["title"] == "Snacks" and s["entries"][0]["title"] == "Bananas" for s in d["sections"])

    # tick it off → in "checked", ready to add again
    iid = next(e["item_id"] for s in d["sections"] for e in s["entries"] if e["title"] == "Bananas")
    assert client.post(f"/api/items/{iid}/done", headers=J).status_code == 200
    run_mac(client)
    d = g(client, "/api/v1/lists/mine/Groceries")
    assert [c["title"] for c in d["checked"]] == ["Bananas"]
    assert d["checked"][0]["item_id"] == iid and d["checked"][0]["apple_id"] is None and d["checked"][0]["today"]

    # hide a list
    r = client.put("/api/v1/lists/mine/Work", headers=J, json={"hidden": True}).json()
    assert r == {"ok": True, "hidden": True, "shopping": False}
    mine = [m for m in g(client, "/api/v1/lists")["mine"] if not m["system"]]
    assert next(m for m in mine if m["name"] == "Work")["hidden"] and mine[-1]["name"] == "Work"
    assert client.put("/api/v1/lists/mine/Work", headers=J, json={}).status_code == 400
    assert client.put("/api/v1/lists/mine/Work", headers=J, json={"hidden": "yes"}).status_code == 400
    assert client.get("/api/v1/lists/mine/Nope", headers=J).status_code == 404


def test_shopping_is_whole_words_and_your_choice_wins(client, llm):
    from app.lists import is_shopping
    for name in ("Groceries", "🛒 Grocery", "Costco & Target run", "Farmers market", "Trader Joe's", "Sam’s Club",
                 "Whole Foods", "Food drive"):
        assert is_shopping(name), name
    for name in ("Marketing", "Bookstore", "Restore the deck", "Seafood recipes", "Household", "Work"):
        assert not is_shopping(name), name

    cat = CATALOG + [{"title": "Marketing", "color": "#FF2D55", "kind": "reminder", "account": "iCloud"}]
    more(client, calendars=cat, extra=[{"id": "R-ads", "title": "Book the ads", "list": "Marketing"}])
    mine = {m["name"]: m for m in g(client, "/api/v1/lists")["mine"]}
    assert not mine["Marketing"]["shopping"] and mine["Groceries"]["shopping"]
    assert g(client, "/api/v1/lists/mine/Marketing")["aisles"] == []

    # switch a list on: it is laid out by aisle, comes first with the shopping lists, and leaves Someday
    r = client.put("/api/v1/lists/mine/Household", headers=J, json={"shopping": True}).json()
    assert r == {"ok": True, "hidden": False, "shopping": True}
    d = g(client, "/api/v1/lists/mine/Household")
    assert d["shopping"] and d["aisles"] and all(s["title"] in d["aisles"] for s in d["sections"])
    home = g(client, "/api/v1/lists")
    assert [m["name"] for m in home["mine"]][:2] == ["Groceries", "Household"]
    assert [e["title"] for e in g(client, "/api/v1/lists/smart/someday")["entries"]] == ["Book the ads"]

    # switch one off: the stored choice beats the name, on every screen
    client.put("/api/v1/lists/mine/Groceries", headers=J, json={"shopping": False})
    d = g(client, "/api/v1/lists/mine/groceries")
    assert not d["shopping"] and d["aisles"] == [] and [s["title"] for s in d["sections"]] == [None]
    assert d["sections"][0]["entries"][0]["title"] == "Return library books"       # by date, then A–Z
    someday = [e["title"] for e in g(client, "/api/v1/lists/smart/someday")["entries"]]
    assert someday == ["Book the ads", "Eggs", "Milk"]
    # an add is one to-do there now: no aisle
    r = client.post("/api/v1/lists/mine/Groceries/items", headers=J, json={"title": "Bananas"}).json()
    assert r["ok"] and r["aisle"] is None

    # null: back to the guess from the name
    r = client.put("/api/v1/lists/mine/Groceries", headers=J, json={"shopping": None}).json()
    assert r["shopping"] is True
    assert client.put("/api/v1/lists/mine/Household", headers=J, json={"shopping": None}).json()["shopping"] is False
    assert client.put("/api/v1/lists/mine/Work", headers=J, json={"shopping": "yes"}).status_code == 400
    # both at once
    r = client.put("/api/v1/lists/mine/Work", headers=J, json={"hidden": True, "shopping": True}).json()
    assert r == {"ok": True, "hidden": True, "shopping": True}


def test_your_order_of_lists(client):
    more(client)
    names = lambda: [m["name"] for m in g(client, "/api/v1/lists")["mine"]]   # noqa: E731
    assert names() == ["Groceries", "Household", "Work", "⏳ Waiting on"]
    r = client.put("/api/v1/lists/order", headers=J, json={"names": ["Work", "work", " Household ", "Groceries"]})
    assert r.json() == {"ok": True, "names": ["Work", "Household", "Groceries"]}
    assert names() == ["Groceries", "Work", "Household", "⏳ Waiting on"]      # shopping lists stay first
    # two shopping lists keep your order between themselves; a list you did not name goes after, A–Z
    client.put("/api/v1/lists/mine/Household", headers=J, json={"shopping": True})
    client.put("/api/v1/lists/order", headers=J, json={"names": ["Household", "Groceries"]})
    assert names() == ["Household", "Groceries", "Work", "⏳ Waiting on"]
    # hidden lists stay last
    client.put("/api/v1/lists/mine/Household", headers=J, json={"hidden": True})
    assert names()[-2:] == ["Household", "⏳ Waiting on"]
    for bad in ({}, {"names": "Work"}, {"names": ["Work", 3]}, {"names": [""]}):
        assert client.put("/api/v1/lists/order", headers=J, json=bad).status_code == 400


def test_second_brains_waiting_list_starts_hidden(client, llm):
    more(client)
    own = lambda: next(m for m in g(client, "/api/v1/lists")["mine"] if m["system"])   # noqa: E731
    assert own()["name"] == "⏳ Waiting on" and own()["hidden"]
    d = g(client, "/api/v1/lists/mine/⏳ Waiting on")
    assert d["system"] and d["hidden"] and d["title"] == "Waiting on"
    # shown from Edit Lists, it stays shown; hidden again, it is hidden
    assert client.put("/api/v1/lists/mine/⏳ Waiting on", headers=J, json={"hidden": False}).json()["hidden"] is False
    assert not own()["hidden"] and not g(client, "/api/v1/lists/mine/⏳ Waiting on")["hidden"]
    client.put("/api/v1/lists/mine/⏳ Waiting on", headers=J, json={"hidden": True})
    assert own()["hidden"]
    # a list of yours with an emoji keeps it
    more(client, calendars=CATALOG + [{"title": "🎄 Christmas", "color": None, "kind": "reminder", "account": None}])
    tree = next(m for m in g(client, "/api/v1/lists")["mine"] if "Christmas" in m["name"])
    assert tree["title"] == "🎄 Christmas" and not tree["system"] and not tree["hidden"]


def test_a_ticked_reminder_of_yours_is_in_checked_completed_and_done_today(client, llm):
    """Your own reminders, ticked in the app, show where Second Brain's do: "In Cart", Completed, "5 today"."""
    more(client)
    assert g(client, "/api/v1/lists")["done_today"] == 0
    assert client.post("/api/v1/apple/R-milk/done", headers=J, json={"done": True}).json()["ok"]
    d = g(client, "/api/v1/lists/mine/Groceries")
    assert d["count"] == 2 and "Milk" not in [e["title"] for s in d["sections"] for e in s["entries"]]
    assert d["checked"] == [{"item_id": None, "apple_id": "R-milk", "title": "Milk", "at": d["checked"][0]["at"],
                             "today": True}]
    assert g(client, "/api/v1/lists")["done_today"] == 1
    # one of Second Brain's own, ticked after it: newest first, both today
    r = client.post("/api/v1/lists/mine/Groceries/items", headers=J, json={"title": "Bananas"})
    assert r.status_code == 200, r.text
    run_mac(client)
    d = g(client, "/api/v1/lists/mine/Groceries")
    iid = next(e["item_id"] for s in d["sections"] for e in s["entries"] if e["title"] == "Bananas")
    client.post(f"/api/items/{iid}/done", headers=J)
    run_mac(client)
    d = g(client, "/api/v1/lists/mine/Groceries")
    assert [(c["title"], c["today"]) for c in d["checked"]] == [("Bananas", True), ("Milk", True)]
    assert g(client, "/api/v1/lists")["done_today"] == 2
    save("list_checked", d)

    # Completed: asked for with apple=1, as rows shaped like items, newest first
    h = g(client, "/api/v1/items?tab=history&apple=1")["items"]
    assert [i["title"].split(" · ")[0] for i in h[:2]] == ["Bananas", "Milk"]
    milk = h[1]
    assert milk["id"] == "apple:R-milk" and milk["apple_id"] == "R-milk" and milk["status"] == "completed"
    assert milk["list"] == "Groceries" and milk["completed_at"] == d["checked"][1]["at"] and milk["steps"] == []
    assert "apple_id" not in h[0]                       # one of Second Brain's: un-ticked by its item id
    save("items_completed", g(client, "/api/v1/items?tab=history&apple=1"))
    # an older app does not ask, and does not get rows it cannot open
    assert "Milk" not in [i["title"] for i in g(client, "/api/v1/items?tab=history")["items"]]

    # ticked the day before yesterday: still listed, but not "today"; older than that: gone
    ext = client.app_state.lists.external
    ext.mark_done("R-eggs", True, at=datetime.now(TZ) - timedelta(days=1, hours=23))
    eggs = next(c for c in g(client, "/api/v1/lists/mine/Groceries")["checked"] if c["title"] == "Eggs")
    assert eggs["apple_id"] == "R-eggs" and not eggs["today"]
    assert g(client, "/api/v1/lists")["done_today"] == 2
    ext.mark_done("R-eggs", False)
    ext.mark_done("R-eggs", True, at=datetime.now(TZ) - timedelta(days=4))
    assert "Eggs" not in [c["title"] for c in g(client, "/api/v1/lists/mine/Groceries")["checked"]]

    # un-ticked: back on the list, out of every finished group
    client.post("/api/v1/apple/R-milk/done", headers=J, json={"done": False})
    d = g(client, "/api/v1/lists/mine/Groceries")
    assert "Milk" in [e["title"] for s in d["sections"] for e in s["entries"]]
    assert "Milk" not in [c["title"] for c in d["checked"]]
    assert g(client, "/api/v1/lists")["done_today"] == 1
    # a reminder ticked in Reminders itself just leaves the snapshot: no record, so nowhere here
    more(client, drop=("R-reg",))
    assert "Renew car registration" not in [i["title"] for i in g(client, "/api/v1/items?tab=history&apple=1")["items"]]


def test_a_tick_made_on_the_mac_counts_by_its_time_not_its_text(client, llm):
    """The Mac reports a tick with its own offset ("00:01:00-06:00") and the brain writes UTC, so the two
    are compared as times: one made a minute after midnight is today's, one a minute before is not."""
    more(client)
    for title in ("Bananas", "Coffee"):
        assert client.post("/api/v1/lists/mine/Groceries/items", headers=J, json={"title": title}).status_code == 200
    run_mac(client)
    d = g(client, "/api/v1/lists/mine/Groceries")
    ids = {e["title"]: e["item_id"] for s in d["sections"] for e in s["entries"] if e["item_id"]}
    midnight = datetime.combine(datetime.now(TZ).date(), datetime.min.time(), TZ)
    for title, at in (("Bananas", midnight + timedelta(minutes=1)), ("Coffee", midnight - timedelta(minutes=1))):
        client.app_state.db.execute("UPDATE items SET status='completed', completed_at=? WHERE item_id=?",
                                    (at.isoformat(), ids[title]))
    # one of your own, ticked here an hour before midnight (stored in UTC): between the two
    client.app_state.lists.external.mark_done("R-milk", True, at=midnight - timedelta(hours=1))
    checked = g(client, "/api/v1/lists/mine/Groceries")["checked"]
    assert [(c["title"], c["today"]) for c in checked] == [("Bananas", True), ("Coffee", False), ("Milk", False)]
    assert g(client, "/api/v1/lists")["done_today"] == 1
    done = [i["title"].split(" · ")[0] for i in g(client, "/api/v1/items?tab=history&apple=1")["items"]]
    assert done[:3] == ["Bananas", "Coffee", "Milk"]


def test_everything_open_in_one_payload(client, llm):
    """GET /lists/all: what each client keeps and searches on the device."""
    more(client)
    llm.responder = lambda p: extraction(reminder("Call the plumber", due=day(0), time="15:00"),
                                         act("create_event", title="Piano lesson", start=f"{day(1)}T16:30:00",
                                             end=f"{day(1)}T17:15:00"),
                                         act("save_to_collection", collection="places", person="Wife",
                                             title="Taqueria El Sol on Main St", url="https://example.com/sol"))
    post(client, event_id="imessage:a1", text="We should try the new taco place on Main https://example.com/sol")
    run_mac(client)
    llm.responder = lambda p: extraction(reminder("Maybe paint the fence", due=day(-2)))
    post(client, event_id="imessage:a2", text="we should paint the fence sometime")      # past date → review
    a = g(client, "/api/v1/lists/all")
    assert set(a) == {"entries", "saved", "events", "review"}
    titles = [e["title"] for e in a["entries"]]
    assert {"Milk", "Eggs", "Call the plumber", "Clean the gutters", "Return library books"} <= set(titles)
    assert titles[0] == "Return library books"                     # soonest first, no date last
    milk = next(e for e in a["entries"] if e["title"] == "Milk")
    assert milk["list"] == "Groceries" and milk["apple_id"] == "R-milk" and milk["item_id"] is None
    plumber = next(e for e in a["entries"] if e["title"] == "Call the plumber")
    assert plumber["item_id"] and plumber["from_label"] == "Wife"
    # searched by note and link too: your own note, not the one Second Brain writes into Reminders
    assert plumber["notes"] is None and plumber["url"] is None
    r = client.patch(f"/api/v1/items/{plumber['item_id']}", headers=J, json={"notes": "Ask about the water heater"})
    assert r.status_code == 200, r.text
    a = g(client, "/api/v1/lists/all")
    assert next(e for e in a["entries"] if e["title"] == "Call the plumber")["notes"] == "Ask about the water heater"
    # a row wraps and then uses the short form; only a widget line goes down to the tiny one
    forms = {e["title"]: (e["short_title"], e["tiny_title"]) for e in a["entries"]}
    assert forms["Renew car registration"] == ("Renew car", "Renew car") and forms["Clean the gutters"] == (None, "Gutters")
    assert "Maybe paint the fence" not in titles and "Piano lesson" not in titles
    place = a["saved"][0]
    assert place["title"] == "Taqueria El Sol on Main St" and place["collection"] == "places"
    assert place["collection_label"] == "Places to try" and place["url"] == "https://example.com/sol"
    assert [e["title"] for e in a["events"]] == ["Piano lesson"] and a["events"][0]["kind"] == "event"
    assert [r["title"] for r in a["review"]] == ["Maybe paint the fence"] and a["review"][0]["status"] == "proposed"
    assert a["review"][0]["origin"]["sender"] == "Wife"
    save("lists_all", a)
    # nothing that is done
    client.post("/api/v1/apple/R-milk/done", headers=J, json={"done": True})
    assert "Milk" not in [e["title"] for e in g(client, "/api/v1/lists/all")["entries"]]


def test_the_ideas_collection_has_one_name(tmp_path):
    from app.config import DEFAULT_COLLECTIONS
    assert next(c.label for c in DEFAULT_COLLECTIONS if c.key == "someday") == "Ideas"
    old = [c.model_dump() | {"label": "Someday / ideas"} if c.key == "someday" else c.model_dump()
           for c in DEFAULT_COLLECTIONS]
    cfg = make_cfg(tmp_path, collections=old)                     # settings saved before 0.32
    assert next(c.label for c in cfg.collections if c.key == "someday") == "Ideas"
    mine = [c.model_dump() | {"label": "Projects"} if c.key == "someday" else c.model_dump() for c in DEFAULT_COLLECTIONS]
    assert next(c.label for c in make_cfg(tmp_path, collections=mine).collections if c.key == "someday") == "Projects"


def test_unknown_groceries_go_to_your_model(client, llm):
    snapshot(client, reminders=[{"id": "R-x", "title": "Gochujang", "list": "Groceries"}])
    llm.json_responder = lambda name, messages: {"aisles": ["Pantry"]} if name == "aisles" else RuntimeError()
    lists = client.app_state.lists
    assert asyncio.run(lists.classify()) == 1
    d = g(client, "/api/v1/lists/mine/Groceries")
    assert d["sections"][0]["title"] == "Pantry"


def test_saved_cards_preview_and_status(client, llm):
    llm.responder = lambda p: extraction(act("save_to_collection", collection="watch_read", title="The Bear",
                                             url="https://example.com/the-bear", source_quote="watch The Bear"))
    post(client, event_id="imessage:s1", text="You have to watch The Bear https://example.com/the-bear")
    run_mac(client)
    lists = client.app_state.lists

    async def fetch(url):
        return ('<html><head><meta property="og:title" content="The Bear | FX">'
                '<meta property="og:image" content="/img/bear.jpg"><meta property="og:site_name" content="FX">'
                '</head></html>')
    lists._fetch = fetch
    key = next(s["key"] for s in g(client, "/api/v1/lists")["saved"] if s["count"])
    d = g(client, f"/api/v1/lists/saved/{key}")
    c = d["cards"][0]
    assert c["title"] == "The Bear" and c["who"] == "Wife" and "watch The Bear" in c["quote"]
    assert c["image"] == "https://example.com/img/bear.jpg" and c["site"] == "FX" and c["status"] == "want"
    # the quote that can be shown whole: the link is gone, nothing is cut
    assert c["quote_short"] == "You have to watch The Bear"
    # who sent it, with her photo's path and the key of her page
    assert c["who_ref"]["label"] == "Wife" and c["who_ref"]["key"] and "photo" in c["who_ref"]
    assert c["person_ref"] == c["who_ref"] and c["collection"] == "watch_read" and c["collection_label"] == "Watch & read"
    assert d["tracks_status"] is True
    save("saved_cards", d)
    assert client.post(f"/api/v1/items/{c['item_id']}/saved_status", headers=J, json={"status": "meh"}).status_code == 400
    assert client.post(f"/api/v1/items/{c['item_id']}/saved_status", headers=J, json={"status": "loved"}).status_code == 200
    assert g(client, f"/api/v1/lists/saved/{key}")["cards"][0]["status"] == "loved"


def test_saved_quote_is_whole_or_absent():
    from app.lists import QUOTE_MAX, quote_short
    assert QUOTE_MAX == 70
    assert quote_short("We should try the new taco place on Main") == "We should try the new taco place on Main"
    assert quote_short("You have to watch The Bear https://example.com/the-bear") == "You have to watch The Bear"
    assert quote_short("Look at this: www.example.com/x") == "Look at this"
    # as many opening sentences as fit, never part of one
    said = "Loved it! You should go. Really, it is the best taco place I have been to in a very long time."
    assert quote_short(said) == "Loved it! You should go."
    # "Dr." and an initial do not end a sentence
    assert quote_short("Dr. Lee’s office called. They need Emma’s records by Friday, the whole file.") == \
        "Dr. Lee’s office called."
    assert quote_short("Ask J. Smith about the fence. Thanks") == "Ask J. Smith about the fence. Thanks"
    # the first sentence alone is too long: no quote on the row (the sheet has the whole message)
    long = "This first sentence goes on and on, well past the seventy characters a row has room for. Short."
    assert quote_short(long) is None
    assert quote_short("https://example.com/only-a-link") is None and quote_short(None) is None and quote_short("") is None
    exactly = "x" * 70
    assert quote_short(exactly) == exactly and quote_short(exactly + "x") is None
    assert not any((quote_short(t) or "").endswith("…") for t in (said, long, exactly))


def test_saved_cards_say_who_it_is_for_and_what_tracks_status(client, llm):
    llm.responder = lambda p: extraction(
        act("save_to_collection", collection="gift_ideas", person="Wife", title="Kindle", url="https://example.com/k"),
        act("save_to_collection", collection="about_person", person="Nick", title="Loves fly fishing"))
    post(client, event_id="imessage:g1", text="I'd love a kindle. And Nick loves fly fishing, remember that")
    run_mac(client)
    gifts = g(client, "/api/v1/lists/saved/gift_ideas")
    assert gifts["tracks_status"] and gifts["cards"][0]["person_ref"]["label"] == "Wife"     # "For Wife"
    facts = g(client, "/api/v1/lists/saved/about_person")
    assert facts["tracks_status"] is False                    # facts: no ring, no heart
    fact = facts["cards"][0]
    assert fact["person"] == "Nick" and fact["who"] == "Wife" and fact["who_ref"]["label"] == "Wife"
    assert fact["person_ref"]["label"] == "Nick" and fact["person_ref"]["key"]      # a row to Nick's page
    assert fact["quote_short"] == "I'd love a kindle. And Nick loves fly fishing, remember that"
    save("saved_facts", facts)
