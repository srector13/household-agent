"""Ask your brain: answers from what's saved, with the sources it used."""
import json

from conftest import extraction, reminder
from test_api_v1 import save
from test_items import act, day, post, run_mac

J = {"X-Requested-With": "fetch"}


def seed(client, llm):
    llm.responder = lambda p: extraction(
        act("save_to_collection", collection="about_person", title="Ring size 6", person="Wife"),
        act("save_to_collection", collection="gift_ideas", title="Kindle Paperwhite", person="Wife",
            url="https://example.com/kindle"),
        reminder("Call the plumber about the sink", due=day(2), time="09:00"))
    post(client, event_id="imessage:a1", text="my ring size is 6, I'd love a kindle, and call the plumber")
    run_mac(client)


def test_answers_from_the_right_snippets(client, llm):
    seed(client, llm)
    seen = {}

    def answer(name, messages):
        seen["name"], seen["messages"] = name, messages
        return {"answer": "Her ring size is 6."}

    llm.json_responder = answer
    r = client.post("/api/v1/ask", headers=J, json={"question": "What's my wife's ring size?"}).json()
    assert r["ok"] and r["answer"] == "Her ring size is 6."
    assert r["sources"][0]["title"] == "Ring size 6" and r["sources"][0]["kind"] == "item"
    assert r["sources"][0]["person"] == "Wife" and len(r["sources"]) <= 6
    prompt = seen["messages"][-1]["content"]
    assert "Ring size 6" in prompt and "Question: What's my wife's ring size?" in prompt
    assert "ONLY the notes" in seen["messages"][0]["content"] and seen["name"] == "answer"
    save("ask", r)


def test_messages_are_searched_too_and_person_names_pull_their_items(client, llm):
    seed(client, llm)
    llm.json_responder = lambda n, m: {"answer": "The plumber is Tuesday at 9."}
    r = client.post("/api/v1/ask", headers=J, json={"question": "when is the plumber coming"}).json()
    kinds = {s["kind"] for s in r["sources"]}
    assert "item" in kinds and "message" in kinds
    assert r["sources"][0]["title"].startswith("Call the plumber")
    r = client.post("/api/v1/ask", headers=J, json={"question": "gift ideas for Wife"}).json()
    assert "Kindle Paperwhite" in [s["title"] for s in r["sources"][:3]]


def test_nothing_saved_and_model_down(client, llm):
    calls = []
    llm.json_responder = lambda n, m: calls.append(m) or {"answer": "x"}
    r = client.post("/api/v1/ask", headers=J, json={"question": "zebra passport number"}).json()
    assert r["ok"] and "don't have anything saved" in r["answer"] and r["sources"] == [] and not calls
    seed(client, llm)
    llm.json_responder = lambda n, m: RuntimeError("vLLM down")
    r = client.post("/api/v1/ask", headers=J, json={"question": "ring size?"}).json()
    assert r["ok"] is False and "can't reach" in r["answer"] and r["sources"][0]["title"] == "Ring size 6"
    assert client.post("/api/v1/ask", headers=J, json={"question": ""}).status_code == 422


def test_answer_parsing_tolerates_plain_text():
    from app.ask import _parse_answer
    assert _parse_answer('{"answer": " Size 6. "}') == "Size 6."
    assert _parse_answer("<think>hmm</think>Size 6.") == "Size 6."
    assert json.loads(json.dumps(_parse_answer('"Size 6"'))) == "Size 6"
