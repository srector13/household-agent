"""Round 3: edit an item's title or person, rename/merge people, your own and people's photos, "me"."""
import base64

from conftest import extraction, reminder
from test_items import act, day, items, post, run_mac

J = {"X-Requested-With": "fetch"}
JPEG = b"\xff\xd8\xff\xe0" + b"\x00" * 100 + b"\xff\xd9"
PHOTO = base64.b64encode(JPEG).decode()


def by_title(client, start):
    return next(i for i in items(client) if i["title"].startswith(start))


def patch(client, item_id, **body):
    r = client.patch(f"/api/v1/items/{item_id}", headers=J, json=body)
    assert r.status_code == 200, r.text
    return r.json()["item"]


def test_edit_title_of_an_item_in_reminders(client, llm):
    llm.responder = lambda p: extraction(reminder("Call the plumbr", due=day(1), time="09:00"))
    post(client, event_id="imessage:e1", text="call the plumber tomorrow at 9")
    run_mac(client)
    it = by_title(client, "Call the plumbr")
    out = patch(client, it["item_id"], title="Call the plumber about the sink")
    assert out["title"] == "Call the plumber about the sink" and out["origin"]["text"]
    (cmd,) = run_mac(client)
    assert cmd["op"] == "update_item" and cmd["payload"]["changes"] == {"title": "Call the plumber about the sink"}
    assert cmd["payload"]["apple_item_id"]
    log = client.app_state.pipeline.items.history(it["item_id"])
    assert log[-1]["action"] == "edited"
    assert client.get(f"/api/v1/items/{it['item_id']}", headers=J).json()["item"]["title"].endswith("the sink")
    assert client.get("/api/v1/items/nope", headers=J).status_code == 404


def test_person_change_rewrites_the_name_in_the_title(client, llm):
    client.app_state.cfg.rules.person_in_title = True
    llm.responder = lambda p: extraction(reminder("Pick up eggs", due=day(1), time="17:00"))
    post(client, event_id="imessage:e2", text="eggs tomorrow")
    run_mac(client)
    it = by_title(client, "Pick up eggs")
    assert it["title"] == "Pick up eggs · Wife" and it["person"] == "Wife"
    out = patch(client, it["item_id"], person="Nick")
    assert out["title"] == "Pick up eggs · Nick" and out["person"] == "Nick"
    assert run_mac(client)[0]["payload"]["changes"] == {"title": "Pick up eggs · Nick"}
    out = patch(client, it["item_id"], person=None)                  # cleared
    assert out["title"] == "Pick up eggs" and out["person"] is None
    out = patch(client, it["item_id"], title="Eggs and milk")         # omitted person = unchanged
    assert out["person"] is None and out["title"] == "Eggs and milk"


def test_pending_create_is_patched_not_updated(client, llm):
    client.app_state.cfg.rules.person_in_title = False
    llm.responder = lambda p: extraction(act("save_to_collection", collection="gift_ideas", title="Lego set",
                                             url="https://example.com/lego"))
    post(client, event_id="imessage:e3", text="lego for jack?")
    it = by_title(client, "Lego set")
    patch(client, it["item_id"], person="Jack", title="Lego Titanic set")
    (cmd,) = run_mac(client)                                          # only the create, already corrected
    assert cmd["op"] == "create_reminder"
    p = cmd["payload"]
    assert p["title"] == "Lego Titanic set" and p["section"] == "Jack" and "Jack" in (p["title_fallback"] or "")
    assert by_title(client, "Lego Titanic").get("person") == "Jack"


def test_rename_a_mentioned_person_into_someone_else(client, llm):
    llm.responder = lambda p: extraction(
        act("save_to_collection", collection="gift_ideas", title="Fishing rod", person="Alex's brother"),
        act("save_to_collection", collection="about_person", title="Likes fly fishing", person="Alex's brother"))
    post(client, event_id="imessage:e4", text="alex's brother wants a fishing rod, he loves fly fishing")
    run_mac(client)
    roster = client.get("/api/v1/people", headers=J).json()["people"]
    who = next(p for p in roster if p["label"] == "Alex's brother")
    assert who["mentioned"] and who["key"].startswith("p-")
    r = client.post(f"/api/v1/people/{who['key']}/rename", headers=J, json={"to": "Nick"})
    assert r.status_code == 200, r.text
    nick = r.json()["person"]
    assert nick["label"] == "Nick" and nick["gifts"] == 1 and nick["facts"] == 1
    roster = client.get("/api/v1/people", headers=J).json()["people"]
    assert not any(p["label"] == "Alex's brother" for p in roster)
    assert {i["person"] for i in items(client) if i["title"] in ("Fishing rod", "Likes fly fishing")} == {"Nick"}
    # merging into someone who already exists works too
    r = client.post(f"/api/v1/people/{nick['key']}/rename", headers=J, json={"to": "Wife"})
    assert r.json()["person"]["label"] == "Wife" and r.json()["person"]["gifts"] == 1


def test_rename_a_watched_person_renames_the_allowlist(client):
    roster = client.get("/api/v1/people", headers=J).json()["people"]
    wife = next(p for p in roster if p["label"] == "Wife")
    r = client.post(f"/api/v1/people/{wife['key']}/rename", headers=J, json={"to": "Sarah"})
    assert r.status_code == 200, r.text
    assert r.json()["person"]["label"] == "Sarah" and r.json()["person"]["handle"]
    assert client.app_state.cfg.watch.imessage.allow[0].label == "Sarah"
    assert client.post("/api/v1/people/nobody/rename", headers=J, json={"to": "X"}).status_code == 404


def test_photos_for_people_and_me(client):
    roster = client.get("/api/v1/people", headers=J).json()["people"]
    wife = next(p for p in roster if p["label"] == "Wife")
    r = client.post(f"/api/v1/people/{wife['key']}/photo", headers=J, json={"photo": PHOTO})
    assert r.status_code == 200, r.text
    url = r.json()["person"]["photo"]
    assert url.startswith("/avatars/pp-")
    img = client.get(url.split("?")[0], headers=J)
    assert img.status_code == 200 and img.content == JPEG
    # the override wins wherever this person shows up
    assert next(p for p in client.get("/api/v1/people", headers=J).json()["people"] if p["label"] == "Wife")["photo"] == url
    # survives a rename
    r = client.post(f"/api/v1/people/{wife['key']}/rename", headers=J, json={"to": "Sarah"})
    assert r.json()["person"]["photo"].startswith("/avatars/pp-")
    sarah = r.json()["person"]
    r = client.delete(f"/api/v1/people/{sarah['key']}/photo", headers=J)
    assert r.json()["person"]["photo"] is None
    bad = client.post(f"/api/v1/people/{sarah['key']}/photo", headers=J,
                      json={"photo": base64.b64encode(b"GIF89a" + b"0" * 20).decode()})
    assert bad.status_code == 400
    # me
    assert client.get("/api/v1/me", headers=J).json() == {"name": None, "photo": None}
    me = client.post("/api/v1/me", headers=J, json={"name": "Steve", "photo": PHOTO}).json()
    assert me["name"] == "Steve" and me["photo"].startswith("/avatars/pp-")
    assert client.get("/api/v1/info", headers=J).json()["me"] == me
    me = client.post("/api/v1/me", headers=J, json={"remove_photo": True}).json()
    assert me == {"name": "Steve", "photo": None}


def test_share_capture_is_marked_shared(client, llm):
    llm.responder = lambda p: extraction(reminder("RSVP to Emma's party", due=day(3)))
    r = client.post("/api/capture", headers=J, json={"text": "Emma's 7th birthday! Sat 2pm. RSVP by Friday",
                                                    "via": "share", "sync": True})
    assert r.json()["ok"]
    ev = client.get("/api/v1/activity", headers=J).json()["events"][0]
    assert ev["subject"] == "Shared from iPhone" and ev["sender"] == "Me"
    trace = client.get(f"/api/events/{ev['id']}").json()["trace"]
    assert any(t["step"] == "shared" for t in trace)
