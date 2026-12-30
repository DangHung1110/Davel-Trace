"""Unit and contract tests for mobile-readiness & cloud deployment upgrades."""

from __future__ import annotations

from concurrent.futures.process import BrokenProcessPool
import os
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError
from starlette.websockets import WebSocketDisconnect

from BE.app.core.config import Settings
from BE.app.main import app
from BE.app.modules.identity import google_api
from BE.app.modules.identity.domain import Principal
from BE.app.modules.identity.google_oauth import is_mobile_callback
from BE.app.modules.identity.service import IdentityError
from BE.app.modules.planning_lifecycle import worker
from BE.app.modules.routing import api as routing_api
from BE.app.modules.trip_groups import api as trip_groups_api
from BE.app.modules.trip_groups.chat_hub import chat_hub

REPO_ROOT = Path(__file__).resolve().parents[3]


def test_mobile_google_redirect_uri_and_planner_workers_config() -> None:
    default = Settings(_env_file=None)
    assert default.mobile_google_redirect_uri == "daveltrace://auth/google"
    assert default.planner_process_workers == 0
    assert is_mobile_callback("daveltrace://auth/google", default) is True
    assert is_mobile_callback("https://evil.example", default) is False

    tuned = Settings(planner_process_workers=2, _env_file=None)
    assert tuned.planner_process_workers == 2

    for bad_uri in (
        "https://app.example/callback",
        "javascript://alert(1)",
        "daveltrace://auth/google?extra=1",
        "daveltrace://user:pass@auth/google",
    ):
        with pytest.raises(ValidationError):
            Settings(mobile_google_redirect_uri=bad_uri, _env_file=None)


def test_mobile_google_result_redirects_only_one_time_handoff() -> None:
    response = google_api.mobile_result(
        "daveltrace://auth/google",
        {"handoff": "one-time-handoff-token-1234567890abcdef"},
    )
    assert response.status_code == 302
    assert response.headers["cache-control"] == "no-store"
    assert response.headers["referrer-policy"] == "no-referrer"
    location = response.headers["location"]
    parsed = urlsplit(location)
    assert parsed.scheme == "daveltrace"
    assert parsed.netloc == "auth"
    assert parsed.path == "/google"
    params = parse_qs(parsed.query)
    assert params["handoff"] == ["one-time-handoff-token-1234567890abcdef"]
    assert "access_token" not in location and "refresh_token" not in location


def test_capabilities_exposes_mobile_google_redirect_uri() -> None:
    with TestClient(app) as client:
        response = client.get("/v1/auth/capabilities")
    assert response.status_code == 200
    assert response.json()["google_mobile_redirect_uri"] == "daveltrace://auth/google"


def test_map_embed_serves_3d_html_and_hides_paths_when_missing(tmp_path, monkeypatch) -> None:
    with TestClient(app) as client:
        ok = client.get("/v1/maps/embed")
        assert ok.status_code == 200
        assert "text/html" in ok.headers["content-type"]
        assert "DavelMapNative" in ok.text
        assert "__davelMapReceive" in ok.text

        monkeypatch.setattr(routing_api, "MAP_EMBED_PATH", tmp_path / "missing.html")
        missing = client.get("/v1/maps/embed")
        assert missing.status_code == 503
        assert str(tmp_path) not in missing.text


def test_group_chat_websocket_auth_isolation_and_live_broadcast(monkeypatch) -> None:
    trip_id = uuid4()
    member_id = uuid4()
    outsider_id = uuid4()

    def fake_principal(token: str) -> Principal:
        if token == "member-token":
            return Principal(
                account_id=member_id,
                session_id=uuid4(),
                roles=("traveler",),
                correlation_id="test-cid",
            )
        if token == "outsider-token":
            return Principal(
                account_id=outsider_id,
                session_id=uuid4(),
                roles=("traveler",),
                correlation_id="test-cid",
            )
        raise IdentityError("AUTHENTICATION_REQUIRED", "Bạn cần đăng nhập.", 401)

    active = {"member": True}

    def fake_authorize(self, account_id: UUID, requested_trip_id: UUID) -> None:
        if not active["member"] or account_id != member_id or requested_trip_id != trip_id:
            raise IdentityError("NOT_FOUND", "Không tìm thấy.", 404)

    monkeypatch.setattr(trip_groups_api, "principal_from_token", fake_principal)
    monkeypatch.setattr(trip_groups_api.TripGroupService, "authorize_chat", fake_authorize)

    with TestClient(app) as client:
        # 1. Invalid token is rejected with 4401.
        with client.websocket_connect(f"/v1/trip-groups/{trip_id}/chat/ws") as ws:
            ws.send_json({"type": "auth", "token": "bad-token"})
            with pytest.raises(WebSocketDisconnect) as exc:
                ws.receive_json()
            assert exc.value.code == 4401

        # 2. Authenticated non-member is rejected with 4403.
        with client.websocket_connect(f"/v1/trip-groups/{trip_id}/chat/ws") as ws:
            ws.send_json({"type": "auth", "token": "outsider-token"})
            with pytest.raises(WebSocketDisconnect) as exc:
                ws.receive_json()
            assert exc.value.code == 4403

        # 3. Active member connects, pings, and receives live message broadcast.
        with client.websocket_connect(f"/v1/trip-groups/{trip_id}/chat/ws") as ws:
            ws.send_json({"type": "auth", "token": "member-token"})
            connected = ws.receive_json()
            assert connected == {"type": "connected", "trip_id": str(trip_id)}

            ws.send_json({"type": "ping"})
            assert ws.receive_json() == {"type": "pong"}

            chat_hub.publish(
                trip_id,
                {"type": "message", "item": {"id": "msg-1", "text": "Hẹn ở Cầu Rồng"}},
            )
            pushed = ws.receive_json()
            assert pushed["type"] == "message"
            assert pushed["item"]["text"] == "Hẹn ở Cầu Rồng"

            # 4. Events keep their order while each one is checked.
            for index in range(20):
                chat_hub.publish(trip_id, {"type": "message", "item": {"id": index}})
            assert [ws.receive_json()["item"]["id"] for _ in range(20)] == list(range(20))

            # 5. A member who left gets no later message on the open socket.
            active["member"] = False
            chat_hub.publish(trip_id, {"type": "message", "item": {"text": "Bí mật"}})
            with pytest.raises(WebSocketDisconnect) as exc:
                ws.receive_json()
            assert exc.value.code == 4403


def _exit_worker() -> None:
    os._exit(9)


def test_planner_pool_recovers_after_a_worker_dies() -> None:
    try:
        with pytest.raises(BrokenProcessPool):
            worker.run_in_planner_pool(1, 60, _exit_worker)
        assert worker.run_in_planner_pool(1, 60, abs, -3) == 3
    finally:
        worker.shutdown_planner_pool()


def test_render_blueprint_never_exposes_the_dev_outbox() -> None:
    render_yaml = (REPO_ROOT / "render.yaml").read_text(encoding="utf-8")
    assert 'IDENTITY_DEV_OUTBOX_ENABLED\n        value: "false"' in render_yaml
    assert "branch: main" in render_yaml


def test_production_dockerfile_and_entrypoint_include_runtime_artifacts() -> None:
    dockerfile = (REPO_ROOT / "BE" / "Dockerfile").read_text(encoding="utf-8")
    entrypoint = (REPO_ROOT / "BE" / "deploy" / "entrypoint.sh").read_text(encoding="utf-8")
    dockerignore = (REPO_ROOT / ".dockerignore").read_text(encoding="utf-8")
    render_yaml = (REPO_ROOT / "render.yaml").read_text(encoding="utf-8")
    assert "libgomp1" in dockerfile
    assert "data/danang.pmtiles" in dockerfile
    assert "FE/web/map_embed.html" in dockerfile
    assert "USER davel" in dockerfile
    assert "PLANNER_PROCESS_WORKERS=2" in dockerfile
    assert "alembic -c BE/alembic.ini upgrade head" in entrypoint
    assert "postgresql+psycopg://" in entrypoint
    assert "uvicorn BE.app.main:app" in entrypoint
    assert "BE/eval/" not in dockerignore
    assert 'value: "0"' in render_yaml

    for line in dockerfile.splitlines():
        if line.startswith("COPY "):
            src = line.split()[1]
            assert (REPO_ROOT / src).exists(), f"Dockerfile COPY source missing: {src}"
