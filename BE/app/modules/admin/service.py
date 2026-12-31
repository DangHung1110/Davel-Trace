"""Transactional Admin service coordinating policy validation and persistence."""

from __future__ import annotations

from typing import Any
from uuid import UUID

from BE.app.core.config import Settings
from BE.app.core.health import build_readiness
from BE.app.db.models import AccountModel, TripModel
from BE.app.db.session import session_scope
from BE.app.modules.admin import application, infrastructure
from BE.app.modules.admin.domain import (
    ALLOWED_ROLES,
    build_catalog_summary,
    parse_bootstrap_emails,
)
from BE.app.modules.identity.domain import Principal
from BE.app.modules.identity.service import IdentityError


class AdminService:
    def __init__(self, settings: Settings) -> None:
        self.settings = settings
        self.bootstrap_emails = parse_bootstrap_emails(settings.admin_bootstrap_emails)

    def authorize_admin(self, principal: Principal) -> tuple[Principal, dict[str, Any]]:
        """Ensure principal holds active 'administrator' role (with bootstrap promotion)."""
        with session_scope(self.settings.database_url) as session:
            account, roles = infrastructure.ensure_bootstrap_admin(
                session,
                principal.account_id,
                self.bootstrap_emails,
                principal.correlation_id,
            )
            if account is None or account.status != "active":
                raise IdentityError(
                    "AUTHENTICATION_REQUIRED",
                    "Tài khoản không còn hoạt động. Vui lòng đăng nhập lại.",
                    401,
                )
            if "administrator" not in roles:
                raise IdentityError(
                    "FORBIDDEN",
                    "Tài khoản này không có quyền quản trị viên.",
                    403,
                )
            refreshed = Principal(
                account_id=principal.account_id,
                session_id=principal.session_id,
                roles=frozenset(roles),
                correlation_id=principal.correlation_id,
            )
            profile = infrastructure.serialize_account_row(session, account)
            return refreshed, profile

    def overview(self, catalog: dict[str, Any] | None, correlation_id: str) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            metrics = infrastructure.overview_metrics(session)
        readiness = build_readiness(self.settings, correlation_id=correlation_id)
        catalog_summary = (
            build_catalog_summary(catalog)
            if isinstance(catalog, dict)
            else {
                "snapshot": self.settings.snapshot_name,
                "total": 0,
                "active": 0,
                "excluded": 0,
                "verified": 0,
                "by_zone": [],
                "by_category": [],
            }
        )
        return {
            "readiness": readiness,
            "metrics": metrics,
            "catalog": catalog_summary,
            "allowed_roles": list(ALLOWED_ROLES),
        }

    def list_accounts(
        self,
        *,
        q: str = "",
        status: str = "",
        role: str = "",
        limit: int = 30,
        offset: int = 0,
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            return infrastructure.list_accounts(
                session, q=q, status=status, role=role, limit=limit, offset=offset
            )

    def update_account_status(
        self, actor: Principal, account_id: UUID, new_status: str
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            account = session.get(AccountModel, account_id)
            if account is None:
                raise IdentityError("NOT_FOUND", "Không tìm thấy tài khoản.", 404)
            target_roles = infrastructure.active_roles_for_account(session, account_id)
            active_admins = infrastructure.count_active_admins(session)
            try:
                validated = application.validate_status_change(
                    actor_id=actor.account_id,
                    target_id=account.account_id,
                    current_status=account.status,
                    new_status=new_status,
                    target_is_admin="administrator" in target_roles,
                    active_admin_count=active_admins,
                )
            except application.AdminPolicyError as exc:
                raise IdentityError(exc.code, exc.message, exc.status) from exc
            return infrastructure.apply_account_status(
                session,
                account=account,
                new_status=validated,
                actor_id=actor.account_id,
                actor_session_id=actor.session_id,
                correlation_id=actor.correlation_id,
            )

    def update_account_roles(
        self, actor: Principal, account_id: UUID, roles: list[str]
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            account = session.get(AccountModel, account_id)
            if account is None:
                raise IdentityError("NOT_FOUND", "Không tìm thấy tài khoản.", 404)
            target_roles = infrastructure.active_roles_for_account(session, account_id)
            active_admins = infrastructure.count_active_admins(session)
            try:
                validated = application.validate_role_change(
                    actor_id=actor.account_id,
                    target_id=account.account_id,
                    requested_roles=roles,
                    target_is_admin="administrator" in target_roles,
                    active_admin_count=active_admins,
                )
            except application.AdminPolicyError as exc:
                raise IdentityError(exc.code, exc.message, exc.status) from exc
            return infrastructure.apply_account_roles(
                session,
                account=account,
                new_roles=validated,
                actor_id=actor.account_id,
                actor_session_id=actor.session_id,
                correlation_id=actor.correlation_id,
            )

    def revoke_account_sessions(self, actor: Principal, account_id: UUID) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            account = session.get(AccountModel, account_id)
            if account is None:
                raise IdentityError("NOT_FOUND", "Không tìm thấy tài khoản.", 404)
            return infrastructure.revoke_account_sessions(
                session,
                account=account,
                actor_id=actor.account_id,
                actor_session_id=actor.session_id,
                correlation_id=actor.correlation_id,
            )

    def list_trips(
        self,
        *,
        q: str = "",
        scope: str = "all",
        lifecycle_state: str = "non_purged",
        limit: int = 30,
        offset: int = 0,
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            return infrastructure.list_trips(
                session,
                q=q,
                scope=scope,
                lifecycle_state=lifecycle_state,
                limit=limit,
                offset=offset,
            )

    def get_trip_detail(self, trip_id: UUID) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            detail = infrastructure.get_trip_detail(session, trip_id)
            if detail is None:
                raise IdentityError("NOT_FOUND", "Không tìm thấy chuyến đi.", 404)
            return detail

    def trip_lifecycle(self, actor: Principal, trip_id: UUID, action: str) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            trip = session.get(TripModel, trip_id)
            if trip is None:
                raise IdentityError("NOT_FOUND", "Không tìm thấy chuyến đi.", 404)
            try:
                validated = application.validate_trip_lifecycle_action(trip.lifecycle_state, action)
            except application.AdminPolicyError as exc:
                raise IdentityError(exc.code, exc.message, exc.status) from exc
            return infrastructure.apply_trip_lifecycle(
                session,
                trip=trip,
                action=validated,
                actor_id=actor.account_id,
                actor_session_id=actor.session_id,
                correlation_id=actor.correlation_id,
            )

    def list_pois(
        self,
        catalog: dict[str, Any],
        *,
        q: str = "",
        zone: str = "",
        category: str = "",
        status: str = "all",
        verified: bool | None = None,
        limit: int = 40,
        offset: int = 0,
    ) -> dict[str, Any]:
        return application.filter_pois(
            catalog,
            q=q,
            zone=zone,
            category=category,
            status=status,
            verified=verified,
            limit=limit,
            offset=offset,
        )

    def list_planning_requests(
        self,
        *,
        status: str = "all",
        kind: str = "all",
        limit: int = 40,
        offset: int = 0,
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            return infrastructure.list_planning_requests(
                session, status=status, kind=kind, limit=limit, offset=offset
            )

    def list_expenses(
        self,
        *,
        q: str = "",
        category: str = "all",
        limit: int = 40,
        offset: int = 0,
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            return infrastructure.list_expenses(
                session, q=q, category=category, limit=limit, offset=offset
            )

    def list_audit_logs(
        self,
        *,
        category: str = "all",
        outcome: str = "all",
        limit: int = 50,
        offset: int = 0,
    ) -> dict[str, Any]:
        with session_scope(self.settings.database_url) as session:
            return infrastructure.list_audit_logs(
                session, category=category, outcome=outcome, limit=limit, offset=offset
            )
