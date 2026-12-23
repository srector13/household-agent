"""Picking the model and how hard it thinks, from the app (brain ≥ 0.27)."""
from app.config import LLMConfig
from app.extract import VLLMClient
from test_api_v1 import J, save


def body(**kw):
    return VLLMClient(LLMConfig(**kw)).request_body([{"role": "user", "content": "hi"}])


def test_thinking_levels_in_the_request():
    off = body()                                    # the default stays as it was: thinking off
    assert off["chat_template_kwargs"] == {"enable_thinking": False} and "reasoning_effort" not in off
    assert off["max_tokens"] == 1024
    low = body(reasoning="low")
    assert low["reasoning_effort"] == "low" and low["chat_template_kwargs"] == {"reasoning_effort": "low"}
    assert low["max_tokens"] == 2048                # room to think and still answer
    assert body(reasoning="high", max_tokens=16000)["max_tokens"] == 16000
    plain = body(reasoning="default")
    assert "reasoning_effort" not in plain and "chat_template_kwargs" not in plain
    assert "chat_template_kwargs" not in body(disable_thinking=False)   # old setting still respected
    assert LLMConfig(reasoning="medium").effective_timeout_s == 120


def test_list_and_set_the_model(client, llm, cfg):
    async def list_models(base_url=None, api_key=None):
        return ["qwen3-32b", "Glimmer", "gpt-oss-20b"], 41.7
    llm.list_models = list_models
    v = client.get("/api/v1/llm", headers=J).json()
    assert v["models"] == ["Glimmer", "gpt-oss-20b", "qwen3-32b"] and v["reachable"]
    assert v["thinking"] == "off" and v["model_found"] is False and v["latency_ms"] == 42

    v = client.put("/api/v1/llm", headers=J, json={"model": "Glimmer", "thinking": "low"}).json()
    assert v["model"] == "Glimmer" and v["thinking"] == "low" and v["model_found"] is True
    assert cfg.llm.model == "Glimmer" and cfg.llm.reasoning == "low"
    save("llm", v)
    assert client.get("/api/settings").json()["values"]["llm.reasoning"] == "low"

    assert client.put("/api/v1/llm", headers=J, json={"thinking": "max"}).status_code == 400
    assert client.put("/api/v1/llm", headers=J, json={"model": " "}).status_code == 400
    assert client.put("/api/v1/llm", headers=J, json={}).status_code == 400


def test_server_down_is_reported_not_raised(client, llm):
    async def down(base_url=None, api_key=None):
        raise ConnectionError("All connection attempts failed")
    llm.list_models = down
    v = client.get("/api/v1/llm", headers=J).json()
    assert not v["reachable"] and v["models"] == [] and "connection" in v["error"]
