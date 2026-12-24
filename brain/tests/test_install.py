"""Installing the signed iPhone/iPad app from the brain (brain ≥ 0.28)."""
import io
import plistlib
import shutil
import subprocess
import zipfile

import pytest

from app.distribute import WrongPassphrase, decrypt, encrypt, read_ipa
from test_api_v1 import J, save

PW = "correct horse battery staple"


def fake_ipa(version="1.0.40", signed=True) -> bytes:
    """Byte-for-byte the same on every call (fixed timestamps), so downloads can be compared."""
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        class Z:   # writestr with a fixed date, not "now"
            @staticmethod
            def writestr(name, data):
                zf.writestr(zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0)), data)
        z = Z
        z.writestr("Payload/SecondBrain.app/Info.plist", plistlib.dumps({
            "CFBundleIdentifier": "PolarReality.SecondBrain", "CFBundleShortVersionString": version,
            "CFBundleVersion": version.split(".")[-1], "CFBundleDisplayName": "Second Brain"}))
        z.writestr("Payload/SecondBrain.app/SecondBrain", b"\0" * 64)
        if signed:
            z.writestr("Payload/SecondBrain.app/embedded.mobileprovision", b"profile")
            z.writestr("Payload/SecondBrain.app/PlugIns/SecondBrainWidgets.appex/embedded.mobileprovision", b"p")
    return buf.getvalue()


class FakeGitHub:
    def __init__(self, blob, tag="v1.0.40", name=None):
        self.blob, self.tag, self.asset_id, self.calls = blob, tag, 7, []
        self.name = name or f"SecondBrain-{tag}-signed.ipa.enc"

    async def __call__(self, url, json=False):
        self.calls.append(url)
        if json:
            return {"tag_name": self.tag, "published_at": "2026-12-24T10:00:00Z", "assets": [
                {"id": 1, "name": f"SecondBrain-{self.tag}-unsigned.ipa", "browser_download_url": "https://x/u"},
                {"id": self.asset_id, "name": self.name, "browser_download_url": "https://x/s"}]}
        return self.blob


def test_encryption_round_trip_and_wrong_passphrase():
    ipa = fake_ipa()
    assert decrypt(encrypt(ipa, PW), PW) == ipa
    with pytest.raises(WrongPassphrase):
        decrypt(encrypt(ipa, PW), "nope")
    with pytest.raises(ValueError):
        decrypt(b"not encrypted at all, sorry" * 3, PW)


@pytest.mark.skipif(not shutil.which("openssl"), reason="no openssl CLI")
def test_matches_what_the_pipeline_writes(tmp_path):
    """The release encrypts with the openssl CLI; the brain must read it."""
    src, enc = tmp_path / "a.ipa", tmp_path / "a.enc"
    src.write_bytes(fake_ipa())
    subprocess.run(["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-md", "sha256", "-salt",
                    "-in", str(src), "-out", str(enc), "-pass", "env:P"], check=True, env={"P": PW})
    assert decrypt(enc.read_bytes(), PW) == src.read_bytes()


def test_unsigned_ipa_is_refused():
    with pytest.raises(ValueError, match="isn't signed"):
        read_ipa(fake_ipa(signed=False))
    assert read_ipa(fake_ipa())["extensions"] == ["SecondBrainWidgets.appex"]


@pytest.fixture
def gh():
    return FakeGitHub(encrypt(fake_ipa(), PW))


@pytest.fixture
def dist_client(cfg, llm, alerter, gh):
    from fastapi.testclient import TestClient
    from app.main import create_app
    cfg.dashboard.public_url = "https://brain.example.ts.net"
    app = create_app(cfg, llm=llm, alerter=alerter, background=False, dist_fetcher=gh)
    with TestClient(app) as c:
        yield c


def test_not_set_up_until_the_passphrase_is_saved(dist_client, gh):
    s = dist_client.get("/api/v1/app/build", headers=J).json()
    assert s["problem"] == "not_set_up" and not s["available"] and s["install_url"] is None and not gh.calls


def test_install_flow(dist_client, gh, cfg):
    cfg.app_updates.passphrase = PW
    s = dist_client.get("/api/v1/app/build", headers=J).json()
    assert s["available"] and s["version"] == "1.0.40" and s["bundle_id"] == "PolarReality.SecondBrain"
    assert s["install_url"].startswith("itms-services://?action=download-manifest&url=https%3A%2F%2Fbrain.example")
    save("app_build", s)
    token = s["install_url"].split("%2Fdist%2F")[1].split("%2F")[0]
    m = plistlib.loads(dist_client.get(f"/dist/{token}/manifest.plist").content)
    item = m["items"][0]
    assert item["metadata"]["bundle-identifier"] == "PolarReality.SecondBrain"
    assert item["assets"][0]["url"] == f"https://brain.example.ts.net/dist/{token}/SecondBrain.ipa"
    assert dist_client.get(f"/dist/{token}/SecondBrain.ipa").content == fake_ipa()
    assert dist_client.get("/dist/wrongtoken/SecondBrain.ipa").status_code == 404
    assert dist_client.get("/dist/wrongtoken/manifest.plist").status_code == 404

    # Checked at most every 30 minutes unless asked; the same build isn't downloaded twice.
    n = len(gh.calls)
    dist_client.get("/api/v1/app/build", headers=J)
    assert len(gh.calls) == n
    dist_client.post("/api/v1/app/build/check", headers=J)
    assert gh.calls[n:] == ["https://api.github.com/repos/srector13/household-agent/releases/latest"]

    # A newer release replaces it.
    gh.tag, gh.asset_id, gh.blob = "v1.0.41", 8, encrypt(fake_ipa("1.0.41"), PW)
    gh.name = "SecondBrain-v1.0.41-signed.ipa.enc"
    assert dist_client.post("/api/v1/app/build/check", headers=J).json()["version"] == "1.0.41"
    assert "1.0.41" in dist_client.get("/install").text


def test_wrong_passphrase_keeps_the_last_good_build(dist_client, gh, cfg):
    cfg.app_updates.passphrase = PW
    assert dist_client.post("/api/v1/app/build/check", headers=J).json()["available"]
    cfg.app_updates.passphrase = "typo"
    gh.asset_id, gh.tag = 9, "v1.0.42"
    s = dist_client.post("/api/v1/app/build/check", headers=J).json()
    assert s["available"] and s["version"] == "1.0.40" and "passphrase" in s["error"]


def test_needs_https(dist_client, cfg):
    cfg.app_updates.passphrase = PW
    cfg.dashboard.public_url = "http://100.64.0.1:8080"
    s = dist_client.post("/api/v1/app/build/check", headers=J).json()
    assert s["problem"] == "not_https" and not s["available"]
    assert "https" in dist_client.get("/install").text


def test_passphrase_is_a_secret_setting(dist_client):
    r = dist_client.patch("/api/settings", headers=J, json={"app_updates": {"passphrase": PW}})
    assert r.status_code == 200
    assert dist_client.get("/api/settings").json()["values"]["app_updates.passphrase"] == "••••"
