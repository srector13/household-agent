"""IMAP IDLE listener (phase 5): new mail from allowlisted senders → the same pipeline.

One thread per folder (IDLE watches a single selected mailbox). Messages are fetched with
BODY.PEEK so nothing is marked read. On first run (or UIDVALIDITY change) we start from the
newest UID — no backfill.
"""
from __future__ import annotations

import asyncio
import email
import email.policy
import hashlib
import html
import logging
import re
import threading
import time
from datetime import datetime, timezone
from email.message import EmailMessage
from email.utils import parseaddr, parsedate_to_datetime
from html.parser import HTMLParser
from typing import Any

from .config import Config
from .gate import allowlist_label, mail_matches
from .models import DB
from .schemas import Event

log = logging.getLogger("brain.mail")
IDLE_RENEW_S = 20 * 60
MAX_TEXT = 4000


# ---- parsing (pure functions, unit-tested) ---------------------------------------
class _HTMLText(HTMLParser):
    BLOCK = {"p", "div", "br", "li", "tr", "h1", "h2", "h3", "h4", "table", "blockquote"}

    def __init__(self) -> None:
        super().__init__()
        self.out: list[str] = []
        self.skip = 0
        self.quote_depth = 0

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in ("style", "script", "head"):
            self.skip += 1
        if tag == "blockquote" or "gmail_quote" in (a.get("class") or "") or a.get("id") == "divRplyFwdMsg":
            self.quote_depth += 1
        if tag in self.BLOCK:
            self.out.append("\n")

    def handle_endtag(self, tag):
        if tag in ("style", "script", "head"):
            self.skip = max(0, self.skip - 1)
        if tag == "blockquote":
            self.quote_depth = max(0, self.quote_depth - 1)
        if tag in self.BLOCK:
            self.out.append("\n")

    def handle_data(self, data):
        if not self.skip and not self.quote_depth:
            self.out.append(data)


def html_to_text(s: str) -> str:
    p = _HTMLText()
    p.feed(s)
    text = html.unescape("".join(p.out))
    text = re.sub(r"[ \t\xa0]+", " ", text)
    return re.sub(r"\n\s*\n+", "\n\n", text).strip()


QUOTE_HEADERS = [
    re.compile(r"^On .{5,200}(wrote|écrit|schrieb):?\s*$", re.I),
    re.compile(r"^-{2,}\s*Original Message\s*-{2,}", re.I),
    re.compile(r"^-{2,}\s*Forwarded message\s*-{2,}", re.I),
    re.compile(r"^From:\s.+", re.I),  # Outlook-style reply header block
    re.compile(r"^_{10,}\s*$"),
]
SIGNATURE = [
    re.compile(r"^--\s*$"),
    re.compile(r"^Sent from my (iPhone|iPad|Android|mobile)", re.I),
    re.compile(r"^Get Outlook for ", re.I),
]


def strip_quoted(text: str) -> str:
    lines = text.replace("\r\n", "\n").split("\n")
    out: list[str] = []
    for i, line in enumerate(lines):
        s = line.strip()
        if s.startswith(">"):
            continue
        if any(p.match(s) for p in SIGNATURE):
            break
        # A "From:" line only starts a quote block if followed by Sent:/Date: soon after.
        if QUOTE_HEADERS[3].match(s):
            nxt = " ".join(l.strip() for l in lines[i + 1:i + 4])
            if re.search(r"\b(Sent|Date):", nxt, re.I):
                break
            out.append(line)
            continue
        if any(p.match(s) for j, p in enumerate(QUOTE_HEADERS) if j != 3):
            break
        out.append(line)
    text = "\n".join(out)
    text = re.sub(r"\n{3,}", "\n\n", text).strip()
    return text[:MAX_TEXT]


def _body_text(msg: EmailMessage) -> str:
    part = msg.get_body(preferencelist=("plain",))
    if part is not None:
        try:
            return part.get_content()
        except (LookupError, UnicodeDecodeError):
            pass
    part = msg.get_body(preferencelist=("html",))
    if part is not None:
        try:
            return html_to_text(part.get_content())
        except (LookupError, UnicodeDecodeError):
            pass
    return ""


def parse_message(raw: bytes, *, fallback_id: str) -> dict[str, Any]:
    msg = email.message_from_bytes(raw, policy=email.policy.default)
    assert isinstance(msg, EmailMessage)
    name, sender = parseaddr(str(msg.get("From", "")))
    sender = sender.lower()
    mid = str(msg.get("Message-ID", "")).strip().strip("<>")
    mid = re.sub(r"[^\w.@+\-=]", "", mid)[:200]
    try:
        received = parsedate_to_datetime(str(msg["Date"])) if msg.get("Date") else None
    except (TypeError, ValueError):
        received = None
    if received is None or received.tzinfo is None:
        received = datetime.now(timezone.utc)
    return {
        "event_id": f"mail:{mid or hashlib.sha1(fallback_id.encode()).hexdigest()[:20]}",
        "sender": sender,
        "sender_name": name.strip().strip('"') or None,
        "subject": str(msg.get("Subject", "")).strip() or None,
        "received_at": received,
        "text": strip_quoted(_body_text(msg)),
    }


# ---- junk: sales, newsletters, social, auto-replies ------------------------------------
JUNK_HEADERS = "LIST-UNSUBSCRIBE LIST-ID PRECEDENCE AUTO-SUBMITTED X-AUTORESPONSE-SUPPRESS X-SPAM-FLAG X-SPAM-STATUS"
MARKETING_LOCALS = re.compile(r"^(marketing|promo(tions?)?|newsletters?|news|deals|offers|sales|specials|rewards|"
                              r"shop|store|hello|updates?|digest|campaigns?|mailer|email|e-?news)([._+-].*)?$")
SALE_SUBJECT = re.compile(r"(\d+\s?% off|\bsale\b|\bdeals?\b|limited time|free shipping|black friday|cyber monday|"
                          r"\bcoupon|promo code|save \$|\bclearance\b|last chance|ends tonight|exclusive offer|"
                          r"\bwebinar\b|unsubscribe)", re.I)


def junk_reason(sender: str, headers: bytes | str | None, subject: str | None) -> str | None:
    """Why an email isn't worth reading (None = read it). Looks only at headers, never the body."""
    h = email.message_from_bytes(headers if isinstance(headers, bytes) else (headers or "").encode(),
                                 policy=email.policy.default)
    auto = str(h.get("Auto-Submitted", "")).strip().lower()
    if auto and auto != "no":
        return "auto-reply"
    if str(h.get("X-Spam-Flag", "")).strip().upper() == "YES" or str(h.get("X-Spam-Status", "")).lower().startswith("yes"):
        return "spam"
    if str(h.get("Precedence", "")).strip().lower() in ("bulk", "junk", "list"):
        return "bulk mail"
    if h.get("List-Unsubscribe") or h.get("List-Id"):
        return "newsletter or marketing"
    local = (sender or "").split("@", 1)[0].lower()
    if MARKETING_LOCALS.match(local):
        return "marketing sender"
    if subject and SALE_SUBJECT.search(subject):
        return "sale or promotion"
    return None


class ReadOnlyIMAP:
    """Wraps the IMAP connection so nothing can change the mailbox: folders are only ever opened with
    EXAMINE (read-only), messages are read with BODY.PEEK (never marked read), and any command that
    could store flags, move, copy, delete or send fails here before it reaches the server."""
    ALLOWED = {"login", "logout", "search", "fetch", "idle", "idle_check", "idle_done", "list_folders",
               "gmail_search", "noop", "capabilities", "has_capability"}

    def __init__(self, client):
        self._c = client

    def select_folder(self, folder, readonly=True):
        if not readonly:
            raise PermissionError("mailboxes are only opened read-only")
        return self._c.select_folder(folder, readonly=True)

    def fetch(self, messages, data, *a, **kw):
        for d in ([data] if isinstance(data, (str, bytes)) else data):
            t = d.decode() if isinstance(d, bytes) else d
            if t.upper().startswith("BODY[") or t.upper().startswith("RFC822") and t.upper() != "RFC822.SIZE":
                raise PermissionError(f"{t} would mark mail as read; use BODY.PEEK")
        return self._c.fetch(messages, data, *a, **kw)

    def __getattr__(self, name):
        if name not in self.ALLOWED:
            raise PermissionError(f"IMAP {name} is not allowed: the brain only reads mail")
        return getattr(self._c, name)


# ---- listener -------------------------------------------------------------------------
class MailListener:
    """Watches every enabled account (iCloud, Gmail, …): one IDLE thread per account and folder."""

    def __init__(self, cfg: Config, db: DB, pipeline, health, loop: asyncio.AbstractEventLoop):
        self.cfg = cfg
        self.mc = cfg.watch.mail
        self.db = db
        self.pipeline = pipeline
        self.health = health
        self.loop = loop
        self._stop = threading.Event()
        self._threads: list[threading.Thread] = []
        self._clients: dict[str, Any] = {}
        health.mail_status = {"enabled": True, "state": "starting", "folders": {}, "accounts": {}}

    def start(self) -> None:
        for acct in self.mc.active():
            for folder in acct.folders:
                t = threading.Thread(target=self._run, args=(acct, folder), name=f"imap-{acct.id}-{folder}", daemon=True)
                t.start()
                self._threads.append(t)
        if not self._threads:
            self.health.mail_status.update(state="error", error="no mail accounts with a password")

    def stop(self) -> None:
        self._stop.set()
        for c in list(self._clients.values()):
            try:
                c.idle_done()
            except Exception:  # noqa: BLE001
                pass

    def _status(self, acct, folder: str, state: str, error: str | None = None) -> None:
        st = self.health.mail_status
        st["folders"][f"{acct.name}/{folder}"] = {"state": state, "error": error, "at": time.time(), "account": acct.id}
        mine = [f for f in st["folders"].values() if f.get("account") == acct.id]
        a_states = {f["state"] for f in mine}
        st["accounts"][acct.id] = {
            "state": "error" if "error" in a_states else ("idle" if a_states == {"idle"} else state),
            "error": next((f["error"] for f in mine if f["error"]), None), "at": time.time()}
        states = {f["state"] for f in st["folders"].values()}
        st["state"] = "error" if "error" in states else ("idle" if states == {"idle"} else state)
        st["error"] = error

    @staticmethod
    def state_key(acct, folder: str) -> str:
        # the first account keeps the key it had before there were several
        return f"mail:{folder}" if acct.id == "main" else f"mail:{acct.id}:{folder}"

    def _run(self, acct, folder: str) -> None:
        backoff = 5
        while not self._stop.is_set():
            try:
                self._session(acct, folder)
                backoff = 5
            except Exception as e:  # noqa: BLE001 — reconnect on any drop
                log.warning("IMAP %s/%s: %r — reconnecting in %ss", acct.name, folder, e, backoff)
                self._status(acct, folder, "error", friendly_error(e))
                self._stop.wait(backoff)
                backoff = min(backoff * 2, 300)

    def _session(self, acct, folder: str) -> None:
        from imapclient import IMAPClient

        self._status(acct, folder, "connecting")
        with IMAPClient(acct.host, port=acct.port, ssl=True, timeout=60) as raw:
            c = ReadOnlyIMAP(raw)
            self._clients[f"{acct.id}/{folder}"] = c
            c.login(acct.username, acct.password or "")
            info = c.select_folder(folder, readonly=True)
            uidvalidity = int(info[b"UIDVALIDITY"])
            key = self.state_key(acct, folder)
            state = self.db.kv_get(key)
            if not state or state.get("uidvalidity") != uidvalidity:
                uids = c.search(["ALL"])
                state = {"uidvalidity": uidvalidity, "last_uid": max(uids) if uids else 0}
                self.db.kv_set(key, state)
                log.info("IMAP %s/%s: starting after UID %s (no backfill)", acct.name, folder, state["last_uid"])
            self._fetch_new(c, f"{acct.id}:{folder}", key, state, acct=acct)
            while not self._stop.is_set():
                self._status(acct, folder, "idle")
                c.idle()
                started = time.time()
                try:
                    responses: list = []
                    while not self._stop.is_set() and time.time() - started < IDLE_RENEW_S:
                        responses = c.idle_check(timeout=30)
                        if any(r[1] == b"EXISTS" for r in responses if isinstance(r, tuple) and len(r) > 1):
                            break
                finally:
                    c.idle_done()
                self._fetch_new(c, f"{acct.id}:{folder}", key, state, acct=acct)

    def _fetch_new(self, c, folder: str, key: str, state: dict[str, Any], acct=None) -> None:
        uids = [u for u in c.search(["UID", f"{state['last_uid'] + 1}:*"]) if u > state["last_uid"]]
        if not uids:
            return
        mc = self.cfg.watch.mail
        envs = c.fetch(uids, ["ENVELOPE", f"BODY.PEEK[HEADER.FIELDS ({JUNK_HEADERS})]"])
        gmail_junk: set[int] = set()
        if mc.skip_marketing and acct is not None and acct.host == "imap.gmail.com":
            try:  # Gmail's own Promotions and Social tabs
                gmail_junk = set(c.gmail_search("category:promotions OR category:social")) & set(uids)
            except Exception as e:  # noqa: BLE001
                log.debug("gmail category search failed: %r", e)
        for uid in sorted(uids):
            data = envs.get(uid, {})
            env = data.get(b"ENVELOPE")
            headers = next((v for k, v in data.items() if isinstance(k, bytes) and k.startswith(b"BODY[HEADER")), b"")
            sender, subject = "", None
            if env and env.from_:
                a = env.from_[0]
                sender = f"{(a.mailbox or b'').decode(errors='replace')}@{(a.host or b'').decode(errors='replace')}".lower()
            if env is not None and getattr(env, "subject", None):
                subject = _decode_subject(env.subject)
            probe = Event(event_id="probe", source="mail", sender_handle=sender,
                          received_at=datetime.now(timezone.utc), text="")
            why = None
            if not allowlist_label(self.cfg, probe)[0]:
                why = "never read" if mail_matches(mc.block_senders, sender) else None
                if why:
                    self._skipped(sender, subject, why, acct)
            elif mc.skip_marketing and not mail_matches(mc.allow_senders, sender):
                why = "Gmail Promotions/Social" if uid in gmail_junk else junk_reason(sender, headers, subject)
                if why:
                    self._skipped(sender, subject, why, acct)
            if allowlist_label(self.cfg, probe)[0] and not why:
                raw = c.fetch([uid], ["BODY.PEEK[]"])[uid][b"BODY[]"]
                self._submit(raw, fallback_id=f"{folder}:{state['uidvalidity']}:{uid}")
            state["last_uid"] = uid
            self.db.kv_set(key, state)

    def _skipped(self, sender: str, subject: str | None, why: str, acct) -> None:
        """Remember the last few skipped emails (sender, subject, why — never the body) so Settings can show
        them with an "Always read" button."""
        rows = (self.db.kv_get("mail_skipped", []) or [])[-49:]
        rows.append({"at": datetime.now(timezone.utc).isoformat(), "sender": sender, "subject": (subject or "")[:160],
                     "reason": why, "account": getattr(acct, "name", None)})
        self.db.kv_set("mail_skipped", rows)
        log.info("mail from %s skipped: %s", sender, why)

    def _submit(self, raw: bytes, *, fallback_id: str) -> None:
        m = parse_message(raw, fallback_id=fallback_id)
        if not m["text"] and not m["subject"]:
            return
        ev = Event(event_id=m["event_id"], source="mail", sender_handle=m["sender"], sender_label=m.get("sender_name"),
                   received_at=m["received_at"], text=m["text"] or m["subject"] or "", subject=m["subject"])
        fut = asyncio.run_coroutine_threadsafe(self.pipeline.ingest(ev), self.loop)
        res = fut.result(timeout=60)
        self.health.mail_status["last_message_at"] = datetime.now(timezone.utc).isoformat()
        log.info("mail %s → %s", m["event_id"], res.get("status"))


def _decode_subject(raw: bytes | str) -> str:
    """ENVELOPE subjects can be RFC 2047 encoded (=?UTF-8?B?…?=)."""
    from email.header import decode_header, make_header
    t = raw.decode(errors="replace") if isinstance(raw, bytes) else str(raw)
    try:
        return str(make_header(decode_header(t)))
    except Exception:  # noqa: BLE001
        return t


# ---- account check (Settings → Mail → Add) -------------------------------------------
def friendly_error(e: Exception) -> str:
    t = str(e) or repr(e)
    low = t.lower()
    if "authenticat" in low or "invalid credentials" in low or "login" in low and "fail" in low:
        return ("The server refused the password. Use an app-specific password "
                "(iCloud: account.apple.com → Sign-In and Security; Gmail: myaccount.google.com/apppasswords).")
    if "timed out" in low or "timeout" in low:
        return "The mail server didn't answer in time."
    if "name or service not known" in low or "nodename nor servname" in low or "getaddrinfo" in low:
        return "Couldn't find that mail server. Check the server name."
    return t[:300]


def check_account(acct) -> dict[str, Any]:
    """Logs in once and lists folders. Blocking; run it in a thread."""
    from imapclient import IMAPClient
    try:
        with IMAPClient(acct.host, port=acct.port, ssl=True, timeout=20) as raw:
            c = ReadOnlyIMAP(raw)
            c.login(acct.username, acct.password or "")
            folders = [f[2] for f in c.list_folders()]
            missing = [f for f in acct.folders if f not in folders and f.upper() != "INBOX"]
            return {"ok": True, "folders": folders[:200], "missing": missing}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "error": friendly_error(e)}

