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
