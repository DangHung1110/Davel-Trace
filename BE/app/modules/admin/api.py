"""HTTP endpoints and Web UI surface for the Davel-Trace Admin Dashboard."""

from __future__ import annotations

from pathlib import Path
from typing import Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field

from BE.app.core.config import get_settings
from BE.app.core.request_context import get_correlation_id
from BE.app.modules.admin.service import AdminService
from BE.app.modules.identity.dependencies import current_principal
from BE.app.modules.identity.domain import Principal

router = APIRouter(tags=["admin"])
ADMIN_UI_PATH = Path(__file__).with_name("ui.html")


class AccountStatusBody(BaseModel):
    status: Literal["active", "suspended"]


class AccountRolesBody(BaseModel):
    roles: list[str] = Field(min_length=1, max_length=5)


class TripLifecycleBody(BaseModel):
    action: Literal["archive", "restore", "purge"]


def _service() -> AdminService:
    return AdminService(get_settings())


def require_admin(principal: Principal = Depends(current_principal)) -> Principal:
    refreshed, _ = _service().authorize_admin(principal)
    return refreshed


def _safe_read_catalog(request: Request) -> dict | None:
    reader = getattr(request.app.state, "catalog_reader", None)
    if reader is None:
        return None
    try:
        return reader()
    except Exception:
        return None


def _serve_admin_ui() -> HTMLResponse:
    if not ADMIN_UI_PATH.is_file():
        raise HTTPException(status_code=503, detail="Admin interface is unavailable.")
    html = ADMIN_UI_PATH.read_text(encoding="utf-8")
    return HTMLResponse(
        html,
        headers={
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff",
            "Referrer-Policy": "same-origin",
        },
    )


@router.get("/admin", include_in_schema=False)
@router.get("/admin/", include_in_schema=False)
def admin_web_portal() -> HTMLResponse:
    return _serve_admin_ui()


@router.get("/v1/admin/me")
def admin_me(principal: Principal = Depends(current_principal)) -> dict:
    _, profile = _service().authorize_admin(principal)
    return {"admin": profile}


@router.get("/v1/admin/overview")
def admin_overview(
    request: Request,
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().overview(_safe_read_catalog(request), get_correlation_id())


@router.get("/v1/admin/accounts")
def admin_list_accounts(
    q: str = Query(default="", max_length=120),
    status: str = Query(default="all", max_length=32),
    role: str = Query(default="all", max_length=32),
    limit: int = Query(default=30, ge=1, le=100),
    offset: int = Query(default=0, ge=0, le=10000),
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().list_accounts(q=q, status=status, role=role, limit=limit, offset=offset)


@router.patch("/v1/admin/accounts/{account_id}/status")
def admin_update_account_status(
    account_id: UUID,
    body: AccountStatusBody,
    admin: Principal = Depends(require_admin),
) -> dict:
    return _service().update_account_status(admin, account_id, body.status)


@router.put("/v1/admin/accounts/{account_id}/roles")
def admin_update_account_roles(
    account_id: UUID,
    body: AccountRolesBody,
    admin: Principal = Depends(require_admin),
) -> dict:
    return _service().update_account_roles(admin, account_id, body.roles)


@router.post("/v1/admin/accounts/{account_id}/revoke-sessions")
def admin_revoke_account_sessions(
    account_id: UUID,
    admin: Principal = Depends(require_admin),
) -> dict:
    return _service().revoke_account_sessions(admin, account_id)


@router.get("/v1/admin/trips")
def admin_list_trips(
    q: str = Query(default="", max_length=120),
    scope: str = Query(default="all", max_length=24),
    lifecycle_state: str = Query(default="non_purged", max_length=24),
    limit: int = Query(default=30, ge=1, le=100),
    offset: int = Query(default=0, ge=0, le=10000),
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().list_trips(
        q=q, scope=scope, lifecycle_state=lifecycle_state, limit=limit, offset=offset
    )


@router.get("/v1/admin/trips/{trip_id}")
def admin_trip_detail(
    trip_id: UUID,
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().get_trip_detail(trip_id)


@router.post("/v1/admin/trips/{trip_id}/lifecycle")
def admin_trip_lifecycle(
    trip_id: UUID,
    body: TripLifecycleBody,
    admin: Principal = Depends(require_admin),
) -> dict:
    return _service().trip_lifecycle(admin, trip_id, body.action)


@router.get("/v1/admin/pois")
def admin_list_pois(
    request: Request,
    q: str = Query(default="", max_length=120),
    zone: str = Query(default="", max_length=48),
    category: str = Query(default="", max_length=48),
    status: str = Query(default="all", max_length=24),
    verified: bool | None = Query(default=None),
    limit: int = Query(default=40, ge=1, le=100),
    offset: int = Query(default=0, ge=0, le=10000),
    _admin: Principal = Depends(require_admin),
) -> dict:
    catalog = _safe_read_catalog(request)
    if catalog is None:
        raise HTTPException(status_code=503, detail="Catalog snapshot is temporarily unavailable.")
    return _service().list_pois(
        catalog,
        q=q,
        zone=zone,
        category=category,
        status=status,
        verified=verified,
        limit=limit,
        offset=offset,
    )


@router.get("/v1/admin/planning-requests")
def admin_list_planning_requests(
    status: str = Query(default="all", max_length=24),
    kind: str = Query(default="all", max_length=24),
    limit: int = Query(default=40, ge=1, le=100),
    offset: int = Query(default=0, ge=0, le=10000),
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().list_planning_requests(
        status=status, kind=kind, limit=limit, offset=offset
    )


@router.get("/v1/admin/expenses")
def admin_list_expenses(
    q: str = Query(default="", max_length=120),
    category: str = Query(default="all", max_length=32),
    limit: int = Query(default=40, ge=1, le=100),
    offset: int = Query(default=0, ge=0, le=10000),
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().list_expenses(q=q, category=category, limit=limit, offset=offset)


@router.get("/v1/admin/audit-logs")
def admin_list_audit_logs(
    category: str = Query(default="all", max_length=64),
    outcome: str = Query(default="all", max_length=32),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0, le=10000),
    _admin: Principal = Depends(require_admin),
) -> dict:
    return _service().list_audit_logs(
        category=category, outcome=outcome, limit=limit, offset=offset
    )
