"""POST /v1/parse (T020, lane C). NL -> TripRequest per contracts/api.md.

In: {"text": "...", "user_id": "u1"}. Out: TripRequest JSON (+
assumptions/soft_prefs/hard_constraints/uncertainties) OR
{"needs_clarification": [...]} when the city is missing.
"""

from fastapi import APIRouter
from pydantic import BaseModel

from BE.app.routers import error
from BE.app.services import parser as parser_svc
from BE.app.services.llm import LLMError
from BE.app.services.parser_guardrails import TravelerTextError

router = APIRouter(prefix="/v1", tags=["parse"])

LLM_UNAVAILABLE_MESSAGE = "Dich vu AI tam thoi khong san sang, vui long thu lai sau."


class ParseIn(BaseModel):
    text: str
    user_id: str = "u1"


@router.post("/parse")
def parse(body: ParseIn) -> dict:
    try:
        out = parser_svc.parse(body.text, body.user_id)
    except LLMError:
        return error("LLM_UNAVAILABLE", LLM_UNAVAILABLE_MESSAGE, 503)
    except TravelerTextError as exc:
        return error("VALIDATION_ERROR", str(exc), 422)
    if out.get("off_topic"):
        return out
    if "needs_clarification" in out:
        return {"needs_clarification": out["needs_clarification"],
                "assumptions": out.get("assumptions", []),
                "soft_prefs": out.get("soft_prefs", []),
                **({"unresolved": out["unresolved"]} if out.get("unresolved") else {})}
    trip = out["trip"]
    return {**trip.model_dump(), "assumptions": out.get("assumptions", []),
            "soft_prefs": out.get("soft_prefs", []),
            "hard_constraints": out.get("hard_constraints", []),
            "uncertainties": out.get("uncertainties", []),
            **({"unresolved": out["unresolved"]} if out.get("unresolved") else {})}
