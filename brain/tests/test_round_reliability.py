"""Model switch safety, family-calendar duplicates and update pushes (brain ≥ 0.30)."""
import asyncio

import httpx
import pytest

from app.config import LLMConfig
from app.extract import LLMError, LLMMisconfigured, VLLMClient
from conftest import extraction, msg, reminder
from test_api import post
from test_api_v1 import J


@pytest.fixture
def anyio_backend():
    return "asyncio"


def _client(status, text):
    c = VLLMClient(LLMConfig(model="Glimmer", base_url="http://spark:8000/v1"))
    c.http = httpx.AsyncClient(transport=httpx.MockTransport(lambda req: httpx.Response(status, text=text)))
    return c


@pytest.mark.anyio
async def test_model_not_found_is_a_setting_not_a_bad_message():
    with pytest.raises(LLMMisconfigured, match="“Glimmer” isn't served"):
        await _client(404, '{"error":"The model `Glimmer` does not exist."}').complete([{"role": "user", "content": "x"}])
    with pytest.raises(LLMMisconfigured, match="API key"):
        await _client(401, "unauthorized").complete([{"role": "user", "content": "x"}])
    with pytest.raises(LLMMisconfigured):
        await _client(400, "{\"error\":\"model 'glimer' not found\"}").complete([{"role": "user", "content": "x"}])
    err = None
    try:
        await _client(400, "bad request: messages too long").complete([{"role": "user", "content": "x"}])
    except LLMError as e:
        err = e
    assert err is not None and not isinstance(err, LLMMisconfigured)


def test_wrong_model_keeps_messages_waiting_and_says_why(client, llm, alerter):
    llm.responder = lambda p: LLMMisconfigured("The model “Glimmer” isn't served by http://spark:8000/v1 (HTTP 404)")
    for i in range(3):
        assert post(client, msg(event_id=f"imessage:m{i}", text=f"please buy milk {i}"))["result"] == "received"
    db = client.app_state.db
    assert db.one("SELECT MAX(attempts) n FROM events")["n"] == 0          # an outage doesn't use up retries
    kinds = [k for k, _ in alerter.sent]
    assert "llm_down" in kinds
    text = next(t for k, t in alerter.sent if k == "llm_down")
    assert "isn't served" in text and "Settings → Advanced → Model" in text


def test_retry_all_failed_reads(client, llm, alerter):
    llm.responder = lambda p: "not json at all"
    for i in range(5):
        assert post(client, msg(event_id=f"imessage:f{i}", text=f"call the vet {i}"))["result"] == "failed"
    assert [k for k, _ in alerter.sent].count("llm_errors") == 1            # five in a row → one alert
    a = client.get("/api/v1/activity", headers=J).json()
    assert a["failed_reads"] == 5
    assert client.get("/api/v1/activity/failed", headers=J).json()["count"] == 5

    llm.responder = lambda p: extraction(reminder("Call the vet"))
    r = client.post("/api/v1/activity/retry-failed", headers=J, json={}).json()
    assert r == {"ok": True, "retried": 5}
    client.portal.call(asyncio.sleep, 0.3)
    db = client.app_state.db
    assert db.one("SELECT COUNT(*) n FROM events WHERE status='failed'")["n"] == 0
    assert client.get("/api/v1/activity/failed", headers=J).json()["count"] == 0
    d = client.get("/api/v1/events/imessage:f0", headers=J).json()
    assert d["read_by"]["model"] == "qwen" and d["read_by"]["thinking"] == "off"
    assert client.post("/api/v1/activity/retry-failed", headers=J, json={"days": 0}).status_code == 400


def test_same_event_on_two_family_calendars():
    from app.timeline import drop_duplicates

    def ev(title, cal, loc=None, ours=False):
        return {"kind": "event", "title": title, "start": "2026-12-26T10:00:00-06:00", "at": "2026-12-26T10:00:00-06:00",
                "all_day": False, "ours": ours, "location": loc, "calendar": cal}
    rows = [ev("Brunch at Grandma's", "Family"), ev("Brunch - Grandma's house", "Extended", loc="12 Oak St"),
            ev("Brunch", "Family"), ev("Soccer - Emma", "Family"), ev("Soccer - Luca", "Extended")]
    out = drop_duplicates(rows)
    titles = [r["title"] for r in out]
    # the fuller copy (it has a place) stays and says where else it is
    assert "Brunch - Grandma's house" in titles and "Brunch at Grandma's" not in titles
    kept = next(r for r in out if r["title"] == "Brunch - Grandma's house")
    assert kept["also_on"] == ["Family"]
    assert "Soccer - Emma" in titles and "Soccer - Luca" in titles      # different kids: both stay
    # same calendar twice isn't touched
    same = drop_duplicates([ev("Swim", "Family"), ev("Swim", "Family")])
    assert len(same) == 2


@pytest.mark.anyio
async def test_new_signed_build_sends_a_push(tmp_path):
    from test_install import PW, FakeGitHub, fake_ipa
    from app.distribute import AppDist, encrypt
    from conftest import FakeAlerter, make_cfg
    from app.models import DB
    cfg = make_cfg(tmp_path)
    cfg.app_updates.passphrase = PW
    cfg.dashboard.public_url = "https://brain.example.ts.net"
    gh = FakeGitHub(encrypt(fake_ipa(), PW))
    dist = AppDist(cfg, DB(cfg.storage.db_path), tmp_path / "app", fetch=gh)
    alerter = FakeAlerter()
    await dist.tick(alerter)                      # the first build: no push (you're setting it up)
    assert alerter.sent == []
    gh.tag, gh.asset_id, gh.blob = "v1.0.41", 8, encrypt(fake_ipa("1.0.41"), PW)
    gh.name = "SecondBrain-v1.0.41-signed.ipa.enc"
    dist.db.kv_set("dist_checked_at", None)
    await dist.tick(alerter)
    assert alerter.sent and "1.0.41 is ready" in alerter.sent[0][1]
