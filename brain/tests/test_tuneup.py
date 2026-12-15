"""Tune-up: snooze / dismiss what needs attention (call nudges first), and short titles in the morning push."""
from datetime import timedelta

from test_v2 import J, g, today


def _checkin(client):
    key = g(client, "/api/v1/people")["people"][0]["key"]
    client.put(f"/api/v1/people/{key}/cadence", headers=J, json={"days": 14})
    a = next(a for a in g(client, "/api/v1/people")["attention"] if a["kind"] == "checkin")
    return key, a


def test_snooze_hides_the_call_nudge_and_its_plan_card(client):
    key, a = _checkin(client)
    assert a["id"].startswith("checkin:")
    plan = g(client, "/api/v1/plan")["cards"]
    assert any(c.get("nudge_id") == a["id"] for c in plan)
    r = client.post("/api/v1/people/attention", headers=J, json={"id": a["id"], "action": "snooze", "days": 3})
    assert r.status_code == 200, r.text
    assert r.json()["hidden_until"] == (today() + timedelta(days=3)).isoformat()
    assert not any(x["id"] == a["id"] for x in g(client, "/api/v1/people")["attention"])
    assert not any(c.get("checkin_key") == key for c in g(client, "/api/v1/plan")["cards"])
    # undo
    client.post("/api/v1/people/attention", headers=J, json={"id": a["id"], "action": "clear"})
    assert any(x["id"] == a["id"] for x in g(client, "/api/v1/people")["attention"])


def test_dismiss_waits_a_whole_cycle_for_keep_in_touch(client):
    _, a = _checkin(client)
    r = client.post("/api/v1/people/attention", headers=J, json={"id": a["id"], "action": "dismiss"})
    assert r.json()["hidden_until"] == (today() + timedelta(days=14)).isoformat()   # every 14 days → 14 from now
    assert not any(x["id"] == a["id"] for x in g(client, "/api/v1/people")["attention"])


def test_dismiss_anything_else_is_for_good_and_bad_input_is_refused(client):
    social = client.app_state.social
    assert social.set_nudge("date:sarah:2026-12-22", "dismiss", today()) == "9999-12-31"
    for body in ({"id": "checkin:x", "action": "nap"}, {"id": "checkin:x", "action": "snooze", "days": 0},
                 {"action": "snooze"}):
        assert client.post("/api/v1/people/attention", headers=J, json=body).status_code == 422


def test_expired_snoozes_come_back(client):
    social = client.app_state.social
    social.set_nudge("checkin:mom", "snooze", today() - timedelta(days=5), days=2)   # ended 3 days ago
    assert "checkin:mom" not in social.nudges(today())


def test_morning_notification_uses_short_titles(client):
    from app.daily import Daily
    d = Daily.__new__(Daily)
    d.shorts = client.app_state.shorts
    assert d._short("Call the plumber about the sink") == "Call plumber re: sink"
    assert d._short("Pay bill") == "Pay bill"
    d.shorts = None
    assert d._short("Call the plumber about the sink") == "Call the plumber about the sink"


# ---- the same event on a family calendar and on yours ----------------------------------------------
def test_family_calendar_duplicate_is_left_out(client, llm):
    from conftest import event, extraction
    from test_items import day, post, run_mac
    from test_timeline import snapshot
    snapshot(client, events=[
        {"id": "F-cut", "title": "Haircut - Luca", "start": f"{day(1)}T16:00:00-06:00",
         "end": f"{day(1)}T17:00:00-06:00", "calendar": "Family", "calendar_color": "#FFCC00",
         "location": "Legacy Barber Shop, 2nd St"},
        {"id": "F-dentist", "title": "Dentist - Emma", "start": f"{day(1)}T16:00:00-06:00",
         "end": f"{day(1)}T17:00:00-06:00", "calendar": "Family"},          # same time, different thing
        {"id": "F-lab", "title": "LMH - Lab/Dr Soule", "start": f"{day(1)}T12:40:00-06:00",
         "end": f"{day(1)}T14:40:00-06:00", "calendar": "Extended"}])
    llm.responder = lambda p: extraction(event("Luca's haircut at Legacy Barber Shop", f"{day(1)}T16:00",
                                               f"{day(1)}T17:00", location="Legacy Barber Shop"))
    post(client, event_id="imessage:cut", text="Luca haircut tomorrow at 4 at Legacy", is_from_me=False)
    run_mac(client)
    t = g(client, f"/api/v1/timeline?day={day(1)}")
    titles = [e["title"] for e in t["entries"]]
    assert "Haircut - Luca" not in titles, titles
    assert "Dentist - Emma" in titles and "LMH - Lab/Dr Soule" in titles
    mine = next(e for e in t["entries"] if e["title"].startswith("Luca's haircut"))
    assert mine["ours"] and mine["also_on"] == ["Family"]
    assert g(client, "/api/v1/sources")["hide_duplicates"] is True
    # turned off: both show
    r = client.put("/api/v1/sources/duplicates", headers=J, json={"hide": False})
    assert r.status_code == 200 and r.json()["hide_duplicates"] is False
    titles = [e["title"] for e in g(client, f"/api/v1/timeline?day={day(1)}")["entries"]]
    assert "Haircut - Luca" in titles
    assert client.put("/api/v1/sources/duplicates", headers=J, json={"hide": "yes"}).status_code == 400


def test_only_clean_matches():
    from app.timeline import same_event

    def ev(title, start, ours, loc=None, all_day=False):
        return {"kind": "event", "title": title, "start": start, "at": start, "all_day": all_day, "ours": ours,
                "location": loc}
    t = "2026-12-15T16:00:00-06:00"
    assert same_event(ev("Luca's haircut at Legacy Barber Shop", t, True), ev("Haircut - Luca", t, False))
    assert same_event(ev("Dentist appointment for Emma", t, True), ev("Dentist", t, False))     # exact time
    assert not same_event(ev("Dentist appointment for Emma", t, True), ev("Dentist", "2026-12-15T16:10:00-06:00", False))
    assert not same_event(ev("Dentist appointment for Emma", t, True), ev("Dentist - Luca", t, False))
    assert not same_event(ev("Soccer practice", t, True), ev("Soccer practice", "2026-12-15T17:00:00-06:00", False))
    assert same_event(ev("Emma's picture day", "2026-12-15T00:00:00-06:00", True, all_day=True),
                      ev("Picture day - Emma", "2026-12-15T00:00:00-06:00", False, all_day=True))
