"""Authenticated HTTP endpoints for private trip groups."""

import asyncio
from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Header, Query, Response, WebSocket, WebSocketDisconnect
from pydantic import BaseModel, ConfigDict, Field

from BE.app.modules.identity.dependencies import current_principal, principal_from_token
from BE.app.modules.identity.domain import Principal
from BE.app.modules.identity.service import IdentityError

from .chat_hub import chat_hub
from .service import TripGroupService

router = APIRouter(prefix="/v1/trip-groups", tags=["trip-groups"])
Actor = Annotated[Principal, Depends(current_principal)]


class Body(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)


class CoverBody(Body):
    preset: Literal["my-khe", "son-tra", "dragon-bridge"] | None = None
    jpeg: str | None = Field(default=None, max_length=350000)


class JoinBody(Body):
    code: str = Field(min_length=16, max_length=128)
    display_name: str | None = Field(default=None, min_length=1, max_length=120)


class GuestBody(Body):
    display_name: str = Field(min_length=1, max_length=120)


class SuggestionBody(Body):
    member_id: UUID | None = None
    poi_id: str | None = Field(default=None, min_length=1, max_length=128)
    kind: Literal["place", "interest", "avoid", "food", "accessibility"]
    title: str = Field(default="", max_length=200)
    notes: str = Field(default="", max_length=500)
    priority: bool = False
    use_profile: bool = False


class ToggleBody(Body):
    enabled: bool


class SuggestionsBody(Body):
    items: list[SuggestionBody] = Field(min_length=1, max_length=20)


class MessageBody(Body):
    text: str = Field(default="", max_length=2000)
    poi_id: str | None = Field(default=None, min_length=1, max_length=128)
    reply_to_id: UUID | None = None


class PinBody(Body):
    message_id: UUID | None


class ExpenseBody(Body):
    payer_id: UUID
    member_ids: list[UUID] = Field(min_length=1, max_length=20)
    kind: Literal["expense", "settlement"] = "expense"
    label: str = Field(min_length=1, max_length=200)
    amount_vnd: int = Field(gt=0, le=10**12, strict=True)
    source: Literal["personal", "fund"] = "personal"
    note: str = Field(default="", max_length=500)
    version: int | None = Field(default=None, ge=1)


class ContributionBody(Body):
    member_id: UUID | None = None
    amount_vnd: int = Field(gt=0, le=10**12, strict=True)
    note: str = Field(default="", max_length=500)
    method: Literal["manual", "demo"] = "manual"


class ContributionUpdateBody(Body):
    amount_vnd: int = Field(gt=0, le=10**12, strict=True)
    note: str = Field(default="", max_length=500)
    version: int | None = Field(default=None, ge=1)


@router.get("")
def list_groups(current: Actor):
    return TripGroupService().list(current.account_id)


@router.post("/join")
def join(body: JoinBody, current: Actor):
    return TripGroupService().join(current.account_id, body.code, body.display_name)


@router.put("/{trip_id}")
def enable(trip_id: UUID, current: Actor):
    return TripGroupService().enable(current.account_id, trip_id)


@router.get("/{trip_id}")
def group(trip_id: UUID, current: Actor):
    return TripGroupService().detail(current.account_id, trip_id)


@router.delete("/{trip_id}", status_code=204)
def delete_group(trip_id: UUID, current: Actor):
    TripGroupService().delete_group(current.account_id, trip_id)
    return Response(status_code=204)


@router.get("/{trip_id}/cover")
def cover(trip_id: UUID, current: Actor, response: Response):
    response.headers["Cache-Control"] = "private, no-store"
    return TripGroupService().cover(current.account_id, trip_id)


@router.put("/{trip_id}/cover")
def set_cover(trip_id: UUID, body: CoverBody, current: Actor):
    return TripGroupService().set_cover(current.account_id, trip_id, body.jpeg, body.preset)


@router.post("/{trip_id}/invites", status_code=201)
def create_invite(trip_id: UUID, current: Actor):
    return TripGroupService().create_invite(current.account_id, trip_id)


@router.get("/{trip_id}/invites")
def list_invites(trip_id: UUID, current: Actor):
    return TripGroupService().invites(current.account_id, trip_id)


@router.delete("/{trip_id}/invites/{invite_id}")
def revoke_invite(trip_id: UUID, invite_id: UUID, current: Actor):
    return TripGroupService().revoke_invite(current.account_id, trip_id, invite_id)


@router.post("/{trip_id}/guests", status_code=201)
def add_guest(trip_id: UUID, body: GuestBody, current: Actor):
    return TripGroupService().add_guest(current.account_id, trip_id, body.display_name)


@router.delete("/{trip_id}/members/{member_id}", status_code=204)
def remove_member(trip_id: UUID, member_id: UUID, current: Actor):
    TripGroupService().remove_member(current.account_id, trip_id, member_id)
    return Response(status_code=204)


@router.post("/{trip_id}/suggestions", status_code=201)
def suggest(trip_id: UUID, body: SuggestionBody, current: Actor):
    return TripGroupService().suggest(current.account_id, trip_id, body.model_dump())


@router.post("/{trip_id}/suggestions/bulk", status_code=201)
def confirm_suggestions(trip_id: UUID, body: SuggestionsBody, current: Actor):
    return TripGroupService().suggest_many(
        current.account_id, trip_id, [item.model_dump() for item in body.items]
    )


@router.delete("/{trip_id}/suggestions/{suggestion_id}")
def retract_suggestion(trip_id: UUID, suggestion_id: UUID, current: Actor):
    return TripGroupService().suggestion_action(
        current.account_id, trip_id, suggestion_id, "delete"
    )


@router.put("/{trip_id}/suggestions/{suggestion_id}/vote")
def vote(trip_id: UUID, suggestion_id: UUID, body: ToggleBody, current: Actor):
    return TripGroupService().suggestion_action(
        current.account_id,
        trip_id,
        suggestion_id,
        "vote",
        body.enabled,
    )


@router.put("/{trip_id}/suggestions/{suggestion_id}/approval")
def approve(trip_id: UUID, suggestion_id: UUID, body: ToggleBody, current: Actor):
    return TripGroupService().suggestion_action(
        current.account_id,
        trip_id,
        suggestion_id,
        "approval",
        body.enabled,
    )


@router.get("/{trip_id}/chat")
def list_messages(
    trip_id: UUID,
    current: Actor,
    before: UUID | None = None,
    limit: int = Query(default=50, ge=1, le=100),
):
    return TripGroupService().chat(current.account_id, trip_id, before, limit)


@router.post("/{trip_id}/chat", status_code=201)
def send_message(trip_id: UUID, body: MessageBody, current: Actor):
    message = TripGroupService().post_message(
        current.account_id, trip_id, body.text, body.poi_id, body.reply_to_id
    )
    chat_hub.publish(trip_id, {"type": "message", "item": message})
    return message


@router.put("/{trip_id}/chat/pinned-meeting")
def pin_meeting(trip_id: UUID, body: PinBody, current: Actor):
    result = TripGroupService().pin_meeting(current.account_id, trip_id, body.message_id)
    chat_hub.publish(
        trip_id,
        {"type": "pinned_meeting", "pinned_meeting": result.get("pinned_meeting")},
    )
    return result


@router.websocket("/{trip_id}/chat/ws")
async def chat_stream(websocket: WebSocket, trip_id: UUID):
    """Real-time group chat stream.

    Authenticates via `Authorization: Bearer <token>` header (native clients) or
    an initial JSON frame `{"type": "auth", "token": "<token>"}` (web/mobile)
    so bearer tokens are never placed in URL query strings.
    """
    await websocket.accept()
    token = ""
    auth_header = websocket.headers.get("authorization") or ""
    if auth_header.lower().startswith("bearer "):
        token = auth_header.split(" ", 1)[1].strip()
    if not token:
        try:
            first = await asyncio.wait_for(websocket.receive_json(), timeout=5.0)
        except (asyncio.TimeoutError, WebSocketDisconnect, ValueError, RuntimeError):
            await websocket.close(code=4401)
            return
        if not isinstance(first, dict) or first.get("type") != "auth":
            await websocket.close(code=4401)
            return
        token = str(first.get("token") or "").strip()
    try:
        actor = await asyncio.to_thread(principal_from_token, token)
    except IdentityError:
        await websocket.close(code=4401)
        return
    try:
        await asyncio.to_thread(TripGroupService().authorize_chat, actor.account_id, trip_id)
    except IdentityError:
        await websocket.close(code=4403)
        return

    loop = asyncio.get_running_loop()
    chat_hub.subscribe(
        trip_id,
        websocket,
        loop,
        lambda: TripGroupService().authorize_chat(actor.account_id, trip_id),
    )
    try:
        await websocket.send_json({"type": "connected", "trip_id": str(trip_id)})
        while True:
            incoming = await websocket.receive_json()
            if isinstance(incoming, dict) and incoming.get("type") == "ping":
                await websocket.send_json({"type": "pong"})
    except (WebSocketDisconnect, ValueError, RuntimeError):
        pass
    finally:
        chat_hub.unsubscribe(trip_id, websocket)


@router.post("/{trip_id}/fund/contributions", status_code=201)
def contribute(
    trip_id: UUID,
    body: ContributionBody,
    current: Actor,
    key: str = Header(alias="Idempotency-Key", min_length=1, max_length=128),
):
    return TripGroupService().save_contribution(
        current.account_id, trip_id, body.model_dump(), key
    )


@router.patch("/{trip_id}/fund/contributions/{contribution_id}")
def edit_contribution(
    trip_id: UUID,
    contribution_id: UUID,
    body: ContributionUpdateBody,
    current: Actor,
):
    return TripGroupService().update_contribution(
        current.account_id, trip_id, contribution_id, body.model_dump()
    )


@router.post("/{trip_id}/expenses", status_code=201)
def add_expense(
    trip_id: UUID,
    body: ExpenseBody,
    current: Actor,
    key: str | None = Header(
        default=None, alias="Idempotency-Key", min_length=1, max_length=128
    ),
):
    return TripGroupService().save_expense(
        current.account_id, trip_id, body.model_dump(), key=key
    )


@router.patch("/{trip_id}/expenses/{expense_id}")
def edit_expense(trip_id: UUID, expense_id: UUID, body: ExpenseBody, current: Actor):
    return TripGroupService().save_expense(
        current.account_id, trip_id, body.model_dump(), expense_id
    )


@router.delete("/{trip_id}/expenses/{expense_id}")
def delete_expense(trip_id: UUID, expense_id: UUID, current: Actor):
    return TripGroupService().delete_expense(current.account_id, trip_id, expense_id)


@router.get("/{trip_id}/expenses/{expense_id}/history")
def expense_history(trip_id: UUID, expense_id: UUID, current: Actor):
    return TripGroupService().expense_history(current.account_id, trip_id, expense_id)
