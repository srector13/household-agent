"""Second Brain as an MCP connector for Muse / Claude (brain ≥ 0.30)."""
import pytest

from conftest import extraction, reminder
from test_api_v1 import J, save
from test_items import day, post, run_mac
from test_timeline import snapshot


def rpc(client, path, method, params=None, mid=1, headers=None):
    body = {"jsonrpc": "2.0", "method": method, "params": params or {}}
    if mid is not None:
        body["id"] = mid
    return client.post(path, json=body, headers={"Accept": "application/json, text/event-stream",
                                                  "Origin": "https://muse.meta.com", **(headers or {})})


@pytest.fixture
def mcp(client, cfg):
    cfg.connector.enabled = True
    cfg.dashboard.public_url = "https://brain.example.ts.net"
    st = client.get("/api/v1/connector", headers=J).json()
    return st["url"].split(":8443")[1]          # /mcp/<token>


def call(client, path, name, args=None):
    r = rpc(client, path, "tools/call", {"name": name, "arguments": args or {}})
    assert r.status_code == 200, r.text
    res = r.json()["result"]
    return res["content"][0]["text"], res["isError"]


def test_off_by_default_and_needs_the_token(client, cfg):
    st = client.get("/api/v1/connector", headers=J).json()
    assert st["enabled"] is False and st["needs_https"] is True and st["url"] is None
    cfg.connector.enabled = True
    assert rpc(client, "/mcp/not-the-token", "ping").status_code == 404
    assert rpc(client, "/mcp", "ping").status_code == 404                      # no bearer
    cfg.dashboard.public_url = "https://brain.example.ts.net"
    st = client.get("/api/v1/connector", headers=J).json()
    assert st["url"].startswith("https://brain.example.ts.net:8443/mcp/")
    token = st["url"].rsplit("/", 1)[1]
    assert rpc(client, "/mcp", "ping", headers={"Authorization": f"Bearer {token}"}).json()["result"] == {}
    cfg.connector.enabled = False
    assert rpc(client, f"/mcp/{token}", "ping").status_code == 404


def test_handshake_and_tools(client, cfg, mcp):
    r = rpc(client, mcp, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                       "clientInfo": {"name": "muse", "version": "1"}})
    res = r.json()["result"]
    assert res["protocolVersion"] == "2025-06-18" and "tools" in res["capabilities"]
    assert res["serverInfo"]["name"] == "second-brain"
    assert rpc(client, mcp, "notifications/initialized", mid=None).status_code == 202
    assert client.get(mcp).status_code == 405
    names = [t["name"] for t in rpc(client, mcp, "tools/list").json()["result"]["tools"]]
    assert names == ["get_day", "list_todos", "capture", "add_to_list", "complete_todo", "ask", "about_person"]
    cfg.connector.allow_changes = False
    cfg.connector.allow_ask = False
    names = [t["name"] for t in rpc(client, mcp, "tools/list").json()["result"]["tools"]]
    assert names == ["get_day", "list_todos"]
    text, err = call(client, mcp, "capture", {"text": "buy milk"})
    assert err and "turned-off" in text
    assert rpc(client, mcp, "nope/nope").json()["error"]["code"] == -32601
    assert client.post(mcp, content=b"{not json").status_code == 400


def test_day_todos_capture_and_tick_off(client, llm, cfg, mcp):
    snapshot(client)
    llm.responder = lambda p: extraction(reminder("Pick up dry cleaning", due=day(0), time="23:58"),
                                         reminder("Order the cake", due=day(0)))
    post(client, event_id="imessage:c1", text="dry cleaning tonight and the cake", is_from_me=False)
    run_mac(client)
    text, err = call(client, mcp, "get_day")
    assert not err and "11:58 PM Pick up dry cleaning (reminder)" in text, text
    assert "Anytime: Order the cake" in text
    todos, _ = call(client, mcp, "list_todos")
    assert "Pick up dry cleaning — 11:58 PM" in todos and "[id: " in todos

    llm.responder = lambda p: extraction(reminder("Call the plumber", due=day(1), time="09:00"))
    text, err = call(client, mcp, "capture", {"text": "remind me to call the plumber tomorrow at 9"})
    assert not err and "Got it" in text, text
    db = client.app_state.db
    ev = db.one("SELECT * FROM events WHERE source='capture' ORDER BY id DESC LIMIT 1")
    assert ev["text"] == "remind me to call the plumber tomorrow at 9" and ev["is_from_me"]

    text, err = call(client, mcp, "complete_todo", {"todo": "dry cleaning"})
    assert not err and text == "Done: Pick up dry cleaning.", text
    assert "dry cleaning" not in call(client, mcp, "list_todos")[0]
    text, err = call(client, mcp, "complete_todo", {"todo": "walk the llama"})
    assert err and "No open to-do" in text
    st = client.get("/api/v1/connector", headers=J).json()
    assert st["calls"] >= 6 and st["last_tool"] == "complete_todo"
    save("connector", st)


def test_add_to_list_and_unknown_list(client, llm, cfg, mcp):
    snapshot(client)
    text, err = call(client, mcp, "add_to_list", {"list": "groceries", "items": ["Coffee filters", "Bread", "Eggs"]})
    assert not err and "Added Coffee filters, Bread to Groceries." in text, text
    assert "Already on Groceries: Eggs" in text
    text, err = call(client, mcp, "add_to_list", {"list": "Hardware store", "items": ["nails"]})
    assert err and "no list called" in text


def test_rotate_makes_the_old_url_stop(client, cfg, mcp):
    old = mcp
    st = client.post("/api/v1/connector/rotate", headers=J).json()
    assert rpc(client, old, "ping").status_code == 404
    assert rpc(client, st["url"].split(":8443")[1], "ping").status_code == 200
