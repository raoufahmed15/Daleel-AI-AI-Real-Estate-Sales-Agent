import json
import urllib.request

from ..integrations.contracts import ModuleNotConfigured


RAG_URL = "http://127.0.0.1:8100"


def chat(request) -> dict:
    text = " ".join(
        f"{turn.role}: {turn.text}".strip()
        for turn in request.messages
        if turn.text.strip()
    )
    payload = json.dumps({
        "query": text[-4000:],
        "session_id": f"llm_{request.lead_id or 'guest'}",
    }).encode("utf-8")
    req = urllib.request.Request(
        f"{RAG_URL}/api/chat",
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=50) as response:
            result = json.loads(response.read().decode("utf-8"))
    except Exception as error:
        raise ModuleNotConfigured(
            "RAG API is not available on port 8100."
        ) from error
    return {
        "status": "integrated",
        "reply": str(result.get("reply") or result.get("answer") or ""),
    }
