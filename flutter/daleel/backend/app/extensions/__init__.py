"""Register local model adapters here when they are ready."""


def register(registry):
    from .ocr import extract_image_text
    from .recommendation import recommend
    from .external_llm import chat
    from .rag import query

    registry.register("ocr", extract_image_text)
    registry.register("recommendation_engine", recommend)
    registry.register("llm_agent", chat)
    registry.register("rag", query)
