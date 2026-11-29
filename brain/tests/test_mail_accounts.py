"""Several mailboxes (iCloud + the family Gmail + …), added from the app with an app-specific password."""
import threading

import pytest

from conftest import make_cfg
from app import mail
from app.mail import MailListener

J = {"X-Requested-With": "fetch"}


@pytest.fixture
def ok_login(monkeypatch):
    seen = []

    def check(acct):
        seen.append(acct)
        if acct.password == "wrong":
            return {"ok": False, "error": mail.friendly_error(Exception("[AUTHENTICATIONFAILED] Invalid credentials"))}
        return {"ok": True, "folders": ["INBOX"], "missing": []}

    monkeypatch.setattr(mail, "check_account", check)
    return seen


def test_old_single_account_config_becomes_the_first_account(tmp_path):
    cfg = make_cfg(tmp_path, watch={"imessage": {"allow": []}, "mail": {
        "enabled": True, "host": "imap.gmail.com", "username": "family@gmail.com", "password": "abcd efgh",
        "folders": ["INBOX", "School"]}})
    (a,) = cfg.watch.mail.accounts
    assert (a.id, a.provider, a.name, a.host, a.folders) == ("main", "gmail", "Gmail", "imap.gmail.com", ["INBOX", "School"])
    assert cfg.watch.mail.host == "" and cfg.watch.mail.active() == [a]
    assert MailListener.state_key(a, "INBOX") == "mail:INBOX"   # keeps its place in the mailbox


def test_add_icloud_and_gmail(client, ok_login):
    r = client.post("/api/v1/mail/accounts", headers=J, json={
        "provider": "icloud", "username": "me@me.com", "password": "aaaa-bbbb-cccc-dddd"})
    assert r.status_code == 200, r.text
    r = client.post("/api/v1/mail/accounts", headers=J, json={
        "provider": "gmail", "name": "Family Gmail", "username": "smithfamily@gmail.com", "password": "abcd efgh ijkl mnop"})
    out = r.json()
    assert out["enabled"] is True
    by = {a["username"]: a for a in out["accounts"]}
    assert by["me@me.com"]["host"] == "imap.mail.me.com" and by["me@me.com"]["name"] == "iCloud"
    assert by["smithfamily@gmail.com"]["host"] == "imap.gmail.com" and by["smithfamily@gmail.com"]["name"] == "Family Gmail"
    assert all(a["has_password"] for a in out["accounts"]) and "password" not in by["me@me.com"]
    assert [a.username for a in ok_login] == ["me@me.com", "smithfamily@gmail.com"]   # each was tested first
    cfg = client.app_state.cfg
    assert [a.username for a in cfg.watch.mail.active()] == ["me@me.com", "smithfamily@gmail.com"]
    # the generic settings view never shows the passwords …
    s = client.get("/api/settings", headers=J).json()
    assert {a["password"] for a in s["values"]["watch.mail.accounts"]} == {"••••"}
    # … and saving accounts back with masked passwords keeps them
    rows = s["values"]["watch.mail.accounts"]
    rows[0]["name"] = "My iCloud"
    r = client.patch("/api/settings", headers=J, json={"watch": {"mail": {"accounts": rows}}})
    assert r.status_code == 200, r.text
    assert cfg.watch.mail.accounts[0].name == "My iCloud" and cfg.watch.mail.accounts[0].password == "aaaa-bbbb-cccc-dddd"


def test_wrong_password_duplicates_and_removing(client, ok_login):
    r = client.post("/api/v1/mail/accounts", headers=J, json={"provider": "gmail", "username": "x@gmail.com", "password": "wrong"})
    assert r.status_code == 400 and "app-specific password" in r.json()["detail"]
    assert client.app_state.cfg.watch.mail.accounts == []
    body = {"provider": "gmail", "username": "x@gmail.com", "password": "right"}
    assert client.post("/api/v1/mail/accounts", headers=J, json=body).status_code == 200
    assert client.post("/api/v1/mail/accounts", headers=J, json=body).status_code == 409
    r = client.post("/api/v1/mail/accounts", headers=J, json={"provider": "other", "username": "me@work.com", "password": "p"})
    assert r.status_code == 400 and "IMAP server" in r.json()["detail"]
    acct = client.app_state.cfg.watch.mail.accounts[0]
    r = client.patch(f"/api/v1/mail/accounts/{acct.id}", headers=J, json={"enabled": False})
    assert r.json()["accounts"][0]["enabled"] is False and r.json()["accounts"][0]["state"] == "off"
    assert client.app_state.cfg.watch.mail.active() == []
    r = client.delete(f"/api/v1/mail/accounts/{acct.id}", headers=J)
    assert r.json()["accounts"] == []


def test_test_button_uses_the_saved_password(client, ok_login):
    client.post("/api/v1/mail/accounts", headers=J, json={"provider": "icloud", "username": "me@me.com", "password": "pw"})
    r = client.post("/api/v1/mail/test", headers=J, json={"provider": "icloud", "username": "me@me.com", "test": True})
    assert r.json()["ok"] and ok_login[-1].password == "pw"


def test_listener_watches_every_account_and_folder(tmp_path, monkeypatch):
    cfg = make_cfg(tmp_path, watch={"imessage": {"allow": []}, "mail": {"enabled": True, "accounts": [
        {"provider": "icloud", "username": "me@me.com", "password": "a"},
        {"provider": "gmail", "username": "fam@gmail.com", "password": "b", "folders": ["INBOX", "Kids"]},
        {"provider": "gmail", "username": "old@gmail.com", "password": "c", "enabled": False},
        {"provider": "gmail", "username": "nopw@gmail.com"}]}})
    started = []
    monkeypatch.setattr(MailListener, "_run", lambda self, acct, folder: started.append((acct.username, folder)))

    class H:
        mail_status = {}

    ml = MailListener(cfg, None, None, H(), None)
    ml.start()
    for t in ml._threads:
        t.join(1)
    assert sorted(started) == [("fam@gmail.com", "INBOX"), ("fam@gmail.com", "Kids"), ("me@me.com", "INBOX")]
    assert MailListener.state_key(cfg.watch.mail.accounts[0], "INBOX") == "mail:me-me-com:INBOX"
    assert isinstance(ml._stop, threading.Event)


def test_settings_page_lists_accounts_without_passwords(client, ok_login):
    client.post("/api/v1/mail/accounts", headers=J, json={"provider": "icloud", "username": "me@me.com", "password": "secret-pw"})
    t = client.get("/settings").text
    assert 'data-acct="me-me-com"' in t and "imap.mail.me.com" in t and "secret-pw" not in t
