"""People v2 (needs attention, sections, dates, keep in touch, ask about someone, timeline) and
Lists v2 (smart lists, your Reminders lists with aisles and no duplicates, saved things as cards)."""
import asyncio
from datetime import datetime, timedelta

from conftest import AUTH, TZ, extraction, reminder
from test_api_v1 import save
from test_items import act, day, post, run_mac
from test_timeline import snapshot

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
def test_lists_overview_smart_and_mine(client, llm):
    snapshot(client)
    llm.responder = lambda p: extraction(reminder("Call the plumber", due=day(0), time="15:00"),
                                         act("waiting_on", title="Nick sends the invoice", person="Nick"))
    post(client, event_id="imessage:l1", text="call the plumber at 3, Nick will send the invoice")
    run_mac(client)
    d = g(client, "/api/v1/lists")
    smart = {s["key"]: s["count"] for s in d["smart"]}
    assert smart["today"] >= 2      # the plumber + library books (overdue)
    assert smart["upcoming"] >= 1   # car registration
    assert smart["someday"] >= 2    # milk, eggs
    mine = {m["name"]: m for m in d["mine"]}
    assert mine["Groceries"]["shopping"] and mine["Groceries"]["count"] == 3
    assert d["mine"][0]["name"] == "Groceries"     # shopping lists first
    assert any(s["key"] == "gift_ideas" for s in d["saved"])
    save("lists_v2", d)
    today_ = g(client, "/api/v1/lists/smart/today")["entries"]
    assert {"Call the plumber", "Return library books"} <= {e["title"] for e in today_}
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

    # hide a list
    client.put("/api/v1/lists/mine/Work", headers=J, json={"hidden": True})
    mine = g(client, "/api/v1/lists")["mine"]
    assert next(m for m in mine if m["name"] == "Work")["hidden"] and mine[-1]["name"] == "Work"
    assert client.get("/api/v1/lists/mine/Nope", headers=J).status_code == 404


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
    save("saved_cards", d)
    assert client.post(f"/api/v1/items/{c['item_id']}/saved_status", headers=J, json={"status": "meh"}).status_code == 400
    assert client.post(f"/api/v1/items/{c['item_id']}/saved_status", headers=J, json={"status": "loved"}).status_code == 200
    assert g(client, f"/api/v1/lists/saved/{key}")["cards"][0]["status"] == "loved"
