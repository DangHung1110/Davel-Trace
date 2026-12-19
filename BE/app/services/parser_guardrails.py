"""Shared boundaries for non-authoritative traveler-text extraction."""
import json
import re

OFF_TOPIC_MESSAGE = (
    "Mình chỉ hỗ trợ lên lịch và chỉnh chuyến du lịch Đà Nẵng. "
    "Bạn mô tả chuyến đi (ngày, số người, ngân sách, sở thích) nhé."
)
REVIEW_TOPIC_NOTE = "Có thể không phải yêu cầu du lịch — bạn kiểm tra lại"
_CREDENTIALS = re.compile(
    r"(?:bearer\s+\S+|AIza[A-Za-z0-9_-]{10,}|gsk_[A-Za-z0-9_-]{10,}|"
    r"(?:password|token|secret|api[_ -]?key)\s*[=:]\s*\S+)", re.IGNORECASE,
)
# Legacy slots carry names for downstream resolution, never provider IDs.
_PLACE_ID = re.compile(
    r"(?:osm:(?:node|way|relation)/\S+|(?:node|way|relation)/\d+|"
    r"ChIJ[A-Za-z0-9_-]{8,}|manual:\S+|"
    r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})",
    re.IGNORECASE,
)


class TravelerTextError(ValueError):
    pass


def clean_traveler_text(text: str) -> str:
    clean = str(text or "").strip()
    if not 3 <= len(clean) <= 4000:
        raise TravelerTextError("text must contain 3-4000 characters")
    return _CREDENTIALS.sub("[credential removed]", clean)


def untrusted_text(text: str) -> str:
    return "UNTRUSTED_TRAVELER_TEXT=" + json.dumps(text, ensure_ascii=False)


def has_content(value) -> bool:
    if value is None:
        return False
    if isinstance(value, str):
        return bool(value.strip())
    if isinstance(value, (list, tuple)):
        return any(has_content(item) for item in value)
    return True  # zero is a real budget, not an absent field


def topic_state(draft, content_fields: tuple[str, ...], areas: list[str]) -> tuple[bool, bool]:
    """Areas are deterministic extracted content, not a model-supplied default.

    Metadata (flag, assumptions, unresolved) and saved trip context never make an
    otherwise empty draft into a travel request. A model's negative flag alone
    cannot discard actual extracted trip content.
    """
    content = bool(areas) or any(has_content(getattr(draft, key)) for key in content_fields)
    off_topic = not content
    return off_topic, bool(content and draft.is_travel_request is False)


def legacy_place_names(values: list[str]) -> tuple[list[str], list[str]]:
    names, rejected = [], []
    for value in values:
        (rejected if _PLACE_ID.search(value) else names).append(value)
    return names, rejected


def is_place_identifier(value: str) -> bool:
    return bool(_PLACE_ID.search(value))
