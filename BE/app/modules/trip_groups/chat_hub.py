"""In-process pub/sub hub for real-time group chat WebSocket updates."""

from __future__ import annotations

import asyncio
from collections.abc import Callable
from dataclasses import dataclass, field
import threading
from uuid import UUID

from fastapi import WebSocket


@dataclass(eq=False)
class _Subscriber:
    websocket: WebSocket
    loop: asyncio.AbstractEventLoop
    authorize: Callable[[], None]
    # Keeps events in publish order while each one waits for its access check.
    lock: asyncio.Lock = field(default_factory=asyncio.Lock)


class GroupChatHub:
    """Tracks active WebSocket subscribers per trip_id and broadcasts safely across threads."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._subscribers: dict[UUID, dict[WebSocket, _Subscriber]] = {}

    def subscribe(
        self,
        trip_id: UUID,
        websocket: WebSocket,
        loop: asyncio.AbstractEventLoop,
        authorize: Callable[[], None],
    ) -> None:
        """`authorize` raises once the subscriber may no longer read this chat."""
        with self._lock:
            self._subscribers.setdefault(trip_id, {})[websocket] = _Subscriber(
                websocket, loop, authorize
            )

    def unsubscribe(self, trip_id: UUID, websocket: WebSocket) -> None:
        with self._lock:
            bucket = self._subscribers.get(trip_id)
            if not bucket:
                return
            bucket.pop(websocket, None)
            if not bucket:
                self._subscribers.pop(trip_id, None)

    def publish(self, trip_id: UUID, payload: dict) -> None:
        with self._lock:
            targets = list(self._subscribers.get(trip_id, {}).values())
        for subscriber in targets:
            if subscriber.loop.is_closed():
                self.unsubscribe(trip_id, subscriber.websocket)
                continue
            try:
                future = asyncio.run_coroutine_threadsafe(
                    self._deliver(trip_id, subscriber, payload),
                    subscriber.loop,
                )
                future.add_done_callback(lambda f: f.exception() if not f.cancelled() else None)
            except RuntimeError:
                self.unsubscribe(trip_id, subscriber.websocket)

    async def _deliver(
        self,
        trip_id: UUID,
        subscriber: _Subscriber,
        payload: dict,
    ) -> None:
        websocket = subscriber.websocket
        async with subscriber.lock:
            try:
                # Membership can end after the socket opened (left, removed, group deleted).
                await asyncio.to_thread(subscriber.authorize)
            except Exception:
                self.unsubscribe(trip_id, websocket)
                try:
                    await websocket.close(code=4403)
                except Exception:
                    pass  # Already closed.
                return
            try:
                await websocket.send_json(payload)
            except Exception:
                self.unsubscribe(trip_id, websocket)


chat_hub = GroupChatHub()
