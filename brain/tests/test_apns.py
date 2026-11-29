"""Native notifications through Apple (APNs) for the Second Brain app."""
import base64
import json

import pytest
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature
from fastapi.testclient import TestClient

from conftest import FakeAlerter, FakeLLM, make_cfg
from app.apns import make_jwt
from app.main import create_app

J = {"X-Requested-With": "fetch"}
TOKEN = "ab" * 32


def p8() -> tuple[str, ec.EllipticCurvePublicKey]:
    k = ec.generate_private_key(ec.SECP256R1())
    pem = k.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                          serialization.NoEncryption()).decode()
    return pem, k.public_key()


def unb64(s: str) -> bytes:
    return base64.urlsafe_b64decode(s + "=" * (-len(s) % 4))


def test_provider_token_is_a_valid_es256_jwt():
    pem, pub = p8()
    tok = make_jwt(pem, "KEY123", "TEAM456", now=1_700_000_000)
    h, c, sig = tok.split(".")
    assert json.loads(unb64(h)) == {"alg": "ES256", "kid": "KEY123"}
    assert json.loads(unb64(c)) == {"iss": "TEAM456", "iat": 1_700_000_000}
    raw = unb64(sig)
    pub.verify(encode_dss_signature(int.from_bytes(raw[:32], "big"), int.from_bytes(raw[32:], "big")),
               f"{h}.{c}".encode(), ec.ECDSA(hashes.SHA256()))   # raises if wrong


@pytest.fixture
def apple(tmp_path):
    """An app whose APNs requests go to a fake Apple. Quiet hours off."""
    calls, answers = [], {}
    pem, _ = p8()
    cfg = make_cfg(tmp_path, push={"quiet_start": "", "quiet_end": "", "apns_key": pem, "apns_key_id": "KEY123",
                                   "apns_team_id": "TEAM456"})

    def sender(host, token, headers, body):
        calls.append({"host": host, "token": token, "headers": headers, "body": json.loads(body)})
        return answers.get((host, token), (200, ""))

    app = create_app(cfg, llm=FakeLLM(), alerter=FakeAlerter(), background=False, apns_sender=sender)
    with TestClient(app) as c:
        c.app_state, c.calls, c.answers = app.state, calls, answers
        yield c


def register(c, env="sandbox", token=TOKEN):
    r = c.post("/api/v1/push/apns", headers=J, json={"token": token, "bundle_id": "com.example.brain", "env": env,
                                                     "name": "iPhone"})
    assert r.status_code == 200, r.text


def test_register_and_send(apple):
    assert apple.get("/api/v1/info", headers=J).json()["apns"] is True
    register(apple)
    r = apple.post("/api/push/test", headers=J).json()
    assert r["ok"] and r["sent"] == 1
    (call,) = apple.calls
    assert call["host"] == "https://api.sandbox.push.apple.com" and call["token"] == TOKEN
    h = call["headers"]
    assert h["apns-topic"] == "com.example.brain" and h["apns-push-type"] == "alert" and h["authorization"].startswith("bearer ")
    assert call["body"]["aps"]["alert"]["body"] == "Notifications work. 🎉" and call["body"]["url"] == "/"
    devs = apple.get("/api/v1/push/apns", headers=J).json()["devices"]
    assert devs[0]["last_ok"] and devs[0]["token"].endswith("…")       # never hands the token back


def test_urgent_kinds_are_time_sensitive_and_carry_the_link(apple):
    register(apple, env="production")
    import asyncio
    asyncio.run(apple.app_state.push.send("system", "Mac offline", "No heartbeat for 10 min", url="/system"))
    body = apple.calls[-1]["body"]
    assert body["aps"]["interruption-level"] == "time-sensitive" and body["url"] == "/system"
    assert apple.calls[-1]["host"] == "https://api.push.apple.com"


def test_wrong_environment_is_fixed_and_dead_tokens_dropped(apple):
    register(apple, env="sandbox")
    apple.answers[("https://api.sandbox.push.apple.com", TOKEN)] = (400, "BadDeviceToken")
    assert apple.post("/api/push/test", headers=J).json()["sent"] == 1
    assert [c["host"] for c in apple.calls] == ["https://api.sandbox.push.apple.com", "https://api.push.apple.com"]
    assert apple.app_state.push.apns.devices()[0]["env"] == "production"
    apple.answers[("https://api.push.apple.com", TOKEN)] = (410, "Unregistered")
    assert apple.post("/api/push/test", headers=J).json()["ok"] is False
    assert apple.app_state.push.apns.devices() == []


def test_errors_are_explained_and_not_configured_means_no_calls(apple):
    register(apple)
    apple.answers[("https://api.sandbox.push.apple.com", TOKEN)] = (403, "InvalidProviderToken")
    apple.answers[("https://api.push.apple.com", TOKEN)] = (403, "InvalidProviderToken")
    r = apple.post("/api/push/test", headers=J).json()
    assert not r["ok"] and "InvalidProviderToken" in r["error"]
    apple.app_state.cfg.push.apns_key = None
    n = len(apple.calls)
    apple.post("/api/push/test", headers=J)
    assert len(apple.calls) == n
    assert apple.get("/api/v1/info", headers=J).json()["apns"] is False


def test_bad_tokens_rejected_and_key_masked(apple):
    r = apple.post("/api/v1/push/apns", headers=J, json={"token": "not-hex" * 8, "bundle_id": "x.y"})
    assert r.status_code == 400
    assert apple.get("/api/settings", headers=J).json()["values"]["push.apns_key"] == "••••"


def test_key_pasted_on_one_line_still_works():
    pem, _ = p8()
    one_line = " ".join(pem.splitlines())
    no_armor = "".join(pem.splitlines()[1:-1])
    assert make_jwt(one_line, "K", "T").count(".") == 2
    assert make_jwt(no_armor, "K", "T").count(".") == 2
