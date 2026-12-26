"""In-process pub/sub hub for real-time group chat WebSocket updates."""

from __future__ import annotations

import asyncio
import threading
from uuid import UUID

from fastapi import WebSocket


class GroupChatHub:
    """Tracks active WebSocket subscribers per trip_id and broadcasts safely across threads."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._subscribers: dict[UUID, set[tuple[WebSocket, asyncio.AbstractEventLoop]]] = {}

    def subscribe(
        self,
        trip_id: UUID,
        websocket: WebSocket,
        loop: asyncio.AbstractEventLoop,
    ) -> None:
        with self._lock:
            self._subscribers.setdefault(trip_id, set()).add((websocket, loop))

    def unsubscribe(
        self,
        trip_id: UUID,
        websocket: WebSocket,
        loop: asyncio.AbstractEventLoop,
    ) -> None:
        with self._lock:
            bucket = self._subscribers.get(trip_id)
            if not bucket:
                return
            bucket.discard((websocket, loop))
            if not bucket:
                self._subscribers.pop(trip_id, None)

    def publish(self, trip_id: UUID, payload: dict) -> None:
        with self._lock:
            targets = list(self._subscribers.get(trip_id, ()))
        for websocket, loop in targets:
            if loop.is_closed():
                self.unsubscribe(trip_id, websocket, loop)
                continue
            try:
                future = asyncio.run_coroutine_threadsafe(
                    self._deliver(trip_id, websocket, loop, payload),
                    loop,
                )
                future.add_done_callback(lambda f: f.exception() if not f.cancelled() else None)
            except RuntimeError:
                self.unsubscribe(trip_id, websocket, loop)

    async def _deliver(
        self,
        trip_id: UUID,
        websocket: WebSocket,
        loop: asyncio.AbstractEventLoop,
        payload: dict,
    ) -> None:
        try:
            await websocket.send_json(payload)
        except Exception:
            self.unsubscribe(trip_id, websocket, loop)


chat_hub = GroupChatHub()
