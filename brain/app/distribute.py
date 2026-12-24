"""Install the iPhone/iPad app straight from the brain (brain ≥ 0.28).

The release pipeline (build-ipa.yml) signs the app for your registered devices — the app, the widgets and
the Share extension each with their own profile — and attaches it to the GitHub release *encrypted*
(`SecondBrain-v1.0.N-signed.ipa.enc`): the repo is public, and a signed app's profile lists your devices.
It's `openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256` with the passphrase you saved as the
IOS_DIST_PASSPHRASE secret.

The brain downloads the newest one, decrypts it with the same passphrase (Settings → App Updates), and
serves it with an install manifest at an unguessable /dist/<token>/ path, so the phone installs it with
one tap (itms-services). iOS only installs over https with a trusted certificate — the brain's Tailscale
https:// name (dashboard.public_url) works.
"""
from __future__ import annotations

import asyncio
import hashlib
import io
import os
import plistlib
import secrets
import zipfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Awaitable, Callable
from urllib.parse import quote

import httpx

SUFFIX = "-signed.ipa.enc"
ITERATIONS = 200_000
CHECK_EVERY = timedelta(minutes=30)
TOKEN_KEY, BUILD_KEY, ERROR_KEY, CHECKED_KEY, LATEST_KEY = (
    "dist_token", "dist_build", "dist_error", "dist_checked_at", "dist_latest")

Fetch = Callable[..., Awaitable[Any]]   # fetch(url, json=False) -> bytes | dict


class WrongPassphrase(ValueError):
    pass


def _cipher(passphrase: str, salt: bytes):
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    dk = hashlib.pbkdf2_hmac("sha256", passphrase.encode(), salt, ITERATIONS, 48)
    return Cipher(algorithms.AES(dk[:32]), modes.CBC(dk[32:]))


def encrypt(data: bytes, passphrase: str, salt: bytes | None = None) -> bytes:
    """The same bytes `openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -md sha256 -salt` writes."""
    salt = salt or os.urandom(8)
    pad = 16 - len(data) % 16
    enc = _cipher(passphrase, salt).encryptor()
    return b"Salted__" + salt + enc.update(data + bytes([pad]) * pad) + enc.finalize()


def decrypt(blob: bytes, passphrase: str) -> bytes:
    if blob[:8] != b"Salted__" or len(blob) < 32 or (len(blob) - 16) % 16:
        raise ValueError("that isn't an encrypted Second Brain build")
    dec = _cipher(passphrase, blob[8:16]).decryptor()
    out = dec.update(blob[16:]) + dec.finalize()
    pad = out[-1]
    if not 1 <= pad <= 16 or out[-pad:] != bytes([pad]) * pad or out[:4] != b"PK\x03\x04":
        raise WrongPassphrase("the passphrase doesn't match the one the release was encrypted with")
    return out[:-pad]


def read_ipa(data: bytes) -> dict[str, Any]:
    """Name, bundle ID and version from Payload/<App>.app/Info.plist; it must be signed (embedded profile)."""
    try:
        z = zipfile.ZipFile(io.BytesIO(data))
    except zipfile.BadZipFile as e:
        raise ValueError("the build isn't a valid .ipa") from e
    names = z.namelist()
    info = next((n for n in names if n.startswith("Payload/") and n.count("/") == 2
                 and n.endswith(".app/Info.plist")), None)
    if not info:
        raise ValueError("the build has no Payload/<App>.app")
    app = info[: -len("Info.plist")]
    if app + "embedded.mobileprovision" not in names:
        raise ValueError("the build isn't signed (no embedded provisioning profile)")
    p = plistlib.loads(z.read(info))
    return {"bundle_id": p.get("CFBundleIdentifier"), "version": p.get("CFBundleShortVersionString"),
            "build": p.get("CFBundleVersion"),
            "name": p.get("CFBundleDisplayName") or p.get("CFBundleName") or "Second Brain",
            "extensions": sorted({n.split("/")[3] for n in names
                                  if n.startswith(app + "PlugIns/") and n.count("/") >= 4})}


class AppDist:
    def __init__(self, cfg, db, data_dir: Path, fetch: Fetch | None = None):
        self.cfg, self.db, self.dir = cfg, db, Path(data_dir)
        self._fetch = fetch or self._http
        self._lock = asyncio.Lock()

    @property
    def ipa_path(self) -> Path:
        return self.dir / "SecondBrain.ipa"

    def token(self) -> str:
        t = self.db.kv_get(TOKEN_KEY)
        if not t:
            t = secrets.token_hex(16)
            self.db.kv_set(TOKEN_KEY, t)
        return t

    def build(self) -> dict | None:
        b = self.db.kv_get(BUILD_KEY)
        return b if b and self.ipa_path.exists() else None

    @staticmethod
    async def _http(url: str, json: bool = False):
        headers = {"User-Agent": "second-brain",
                   "Accept": "application/vnd.github+json" if json else "application/octet-stream"}
        async with httpx.AsyncClient(follow_redirects=True, timeout=180, headers=headers) as c:
            r = await c.get(url)
            r.raise_for_status()
            return r.json() if json else r.content

    async def check(self, force: bool = False) -> dict:
        """Download the newest signed build if it's one we don't have yet (at most every 30 min unless forced)."""
        pw = self.cfg.app_updates.passphrase
        if not pw:
            return self.status()
        last = self.db.kv_get(CHECKED_KEY)
        now = datetime.now(timezone.utc)
        if not force and last and now - datetime.fromisoformat(last) < CHECK_EVERY:
            return self.status()
        async with self._lock:
            try:
                repo = self.cfg.app_updates.repo.strip().strip("/")
                rel = await self._fetch(f"https://api.github.com/repos/{repo}/releases/latest", json=True)
                asset = next((a for a in rel.get("assets") or [] if str(a.get("name", "")).endswith(SUFFIX)), None)
                self.db.kv_set(LATEST_KEY, {"tag": rel.get("tag_name"), "signed": asset is not None})
                have = self.build()
                if asset and not (have and have.get("asset_id") == asset.get("id")):
                    ipa = decrypt(await self._fetch(asset["browser_download_url"]), pw)
                    meta = read_ipa(ipa)
                    self.dir.mkdir(parents=True, exist_ok=True)
                    tmp = self.ipa_path.with_suffix(".part")
                    tmp.write_bytes(ipa)
                    tmp.replace(self.ipa_path)
                    self.db.kv_set(BUILD_KEY, {**meta, "asset_id": asset.get("id"), "tag": rel.get("tag_name"),
                                               "published_at": rel.get("published_at"), "size": len(ipa),
                                               "sha256": hashlib.sha256(ipa).hexdigest()})
                self.db.kv_set(ERROR_KEY, None)
            except WrongPassphrase as e:
                self.db.kv_set(ERROR_KEY, str(e).capitalize() + ".")
            except Exception as e:  # noqa: BLE001 — shown in Settings → App Updates
                self.db.kv_set(ERROR_KEY, f"Couldn't get the newest build: {str(e) or type(e).__name__}"[:300])
            self.db.kv_set(CHECKED_KEY, now.isoformat())
        return self.status()

    async def tick(self, alerter) -> None:
        """Background check; a new signed build sends a push (tapping it opens the install prompt)."""
        before = self.build()
        await self.check()
        after = self.build()
        if before and after and after.get("asset_id") != before.get("asset_id"):
            name = self.cfg.dashboard.app_name
            await alerter.send("app_update", f"{name} {after.get('version')} is ready — tap to install.",
                               discord=False, url="/install")

    def base_url(self) -> str:
        return (self.cfg.dashboard.public_url or "").rstrip("/")

    def manifest_url(self) -> str:
        return f"{self.base_url()}/dist/{self.token()}/manifest.plist"

    def status(self) -> dict:
        b, err = self.build(), self.db.kv_get(ERROR_KEY)
        latest = self.db.kv_get(LATEST_KEY) or {}
        https = self.base_url().startswith("https://")
        if not self.cfg.app_updates.passphrase:
            problem = "not_set_up"
        elif not https:
            problem = "not_https"
        elif not b:
            problem = "error" if err else "no_signed_build"
        else:
            problem = None
        ok = b is not None and https and bool(self.cfg.app_updates.passphrase)
        return {
            "available": ok,
            "version": b and b.get("version"), "build": b and b.get("build"), "bundle_id": b and b.get("bundle_id"),
            "tag": b and b.get("tag"), "published_at": b and b.get("published_at"),
            "latest_tag": latest.get("tag"), "latest_signed": latest.get("signed"),
            "install_url": f"itms-services://?action=download-manifest&url={quote(self.manifest_url(), safe='')}"
                           if ok else None,
            "page_url": f"{self.base_url()}/install",
            "problem": problem, "error": err, "checked_at": self.db.kv_get(CHECKED_KEY),
        }

    def manifest(self) -> bytes | None:
        b = self.build()
        if not b:
            return None
        return plistlib.dumps({"items": [{
            "assets": [{"kind": "software-package", "url": f"{self.base_url()}/dist/{self.token()}/SecondBrain.ipa"}],
            "metadata": {"bundle-identifier": b["bundle_id"], "bundle-version": b["version"], "kind": "software",
                         "title": b.get("name") or "Second Brain"},
        }]})
