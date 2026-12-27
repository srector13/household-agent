"""People tab: contact photos from the Mac, roster, person pages; People v3 (pins, what is open between
you, call-backs and late promises in Needs Attention, short questions, history)."""
import base64
import re
from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient

from app.main import create_app
from app.social import group_for, opening, question_short, sentences, short_relationship
from conftest import AUTH, TZ, extraction, make_cfg, msg, reminder
from test_api_v1 import save
from test_items import act, day, items, post, run_mac

J = {"X-Requested-With": "fetch"}
JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 200 + b"\xff\xd9"


def test_avatars_and_photos_everywhere(client, llm):
    r = client.post("/api/agent/avatars", headers=AUTH, json={"people": [
        {"handle": "+17855550000", "name": "Sarah Smith", "image": base64.b64encode(JPEG).decode(), "image_hash": "abc123"},
        {"handle": "+15550001111", "name": None, "image": base64.b64encode(b"not a jpeg").decode()},
    ]}).json()
    assert r == {"ok": True, "stored": 2}
    roster = client.app_state.db.all("SELECT handle, name, image IS NOT NULL AS img FROM avatars ORDER BY handle")
    assert [(x["handle"], x["img"]) for x in roster] == [("+15550001111", 0), ("+17855550000", 1)]
    page = client.get("/people").text
    assert 'class="avatar photo' in page and "Sarah Smith" in page
    src = re.search(r'src="(/avatars/[0-9a-f]+\.jpg[^"]*)"', page).group(1)
    img = client.get(src)
    assert img.status_code == 200 and img.headers["content-type"] == "image/jpeg" and img.content == JPEG
    # the photo shows up on activity rows too
    llm.responder = lambda p: extraction(reminder("Pick up eggs"))
    post(client, text="grab eggs?")
    assert 'class="avatar photo' in client.get("/activity").text
    assert client.post("/api/agent/avatars", json={"people": []}).status_code == 401


def test_person_page_sections(client, llm):
    llm.responder = lambda p: extraction(act("track_promise", title="Send Wife the photos", due_date=day(1)))
    post(client, event_id="imessage:1", text="I'll send you the photos tomorrow", is_from_me=True)
    llm.responder = lambda p: extraction(act("waiting_on", title="Babysitter answer", due_date=day(2)))
    post(client, event_id="imessage:2", text="I'll ask the babysitter and let you know")
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Kindle",
                                             url="https://example.com/k"),
                                         act("save_to_collection", collection="about_person", title="Ring size 6"))
    post(client, event_id="imessage:3", text="I'd love a kindle! also my ring size is 6")
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Bread maker",
                                             person="Mom"))
    post(client, event_id="imessage:4", text="Mom wants a bread maker")
    run_mac(client)
    page = client.get("/people").text
    assert "Wife" in page and "🤝 1" in page and "⏳ 1" in page and "🎁 1" in page
    assert "Also mentioned" in page and "Mom" in page
    key = page.split('href="/people/')[1].split('"')[0]
    t = client.get(f"/people/{key}").text
    for s in ("You promised Wife", "Send Wife the photos", "Waiting on Wife", "Babysitter answer", "Gift ideas",
              "Kindle", "Things to remember", "Ring size 6", "Recent messages", "I&#39;d love a kindle"):
        assert s in t, s
    assert 'href="https://example.com/k"' in t and 'class="nav-back" href="/people"' in t
    mom = [k for k in page.split('href="/people/')[1:] if "Mom" in k.split("</a>")[0]][0].split('"')[0]
    assert "Bread maker" in client.get(f"/people/{mom}").text
    assert client.get("/people/nope").status_code == 404


def test_people_tab_in_nav(client):
    t = client.get("/").text
    assert 'href="/people"' in t and ">People" in t


# ---- People v3 -------------------------------------------------------------------------------------
def g(client, url):
    r = client.get(url, headers=J)
    assert r.status_code == 200, r.text
    return r.json()


def ago(**kw):
    return (datetime.now(TZ) - timedelta(**kw)).isoformat()


def missed_call(client, handle="+15552013000", name="Dr. Lee's office", minutes=20):
    at = (datetime.now(timezone.utc) - timedelta(minutes=minutes)).isoformat()
    r = client.post("/api/agent/calls", headers=AUTH, json={"calls": [
        {"id": f"call-{handle}-{minutes}", "handle": handle, "name": name, "in_contacts": True, "at": at,
         "answered": False, "outgoing": False, "duration": 0}]})
    assert r.status_code == 200 and r.json()["reminded"] == 1, r.text
    return at


def make_late(client, title, days):
    """A past date goes to Review, so it is made on time and then slips."""
    it = next(i for i in items(client) if i["title"].startswith(title))
    client.app_state.pipeline.items.update(it["item_id"], state={**it["state"], "due": day(-days)})
    return it["item_id"]


def test_groups_match_whole_words():
    assert group_for({"label": "Jason"}, None) == "other"                 # not somebody's "son"
    assert group_for({"label": "Jason"}, "my son") == "family"
    assert group_for({"label": "Nick"}, "brother-in-law (Sarah's brother)") == "family"
    assert group_for({"label": "Grandma"}, None) == "family" and group_for({"label": "The kids"}, None) == "family"
    assert group_for({"label": "Al"}, "plumber") == "providers"           # stems still match
    assert group_for({"label": "Dr. Lee's office"}, None) == "providers"
    assert group_for({"label": "Ms. Lee"}, "piano teacher") == "school"
    assert group_for({"label": "Bankston"}, None) == "other" and group_for({"label": "Jen"}, "friend") == "friends"
    assert short_relationship("brother-in-law (Sarah's brother)") == "Brother-in-law"
    assert short_relationship("wife") == "Wife" and short_relationship("iPad repair guy") == "iPad repair guy"
    assert short_relationship("my sister's oldest friend") is None and short_relationship(None) is None


def test_question_short_is_the_last_whole_question():
    assert sentences("Can you call Dr. Lee about Emma? Thanks!") == ["Can you call Dr. Lee about Emma?", "Thanks!"]
    assert question_short("Running late. Can you get Emma from piano at 5? 😊") == "Can you get Emma from piano at 5?"
    assert question_short("Are you free Saturday? Or is Sunday better?") == "Or is Sunday better?"
    assert question_short("Dinner at 6\n??") is None and question_short("See you at 6.") is None
    long = "Can you " + "really " * 12 + "get Emma from piano at 5?"
    assert len(long) > 80 and question_short("Hi. " + long) is None      # never cut mid-sentence
    text = "The gutters are overflowing again. " + "It keeps raining and they are full of leaves. " * 3
    assert opening(text) == "The gutters are overflowing again. It keeps raining and they are full of leaves."
    one = "word " * 40 + "end."
    assert opening(one + " More.") == one and opening("Short one.") == "Short one."


def test_first_pins_then_only_you_change_them(tmp_path, llm, alerter):
    allow = [{"handle": f"+1785555010{i}", "label": n}
             for i, n in enumerate(["Wife", "Mom", "Dad", "Sister", "Brother", "Jason"])]
    cfg = make_cfg(tmp_path, watch={"imessage": {"allow": allow}})
    with TestClient(create_app(cfg, llm=llm, alerter=alerter, background=False)) as client:
        llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Bread maker",
                                                 person="Grandma"))
        post(client, event_id="imessage:1", text="Grandma wants a bread maker", handle="+17855550100")
        run_mac(client)
        d = g(client, "/api/v1/people")
        by = {p["label"]: p for p in d["people"]}
        assert by["Jason"]["section"] == "other" and by["Grandma"]["section"] == "family"
        pinned = sorted((p for p in d["people"] if p["pinned"]), key=lambda p: p["pin_order"])
        assert len(pinned) == 4 and pinned[0]["label"] == "Wife"            # four family at most, the one you text first
        assert {p["label"] for p in pinned} < {"Wife", "Mom", "Dad", "Sister", "Brother"}
        assert not by["Jason"]["pinned"] and by["Jason"]["pin_order"] is None
        assert not by["Grandma"]["pinned"]                                  # only mentioned: never pinned for you

        pin = lambda key, on: client.put(f"/api/v1/people/{key}/pin", headers=J, json={"pinned": on})  # noqa: E731
        r = pin(by["Jason"]["key"], True)
        assert r.status_code == 200 and r.json()["pinned"] and r.json()["pins"][-1] == by["Jason"]["key"]
        save("pin", r.json())
        assert pin(by["Jason"]["key"], "yes").status_code == 400 and pin("nope", True).status_code == 404
        jason = next(p for p in g(client, "/api/v1/people")["people"] if p["label"] == "Jason")
        assert jason["pinned"] and jason["pin_order"] == 4                  # in the order pinned
        assert g(client, f"/api/v1/people/{jason['key']}")["person"]["pinned"]

        # pinned again (a second device that had not heard): the place is kept
        first = next(p for p in g(client, "/api/v1/people")["people"] if p["pin_order"] == 0)
        assert pin(first["key"], True).json()["pins"][0] == first["key"]

        # a rename keeps the place
        r = client.post(f"/api/v1/people/{jason['key']}/rename", headers=J, json={"to": "Jay"})
        assert r.status_code == 200 and r.json()["person"]["pinned"] and r.json()["person"]["pin_order"] == 4

        # unpin everyone: the brain never chooses again
        for p in g(client, "/api/v1/people")["people"]:
            if p["pinned"]:
                assert pin(p["key"], False).status_code == 200
        assert not any(p["pinned"] for p in g(client, "/api/v1/people")["people"])


def test_demo_shape_pins_family_then_whoever_you_text_most(tmp_path, llm, alerter):
    cfg = make_cfg(tmp_path, watch={"imessage": {"allow": [
        {"handle": "+17855550000", "label": "Sarah"}, {"chat_id": "chat123", "label": "Family group"}]}})
    app = create_app(cfg, llm=llm, alerter=alerter, background=False)
    with TestClient(app) as client:
        app.state.profiles.put("Sarah", {"relationship": "wife"})
        d = g(client, "/api/v1/people")
        by = {p["label"]: p for p in d["people"]}
        assert by["Sarah"]["pin_order"] == 0 and by["Family group"]["pin_order"] == 1 and len(by) == 2
        sarah, group = by["Sarah"], by["Family group"]
        assert sarah["relationship_short"] == "Wife" and sarah["can_message"] and sarah["can_call"]
        assert group["section_label"] == "Group chat" and not group["can_message"] and not group["can_call"]


def test_no_more_than_eight_pins(tmp_path, llm, alerter):
    allow = [{"handle": f"+1785555020{i}", "label": f"Friend {i}"} for i in range(9)]
    cfg = make_cfg(tmp_path, watch={"imessage": {"allow": allow}})
    with TestClient(create_app(cfg, llm=llm, alerter=alerter, background=False)) as client:
        ppl = g(client, "/api/v1/people")["people"]
        assert sum(p["pinned"] for p in ppl) == 3                           # nobody is family: topped up to three
        codes = [client.put(f"/api/v1/people/{p['key']}/pin", headers=J, json={"pinned": True}).status_code
                 for p in ppl if not p["pinned"]]
        assert codes == [200] * 5 + [400]


def seed_attention(client, llm):
    """Everything Needs Attention can hold, on the demo's names."""
    soon, later = datetime.now(TZ).date() + timedelta(days=1), datetime.now(TZ).date() + timedelta(days=9)
    client.post("/api/agent/avatars", headers=AUTH, json={"people": [
        {"handle": "+17855550000", "name": "Sarah Smith", "birthday": f"1985-{soon.strftime('%m-%d')}"}]})
    llm.responder = lambda p: extraction(act("track_promise", title="Send Wife the photos from the lake trip",
                                             due_date=day(1)))
    post(client, event_id="imessage:p1", text="I'll send you the photos tomorrow", is_from_me=True, received_at=ago(days=6))
    llm.responder = lambda p: extraction(act("waiting_on", title="Babysitter answer", due_date=day(1)))
    post(client, event_id="imessage:w1", text="I'll ask the babysitter and let you know", received_at=ago(days=5))
    llm.responder = lambda p: extraction(reminder("Pick up eggs", due=day(1)), reminder("Do our taxes"),
                                         reminder("Pay the water bill", due=day(0), time="17:00"),
                                         act("create_event", title="Dentist", start=f"{day(45)}T15:30"))
    post(client, event_id="imessage:t1", text="eggs tomorrow, taxes, the water bill by 5, dentist moved",
         received_at=ago(days=4))
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Kindle Paperwhite",
                                             source_quote="I'd love a Kindle"))
    post(client, event_id="imessage:g1", text="I'd love a Kindle", received_at=ago(days=3))
    llm.responder = lambda p: extraction()
    post(client, event_id="imessage:q1", text="Running late. Can you get Emma from piano at 5? 😊",
         received_at=ago(days=2))
    run_mac(client)
    promise, waiting = make_late(client, "Send Wife the photos", 2), make_late(client, "Babysitter answer", 3)
    missed = missed_call(client)
    run_mac(client)
    key = next(p["key"] for p in g(client, "/api/v1/people")["people"] if p["label"] == "Wife")
    client.put(f"/api/v1/people/{key}/profile", headers=J, json={
        "relationship": "wife", "dates": [f"Anniversary: {later.strftime('%m-%d')}"]})
    client.put(f"/api/v1/people/{key}/cadence", headers=J, json={"days": 1})
    return {"key": key, "promise": promise, "waiting": waiting, "missed": missed}


def test_needs_attention_kinds_order_and_fields(client, llm):
    ids = seed_attention(client, llm)
    d = g(client, "/api/v1/people")
    att = d["attention"]
    # a date within two days, the call to return, the question, the late promise, the late waiting-on,
    # the other date, keep in touch
    assert [a["kind"] for a in att] == ["date", "callback", "reply", "promise", "waiting", "date", "checkin"]
    assert [a["rank"] for a in att] == list(range(7))
    soon, call, reply, promise, waiting, later, checkin = att
    assert soon["days"] == 1 and soon["date_label"] == "Birthday" and soon["gift_count"] == 1
    assert later["days"] == 9 and later["date_label"] == "Anniversary"
    assert call["label"] == "Dr. Lee's office" and call["title"] == "Call back Dr. Lee's office"
    assert call["handle"] == "+15552013000" and call["can_call"] and not call["can_message"]
    assert call["id"] == f"callback:{call['item_id']}" and call["event_id"].startswith("call:+15552013000:")
    assert datetime.fromisoformat(call["at"]) == datetime.fromisoformat(ids["missed"])
    assert reply["question_short"] == "Can you get Emma from piano at 5?" and reply["at"] and reply["can_message"]
    assert reply["title"] == "Wife asked you something" and "Running late" in reply["subtitle"]   # older apps
    assert promise["item_id"] == ids["promise"] and promise["id"] == f"promise:{ids['promise']}"
    assert promise["item_title"] == "Send Wife the photos from the lake trip" and promise["late_days"] == 2
    assert promise["title"] == promise["item_title"] and promise["subtitle"] == "2 days late · You promised"
    assert promise["action"] == "Done" and promise["due"] == day(-2)
    assert promise["item_short_title"] and len(promise["item_short_title"]) <= 21     # for a row it would crowd
    assert waiting["item_short_title"] is None                                         # short enough already
    assert waiting["late_days"] == 3 and waiting["item_title"] == "Babysitter answer" and waiting["handle"] == "+1 (785) 555-0000"
    assert checkin["gap_days"] == 2 and checkin["cadence_days"] == 1 and checkin["can_call"]
    assert checkin["at"] == reply["at"]              # when you last talked

    by = {p["label"]: p for p in d["people"]}
    assert by["Wife"]["between_you"] == 3            # a promise, a waiting-on and the question; not her five other to-dos
    assert by["Wife"]["todos"] == 4 and by["Wife"]["relationship_short"] == "Wife" and by["Wife"]["relationship"] == "wife"
    assert by["Wife"]["section_label"] == "Family"
    office = by["Dr. Lee's office"]
    assert office["between_you"] == 1 and office["section_label"] == "Provider" and not office["can_call"]
    assert office["last_talked"] is None             # a missed call is not talking
    save("people_v3", d)

    # a promise due today is not late yet
    client.app_state.pipeline.items.update(ids["promise"], state={
        **client.app_state.pipeline.items.get(ids["promise"])["state"], "due": day(0)})
    assert "promise" not in [a["kind"] for a in g(client, "/api/v1/people")["attention"]]

    # snoozing hides it here only; done clears it everywhere
    r = client.post("/api/v1/people/attention", headers=J, json={"id": call["id"], "action": "snooze", "days": 3})
    assert r.status_code == 200
    d = g(client, "/api/v1/people")
    assert "callback" not in [a["kind"] for a in d["attention"]]
    assert next(p for p in d["people"] if p["label"] == "Dr. Lee's office")["between_you"] == 1
    client.post("/api/v1/people/attention", headers=J, json={"id": call["id"], "action": "clear"})
    assert client.post(f"/api/items/{call['item_id']}/done", headers=J).status_code == 200
    d = g(client, "/api/v1/people")
    assert "callback" not in [a["kind"] for a in d["attention"]]


def test_person_page_between_you_todos_and_history(client, llm):
    ids = seed_attention(client, llm)
    client.post("/api/agent/snapshot", headers=AUTH, json={"calendars": [
        {"title": "Family", "color": "#FF9500", "kind": "event", "account": "iCloud"}]})
    p = g(client, f"/api/v1/people/{ids['key']}")
    assert p["person"]["between_you"] == 3 and len(p["promises"]) == 1 and len(p["waiting"]) == 1
    assert p["owes_reply"]["question_short"] == "Can you get Emma from piano at 5?"
    # every other open to-do, each once: dated first (soonest first), then undated; the event is in Coming Up
    assert [i["title"] for i in p["open_todos"]] == ["Pay the water bill", "Pick up eggs", "Do our taxes"]
    assert {i["title"] for i in p["todos"]} == {"Pay the water bill", "Pick up eggs", "Do our taxes", "Dentist"}
    dentist = next(c for c in p["coming_up"] if c["kind"] == "event")
    assert dentist["title"] == "Dentist" and dentist["days"] == 45 and dentist["item_id"]     # beyond 30 days
    assert dentist["all_day"] is False and dentist["color"] == "#FF9500"
    dates = [c for c in p["coming_up"] if c["kind"] == "date"]
    assert [c["date_label"] for c in dates] == ["Birthday", "Anniversary"] and p["coming_up"][-1] is dentist
    gift = p["gifts"][0]
    assert gift["title"] == "Kindle Paperwhite" and gift["origin"]["sender"] == "Wife" and not gift["origin"]["from_me"]
    assert p["callbacks"] == []

    tl = p["timeline"]
    text = next(m for m in tl if m["event_id"] == "imessage:q1")
    assert text["kind"] == "message" and text["preview"] == "Running late. Can you get Emma from piano at 5? 😊"
    assert text["status"] == "skipped"
    made = [m for m in tl if m["event_id"] == "imessage:t1" and m["kind"] in ("added", "event")]
    assert len(made) == 4 and all(m["from"] == "Wife" and m["source"] == "imessage" for m in made)
    event = next(m for m in made if m["kind"] == "event")
    assert event["start"].startswith(day(45)) and event["all_day"] is False
    mine = next(m for m in tl if m["event_id"] == "imessage:p1" and m["kind"] == "added")
    assert mine["from"] is None                      # your own text
    assert p["timeline_more"] is False
    save("person_v3", p)

    # "Show Earlier": pages never split a text from what it made
    first = g(client, f"/api/v1/people/{ids['key']}/timeline?limit=3")
    assert first["more"] and len(first["timeline"]) >= 3
    seen = [m for m in first["timeline"]]
    page = first
    while page["more"]:
        page = g(client, f"/api/v1/people/{ids['key']}/timeline?limit=3&before={page['timeline'][-1]['at']}")
        assert page["timeline"]
        seen += page["timeline"]
    assert [(m["kind"], m["at"], m["title"]) for m in seen] == [(m["kind"], m["at"], m["title"]) for m in tl]
    whole = g(client, f"/api/v1/people/{ids['key']}/timeline?limit=2")
    assert whole["more"] and sum(m["event_id"] == "imessage:t1" for m in whole["timeline"]) == 4
    save("person_timeline", whole)
    cut = g(client, f"/api/v1/people/{ids['key']}/timeline?limit=1&before={ago(days=3, hours=12)}")
    assert [m["event_id"] for m in cut["timeline"]] == ["imessage:t1"] and cut["more"]
    assert client.get(f"/api/v1/people/{ids['key']}/timeline?before=yesterday", headers=J).status_code == 400
    assert client.get("/api/v1/people/nope/timeline", headers=J).status_code == 404

    # the office that called: one call to return, with the number it came from
    office = next(x for x in g(client, "/api/v1/people")["people"] if x["label"] == "Dr. Lee's office")
    o = g(client, f"/api/v1/people/{office['key']}")
    assert o["person"]["between_you"] == 1 and o["open_todos"] == [] and len(o["todos"]) == 1
    cb = o["callbacks"][0]
    assert cb["item"]["title"] == "Call back Dr. Lee's office" and cb["handle"] == "+15552013000" and cb["can_call"]
    assert datetime.fromisoformat(cb["at"]) == datetime.fromisoformat(ids["missed"])
    call = next(m for m in o["timeline"] if m["kind"] == "added")
    assert call["source"] == "call" and call["from"] == "Dr. Lee's office"
    save("person_callback", o)


def test_a_missed_call_is_not_talking_but_a_call_you_took_is(client, llm):
    missed_call(client, handle="+17855550000", name="Sarah Smith")
    wife = g(client, "/api/v1/people")["people"][0]
    assert wife["label"] == "Wife" and wife["last_talked"] is None and wife["last"] is None
    assert wife["between_you"] == 1
    assert [a["kind"] for a in g(client, "/api/v1/people")["attention"]] == ["callback"]
    took = (datetime.now(timezone.utc) - timedelta(minutes=5)).isoformat()
    client.post("/api/agent/calls", headers=AUTH, json={"calls": [
        {"id": "c-took", "handle": "+1 (785) 555-0000", "at": took, "answered": True, "outgoing": False, "duration": 90}]})
    wife = g(client, "/api/v1/people")["people"][0]
    assert datetime.fromisoformat(wife["last_talked"]) == datetime.fromisoformat(took)
    # it outlives the two-day call log
    client.app_state.db.execute("DELETE FROM calls")
    assert g(client, "/api/v1/people")["people"][0]["last_talked"] == wife["last_talked"]
    # a newer text wins
    llm.responder = lambda p: extraction()
    post(client, event_id="imessage:n1", text="home soon")
    assert g(client, "/api/v1/people")["people"][0]["last_talked"] != wife["last_talked"]


def test_everyone_else_order(client, llm):
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Fly rod", person="Nick"),
                                         act("save_to_collection", collection="gift_ideas", title="Scarf", person="Ava"),
                                         act("waiting_on", title="Invoice", person="Zed"))
    post(client, event_id="imessage:1", text="Nick wants a fly rod, Ava a scarf, Zed will send the invoice")
    run_mac(client)
    # people you text first; then the rest: something open between you first, then A to Z
    assert [p["label"] for p in g(client, "/api/v1/people")["people"]] == ["Wife", "Zed", "Ava", "Nick"]


def test_history_order_and_pages_at_the_same_instant(client, llm):
    """Things one text made in the same millisecond keep one order (the last made first), and a page that
    runs on to the end of an instant stops there."""
    llm.responder = lambda p: extraction(reminder("Pick up eggs", due=day(1)), reminder("Do our taxes"),
                                         reminder("Pay the water bill", due=day(2)), reminder("Book the sitter"))
    post(client, event_id="imessage:t1", text="eggs, taxes, the water bill, the sitter", received_at=ago(days=3))
    run_mac(client)
    db = client.app_state.db
    made = ago(days=2)
    db.execute("UPDATE items SET created_at=?", (made,))
    key = g(client, "/api/v1/people")["people"][0]["key"]
    added = [m["title"] for m in g(client, f"/api/v1/people/{key}")["timeline"] if m["kind"] == "added"]
    assert added == ["Book the sitter", "Pay the water bill", "Do our taxes", "Pick up eggs"]

    # three ticked: two in the same instant, one an hour before. A page of one takes both of the instant
    # and not the third, which no text ties to them.
    by = {i["title"].split(" · ")[0]: i["item_id"] for i in items(client)}
    for title, at in (("Book the sitter", ago(hours=2)), ("Pay the water bill", ago(hours=2)), ("Do our taxes", ago(hours=3))):
        db.execute("UPDATE items SET status='completed', completed_at=? WHERE item_id=?", (at, by[title]))
    db.execute("UPDATE items SET completed_at=(SELECT completed_at FROM items WHERE item_id=?) WHERE item_id=?",
               (by["Book the sitter"], by["Pay the water bill"]))
    page = g(client, f"/api/v1/people/{key}/timeline?limit=1")
    assert [(m["kind"], m["title"]) for m in page["timeline"]] == [("done", "Book the sitter"), ("done", "Pay the water bill")]
    assert page["more"]


def test_remind_me_to_reply(client, llm):
    key = g(client, "/api/v1/people")["people"][0]["key"]
    assert client.post(f"/api/v1/people/{key}/checkin", headers=J, json={"how": "reply"}).status_code == 200
    assert run_mac(client)[0]["payload"]["title"].startswith("Reply to Wife")


def test_a_learned_fact_that_repeats_a_note_is_not_written(client, llm):
    llm.responder = lambda p: extraction(act("save_to_collection", collection="about_person", title="Ring size 6"))
    post(client, event_id="imessage:1", text="my ring size is 6")
    run_mac(client)
    profiles = client.app_state.profiles
    who = next(p for p in profiles.people.roster() if p["label"] == "Wife")
    props = profiles.proposals(who, None, {"facts": ["ring size 6.", "Allergic to walnuts"]})
    assert [p["value"] for p in props] == ["Allergic to walnuts"]
    kept = profiles.accept({"person": {"key": who["key"], "label": "Wife"}, "field": "facts", "value": "Ring Size 6"})
    assert kept["facts"] == []
    assert profiles.accept({**props[0]})["facts"] == ["Allergic to walnuts"]
