"""SQLAlchemy persistence queries for the Admin capability (no FastAPI/router imports)."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import UUID

from sqlalchemy import delete, func, inspect, or_, select, update
from sqlalchemy.orm import Session

from BE.app.db.models import (
    AccountLifecycleEventModel,
    AccountModel,
    ActiveItineraryVersionModel,
    ActiveTripSelectionModel,
    ExpenseEntryModel,
    IdentitySessionModel,
    ItineraryVersionModel,
    PlanningRequestModel,
    RoleAssignmentModel,
    SecurityAuditEventModel,
    TravelerProfileModel,
    TripActivityModel,
    TripDayModel,
    TripLifecycleEventModel,
    TripModel,
)
from BE.app.modules.admin.domain import normalize_pagination
from BE.app.modules.identity.provider_models import GoogleIdentityModel
from BE.app.modules.trip_groups.models import (
    GroupExpenseModel,
    GroupMemberModel,
    GroupMessageModel,
    TripGroupModel,
)


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _iso(value: datetime | None) -> str | None:
    if value is None:
        return None
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc).isoformat()
    return value.isoformat()


def _elapsed_seconds(start: datetime | None, end: datetime | None) -> float | None:
    if start is None or end is None:
        return None
    s = start.replace(tzinfo=timezone.utc) if start.tzinfo is None else start
    e = end.replace(tzinfo=timezone.utc) if end.tzinfo is None else end
    return round(max(0.0, (e - s).total_seconds()), 2)


def _has_table(session: Session, table_name: str) -> bool:
    bind = session.get_bind()
    if bind is None:
        return False
    return inspect(bind).has_table(table_name)


def active_roles_for_account(session: Session, account_id: UUID) -> list[str]:
    rows = session.scalars(
        select(RoleAssignmentModel.role)
        .where(
            RoleAssignmentModel.account_id == account_id,
            RoleAssignmentModel.revoked_at.is_(None),
        )
        .order_by(RoleAssignmentModel.role)
    )
    return list(rows)


def ensure_bootstrap_admin(
    session: Session,
    account_id: UUID,
    bootstrap_emails: frozenset[str],
    correlation_id: str,
) -> tuple[AccountModel | None, list[str]]:
    """Return (account, active_roles), idempotently promoting configured bootstrap admins."""
    account = session.get(AccountModel, account_id)
    if account is None:
        return None, []
    roles = active_roles_for_account(session, account_id)
    if (
        "administrator" not in roles
        and account.status == "active"
        and account.email_normalized.lower() in bootstrap_emails
    ):
        now = _utc_now()
        existing = session.scalar(
            select(RoleAssignmentModel).where(
                RoleAssignmentModel.account_id == account_id,
                RoleAssignmentModel.role == "administrator",
            )
        )
        if existing is None:
            session.add(
                RoleAssignmentModel(
                    account_id=account_id,
                    role="administrator",
                    granted_at=now,
                    granted_by=account_id,
                )
            )
        else:
            existing.revoked_at = None
            existing.granted_at = now
            existing.granted_by = account_id
        session.add(
            SecurityAuditEventModel(
                account_id=account_id,
                category="admin_bootstrap",
                outcome="success",
                correlation_id=correlation_id,
                metadata_json={"email": account.email_normalized},
            )
        )
        session.flush()
        roles = active_roles_for_account(session, account_id)
    return account, roles


def count_active_admins(session: Session) -> int:
    return int(
        session.scalar(
            select(func.count(func.distinct(RoleAssignmentModel.account_id)))
            .join(AccountModel, AccountModel.account_id == RoleAssignmentModel.account_id)
            .where(
                RoleAssignmentModel.role == "administrator",
                RoleAssignmentModel.revoked_at.is_(None),
                AccountModel.status == "active",
            )
        )
        or 0
    )


def overview_metrics(session: Session) -> dict[str, Any]:
    now = _utc_now()
    cutoff_24h = now - timedelta(hours=24)

    account_status_rows = session.execute(
        select(AccountModel.status, func.count()).group_by(AccountModel.status)
    ).all()
    acc_by_status = {status: int(cnt) for status, cnt in account_status_rows}
    total_accounts = sum(acc_by_status.values())
    active_admins = count_active_admins(session)
    google_linked = 0
    if _has_table(session, "google_identities"):
        google_linked = int(
            session.scalar(select(func.count()).select_from(GoogleIdentityModel)) or 0
        )

    active_sessions = int(
        session.scalar(
            select(func.count())
            .select_from(IdentitySessionModel)
            .where(
                IdentitySessionModel.revoked_at.is_(None),
                IdentitySessionModel.refresh_expires_at > now,
            )
        )
        or 0
    )

    trip_state_rows = session.execute(
        select(TripModel.lifecycle_state, func.count()).group_by(TripModel.lifecycle_state)
    ).all()
    trips_by_state = {state: int(cnt) for state, cnt in trip_state_rows}
    total_trips = sum(trips_by_state.values())

    has_groups = _has_table(session, "trip_groups")
    group_trips = 0
    active_group_members = 0
    group_messages = 0
    group_expense_count = 0
    group_expense_vnd = 0
    if has_groups:
        group_trips = int(
            session.scalar(
                select(func.count())
                .select_from(TripGroupModel)
                .join(TripModel, TripModel.trip_id == TripGroupModel.trip_id)
                .where(TripModel.lifecycle_state != "purged")
            )
            or 0
        )
        active_group_members = int(
            session.scalar(
                select(func.count())
                .select_from(GroupMemberModel)
                .where(GroupMemberModel.active.is_(True))
            )
            or 0
        )
        group_messages = int(
            session.scalar(select(func.count()).select_from(GroupMessageModel)) or 0
        )
        group_expense_count = int(
            session.scalar(
                select(func.count())
                .select_from(GroupExpenseModel)
                .where(
                    GroupExpenseModel.deleted_at.is_(None),
                    GroupExpenseModel.kind == "expense",
                )
            )
            or 0
        )
        group_expense_vnd = int(
            session.scalar(
                select(func.coalesce(func.sum(GroupExpenseModel.amount_vnd), 0)).where(
                    GroupExpenseModel.deleted_at.is_(None),
                    GroupExpenseModel.kind == "expense",
                )
            )
            or 0
        )

    personal_expense_count = int(
        session.scalar(select(func.count()).select_from(ExpenseEntryModel)) or 0
    )
    personal_expense_vnd = int(
        session.scalar(select(func.coalesce(func.sum(ExpenseEntryModel.amount), 0))) or 0
    )

    plan_status_rows = session.execute(
        select(PlanningRequestModel.status, func.count()).group_by(PlanningRequestModel.status)
    ).all()
    plans_by_status = {status: int(cnt) for status, cnt in plan_status_rows}
    total_plan_requests = sum(plans_by_status.values())
    itinerary_versions = int(
        session.scalar(select(func.count()).select_from(ItineraryVersionModel)) or 0
    )
    active_plans = int(
        session.scalar(select(func.count()).select_from(ActiveItineraryVersionModel)) or 0
    )

    total_audit = int(
        session.scalar(select(func.count()).select_from(SecurityAuditEventModel)) or 0
    )
    audit_24h = int(
        session.scalar(
            select(func.count())
            .select_from(SecurityAuditEventModel)
            .where(SecurityAuditEventModel.occurred_at >= cutoff_24h)
        )
        or 0
    )

    recent_rows = session.execute(
        select(SecurityAuditEventModel, AccountModel.email_normalized)
        .outerjoin(AccountModel, AccountModel.account_id == SecurityAuditEventModel.account_id)
        .order_by(SecurityAuditEventModel.occurred_at.desc())
        .limit(8)
    ).all()
    recent_activity = [
        {
            "audit_id": str(event.audit_id),
            "category": event.category,
            "outcome": event.outcome,
            "email": email or "Hệ thống / Ẩn danh",
            "occurred_at": _iso(event.occurred_at),
            "metadata": event.metadata_json or {},
        }
        for event, email in recent_rows
    ]

    non_purged_trips = total_trips - trips_by_state.get("purged", 0)
    return {
        "accounts": {
            "total": total_accounts,
            "active": acc_by_status.get("active", 0),
            "suspended": acc_by_status.get("suspended", 0),
            "unverified": acc_by_status.get("unverified", 0),
            "deletion_pending": acc_by_status.get("deletion_pending", 0),
            "admins": active_admins,
            "google_linked": google_linked,
        },
        "sessions": {"active": active_sessions},
        "trips": {
            "total": non_purged_trips,
            "all_records": total_trips,
            "available": trips_by_state.get("available", 0),
            "archived": trips_by_state.get("archived", 0),
            "deleted": trips_by_state.get("deleted", 0),
            "purged": trips_by_state.get("purged", 0),
            "group_trips": group_trips,
            "personal_trips": max(0, non_purged_trips - group_trips),
        },
        "groups": {
            "total": group_trips,
            "active_members": active_group_members,
            "messages": group_messages,
            "group_expense_count": group_expense_count,
            "group_expense_vnd": group_expense_vnd,
        },
        "expenses": {
            "personal_count": personal_expense_count,
            "personal_total_vnd": personal_expense_vnd,
            "group_count": group_expense_count,
            "group_total_vnd": group_expense_vnd,
            "combined_total_vnd": personal_expense_vnd + group_expense_vnd,
        },
        "planning": {
            "total_requests": total_plan_requests,
            "completed": plans_by_status.get("completed", 0),
            "failed": plans_by_status.get("failed", 0),
            "running": plans_by_status.get("running", 0),
            "itinerary_versions": itinerary_versions,
            "active_plans": active_plans,
        },
        "audit": {
            "total_events": total_audit,
            "events_24h": audit_24h,
        },
        "recent_activity": recent_activity,
    }


def serialize_account_row(
    session: Session,
    account: AccountModel,
    display_name: str | None = None,
) -> dict[str, Any]:
    now = _utc_now()
    roles = active_roles_for_account(session, account.account_id)
    active_session_count = int(
        session.scalar(
            select(func.count())
            .select_from(IdentitySessionModel)
            .where(
                IdentitySessionModel.account_id == account.account_id,
                IdentitySessionModel.revoked_at.is_(None),
                IdentitySessionModel.refresh_expires_at > now,
            )
        )
        or 0
    )
    trip_count = int(
        session.scalar(
            select(func.count())
            .select_from(TripModel)
            .where(
                TripModel.account_id == account.account_id,
                TripModel.lifecycle_state != "purged",
            )
        )
        or 0
    )
    google_linked = False
    if _has_table(session, "google_identities"):
        google_linked = (
            session.scalar(
                select(GoogleIdentityModel.subject).where(
                    GoogleIdentityModel.account_id == account.account_id
                )
            )
            is not None
        )
    if display_name is None:
        profile = session.get(TravelerProfileModel, account.account_id)
        display_name = profile.display_name if profile else ""
    return {
        "account_id": str(account.account_id),
        "email": account.email_normalized,
        "display_name": display_name or "",
        "status": account.status,
        "roles": roles,
        "google_linked": google_linked,
        "active_session_count": active_session_count,
        "trip_count": trip_count,
        "verified_at": _iso(account.verified_at),
        "created_at": _iso(account.created_at),
        "updated_at": _iso(account.updated_at),
        "version": account.version,
    }


def list_accounts(
    session: Session,
    *,
    q: str = "",
    status: str = "",
    role: str = "",
    limit: int = 30,
    offset: int = 0,
) -> dict[str, Any]:
    safe_limit, safe_offset = normalize_pagination(limit, offset, max_limit=100)
    query = select(AccountModel, TravelerProfileModel.display_name).outerjoin(
        TravelerProfileModel, TravelerProfileModel.account_id == AccountModel.account_id
    )
    needle = q.strip().lower()
    if needle:
        query = query.where(
            or_(
                func.lower(AccountModel.email_normalized).contains(needle),
                func.lower(func.coalesce(TravelerProfileModel.display_name, "")).contains(needle),
            )
        )
    clean_status = status.strip().lower()
    if clean_status and clean_status != "all":
        query = query.where(AccountModel.status == clean_status)
    clean_role = role.strip().lower()
    if clean_role and clean_role != "all":
        role_subq = select(RoleAssignmentModel.account_id).where(
            RoleAssignmentModel.role == clean_role,
            RoleAssignmentModel.revoked_at.is_(None),
        )
        query = query.where(AccountModel.account_id.in_(role_subq))

    total = int(session.scalar(select(func.count()).select_from(query.subquery())) or 0)
    rows = session.execute(
        query.order_by(AccountModel.created_at.desc(), AccountModel.account_id)
        .limit(safe_limit)
        .offset(safe_offset)
    ).all()
    items = [serialize_account_row(session, account, display_name) for account, display_name in rows]
    return {"total": total, "limit": safe_limit, "offset": safe_offset, "items": items}


def apply_account_status(
    session: Session,
    *,
    account: AccountModel,
    new_status: str,
    actor_id: UUID,
    actor_session_id: UUID,
    correlation_id: str,
) -> dict[str, Any]:
    now = _utc_now()
    previous = account.status
    account.status = new_status
    if new_status == "active":
        if account.verified_at is None:
            account.verified_at = now
        account.deletion_requested_at = None
        account.purge_after = None
    elif new_status == "suspended":
        session.execute(
            update(IdentitySessionModel)
            .where(
                IdentitySessionModel.account_id == account.account_id,
                IdentitySessionModel.revoked_at.is_(None),
            )
            .values(revoked_at=now, revoke_reason="admin_suspended")
        )
    account.updated_at = now
    account.version += 1
    session.add(
        AccountLifecycleEventModel(
            account_id=account.account_id,
            subject_ref=str(account.account_id),
            event_type=f"admin_status_{new_status}",
            correlation_id=correlation_id,
            metadata_json={"from": previous, "to": new_status, "actor_id": str(actor_id)},
        )
    )
    session.add(
        SecurityAuditEventModel(
            account_id=actor_id,
            session_id=actor_session_id,
            category="admin_account_status",
            outcome="success",
            correlation_id=correlation_id,
            metadata_json={
                "target_account_id": str(account.account_id),
                "target_email": account.email_normalized,
                "from": previous,
                "to": new_status,
            },
        )
    )
    session.flush()
    return serialize_account_row(session, account)


def apply_account_roles(
    session: Session,
    *,
    account: AccountModel,
    new_roles: list[str],
    actor_id: UUID,
    actor_session_id: UUID,
    correlation_id: str,
) -> dict[str, Any]:
    now = _utc_now()
    desired = set(new_roles)
    existing_rows = list(
        session.scalars(
            select(RoleAssignmentModel).where(
                RoleAssignmentModel.account_id == account.account_id
            )
        )
    )
    previous_roles = sorted(row.role for row in existing_rows if row.revoked_at is None)
    by_role = {row.role: row for row in existing_rows}

    for role_name in desired:
        row = by_role.get(role_name)
        if row is None:
            session.add(
                RoleAssignmentModel(
                    account_id=account.account_id,
                    role=role_name,
                    granted_at=now,
                    granted_by=actor_id,
                )
            )
        elif row.revoked_at is not None:
            row.revoked_at = None
            row.granted_at = now
            row.granted_by = actor_id

    for role_name, row in by_role.items():
        if role_name not in desired and row.revoked_at is None:
            row.revoked_at = now

    account.updated_at = now
    account.version += 1
    session.add(
        SecurityAuditEventModel(
            account_id=actor_id,
            session_id=actor_session_id,
            category="admin_account_roles",
            outcome="success",
            correlation_id=correlation_id,
            metadata_json={
                "target_account_id": str(account.account_id),
                "target_email": account.email_normalized,
                "before": previous_roles,
                "after": sorted(desired),
            },
        )
    )
    session.flush()
    return serialize_account_row(session, account)


def revoke_account_sessions(
    session: Session,
    *,
    account: AccountModel,
    actor_id: UUID,
    actor_session_id: UUID,
    correlation_id: str,
) -> dict[str, Any]:
    now = _utc_now()
    result = session.execute(
        update(IdentitySessionModel)
        .where(
            IdentitySessionModel.account_id == account.account_id,
            IdentitySessionModel.revoked_at.is_(None),
        )
        .values(revoked_at=now, revoke_reason="admin_revoked")
    )
    revoked_count = int(result.rowcount or 0)
    session.add(
        SecurityAuditEventModel(
            account_id=actor_id,
            session_id=actor_session_id,
            category="admin_revoke_sessions",
            outcome="success",
            correlation_id=correlation_id,
            metadata_json={
                "target_account_id": str(account.account_id),
                "target_email": account.email_normalized,
                "revoked_count": revoked_count,
            },
        )
    )
    session.flush()
    return {
        "account_id": str(account.account_id),
        "email": account.email_normalized,
        "revoked_count": revoked_count,
    }


def _serialize_trip_summary(
    session: Session,
    trip: TripModel,
    owner_email: str,
    owner_name: str | None,
    has_groups: bool,
) -> dict[str, Any]:
    is_group = False
    member_count = 0
    message_count = 0
    group_expense_vnd = 0
    if has_groups:
        grp = session.get(TripGroupModel, trip.trip_id)
        if grp is not None:
            is_group = True
            member_count = int(
                session.scalar(
                    select(func.count())
                    .select_from(GroupMemberModel)
                    .where(
                        GroupMemberModel.trip_id == trip.trip_id,
                        GroupMemberModel.active.is_(True),
                    )
                )
                or 0
            )
            message_count = int(
                session.scalar(
                    select(func.count())
                    .select_from(GroupMessageModel)
                    .where(GroupMessageModel.trip_id == trip.trip_id)
                )
                or 0
            )
            group_expense_vnd = int(
                session.scalar(
                    select(func.coalesce(func.sum(GroupExpenseModel.amount_vnd), 0)).where(
                        GroupExpenseModel.trip_id == trip.trip_id,
                        GroupExpenseModel.deleted_at.is_(None),
                        GroupExpenseModel.kind == "expense",
                    )
                )
                or 0
            )

    personal_expense_count = int(
        session.scalar(
            select(func.count())
            .select_from(ExpenseEntryModel)
            .where(ExpenseEntryModel.trip_id == trip.trip_id)
        )
        or 0
    )
    personal_expense_vnd = int(
        session.scalar(
            select(func.coalesce(func.sum(ExpenseEntryModel.amount), 0)).where(
                ExpenseEntryModel.trip_id == trip.trip_id
            )
        )
        or 0
    )
    planning_request_count = int(
        session.scalar(
            select(func.count())
            .select_from(PlanningRequestModel)
            .where(PlanningRequestModel.trip_id == trip.trip_id)
        )
        or 0
    )
    active_link = session.get(ActiveItineraryVersionModel, trip.trip_id)
    active_version_ordinal = None
    if active_link is not None:
        version_row = session.get(ItineraryVersionModel, active_link.version_id)
        active_version_ordinal = version_row.ordinal if version_row else None

    return {
        "trip_id": str(trip.trip_id),
        "title": trip.title,
        "destination": trip.destination,
        "owner_account_id": str(trip.account_id),
        "owner_email": owner_email,
        "owner_name": owner_name or "",
        "start_date": trip.start_date.isoformat(),
        "end_date": trip.end_date.isoformat(),
        "traveler_count": trip.traveler_count,
        "indicative_budget": float(trip.indicative_budget) if trip.indicative_budget is not None else None,
        "currency": trip.currency,
        "lifecycle_state": trip.lifecycle_state,
        "progress_state": trip.progress_state,
        "review_state": trip.review_state,
        "is_group": is_group,
        "member_count": member_count,
        "message_count": message_count,
        "expense_count": personal_expense_count,
        "expense_total_vnd": personal_expense_vnd + group_expense_vnd,
        "planning_request_count": planning_request_count,
        "active_version_ordinal": active_version_ordinal,
        "created_at": _iso(trip.created_at),
        "updated_at": _iso(trip.updated_at),
    }


def list_trips(
    session: Session,
    *,
    q: str = "",
    scope: str = "all",
    lifecycle_state: str = "non_purged",
    limit: int = 30,
    offset: int = 0,
) -> dict[str, Any]:
    safe_limit, safe_offset = normalize_pagination(limit, offset, max_limit=100)
    has_groups = _has_table(session, "trip_groups")
    query = (
        select(TripModel, AccountModel.email_normalized, TravelerProfileModel.display_name)
        .join(AccountModel, AccountModel.account_id == TripModel.account_id)
        .outerjoin(TravelerProfileModel, TravelerProfileModel.account_id == TripModel.account_id)
    )
    needle = q.strip().lower()
    if needle:
        query = query.where(
            or_(
                func.lower(TripModel.title).contains(needle),
                func.lower(AccountModel.email_normalized).contains(needle),
                func.lower(func.coalesce(TravelerProfileModel.display_name, "")).contains(needle),
            )
        )
    clean_state = (lifecycle_state or "non_purged").strip().lower()
    if clean_state == "non_purged":
        query = query.where(TripModel.lifecycle_state != "purged")
    elif clean_state in ("available", "archived", "deleted", "purged"):
        query = query.where(TripModel.lifecycle_state == clean_state)

    clean_scope = (scope or "all").strip().lower()
    if has_groups and clean_scope == "group":
        query = query.where(TripModel.trip_id.in_(select(TripGroupModel.trip_id)))
    elif has_groups and clean_scope == "personal":
        query = query.where(TripModel.trip_id.notin_(select(TripGroupModel.trip_id)))

    total = int(session.scalar(select(func.count()).select_from(query.subquery())) or 0)
    rows = session.execute(
        query.order_by(TripModel.updated_at.desc(), TripModel.trip_id)
        .limit(safe_limit)
        .offset(safe_offset)
    ).all()
    items = [
        _serialize_trip_summary(session, trip, email, display_name, has_groups)
        for trip, email, display_name in rows
    ]
    return {"total": total, "limit": safe_limit, "offset": safe_offset, "items": items}


def get_trip_detail(session: Session, trip_id: UUID) -> dict[str, Any] | None:
    row = session.execute(
        select(TripModel, AccountModel.email_normalized, TravelerProfileModel.display_name)
        .join(AccountModel, AccountModel.account_id == TripModel.account_id)
        .outerjoin(TravelerProfileModel, TravelerProfileModel.account_id == TripModel.account_id)
        .where(TripModel.trip_id == trip_id)
    ).first()
    if row is None:
        return None
    trip, owner_email, owner_name = row
    has_groups = _has_table(session, "trip_groups")
    summary = _serialize_trip_summary(session, trip, owner_email, owner_name, has_groups)

    days = list(
        session.scalars(
            select(TripDayModel)
            .where(TripDayModel.trip_id == trip.trip_id)
            .order_by(TripDayModel.position)
        )
    )
    days_payload = []
    for day in days:
        activities = list(
            session.scalars(
                select(TripActivityModel)
                .where(TripActivityModel.day_id == day.day_id)
                .order_by(TripActivityModel.position)
            )
        )
        days_payload.append(
            {
                "date": day.local_date.isoformat(),
                "position": day.position,
                "activities": [
                    {
                        "title": item.title,
                        "kind": item.kind,
                        "start_time": item.start_time.isoformat() if item.start_time else None,
                        "end_time": item.end_time.isoformat() if item.end_time else None,
                        "estimated_cost": float(item.estimated_cost)
                        if item.estimated_cost is not None
                        else None,
                        "status": item.progress_state,
                    }
                    for item in activities
                ],
            }
        )

    members_payload: list[dict[str, Any]] = []
    if has_groups and summary["is_group"]:
        members = session.scalars(
            select(GroupMemberModel)
            .where(GroupMemberModel.trip_id == trip.trip_id)
            .order_by(GroupMemberModel.created_at)
        )
        members_payload = [
            {
                "member_id": str(m.id),
                "display_name": m.display_name,
                "active": bool(m.active),
                "is_guest": bool(m.is_guest),
                "is_owner": m.account_id == trip.account_id,
            }
            for m in members
        ]

    expenses = session.scalars(
        select(ExpenseEntryModel)
        .where(ExpenseEntryModel.trip_id == trip.trip_id)
        .order_by(ExpenseEntryModel.spent_at.desc())
        .limit(15)
    )
    expenses_payload = [
        {
            "expense_id": str(exp.expense_id),
            "label": exp.label,
            "category": exp.category,
            "amount_vnd": int(exp.amount),
            "spent_at": _iso(exp.spent_at),
        }
        for exp in expenses
    ]

    return {
        **summary,
        "notes": trip.notes,
        "day_start": trip.day_start.isoformat(),
        "day_end": trip.day_end.isoformat(),
        "preferred_transport": trip.preferred_transport,
        "days": days_payload,
        "group_members": members_payload,
        "recent_expenses": expenses_payload,
    }


def _detach_trip_group(session: Session, trip_id: UUID) -> None:
    if not _has_table(session, "trip_groups"):
        return
    grp = session.get(TripGroupModel, trip_id)
    if grp is not None:
        session.delete(grp)
        session.flush()
    else:
        session.execute(delete(TripGroupModel).where(TripGroupModel.trip_id == trip_id))


def apply_trip_lifecycle(
    session: Session,
    *,
    trip: TripModel,
    action: str,
    actor_id: UUID,
    actor_session_id: UUID,
    correlation_id: str,
) -> dict[str, Any]:
    now = _utc_now()
    previous_state = trip.lifecycle_state
    if action == "archive":
        trip.lifecycle_state = "archived"
        trip.archived_at = now
    elif action == "restore":
        trip.lifecycle_state = "available"
        trip.archived_at = None
        trip.deleted_at = None
        trip.purge_after = None
        _detach_trip_group(session, trip.trip_id)
    elif action == "purge":
        trip.lifecycle_state = "purged"
        trip.deleted_at = trip.deleted_at or now
        trip.purge_after = now
        _detach_trip_group(session, trip.trip_id)

    if action in ("archive", "purge"):
        selection = session.scalar(
            select(ActiveTripSelectionModel).where(ActiveTripSelectionModel.trip_id == trip.trip_id)
        )
        if selection is not None:
            selection.trip_id = None
            selection.version += 1
            selection.updated_at = now

    trip.version += 1
    trip.updated_at = now
    session.add(
        TripLifecycleEventModel(
            trip_id=trip.trip_id,
            account_id=actor_id,
            event_type=f"admin_{action}",
            outcome="success",
            correlation_id=correlation_id,
            metadata_json={"from": previous_state, "to": trip.lifecycle_state},
        )
    )
    session.add(
        SecurityAuditEventModel(
            account_id=actor_id,
            session_id=actor_session_id,
            category=f"admin_trip_{action}",
            outcome="success",
            correlation_id=correlation_id,
            metadata_json={
                "trip_id": str(trip.trip_id),
                "trip_title": trip.title,
                "from": previous_state,
                "to": trip.lifecycle_state,
            },
        )
    )
    session.flush()
    owner = session.get(AccountModel, trip.account_id)
    profile = session.get(TravelerProfileModel, trip.account_id)
    return _serialize_trip_summary(
        session,
        trip,
        owner.email_normalized if owner else "",
        profile.display_name if profile else "",
        _has_table(session, "trip_groups"),
    )


def list_planning_requests(
    session: Session,
    *,
    status: str = "all",
    kind: str = "all",
    limit: int = 40,
    offset: int = 0,
) -> dict[str, Any]:
    safe_limit, safe_offset = normalize_pagination(limit, offset, max_limit=100)
    query = (
        select(PlanningRequestModel, TripModel.title, AccountModel.email_normalized)
        .join(TripModel, TripModel.trip_id == PlanningRequestModel.trip_id)
        .join(AccountModel, AccountModel.account_id == PlanningRequestModel.account_id)
    )
    clean_status = (status or "all").strip().lower()
    if clean_status in ("running", "completed", "failed"):
        query = query.where(PlanningRequestModel.status == clean_status)
    clean_kind = (kind or "all").strip().lower()
    if clean_kind in ("plan", "replan"):
        query = query.where(PlanningRequestModel.request_kind == clean_kind)

    total = int(session.scalar(select(func.count()).select_from(query.subquery())) or 0)
    rows = session.execute(
        query.order_by(PlanningRequestModel.created_at.desc())
        .limit(safe_limit)
        .offset(safe_offset)
    ).all()
    items = [
        {
            "request_id": str(req.request_id),
            "trip_id": str(req.trip_id),
            "trip_title": trip_title,
            "owner_email": owner_email,
            "request_kind": req.request_kind,
            "status": req.status,
            "target_count": req.target_count,
            "returned_count": req.returned_count,
            "shortage_reason": req.shortage_reason,
            "failure_code": req.failure_code,
            "data_version": req.data_version,
            "duration_seconds": _elapsed_seconds(req.created_at, req.completed_at),
            "created_at": _iso(req.created_at),
            "completed_at": _iso(req.completed_at),
        }
        for req, trip_title, owner_email in rows
    ]
    return {"total": total, "limit": safe_limit, "offset": safe_offset, "items": items}


def list_expenses(
    session: Session,
    *,
    q: str = "",
    category: str = "all",
    limit: int = 40,
    offset: int = 0,
) -> dict[str, Any]:
    safe_limit, safe_offset = normalize_pagination(limit, offset, max_limit=100)
    query = (
        select(ExpenseEntryModel, TripModel.title, AccountModel.email_normalized)
        .join(TripModel, TripModel.trip_id == ExpenseEntryModel.trip_id)
        .join(AccountModel, AccountModel.account_id == TripModel.account_id)
    )
    needle = q.strip().lower()
    if needle:
        query = query.where(
            or_(
                func.lower(ExpenseEntryModel.label).contains(needle),
                func.lower(TripModel.title).contains(needle),
                func.lower(AccountModel.email_normalized).contains(needle),
            )
        )
    clean_cat = (category or "all").strip().lower()
    if clean_cat and clean_cat != "all":
        query = query.where(ExpenseEntryModel.category == clean_cat)

    total = int(session.scalar(select(func.count()).select_from(query.subquery())) or 0)
    rows = session.execute(
        query.order_by(ExpenseEntryModel.spent_at.desc(), ExpenseEntryModel.expense_id)
        .limit(safe_limit)
        .offset(safe_offset)
    ).all()
    cat_totals = session.execute(
        select(
            ExpenseEntryModel.category,
            func.count(),
            func.coalesce(func.sum(ExpenseEntryModel.amount), 0),
        ).group_by(ExpenseEntryModel.category)
    ).all()
    by_category = [
        {"category": cat, "count": int(cnt), "total_vnd": int(total_vnd)}
        for cat, cnt, total_vnd in sorted(cat_totals, key=lambda item: int(item[2]), reverse=True)
    ]
    items = [
        {
            "expense_id": str(exp.expense_id),
            "trip_id": str(exp.trip_id),
            "trip_title": trip_title,
            "owner_email": owner_email,
            "label": exp.label,
            "category": exp.category,
            "amount_vnd": int(exp.amount),
            "currency": exp.currency,
            "notes": exp.notes,
            "spent_at": _iso(exp.spent_at),
        }
        for exp, trip_title, owner_email in rows
    ]
    return {
        "total": total,
        "limit": safe_limit,
        "offset": safe_offset,
        "by_category": by_category,
        "items": items,
    }


def list_audit_logs(
    session: Session,
    *,
    category: str = "all",
    outcome: str = "all",
    limit: int = 50,
    offset: int = 0,
) -> dict[str, Any]:
    safe_limit, safe_offset = normalize_pagination(limit, offset, max_limit=100)
    query = select(SecurityAuditEventModel, AccountModel.email_normalized).outerjoin(
        AccountModel, AccountModel.account_id == SecurityAuditEventModel.account_id
    )
    clean_cat = (category or "all").strip().lower()
    if clean_cat and clean_cat != "all":
        query = query.where(func.lower(SecurityAuditEventModel.category) == clean_cat)
    clean_outcome = (outcome or "all").strip().lower()
    if clean_outcome and clean_outcome != "all":
        query = query.where(func.lower(SecurityAuditEventModel.outcome) == clean_outcome)

    total = int(session.scalar(select(func.count()).select_from(query.subquery())) or 0)
    rows = session.execute(
        query.order_by(SecurityAuditEventModel.occurred_at.desc())
        .limit(safe_limit)
        .offset(safe_offset)
    ).all()
    items = [
        {
            "audit_id": str(event.audit_id),
            "account_id": str(event.account_id) if event.account_id else None,
            "email": email or "Hệ thống / Ẩn danh",
            "category": event.category,
            "outcome": event.outcome,
            "correlation_id": event.correlation_id,
            "metadata": event.metadata_json or {},
            "occurred_at": _iso(event.occurred_at),
        }
        for event, email in rows
    ]
    return {"total": total, "limit": safe_limit, "offset": safe_offset, "items": items}
