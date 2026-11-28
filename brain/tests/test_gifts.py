"""Gift ideas always wait for review, and you can say who each one is for before it's saved."""
from conftest import extraction, reminder
from test_items import act, day, items, post, run_mac

J = {"X-Requested-With": "fetch"}


def gift(title="Lego Titanic", person=None):
    return act("save_to_collection", collection="gift_ideas", title=title, url="https://example.com/x", person=person)


def held(client, event_id):
    return [c for c in client.app_state.db.commands_for_event(event_id) if c["status"] == "held"]


def test_gift_ideas_always_wait_for_review(client, llm):
    client.app_state.cfg.rules.review_gifts = True
    llm.responder = lambda p: extraction(gift(), reminder("Order the cake", due=day(1), time="10:00"))
    post(client, event_id="imessage:g1", text="https://example.com/x for christmas?")
    ev = client.get("/api/events/imessage:g1").json()["event"]
    assert ev["status"] == "needs_review"
    assert run_mac(client) == []  # nothing goes to the Mac until you say yes
    review = client.get("/api/v1/review", headers=J).json()["items"][0]
    p = next(x for x in review["proposals"] if x["title"] == "Lego Titanic")
    assert p["collection_key"] == "gift_ideas" and p["person"] == "Wife"
    assert any("who this gift is for" in r for r in review["reasons"])
    # turned off: saved straight away again
    client.app_state.cfg.rules.review_gifts = False
    llm.responder = lambda p: extraction(gift("Puzzle"))
    post(client, event_id="imessage:g2", text="puzzle idea")
    assert [c["payload"]["title"] for c in run_mac(client)] == ["Puzzle"]


def test_approve_with_a_different_person_and_title(client, llm):
    client.app_state.cfg.rules.review_gifts = True
    llm.responder = lambda p: extraction(gift(), reminder("Order the cake", due=day(1), time="10:00"))
    post(client, event_id="imessage:g3", text="https://example.com/x for jack?")
    cmds = held(client, "imessage:g3")
    g = next(c for c in cmds if c["payload"]["title"] == "Lego Titanic")
    r = client.post("/api/v1/review/approve", headers=J, json={
        "event_id": "imessage:g3", "edits": {g["command_id"]: {"person": "Jack", "title": "Lego Titanic set"}}})
    assert r.status_code == 200, r.text
    sent = {c["payload"]["title"]: c["payload"] for c in run_mac(client)}
    p = sent["Lego Titanic set"]
    assert p["section"] == "Jack" and p["list"] == "🎁 Gift ideas"
    assert "Jack" in (p["title_fallback"] or "") and "Wife" not in (p["title_fallback"] or "")
    it = next(i for i in items(client) if i["title"] == "Lego Titanic set")
    assert it["person"] == "Jack" and it["collection"] == "gift_ideas"
    assert any(k.startswith("Order the cake") for k in sent)   # the rest went too
    # Jack shows up in People now that he has a gift idea
    people = client.get("/api/v1/people", headers=J).json()["people"]
    assert any(x["label"] == "Jack" for x in people)


def test_person_edit_only_for_saved_items_and_known_commands(client, llm):
    client.app_state.cfg.rules.review_gifts = True
    llm.responder = lambda p: extraction(gift(), reminder("Order the cake", due=day(1), time="10:00"))
    post(client, event_id="imessage:g4", text="https://example.com/x")
    cake = next(c for c in held(client, "imessage:g4") if c["payload"]["title"].startswith("Order the cake"))
    r = client.post("/api/v1/review/approve", headers=J,
                    json={"event_id": "imessage:g4", "edits": {cake["command_id"]: {"person": "Jack"}}})
    assert r.status_code == 409
    r = client.post("/api/v1/review/approve", headers=J,
                    json={"event_id": "imessage:g4", "edits": {"cmd_nope": {"person": "Jack"}}})
    assert r.status_code == 409
    assert client.get("/api/events/imessage:g4").json()["event"]["status"] == "needs_review"


def test_approving_keeps_waiting_and_routed_lists(client, llm):
    """Approving used to move every reviewed reminder to the default list."""
    client.app_state.cfg.rules.review_gifts = True
    llm.responder = lambda p: extraction(gift(), act("waiting_on", title="Quote from Bob", person="Bob"))
    post(client, event_id="imessage:g5", text="bob will send the quote; also https://example.com/x")
    assert client.post("/api/v1/review/approve", headers=J, json={"event_id": "imessage:g5"}).status_code == 200
    sent = {c["payload"]["title"]: c["payload"] for c in run_mac(client)}
    waiting = next(v for k, v in sent.items() if k.startswith("Quote from Bob"))
    assert waiting["list"] == client.app_state.cfg.rules.waiting_list


def test_web_review_lets_you_change_who(client, llm):
    client.app_state.cfg.rules.review_gifts = True
    llm.responder = lambda p: extraction(gift())
    post(client, event_id="imessage:g6", text="https://example.com/x")
    html = client.get("/review").text
    g = held(client, "imessage:g6")[0]
    assert f'data-cmd="{g["command_id"]}"' in html and "Gift for" in html and 'data-orig="Wife"' in html
    assert '<datalist id="people-names">' in html
