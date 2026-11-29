"""Mail: read everyone by default, never-read / always-read lists, junk skipped, and strictly read-only."""
import asyncio
import threading
from types import SimpleNamespace

import pytest

from conftest import make_cfg
from app.gate import mail_matches
from app.mail import MailListener, ReadOnlyIMAP, junk_reason

J = {"X-Requested-With": "fetch"}


def raw(sender, subject="Early dismissal Wednesday", body="School lets out at 12:30 on Wednesday.", extra=""):
    return (f"From: Someone <{sender}>\r\nTo: me@me.com\r\nSubject: {subject}\r\n"
            f"Message-ID: <{abs(hash((sender, subject)))}@x>\r\nDate: Wed, 19 Nov 2025 08:00:00 -0600\r\n{extra}"
            f"Content-Type: text/plain; charset=utf-8\r\n\r\n{body}\r\n").encode()


@pytest.mark.parametrize("sender,headers,subject,why", [
    ("office@school.org", "", "Early dismissal Wednesday", None),
    ("no-reply@dentist.com", "", "Confirm your appointment Tue 3pm", None),           # transactional: read
    ("news@shop.com", "List-Unsubscribe: <mailto:u@shop.com>\r\n", "New arrivals", "newsletter or marketing"),
    ("team@x.com", "List-Id: <x.list>\r\n", "Weekly digest", "newsletter or marketing"),
    ("a@b.com", "Precedence: bulk\r\n", "hi", "bulk mail"),
    ("a@b.com", "Auto-Submitted: auto-replied\r\n", "Out of office", "auto-reply"),
    ("deals@store.com", "", "Hello", "marketing sender"),
    ("jane@store.com", "", "30% off everything this weekend", "sale or promotion"),
    ("jane@store.com", "", "Black Friday starts now", "sale or promotion"),
    ("bob@gmail.com", "X-Spam-Flag: YES\r\n", "hi", "spam"),
])
def test_junk_reason(sender, headers, subject, why):
    assert junk_reason(sender, headers.encode(), subject) == why


def test_never_and_always_patterns():
    assert mail_matches(["*@linkedin.com"], "news@linkedin.com")
    assert mail_matches(["linkedin.com"], "x@e.linkedin.com")            # bare domain covers subdomains
    assert not mail_matches(["linkedin.com"], "x@notlinkedin.com")
    assert mail_matches(["Bob@Example.com"], "bob@example.com")
    assert mail_matches(["news*@*"], "newsletter@shop.com")
    assert not mail_matches([""], "a@b.com")


class FakeIMAP:
    """uid → raw message; answers like imapclient (headers under BODY[HEADER.FIELDS (…)])."""

    def __init__(self, messages, gmail_junk=()):
        self.messages, self.gmail_junk, self.calls = messages, set(gmail_junk), []

    def search(self, crit):
        lo = int(crit[1].split(":")[0])
        return [u for u in self.messages if u >= lo] or [max(self.messages)]

    def gmail_search(self, q):
        self.calls.append(("gmail_search", q))
        return sorted(self.gmail_junk)

    def fetch(self, uids, what):
        import email
        self.calls.append(("fetch", tuple(what)))
        out = {}
        for u in uids:
            msg = email.message_from_bytes(self.messages[u])
            mailbox, host = email.utils.parseaddr(msg["From"])[1].split("@")
            env = SimpleNamespace(from_=[SimpleNamespace(mailbox=mailbox.encode(), host=host.encode())],
                                  subject=msg["Subject"].encode())
            head, _, _ = self.messages[u].partition(b"\r\n\r\n")
            out[u] = {b"ENVELOPE": env, b"BODY[HEADER.FIELDS (LIST-UNSUBSCRIBE LIST-ID)]": head + b"\r\n\r\n",
                      b"BODY[]": self.messages[u]}
        return out


def run_fetch(tmp_path, imap, host="imap.mail.me.com", **mail):
    cfg = make_cfg(tmp_path)
    for k, v in mail.items():
        setattr(cfg.watch.mail, k, v)
    got = []

    class P:
        async def ingest(self, ev):
            got.append(ev)
            return {"status": "accepted"}

    from app.models import DB
    db = DB(str(tmp_path / "m.db"))
    loop = asyncio.new_event_loop()
    th = threading.Thread(target=loop.run_forever, daemon=True)
    th.start()
    try:
        ml = MailListener(cfg, db, P(), SimpleNamespace(mail_status={}), loop)
        acct = SimpleNamespace(host=host, name="iCloud", id="me")
        ml._fetch_new(ReadOnlyIMAP(imap), "me:INBOX", "mail:me:INBOX", {"uidvalidity": 1, "last_uid": 0}, acct=acct)
    finally:
        loop.call_soon_threadsafe(loop.stop)
    return got, db.kv_get("mail_skipped", [])


def test_reads_everyone_but_skips_junk_and_never_read(tmp_path):
    imap = FakeIMAP({
        1: raw("friend@gmail.com", "Can you pick up the cake Saturday?"),
        2: raw("news@shop.com", "New arrivals", extra="List-Unsubscribe: <mailto:u@shop.com>\r\n"),
        3: raw("ceo@linkedin.com", "You appeared in 4 searches"),
        4: raw("office@school.org", "Field trip form due Friday", extra="List-Id: <parents.school.org>\r\n"),
    })
    got, skipped = run_fetch(tmp_path, imap, block_senders=["linkedin.com"], allow_senders=["*@school.org"])
    assert [e.sender_handle for e in got] == ["friend@gmail.com", "office@school.org"]   # school list: always read
    assert got[0].sender_label == "Someone"
    assert {(s["sender"], s["reason"]) for s in skipped} == {("news@shop.com", "newsletter or marketing"),
                                                             ("ceo@linkedin.com", "never read")}
    assert all("body" not in s and s["subject"] for s in skipped)
    # never fetched a body without PEEK
    fetched = [x for name, what in imap.calls if name == "fetch" for x in what]
    assert fetched and all(x == "ENVELOPE" or x.startswith("BODY.PEEK[") for x in fetched)


def test_skip_marketing_off_and_read_all_off(tmp_path):
    imap = FakeIMAP({1: raw("news@shop.com", "New arrivals", extra="List-Unsubscribe: <x>\r\n"),
                     2: raw("stranger@x.com", "hello")})
    got, _ = run_fetch(tmp_path, imap, skip_marketing=False)
    assert [e.sender_handle for e in got] == ["news@shop.com", "stranger@x.com"]
    got, _ = run_fetch(tmp_path / "b", FakeIMAP(imap.messages), read_all=False, allow_senders=["stranger@x.com"])
    assert [e.sender_handle for e in got] == ["stranger@x.com"]


def test_gmail_promotions_and_social_tabs_are_skipped(tmp_path):
    imap = FakeIMAP({1: raw("store@brand.com", "Your weekend look"), 2: raw("mom@gmail.com", "Dinner Sunday?")},
                    gmail_junk=[1])
    got, skipped = run_fetch(tmp_path, imap, host="imap.gmail.com")
    assert [e.sender_handle for e in got] == ["mom@gmail.com"]
    assert skipped[0]["reason"] == "Gmail Promotions/Social"
    assert ("gmail_search", "category:promotions OR category:social") in imap.calls


def test_read_only_guard():
    class Raw:
        def __getattr__(self, name):
            return lambda *a, **k: (name, a, k)

    c = ReadOnlyIMAP(Raw())
    assert c.select_folder("INBOX")[2] == {"readonly": True}
    assert c.fetch([1], ["BODY.PEEK[]"])[0] == "fetch"
    for bad in (lambda: c.select_folder("INBOX", readonly=False), lambda: c.fetch([1], ["BODY[]"]),
                lambda: c.fetch([1], "RFC822"), lambda: c.add_flags([1], [b"\\Seen"]),
                lambda: c.delete_messages([1]), lambda: c.move([1], "Trash"), lambda: c.expunge(),
                lambda: c.append("INBOX", b"x"), lambda: c.copy([1], "x")):
        with pytest.raises(PermissionError):
            bad()


def test_always_and_never_from_recently_skipped(client):
    db = client.app_state.db
    db.kv_set("mail_skipped", [{"sender": "news@pta.org", "subject": "PTA news", "reason": "newsletter or marketing"},
                               {"sender": "x@spam.com", "subject": "hi", "reason": "sale or promotion"}])
    out = client.get("/api/v1/mail", headers=J).json()
    assert out["read_all"] and out["skip_marketing"] and len(out["skipped"]) == 2
    out = client.post("/api/v1/mail/sender", headers=J, json={"sender": "news@pta.org", "list": "always"}).json()
    assert "news@pta.org" in out["allow_senders"] and [s["sender"] for s in out["skipped"]] == ["x@spam.com"]
    out = client.post("/api/v1/mail/sender", headers=J, json={"sender": "news@pta.org", "list": "never"}).json()
    assert "news@pta.org" in out["block_senders"] and "news@pta.org" not in out["allow_senders"]
