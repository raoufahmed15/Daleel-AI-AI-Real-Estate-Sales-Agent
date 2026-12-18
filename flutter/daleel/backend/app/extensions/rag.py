import json
import urllib.request

from ..integrations.contracts import ModuleNotConfigured


def query(request) -> dict:
    payload = json.dumps({
        "query": request.question,
        "session_id": f"rag_{request.lead_id or 'guest'}",
    }).encode("utf-8")
    req = urllib.request.Request(
        "http://127.0.0.1:8100/api/chat",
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
    sources = result.get("sources") or []
    evidence = [
        {
            "text": source.get("text", "") if isinstance(source, dict) else str(source),
            "source": (
                source.get("source")
                or source.get("doc_id")
                or source.get("title")
                or "inventory"
            )
            if isinstance(source, dict)
            else str(source),
            "source_updated_at": (
                source.get("issue_date") if isinstance(source, dict) else None
            ),
            "source_version": (
                source.get("version") if isinstance(source, dict) else None
            ),
        }
        for source in sources
    ]
    return {
        "status": "integrated",
        "answer": str(result.get("reply") or result.get("answer") or ""),
        "evidence": evidence,
        "sources": [
            item["source"] for item in evidence
        ] if evidence else [],
    }
