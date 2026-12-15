"""Short titles for the Lock Screen and small widgets: rules at once, the model's (checked) when it answers, yours wins."""
import asyncio

from conftest import AUTH, extraction, reminder
from app.short import MAX, TINY, clean, compress, needs_short
from test_items import day, items, post, run_mac

J = {"X-Requested-With": "fetch"}


def shorten(name, messages):
    """A fake model: '1. Check rattling noise in the car' → 'Car rattling noise' etc."""
    out = []
    for line in messages[-1]["content"].splitlines():
        n, _, title = line.partition(". ")
        short, tiny = {"Check rattling noise in the car": ("Car rattling noise", "Car noise"),
                       "Get kids clothes out for tomorrow morning": ("Kids' clothes out", "Kids' clothes"),
                       "Renew the passport before the trip to Mexico": ("Passport for Cancun!", "Passport")}.get(title, ("", ""))
        if short:
            out.append({"n": int(n), "short": short, "tiny": tiny})
    return {"titles": out}


def test_rules():
    assert not needs_short("Look for Luca's Cream")      # 21 chars: fits on the Lock Screen
    assert needs_short("Look for Luca's Cream!") and not needs_short("Pay bill")
    assert MAX == 21 and TINY == 12
    assert clean("  “Car rattling noise” ", "Check rattling noise in the car") == "Car rattling noise"
    assert clean("Check rattling noise in the car", "Check rattling noise in the car") is None   # not shorter
    assert clean("Auto sound", "Check rattling noise in the car") is None          # made-up words
    assert clean("Emma dentist appt", "Dentist appointment for Emma at 3:30") == "Emma dentist appt"  # abbreviations ok
    assert clean("Plumber re: sink", "Call the plumber about the sink · Sarah", TINY) is None    # too long for tiny …
    assert clean("Plumber sink", "Call the plumber about the sink · Sarah", TINY) == "Plumber sink"  # … this fits


def test_rule_based_short_forms_keep_the_context():
    cases = {   # title → (short ≤ 21, tiny ≤ 12)
        "Check bag for kids' food": ("Bag for kids' food", None),
        "Grab candy and stuff from car": ("Grab candy from car", "Candy car"),
        "Check if sweater is for Luca today": ("Sweater is for Luca", "Sweater Luca"),
        "Call the plumber about the sink · Sarah": ("Call plumber re: sink", "Plumber sink"),
        "Dentist appointment for Emma at 3:30": ("Dentist appt for Emma", "Dentist Emma"),
        "Pick up Emma from school at 3": ("Get Emma from school", "Emma school"),
        "Remember to pick up the dry cleaning": ("Get the dry cleaning", "Dry cleaning"),
        "Coffee with Jen at Blue Door Cafe": (None, "Coffee Jen"),
    }
    for title, (short, tiny) in cases.items():
        s, t = compress(title, MAX), compress(title, TINY)
        assert len(s) <= MAX and len(t) <= TINY, title
        if short:
            assert s == short, (title, s)
        if tiny:
            assert t == tiny, (title, t)
    assert compress("Pay the water bill", MAX) == "Pay the water bill"           # fits: untouched
    assert compress("Supercalifragilisticexpialidocious", TINY).endswith("…")


def test_generated_in_batches_and_shown_on_the_timeline(client, llm):
    llm.responder = lambda p: extraction(reminder("Check rattling noise in the car", due=day(0), time="23:58"),
                                         reminder("Get kids clothes out for tomorrow morning"),
                                         reminder("Pay bill", due=day(0), time="23:59"))
    post(client, text="car noise, kids clothes, bill")
    run_mac(client)
    client.post("/api/agent/snapshot", headers=AUTH, json={"reminders": [
        {"id": "R1", "title": "Renew the passport before the trip to Mexico", "list": "Personal", "due": day(0)}]})
    shorts = client.app_state.shorts
    assert "Pay bill" not in shorts.pending()               # fits already
    calls = []
    llm.json_responder = lambda n, m: calls.append(n) or shorten(n, m)
    asyncio.run(shorts.run())
    assert calls == ["short_titles"]
    assert shorts.pending() == []                            # the passport one got a word-boundary trim instead
    t = client.get("/api/v1/timeline", headers=J).json()
    by = {e["title"]: e for e in t["entries"]}
    car = next(v for k, v in by.items() if k.startswith("Check rattling"))
    assert car["short_title"] == "Car rattling noise" and car["tiny_title"] == "Car noise"
    assert next(v for k, v in by.items() if k.startswith("Pay bill"))["short_title"] is None
    w = client.get("/api/v1/widget", headers=J).json()
    kids = next(e for e in w["todos"] if e["title"].startswith("Get kids clothes"))
    assert kids["short_title"] == "Kids' clothes out"
    passport = next(e for e in t["entries"] + w["todos"] if e["title"].startswith("Renew the passport"))
    # "Cancun" was made up, so the rules answer for short; the model's tiny one passed
    assert passport["short_title"] == "Passport trip Mexico" and passport["tiny_title"] == "Passport"
    assert asyncio.run(shorts.run()) == 0 and calls == ["short_titles"]   # nothing left: no more calls


def test_yours_wins_and_a_new_title_gets_a_new_one(client, llm):
    llm.responder = lambda p: extraction(reminder("Check rattling noise in the car", due=day(0), time="23:58"))
    post(client, text="car noise")
    run_mac(client)
    llm.json_responder = shorten
    asyncio.run(client.app_state.shorts.run())
    it = next(i for i in items(client) if i["title"].startswith("Check rattling"))
    r = client.patch(f"/api/v1/items/{it['item_id']}", headers=J, json={"short_title": "Car noise"}).json()
    assert r["item"]["short_title"] == "Car noise" and r["item"]["short_title_mine"]
    r = client.patch(f"/api/v1/items/{it['item_id']}", headers=J, json={"short_title": ""}).json()
    assert r["item"]["short_title"] == "Car rattling noise" and not r["item"]["short_title_mine"]
    client.patch(f"/api/v1/items/{it['item_id']}", headers=J, json={"short_title": "Car noise"})
    r = client.patch(f"/api/v1/items/{it['item_id']}", headers=J,
                     json={"title": "Take the car in about the rattling noise"}).json()
    # the rules answer at once; the model gets asked on the next batch
    assert not r["item"]["short_title_mine"] and r["item"]["short_title"] == "Car rattling noise"
    assert r["item"]["tiny_title"] and len(r["item"]["tiny_title"]) <= 12
    assert any(t.startswith("Take the car in") for t in client.app_state.shorts.pending())


def test_model_down_tries_again_later(client, llm):
    llm.responder = lambda p: extraction(reminder("Check rattling noise in the car"))
    post(client, text="car noise")
    run_mac(client)
    llm.json_responder = lambda n, m: RuntimeError("vLLM down")
    assert asyncio.run(client.app_state.shorts.run()) == 0
    assert client.app_state.shorts.pending()                 # still waiting
