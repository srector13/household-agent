"""Apple Push Notification service: notifications straight to the native Second Brain app.

Needs an APNs auth key (.p8) from a paid Apple Developer account: its contents, the Key ID and your
Team ID (Settings → Notifications). The app registers its device token with the bundle ID it was
signed with and whether its provisioning profile is development (sandbox) or production.
"""
from __future__ import annotations

import base64
import json
import logging
import time
from typing import Any

from .config import Config
from .models import DB, utcnow

log = logging.getLogger("brain.apns")

SCHEMA = """
CREATE TABLE IF NOT EXISTS apns_devices (
    token TEXT PRIMARY KEY,
    bundle_id TEXT NOT NULL,
    env TEXT NOT NULL DEFAULT 'production',   -- sandbox | production
    name TEXT,
    created_at TEXT NOT NULL,
    last_ok TEXT,
    last_error TEXT,
    failures INTEGER NOT NULL DEFAULT 0
);
"""
HOSTS = {"sandbox": "https://api.sandbox.push.apple.com", "production": "https://api.push.apple.com"}
GONE = {"BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"}


def _b64url(b: bytes) -> str:
    return base64.urlsafe_b64encode(b).rstrip(b"=").decode()


def normalize_key(text: str) -> str:
    """The .p8 contents however they were pasted (one line from a password field, with or without the
    BEGIN/END lines) → a proper PEM."""
    import re
    body = re.sub(r"-----(BEGIN|END) PRIVATE KEY-----", "", text or "")
    body = re.sub(r"\s+", "", body)
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return "-----BEGIN PRIVATE KEY-----\n" + "\n".join(lines) + "\n-----END PRIVATE KEY-----\n"


def make_jwt(key_pem: str, key_id: str, team_id: str, now: int | None = None) -> str:
    """ES256 provider token (header.claims.signature) without a JWT library."""
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec
    from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

    header = _b64url(json.dumps({"alg": "ES256", "kid": key_id}, separators=(",", ":")).encode())
    claims = _b64url(json.dumps({"iss": team_id, "iat": int(now or time.time())}, separators=(",", ":")).encode())
    key = serialization.load_pem_private_key(normalize_key(key_pem).encode(), password=None)
    der = key.sign(f"{header}.{claims}".encode(), ec.ECDSA(hashes.SHA256()))
    r, s = decode_dss_signature(der)
    return f"{header}.{claims}.{_b64url(r.to_bytes(32, 'big') + s.to_bytes(32, 'big'))}"


class APNs:
    def __init__(self, cfg: Config, db: DB, sender=None):
        self.cfg = cfg
        self.db = db
        self._sender = sender          # tests: (host, token, headers, body) -> (status, reason)
        self._jwt: tuple[float, str] | None = None
        self._client = None
        with db.lock:
            db.conn.executescript(SCHEMA)

    @property
    def configured(self) -> bool:
        p = self.cfg.push
        return bool(p.apns_key and p.apns_key_id and p.apns_team_id)

    # ---- devices ----------------------------------------------------------------------------
    def register(self, token: str, bundle_id: str, env: str, name: str | None) -> None:
        token = token.strip().lower()
        if not token or any(c not in "0123456789abcdef" for c in token) or not bundle_id:
            raise ValueError("invalid device token")
        env = env if env in HOSTS else "production"
        self.db.execute(
            """INSERT INTO apns_devices (token, bundle_id, env, name, created_at) VALUES (?,?,?,?,?)
               ON CONFLICT(token) DO UPDATE SET bundle_id=excluded.bundle_id, env=excluded.env, name=excluded.name,
               failures=0, last_error=NULL""",
            (token, bundle_id, env, (name or "")[:80], utcnow()))

    def unregister(self, token: str) -> None:
        self.db.execute("DELETE FROM apns_devices WHERE token=?", (token.strip().lower(),))

    def devices(self) -> list[dict[str, Any]]:
        return self.db.all("SELECT token, bundle_id, env, name, created_at, last_ok, last_error, failures "
                           "FROM apns_devices ORDER BY created_at")

    # ---- sending ----------------------------------------------------------------------------
    def _token(self) -> str:
        if self._jwt and time.time() - self._jwt[0] < 45 * 60:   # Apple: refresh 20–60 min
            return self._jwt[1]
        p = self.cfg.push
        tok = make_jwt(p.apns_key or "", p.apns_key_id, p.apns_team_id)
        self._jwt = (time.time(), tok)
        return tok

    def payload(self, title: str, body: str, *, url: str, kind: str, badge: int | None) -> dict[str, Any]:
        aps: dict[str, Any] = {"alert": {"title": title, "body": body[:400]}, "sound": "default", "thread-id": kind,
                               "interruption-level": "time-sensitive" if kind in ("system", "focus") else "active"}
        if badge is not None:
            aps["badge"] = badge
        return {"aps": aps, "url": url, "kind": kind}

    async def send(self, title: str, body: str, *, url: str, kind: str, tag: str | None, badge: int | None) -> int:
        if not self.configured:
            return 0
        devices = self.db.all("SELECT * FROM apns_devices")
        if not devices:
            return 0
        try:
            jwt = self._token()
        except Exception as e:  # noqa: BLE001 — a bad key shouldn't break the brain
            log.warning("APNs key unusable: %r", e)
            for d in devices:
                self.db.execute("UPDATE apns_devices SET last_error=? WHERE token=?",
                                (f"APNs key: {str(e)[:150]}", d["token"]))
            return 0
        body_json = json.dumps(self.payload(title, body, url=url, kind=kind, badge=badge)).encode()
        ok = 0
        for d in devices:
            headers = {"authorization": f"bearer {jwt}", "apns-topic": d["bundle_id"], "apns-push-type": "alert",
                       "apns-priority": "10", "apns-expiration": str(int(time.time()) + 6 * 3600)}
            if tag:
                headers["apns-collapse-id"] = tag[:64]
            env = d["env"]
            status, reason = await self._post(env, d["token"], headers, body_json)
            if status == 400 and reason == "BadDeviceToken":
                # The profile's environment guessed wrong (development vs production): try the other one.
                other = "production" if env == "sandbox" else "sandbox"
                status, reason = await self._post(other, d["token"], headers, body_json)
                if status == 200:
                    env = other
                    self.db.execute("UPDATE apns_devices SET env=? WHERE token=?", (env, d["token"]))
            if status == 200:
                ok += 1
                self.db.execute("UPDATE apns_devices SET last_ok=?, failures=0, last_error=NULL WHERE token=?",
                                (utcnow(), d["token"]))
            elif status == 410 or reason in GONE:
                log.info("APNs: dropping device %s… (%s)", d["token"][:8], reason)
                self.db.execute("DELETE FROM apns_devices WHERE token=?", (d["token"],))
            else:
                log.warning("APNs %s → %s %s", d["token"][:8], status, reason)
                self.db.execute("UPDATE apns_devices SET failures=failures+1, last_error=? WHERE token=?",
                                (f"{status} {reason}"[:200], d["token"]))
        return ok

    async def _post(self, env: str, token: str, headers: dict, body: bytes) -> tuple[int, str]:
        if self._sender:
            return self._sender(HOSTS[env], token, headers, body)
        import httpx
        if self._client is None:
            self._client = httpx.AsyncClient(http2=True, timeout=15)
        try:
            r = await self._client.post(f"{HOSTS[env]}/3/device/{token}", headers=headers, content=body)
        except Exception as e:  # noqa: BLE001
            return 0, f"network: {e!r}"[:200]
        reason = ""
        if r.status_code != 200:
            try:
                reason = r.json().get("reason", "")
            except ValueError:
                reason = r.text[:100]
        return r.status_code, reason
