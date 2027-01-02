"""Round 6: screenshots, missed calls, weather for outdoor plans."""
from datetime import date, datetime, timedelta, timezone

from conftest import AUTH, TZ, extraction, reminder
from test_api_v1 import save
from test_items import items, post, run_mac

J = {"X-Requested-With": "fetch"}


def day(n: int) -> str:
    return (datetime.now(TZ).date() + timedelta(days=n)).isoformat()


def g(client, url):
    r = client.get(url, headers=J)
    assert r.status_code == 200, r.text
    return r.json()


def tick(client, what, *args):
    return client.portal.call(getattr(client.app_state, what).tick, *args)


# ---- screenshots ----------------------------------------------------------------------------------------
def shot(client, asset="A1/L0/001", text="Emma's recital is Friday at 6pm in the school gym", **kw):
    body = {"items": [{"asset_id": asset, "taken_at": datetime.now(TZ).isoformat(), "text": text, **kw}]}
    r = client.post("/api/agent/screenshots", headers=AUTH, json=body)
    assert r.status_code == 200, r.text
    return r.json()


def test_screenshot_becomes_a_capture_with_a_hint(client, llm):
    seen = {}

    def responder(prompt):
        seen["prompt"] = prompt
        return extraction(reminder("Emma's recital", due=day(3), time="18:00"))

    llm.responder = responder
    out = shot(client)
    assert out["accepted"] == 1
    eid = out["items"][0]["event_id"]
    assert eid.startswith("screenshot:") and "A1/L0" not in eid
    client.portal.call(client.app_state.pipeline.process, eid)
    ev = client.app_state.db.get_event(eid)
    assert ev["status"] == "queued" and ev["source"] == "screenshot" and ev["subject"] == "Screenshot"
    system = llm.calls[-1][0]["content"] + llm.calls[-1][1]["content"]
    assert "SCREENSHOT" in system and "status bar" in system
    it = next(i for i in items(client) if i["title"] == "Emma's recital")
    assert it["person"] == "Me"
    # the same screenshot again is a duplicate
    assert shot(client)["items"][0]["status"] == "duplicate"


def test_screenshot_with_nothing_to_do_keeps_no_text(client, llm):
    llm.responder = lambda p: extraction()
    out = shot(client, asset="X", text="Battery 54% 9:41 Settings General About iPhone")
    eid = out["items"][0]["event_id"]
    client.portal.call(client.app_state.pipeline.process, eid)
    ev = client.app_state.db.get_event(eid)
    assert ev["status"] == "skipped" and "About iPhone" not in ev["text"] and ev["extraction"] is None
    traces = client.app_state.db.all("SELECT data FROM trace WHERE event_id=?", (eid,))
    assert traces and not any("About iPhone" in (t["data"] or "") for t in traces)
    # too short is dropped before anything is stored
    assert shot(client, asset="Y", text="9:41")["accepted"] == 0


def test_screenshots_off(client):
    client.patch("/api/settings", headers=J, json={"watch": {"screenshots": {"enabled": False}}})
    assert shot(client)["accepted"] == 0
    cfg = client.get("/api/agent/config", headers=AUTH).json()
    assert cfg["screenshots"] == {"enabled": False, "catch_up_days": 0}
    assert cfg["calls"] == {"enabled": True, "voicemail": True}


# ---- missed calls --------------------------------------------------------------------------------------
def calls(client, *rows, voicemails=()):
    r = client.post("/api/agent/calls", headers=AUTH, json={"calls": list(rows), "voicemails": list(voicemails)})
    assert r.status_code == 200, r.text
    return r.json()


def call(cid, handle, minutes_ago, *, answered=False, outgoing=False, name=None, in_contacts=False, duration=0):
    at = (datetime.now(timezone.utc) - timedelta(minutes=minutes_ago)).isoformat()
    return {"id": cid, "handle": handle, "name": name, "in_contacts": in_contacts, "at": at,
            "answered": answered, "outgoing": outgoing, "duration": duration}


def callbacks(client):
    return [i for i in items(client) if i["title"].startswith("Call back")]


def test_missed_call_from_a_contact_becomes_a_reminder(client, llm):
    n = len(llm.calls)
    calls(client, call("c1", "+1 (555) 201-3000", 5, name="Dr. Lee's office", in_contacts=True))
    assert tick(client, "calls") == 0                       # waits 10 minutes first
    calls(client, call("c0", "+15552013000", 25, name="Dr. Lee's office", in_contacts=True))
    calls(client, call("c1", "+15552013000", 15, name="Dr. Lee's office", in_contacts=True))  # repeat id: ignored
    client.app_state.db.execute("UPDATE calls SET at=? WHERE id='c1'",
                                ((datetime.now(timezone.utc) - timedelta(minutes=12)).isoformat(),))
    out = calls(client, call("c1b", "+15552013000", 11, answered=False, outgoing=True, duration=0),
                voicemails=[{"id": "v1", "handle": "+15552013000",
                             "at": (datetime.now(timezone.utc) - timedelta(minutes=11)).isoformat(),
                             "transcript": "Hi, this is Dr. Lee's office calling to confirm Tuesday."}])
    assert out["reminded"] == 0                              # you tried calling them back: nothing
    client.app_state.db.execute("DELETE FROM calls WHERE id='c1b'")
    client.app_state.db.execute("UPDATE calls SET state='pending', note=NULL")
    assert tick(client, "calls") == 1
    cb = callbacks(client)
    assert len(cb) == 1 and cb[0]["title"] == "Call back Dr. Lee's office" and cb[0]["person"] == "Dr. Lee's office"
    assert cb[0]["category"] == "todo" and cb[0]["state"]["due"] == day(0)
    notes = cb[0]["state"]["notes"]
    assert "Missed at" in notes and "2 calls" in notes and "confirm Tuesday" in notes
    ev = client.app_state.db.get_event(cb[0]["origin_event_id"])
    assert ev["source"] == "call" and ev["status"] == "queued"
    assert len(llm.calls) == n                               # no model call
    assert tick(client, "calls") == 0                        # one reminder for both calls
    # another missed call later the same day: no second reminder (one per number per day)
    calls(client, call("c2", "+15552013000", 11, name="Dr. Lee's office", in_contacts=True))
    tick(client, "calls")
    assert len(callbacks(client)) == 1
    run_mac(client)
    # calling them back ticks it off
    out = calls(client, call("c3", "+15552013000", 0, outgoing=True, duration=120))
    assert out["completed"] == 1
    assert next(i for i in items(client) if i["title"].startswith("Call back"))["status"] == "completed"
    cmds = client.get("/api/agent/commands?wait=0", headers=AUTH).json()["commands"]
    assert any(c["op"] == "update_item" and c["payload"]["changes"] == {"completed": True} for c in cmds)


def test_unknown_number_needs_two_calls(client):
    assert calls(client, call("u1", "+15553334444", 40))["reminded"] == 0
    assert tick(client, "calls") == 0
    assert calls(client, call("u2", "+15553334444", 12))["reminded"] == 1   # the report runs the check right away
    assert callbacks(client)[0]["title"] == "Call back (555) 333-4444"


def test_no_reminder_when_you_already_talked(client, llm):
    # you called them back
    calls(client, call("a1", "+15552013000", 30, in_contacts=True, name="Dr. Lee's office"),
          call("a2", "+15552013000", 20, outgoing=True))
    # a later call from them you picked up
    calls(client, call("b1", "+15556667777", 30, in_contacts=True, name="Mom"),
          call("b2", "+15556667777", 20, answered=True))
    # they texted (the allowlisted Wife), before the Mac sent the call
    post(client, event_id="imessage:w", text="call you later, in a meeting")
    calls(client, call("w1", "+17855550000", 30))
    assert tick(client, "calls") == 0
    assert callbacks(client) == []
    states = {r["id"]: (r["state"], r["note"]) for r in client.app_state.db.all("SELECT * FROM calls")}
    assert states["a1"] == ("skipped", "you called them") and states["w1"] == ("skipped", "they texted")


def test_allowlisted_person_uses_their_label_and_calls_off(client):
    assert calls(client, call("w1", "+17855550000", 20))["reminded"] == 1
    assert callbacks(client)[0]["title"] == "Call back Wife"
    client.patch("/api/settings", headers=J, json={"watch": {"calls": {"enabled": False}}})
    assert calls(client, call("w2", "+17855550000", 20))["stored"] == 0


# ---- weather --------------------------------------------------------------------------------------------
def forecast(rainy: int = 2, *, cold: int | None = None) -> dict:
    """Open-Meteo-shaped forecast: dry 61° days, rain 80% all day on day `rainy`."""
    today = datetime.now(TZ).date()
    hours, temps, rain, codes = [], [], [], []
    d_time, d_code, d_max, d_min, d_rain = [], [], [], [], []
    for i in range(8):
        d = today + timedelta(days=i)
        wet = i == rainy
        freezing = i == cold
        for h in range(24):
            hours.append(f"{d.isoformat()}T{h:02d}:00")
            temps.append(25.0 if freezing else 55.0 + (6 if 12 <= h <= 17 else 0))
            rain.append(80 if wet else 5)
            codes.append(63 if wet else 1)
        d_time.append(d.isoformat())
        d_code.append(63 if wet else 1)
        d_max.append(28.0 if freezing else 61.2)
        d_min.append(20.0 if freezing else 48.0)
        d_rain.append(80 if wet else 5)
    return {"hourly": {"time": hours, "temperature_2m": temps, "precipitation_probability": rain,
                       "weathercode": codes},
            "daily": {"time": d_time, "weathercode": d_code, "temperature_2m_max": d_max,
                      "temperature_2m_min": d_min, "precipitation_probability_max": d_rain}}


class FakeFetcher:
    def __init__(self, data=None):
        self.data = data if data is not None else forecast()
        self.calls = 0

    async def __call__(self, lat, lon):
        self.calls += 1
        if isinstance(self.data, Exception):
            raise self.data
        return self.data


OUTDOOR = {"mow the lawn", "soccer practice", "wash the car"}


def outdoor_llm(llm):
    def responder(name, messages):
        if name != "outdoor":
            return RuntimeError("not this one")
        titles = [line.split(". ", 1) for line in messages[-1]["content"].splitlines()]
        return {"titles": [{"n": int(n), "outdoor": t.lower() in OUTDOOR} for n, t in titles]}
    llm.json_responder = responder


def weather_setup(client, llm, fetcher=None):
    fetcher = fetcher or FakeFetcher()
    client.app_state.weather.fetcher = fetcher
    outdoor_llm(llm)
    r = client.put("/api/v1/weather/home", headers=J, json={"lat": 39.05, "lon": -95.68, "label": "Home"})
    assert r.status_code == 200, r.text
    client.post("/api/agent/snapshot", headers=AUTH, json={
        "events": [{"id": "E-soccer", "title": "Soccer practice", "start": f"{day(2)}T17:00:00",
                    "end": f"{day(2)}T18:30:00", "calendar": "Family", "calendar_color": "#FF9500",
                    "location": "Field 3"},
                   {"id": "E-dentist", "title": "Dentist", "start": f"{day(2)}T09:00:00",
                    "end": f"{day(2)}T10:00:00", "calendar": "Family"}],
        "reminders": [{"id": "R-mow", "title": "Mow the lawn", "list": "Home", "due": day(2)},
                      {"id": "R-mail", "title": "Mail the card", "list": "Home", "due": day(2)}]})
    tick(client, "weather")
    return fetcher


def test_no_home_no_fetch(client, llm):
    f = FakeFetcher()
    client.app_state.weather.fetcher = f
    tick(client, "weather")
    w = g(client, "/api/v1/weather")
    assert f.calls == 0 and w["home"] is None and w["days"] == [] and w["suggestions"] == []


def test_weather_suggestion_and_heads_up(client, llm):
    f = weather_setup(client, llm)
    assert f.calls == 1
    tick(client, "weather")
    assert f.calls == 1                                    # cached for 3 hours
    w = g(client, "/api/v1/weather")
    assert w["home"] == {"lat": 39.05, "lon": -95.68, "label": "Home"} and w["updated_at"]
    assert len(w["days"]) == 7 and w["days"][0] == {"date": day(0), "high": 61, "low": 48, "rain_pct": 5,
                                                     "code": 1, "summary": "Mostly clear"}
    assert w["days"][2]["summary"] == "Rain"
    (s,) = w["suggestions"]
    rainy = date.fromisoformat(day(2)).strftime("%A")
    assert s["apple_id"] == "R-mow" and s["item_id"] is None and s["title"] == "Mow the lawn"
    assert s["reason"] == f"Rain 80% {rainy}" and s["suggest_due"] == day(1)
    assert s["suggest_reason"] == "Tomorrow — dry, 61°"
    # the timeline: a heads-up on the outdoor event only, suggestions for today
    t = g(client, f"/api/v1/timeline?day={day(2)}")
    soccer = next(e for e in t["entries"] if e["title"] == "Soccer practice")
    dentist = next(e for e in t["entries"] if e["title"] == "Dentist")
    assert soccer["weather"] == "80% rain at 5 PM" and dentist["weather"] is None
    assert [x["id"] for x in t["weather_suggestions"]] == [s["id"]]
    assert g(client, "/api/v1/timeline")["weather_suggestions"][0]["id"] == s["id"]
    assert g(client, f"/api/v1/timeline?day={day(1)}")["weather_suggestions"] == []
    ww = g(client, "/api/v1/widget")["weather"]     # the widget header's "☀︎ 31°"
    assert ww and ww["temp"] is not None and ww["high"] is not None and "rain_pct" in ww
    # Today's title line has the same (0.33+); another day has none
    assert g(client, "/api/v1/timeline")["weather"] == ww
    assert g(client, f"/api/v1/timeline?day={day(1)}")["weather"] is None
    save("weather", w)
    save("timeline_weather", t)
    # accept moves your reminder (through the Mac)
    r = client.post(f"/api/v1/weather/suggestions/{s['id']}", headers=J, json={"action": "accept"})
    assert r.status_code == 200, r.text
    assert r.json()["suggestions"] == []
    cmds = client.get("/api/agent/commands?wait=0", headers=AUTH).json()["commands"]
    mv = next(c for c in cmds if c["payload"].get("apple_item_id") == "R-mow")
    assert mv["payload"]["changes"]["due"] == day(1)
    assert client.post(f"/api/v1/weather/suggestions/{s['id']}", headers=J,
                       json={"action": "accept"}).status_code == 404


def test_dismiss_our_reminder_and_outdoor_override(client, llm):
    weather_setup(client, llm)
    llm.responder = lambda p: extraction(reminder("Wash the car", due=day(2), time="10:00"))
    post(client, event_id="imessage:1", text="wash the car saturday morning")
    run_mac(client)
    tick(client, "weather")
    w = g(client, "/api/v1/weather")
    ours = next(s for s in w["suggestions"] if s["item_id"])
    assert ours["title"] == "Wash the car" and ours["suggest_due"] == day(1) and ours["due_time"] == "10:00"
    r = client.post(f"/api/v1/weather/suggestions/{ours['id']}", headers=J, json={"action": "dismiss"})
    assert r.status_code == 200 and all(s["id"] != ours["id"] for s in r.json()["suggestions"])
    assert all(s["id"] != ours["id"] for s in g(client, "/api/v1/weather")["suggestions"])
    sig = client.app_state.learning.signals("2000-01-01")
    assert any("despite the forecast" in s and "Wash the car" in s for s in sig)
    # accept on another of ours reschedules it; "not outdoors" removes the suggestion
    llm.responder = lambda p: extraction(reminder("Mow the lawn", due=day(2)))
    post(client, event_id="imessage:2", text="mow the lawn saturday")
    run_mac(client)
    mine = next(i for i in items(client) if i["title"] == "Mow the lawn")
    assert any(s["item_id"] == mine["item_id"] for s in g(client, "/api/v1/weather")["suggestions"])
    r = client.patch(f"/api/v1/items/{mine['item_id']}", headers=J, json={"outdoor": False})
    assert r.status_code == 200 and r.json()["item"]["outdoor"] is False
    assert not any(s["item_id"] == mine["item_id"] for s in g(client, "/api/v1/weather")["suggestions"])
    r = client.patch(f"/api/v1/items/{mine['item_id']}", headers=J, json={"outdoor": True})
    s = next(s for s in g(client, "/api/v1/weather")["suggestions"] if s["item_id"] == mine["item_id"])
    client.post(f"/api/v1/weather/suggestions/{s['id']}", headers=J, json={"action": "accept"})
    assert next(i for i in items(client) if i["item_id"] == mine["item_id"])["state"]["due"] == day(1)


def test_cold_heads_up_and_failed_fetch_keeps_forecast(client, llm):
    f = weather_setup(client, llm, FakeFetcher(forecast(rainy=-1, cold=2)))
    t = g(client, f"/api/v1/timeline?day={day(2)}")
    assert next(e for e in t["entries"] if e["title"] == "Soccer practice")["weather"] == "25° at 5 PM"
    (s,) = g(client, "/api/v1/weather")["suggestions"]
    assert s["reason"].startswith("Cold 28°")
    f.data = RuntimeError("boom")
    assert client.portal.call(lambda: client.app_state.weather.refresh(force=True)) is False
    assert len(g(client, "/api/v1/weather")["days"]) == 7


def test_weather_settings_and_validation(client):
    r = client.put("/api/v1/weather/home", headers=J, json={"lat": "x"})
    assert r.status_code == 400
    r = client.patch("/api/settings", headers=J, json={"weather": {"rain_pct": 50, "cold_f": 30}})
    assert r.status_code == 200, r.text
    v = client.get("/api/settings", headers=J).json()["values"]
    assert v["weather.rain_pct"] == 50 and v["watch.calls.wait_min"] == 10
