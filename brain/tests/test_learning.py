"""Nightly learning: lessons from your corrections, people profiles, aliases, and where they show up."""
import json
from datetime import datetime, timedelta, timezone

from conftest import TZ, extraction, reminder
from test_api_v1 import save
from test_items import act, day, items, post, run_mac

J = {"X-Requested-With": "fetch"}


def gift(title, person=None):
    return act("save_to_collection", collection="gift_ideas", title=title, url="https://example.com/x", person=person)


def person_key(client, label):
    people = client.get("/api/v1/people", headers=J).json()["people"]
    return next(p["key"] for p in people if p["label"] == label)


def run(client, now=None):
    L = client.app_state.learning
    return client.portal.call(L.run, now)


def system_prompt(llm):
    return llm.calls[-1][0]["content"]


# ---- signals ---------------------------------------------------------------------------------------
def test_signals_describe_what_you_changed(client, llm):
    llm.responder = lambda p: extraction(reminder("Take out trash", due=day(1), time="16:00"),
                                         reminder("Call the plumber · Sarah", due=day(1)),
                                         reminder("Receipt total $42", due=day(1)))
    post(client, text="trash tomorrow, call the plumber; receipt attached")
    run_mac(client)
    by = {i["title"]: i for i in items(client)}
    client.post(f"/api/items/{by['Take out trash']['item_id']}/reschedule", headers=J,
                json={"due": day(1), "due_time": "19:30"})
    client.patch(f"/api/v1/items/{by['Call the plumber · Sarah']['item_id']}", headers=J,
                 json={"title": "Call Joe's Plumbing"})
    client.post(f"/api/items/{by['Receipt total $42']['item_id']}/delete", headers=J)
    sigs = client.app_state.learning.signals()
    text = "\n".join(sigs)
    assert f"moved reminder “Take out trash” from {day(1)} 16:00 to {day(1)} 19:30" in text
    assert "retitled “Call the plumber · Sarah” → “Call Joe's Plumbing”" in text
    assert "deleted reminder “Receipt total $42”" in text
    assert "(from Wife: “trash tomorrow" in sigs[0]          # the message it came from, newest first
    assert sigs[0].startswith("deleted") and all(len(s) <= 300 for s in sigs)


def test_review_skip_and_retie_are_signals(client, llm):
    llm.responder = lambda p: extraction(reminder("Maybe paint the fence", due=day(-2)))
    post(client, event_id="imessage:r1", text="paint the fence sometime")
    client.post("/actions/reject/imessage:r1")
    llm.responder = lambda p: extraction(gift("Lego set", person="Alex's brother"))
    post(client, event_id="imessage:r2", text="lego for alex's brother?")
    it = next(i for i in items(client) if i["title"] == "Lego set")
    client.patch(f"/api/v1/items/{it['item_id']}", headers=J, json={"person": "Nick"})
    text = "\n".join(client.app_state.learning.signals())
    assert "skipped in review: reminder “Maybe paint the fence”" in text
    assert "re-tied gift idea “Lego set” from Alex's brother to Nick" in text


# ---- lessons ---------------------------------------------------------------------------------------
def test_lesson_ops_add_reinforce_revise_remove(client):
    L = client.app_state.learning
    now = datetime.now(timezone.utc)
    out = L.apply_ops({"add": [{"text": "Untimed chores from Wife are for the evening."},
                               {"text": "Don't make reminders from store receipts."}],
                       "reinforce": [], "revise": [], "remove": []}, now)
    assert [a["text"] for a in out["lessons_added"]] == ["Untimed chores from Wife are for the evening.",
                                                        "Don't make reminders from store receipts."]
    a, b = (x["id"] for x in out["lessons_added"])
    mine = L.add_lesson("Put school stuff on the Kids list.")
    out = L.apply_ops({"add": [{"text": "untimed chores from wife are for the evening."}],   # a duplicate: ignored
                       "reinforce": [a], "revise": [{"id": b, "text": "Skip store receipts entirely."},
                                                    {"id": mine["id"], "text": "nope"}],
                       "remove": [mine["id"], "Lnope"]}, now)
    assert out == {"lessons_added": [], "lessons_revised": [{"id": b, "text": "Skip store receipts entirely."}],
                   "lessons_removed": []}
    by = {l["id"]: l for l in L.lessons()}
    assert by[a]["seen"] == 2 and by[b]["text"] == "Skip store receipts entirely."
    assert by[mine["id"]]["text"] == "Put school stuff on the Kids list." and by[mine["id"]]["source"] == "you"
    out = L.apply_ops({"add": [], "reinforce": [], "revise": [], "remove": [a]}, now)
    assert out["lessons_removed"] == ["Untimed chores from Wife are for the evening."]
    assert a not in {l["id"] for l in L.lessons()}


def test_decay_and_cap(client):
    from app import learning as lm
    L = client.app_state.learning
    old = (datetime.now(timezone.utc) - timedelta(days=50)).isoformat()
    L._save([{"id": "L1", "text": "Seen once long ago.", "seen": 1, "first_seen": old, "last_seen": old, "source": "night"},
             {"id": "L2", "text": "Seen often long ago.", "seen": 3, "first_seen": old, "last_seen": old, "source": "night"},
             {"id": "L3", "text": "Yours.", "seen": 1, "first_seen": old, "last_seen": old, "source": "you"}])
    assert L.decay() == ["Seen once long ago."]
    assert {l["id"] for l in L.lessons()} == {"L2", "L3"}
    now = datetime.now(timezone.utc)
    for i in range(lm.MAX_LESSONS + 5):
        L.apply_ops({"add": [{"text": f"Rule number {i}."}]}, now + timedelta(seconds=i))
    ls = L.lessons()
    assert len(ls) == lm.MAX_LESSONS
    assert {"L2", "L3"} <= {l["id"] for l in ls}       # yours always stay; the most-seen night rule too


def test_nightly_run_learns_and_shows_in_the_prompt(client, llm):
    llm.responder = lambda p: extraction(reminder("Take out trash", due=day(1), time="16:00"))
    post(client, text="trash tomorrow")
    run_mac(client)
    it = items(client)[0]
    client.post(f"/api/items/{it['item_id']}/reschedule", headers=J, json={"due": day(1), "due_time": "19:30"})
    asked = {}

    def answer(name, messages):
        asked.setdefault(name, messages)
        if name == "lessons":
            return {"add": [{"text": "Untimed chores from Wife are for the evening."}], "reinforce": [],
                    "revise": [], "remove": []}
        return {"relationship": "wife", "also_called": [], "gift_likes": [], "facts": [], "summary": None}
    llm.json_responder = answer
    r = client.post("/api/v1/learning/run", headers=J)
    assert r.status_code == 200
    body = r.json()
    assert "moved reminder “Take out trash”" in asked["lessons"][1]["content"]
    assert [l["text"] for l in body["lessons"]] == ["Untimed chores from Wife are for the evening."]
    last = body["learned_last"]
    assert last["lessons_added"][0]["text"] == "Untimed chores from Wife are for the evening."
    assert last["profiles"] == [{"key": person_key(client, "Wife"), "label": "Wife", "changes": ["Wife is your wife"]}]
    assert body["enabled"] is True and body["time"] == "03:00" and body["last_run"]
    client.post("/api/v1/learning/lessons", headers=J, json={"text": "Put school stuff on the Kids list."})
    save("learning", client.get("/api/v1/learning", headers=J).json())
    # used from the next message on
    llm.responder = lambda p: extraction(reminder("Water the plants"))
    post(client, event_id="imessage:9", text="water the plants")
    sp = system_prompt(llm)
    assert "## What you've learned about how I like things\n- Untimed chores from Wife are for the evening." in sp
    assert "## People\n- Wife — your wife" in sp
    # the app's card + the morning line
    info = client.get("/api/v1/info", headers=J).json()
    assert info["learned"] == {"count": 2, "at": last["at"]}


def test_no_memory_block_until_something_is_learned(client, llm):
    llm.responder = lambda p: extraction(reminder("Water the plants"))
    post(client, text="water the plants")
    sp = system_prompt(llm)
    assert "What you've learned" not in sp and "## People" not in sp and "{{memory}}" not in sp
    assert client.get("/api/v1/info", headers=J).json()["learned"] is None


def test_model_down_retries_the_same_corrections_next_night(client, llm):
    llm.responder = lambda p: extraction(reminder("Take out trash", due=day(1), time="16:00"))
    post(client, text="trash tomorrow")
    run_mac(client)
    it = items(client)[0]
    client.post(f"/api/items/{it['item_id']}/reschedule", headers=J, json={"due": day(1), "due_time": "19:30"})
    llm.json_responder = lambda name, m: RuntimeError("connection refused")
    r = client.post("/api/v1/learning/run", headers=J).json()
    assert "couldn't reach your model" in r["error"] and r["lessons"] == []
    db = client.app_state.db
    assert db.kv_get("learning_since") is None and db.kv_get("learning_last")   # tried today; same signals tomorrow
    llm.json_responder = lambda name, m: ({"add": [{"text": "Trash goes out in the evening."}], "reinforce": [],
                                           "revise": [], "remove": []} if name == "lessons" else
                                          {"relationship": None, "also_called": [], "gift_likes": [], "facts": [],
                                           "summary": None})
    out = run(client)
    assert "error" not in out and out["signals"] == 1 and out["lessons_added"][0]["text"] == "Trash goes out in the evening."
    assert db.kv_get("learning_since")


def test_nightly_tick_fires_once_per_local_day(client, llm):
    L = client.app_state.learning
    calls = []

    async def fake_run(now=None):
        calls.append(now)
        client.app_state.db.kv_set("learning_last", now.astimezone(TZ).date().isoformat())
        return {}
    L.run = fake_run
    at = lambda d, hm: datetime.fromisoformat(f"2026-12-0{d}T{hm}:00").replace(tzinfo=TZ)  # noqa: E731
    tick = lambda now: client.portal.call(L.tick, now)  # noqa: E731
    assert tick(at(2, "02:59")) is False
    assert tick(at(2, "03:00")) is True
    assert tick(at(2, "03:01")) is False and tick(at(2, "23:59")) is False
    assert tick(at(3, "03:10")) is True
    client.app_state.cfg.learning.enabled = False
    assert tick(at(4, "03:10")) is False
    assert len(calls) == 2


def test_learning_api_lessons(client):
    g = client.get("/api/v1/learning", headers=J).json()
    assert g == {"enabled": True, "time": "03:00", "last_run": None, "lessons": [], "learned_last": None}
    r = client.post("/api/v1/learning/lessons", headers=J, json={"text": "  Put school stuff   on the Kids list. "})
    les = r.json()["lessons"]
    assert les[0]["text"] == "Put school stuff on the Kids list." and les[0]["source"] == "you" and les[0]["seen"] == 1
    assert set(les[0]) == {"id", "text", "seen", "first_seen", "last_seen", "source"}
    assert client.post("/api/v1/learning/lessons", headers=J, json={"text": " "}).status_code == 400
    assert client.delete("/api/v1/learning/lessons/Lnope", headers=J).status_code == 404
    assert client.delete(f"/api/v1/learning/lessons/{les[0]['id']}", headers=J).json()["lessons"] == []


# ---- profiles + aliases ----------------------------------------------------------------------------
def test_retie_teaches_an_alias_that_the_planner_uses(client, llm):
    llm.responder = lambda p: extraction(gift("Lego set", person="Alex's brother"))
    post(client, event_id="imessage:a1", text="lego for alex's brother?")
    it = next(i for i in items(client) if i["title"] == "Lego set")
    client.patch(f"/api/v1/items/{it['item_id']}", headers=J, json={"person": "Nick"})   # instantly learned
    prof = client.get(f"/api/v1/people/{person_key(client, 'Nick')}", headers=J).json()["profile"]
    assert prof["also_called"] == ["Alex's brother"] and prof["pinned"] == {}
    llm.responder = lambda p: extraction(gift("Nerf blaster", person=" alex's Brother "),
                                         act("waiting_on", title="Sizes", person="Alex's brother"))
    post(client, event_id="imessage:a2", text="nerf for alex's brother")
    sp = system_prompt(llm)
    assert "## People\n- Nick — also called “Alex's brother”" in sp
    by = {i["title"]: i for i in items(client)}
    assert by["Nerf blaster"]["person"] == "Nick" and by["Sizes"]["person"] == "Nick"
    trace = client.get("/api/v1/events/imessage:a2", headers=J).json()
    steps = json.dumps(trace, ensure_ascii=False)
    assert "Known names" in steps and "Alex's brother → Nick" in steps


def test_retie_is_not_an_alias_while_the_name_is_still_used_or_watched(client, llm):
    llm.responder = lambda p: extraction(gift("Lego set", person="Alex's brother"), gift("Socks", person="Alex's brother"),
                                         gift("Mug"))
    post(client, text="gift ideas")
    by = {i["title"]: i for i in items(client)}
    client.patch(f"/api/v1/items/{by['Lego set']['item_id']}", headers=J, json={"person": "Nick"})
    assert by["Mug"]["person"] == "Wife"
    client.patch(f"/api/v1/items/{by['Mug']['item_id']}", headers=J, json={"person": "Nick"})
    P = client.app_state.profiles
    assert P.get("Nick") is None          # "Alex's brother" still has Socks; Wife is someone you watch


def test_alias_said_by_someone_only_applies_to_them(client, llm):
    P = client.app_state.profiles
    P.add_alias("Nick", "my brother (by Wife)")
    assert P.resolve("My brother", "Wife") == "Nick"
    assert P.resolve("my brother", "Mom") == "my brother"
    assert P.resolve("Jack", "Wife") == "Jack"


def test_rename_moves_the_profile_and_keeps_the_old_name(client, llm):
    llm.responder = lambda p: extraction(gift("Lego set", person="Alex's brother"))
    post(client, text="lego for alex's brother?")
    key = person_key(client, "Alex's brother")
    r = client.put(f"/api/v1/people/{key}/profile", headers=J, json={"gift_likes": ["Lego"], "bogus": 1})
    assert r.json()["profile"]["gift_likes"] == ["Lego"] and r.json()["profile"]["pinned"] == {"gift_likes": True}
    client.post(f"/api/v1/people/{key}/rename", headers=J, json={"to": "Nick"})
    prof = client.get(f"/api/v1/people/{person_key(client, 'Nick')}", headers=J).json()["profile"]
    assert prof["also_called"] == ["Alex's brother"] and prof["gift_likes"] == ["Lego"]
    assert client.app_state.profiles.get("Alex's brother") is None


def test_profile_edits_are_pinned_and_the_night_keeps_them(client, llm):
    llm.responder = lambda p: extraction(gift("Hydro Flask", person=None))
    post(client, text="I love this water bottle https://example.com/x")
    key = person_key(client, "Wife")
    r = client.put(f"/api/v1/people/{key}/profile", headers=J,
                   json={"relationship": "wife", "also_called": ["Sarah"], "summary": None})
    prof = r.json()["profile"]
    assert prof["relationship"] == "wife" and prof["pinned"] == {"relationship": True, "also_called": True, "summary": True}
    assert set(prof) == {"relationship", "also_called", "gift_likes", "facts", "summary", "pinned", "updated_at"}
    assert client.put(f"/api/v1/people/{key}/profile", headers=J, json={"facts": "x"}).status_code == 400
    assert client.put("/api/v1/people/nope/profile", headers=J, json={}).status_code == 404
    seen = []

    def answer(name, messages):
        seen.append(messages[1]["content"])
        return {"relationship": "sister", "also_called": ["Sare"], "gift_likes": ["insulated water bottles"],
                "facts": ["Allergic to cats"], "summary": "Loves the outdoors."}
    llm.json_responder = answer
    out = run(client)
    assert "Gift idea: Hydro Flask" in seen[0] and "I love this water bottle" in seen[0]
    p = client.get(f"/api/v1/people/{key}", headers=J).json()["profile"]
    assert p["relationship"] == "wife" and p["also_called"] == ["Sarah"] and p["summary"] is None    # pinned
    assert p["gift_likes"] == ["insulated water bottles"] and p["facts"] == ["Allergic to cats"]
    ch = next(x for x in out["profiles"] if x["label"] == "Wife")["changes"]
    assert ch == ["likes “insulated water bottles”", "remember “Allergic to cats”"]


def test_night_aliases_only_grow(client):
    P = client.app_state.profiles
    P.add_alias("Nick", "Alex's brother")
    merged, changes = P.merge("Nick", P.get("Nick"), {"relationship": "brother-in-law", "also_called": ["my brother (by Wife)"],
                                                      "gift_likes": [], "facts": [], "summary": None})
    assert merged["also_called"] == ["Alex's brother", "my brother (by Wife)"]
    assert changes == ["Nick is your brother-in-law", "also called “my brother (by Wife)”"]


def test_ask_knows_who_a_relationship_means(client, llm):
    llm.responder = lambda p: extraction(gift("Nerf blaster", person="Nick"))
    post(client, text="nerf for nick")
    client.app_state.profiles.set_fields("Nick", {"relationship": "brother-in-law", "gift_likes": ["Lego"]})
    seen = {}

    def answer(name, messages):
        seen["notes"] = messages[-1]["content"]
        return {"answer": "Lego, or the Nerf blaster.", "used": []}
    llm.json_responder = answer
    r = client.post("/api/v1/ask", headers=J, json={"question": "What should I get my brother-in-law?"}).json()
    assert r["ok"]
    assert "Nick is your brother-in-law" in seen["notes"] and "Likes as gifts: Lego" in seen["notes"]
    assert "Nerf blaster" in seen["notes"]


def test_morning_line_when_something_was_learned(client, llm):
    d = client.app_state.daily
    sent = []

    class Push:
        async def send(self, kind, title, body, **kw):
            sent.append({"title": title, "body": body, **kw})
    d.push = Push()
    client.app_state.db.kv_set("learned_last", {"at": datetime.now(timezone.utc).isoformat(),
                                                "lessons_added": [{"id": "L1", "text": "x"}], "lessons_revised": [],
                                                "lessons_removed": [], "profiles": [{"key": "k", "label": "Nick",
                                                                                     "changes": ["a", "b"]}]})
    llm.json_responder = lambda name, m: RuntimeError("scores")
    client.post("/api/today/repick", headers=J)
    m = sent[-1]
    assert "🧠 Learned 3 things last night" in m["body"] and m["url"] == "/learned"   # nothing open → the card
    client.app_state.db.kv_set("learned_last", {"at": (datetime.now(timezone.utc) - timedelta(days=3)).isoformat(),
                                                "lessons_added": [{"id": "L1", "text": "x"}]})
    client.post("/api/today/repick", headers=J)
    assert "Learned" not in sent[-1]["body"]
