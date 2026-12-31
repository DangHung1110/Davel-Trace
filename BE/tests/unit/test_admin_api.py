"""Unit and API tests for the Davel-Trace Web Admin capability."""

from __future__ import annotations

from datetime import date, datetime, time, timezone
from decimal import Decimal
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from BE.app.core.config import Settings
from BE.app.db.base import Base
from BE.app.db.models import (
    AccountModel,
    ActiveTripSelectionModel,
    ExpenseEntryModel,
    PlanningRequestModel,
    RoleAssignmentModel,
    TravelerProfileModel,
    TripActivityModel,
    TripDayModel,
    TripModel,
)
from BE.app.db.session import clear_engine_cache, get_engine, session_scope
from BE.app.main import app
from BE.app.modules.admin import api as admin_api
from BE.app.modules.identity import api as identity_api
from BE.app.modules.identity import dependencies as identity_deps
from BE.app.modules.identity import service as identity_service
from BE.app.modules.identity.security import hash_password
from BE.app.modules.identity.service import IdentityService
from BE.app.modules.trip_groups.models import GroupMemberModel, GroupMessageModel, TripGroupModel


def _utc_now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


@pytest.fixture()
def admin_env(tmp_path, monkeypatch):
    db_url = f"sqlite:///{tmp_path / 'admin_test.db'}"
    clear_engine_cache()
    engine = get_engine(db_url)
    Base.metadata.create_all(engine)

    settings = Settings(
        app_mode="test",
        database_url=db_url,
        admin_bootstrap_emails="admin@davel.vn",
        snapshot_dir="BE/data/snapshots/danang-v2",
        _env_file=None,
    )
    monkeypatch.setattr(admin_api, "get_settings", lambda: settings)
    monkeypatch.setattr(identity_api, "get_settings", lambda: settings)
    monkeypatch.setattr(identity_deps, "get_settings", lambda: settings)
    # SQLite drops tzinfo on DateTime(timezone=True); normalize test clock to naive UTC.
    monkeypatch.setattr(identity_service, "now_utc", _utc_now)

    now = _utc_now()
    with session_scope(db_url) as session:
        admin_acc = AccountModel(
            email_normalized="admin@davel.vn",
            password_hash=hash_password("AdminPass123!"),
            status="active",
            verified_at=now,
        )
        traveler_acc = AccountModel(
            email_normalized="traveler@davel.vn",
            password_hash=hash_password("TravelerPass123!"),
            status="active",
            verified_at=now,
        )
        unverified_acc = AccountModel(
            email_normalized="pending@davel.vn",
            password_hash=hash_password("PendingPass123!"),
            status="unverified",
        )
        session.add_all([admin_acc, traveler_acc, unverified_acc])
        session.flush()

        session.add_all([
            RoleAssignmentModel(account_id=admin_acc.account_id, role="traveler"),
            RoleAssignmentModel(account_id=traveler_acc.account_id, role="traveler"),
            RoleAssignmentModel(account_id=unverified_acc.account_id, role="traveler"),
            TravelerProfileModel(account_id=admin_acc.account_id, display_name="Quản trị viên"),
            TravelerProfileModel(account_id=traveler_acc.account_id, display_name="Minh Anh"),
        ])

        personal_trip = TripModel(
            account_id=traveler_acc.account_id,
            title="Đà Nẵng cuối tuần",
            destination="da_nang",
            start_date=date(2026, 12, 31),
            end_date=date(2027, 1, 1),
            traveler_count=1,
            indicative_budget=Decimal("2500000"),
            day_start=time(8, 0),
            day_end=time(21, 0),
            profile_version=1,
            profile_snapshot={"display_name": "Minh Anh"},
        )
        group_trip = TripModel(
            account_id=traveler_acc.account_id,
            title="Nhóm bạn Sơn Trà",
            destination="da_nang",
            start_date=date(2027, 1, 2),
            end_date=date(2027, 1, 3),
            traveler_count=3,
            indicative_budget=Decimal("5000000"),
            day_start=time(8, 0),
            day_end=time(21, 0),
            profile_version=1,
            profile_snapshot={"display_name": "Minh Anh"},
        )
        session.add_all([personal_trip, group_trip])
        session.flush()

        day1 = TripDayModel(trip_id=personal_trip.trip_id, local_date=date(2026, 12, 31), position=0)
        session.add(day1)
        session.flush()
        session.add(
            TripActivityModel(
                day_id=day1.day_id,
                title="Cầu Rồng",
                kind="poi",
                start_time=time(9, 0),
                end_time=time(10, 30),
                estimated_cost=Decimal("0"),
                position=0,
            )
        )
        session.add(
            ActiveTripSelectionModel(account_id=traveler_acc.account_id, trip_id=personal_trip.trip_id)
        )
        session.add(
            ExpenseEntryModel(
                trip_id=personal_trip.trip_id,
                label="Mì Quảng Bà Mua",
                amount=Decimal("120000"),
                currency="VND",
                category="food",
                spent_at=now,
                created_by=traveler_acc.account_id,
            )
        )
        session.add(
            PlanningRequestModel(
                account_id=traveler_acc.account_id,
                trip_id=personal_trip.trip_id,
                request_kind="plan",
                idempotency_key=f"plan-{uuid4()}",
                request_fingerprint="a" * 64,
                trip_version=1,
                data_version="danang-v2",
                input_payload={},
                status="completed",
                target_count=3,
                returned_count=3,
                created_at=now,
                completed_at=now,
            )
        )
        session.add(TripGroupModel(trip_id=group_trip.trip_id))
        session.flush()
        member = GroupMemberModel(
            trip_id=group_trip.trip_id,
            account_id=traveler_acc.account_id,
            display_name="Minh Anh",
        )
        session.add(member)
        session.flush()
        session.add(
            GroupMessageModel(
                trip_id=group_trip.trip_id,
                member_id=member.id,
                kind="message",
                text="Hẹn nhau lúc 8h sáng nhé",
            )
        )

        ids = {
            "admin_id": str(admin_acc.account_id),
            "traveler_id": str(traveler_acc.account_id),
            "unverified_id": str(unverified_acc.account_id),
            "personal_trip_id": str(personal_trip.trip_id),
            "group_trip_id": str(group_trip.trip_id),
        }

    svc = IdentityService(settings)
    admin_login = svc.login("admin@davel.vn", "AdminPass123!", "Admin Browser", "web_admin", "cid-admin")
    traveler_login = svc.login("traveler@davel.vn", "TravelerPass123!", "Phone", "mobile", "cid-user")
    ids["admin_token"] = admin_login["access_token"]
    ids["traveler_token"] = traveler_login["access_token"]

    yield ids
    clear_engine_cache()


def test_admin_web_portal_serves_html() -> None:
    with TestClient(app) as client:
        res = client.get("/admin")
        assert res.status_code == 200
        assert "text/html" in res.headers["content-type"]
        assert res.headers["cache-control"] == "no-store"
        assert "Davel-Trace Admin" in res.text
        assert "/v1/admin/overview" in res.text

        slash = client.get("/admin/")
        assert slash.status_code == 200


def test_admin_rbac_bootstrap_and_rejection(admin_env) -> None:
    with TestClient(app) as client:
        # 1. Unauthenticated -> 401
        assert client.get("/v1/admin/overview").status_code == 401

        # 2. Regular traveler -> 403
        res_user = client.get(
            "/v1/admin/overview",
            headers={"Authorization": f"Bearer {admin_env['traveler_token']}"},
        )
        assert res_user.status_code == 403
        assert res_user.json()["error"] == "FORBIDDEN"

        # 3. Bootstrap admin auto-promoted cleanly on first /v1/admin/me call
        res_me = client.get(
            "/v1/admin/me",
            headers={"Authorization": f"Bearer {admin_env['admin_token']}"},
        )
        assert res_me.status_code == 200
        profile = res_me.json()["admin"]
        assert profile["email"] == "admin@davel.vn"
        assert "administrator" in profile["roles"]
        assert "password_hash" not in profile


def test_admin_overview_and_management_flows(admin_env) -> None:
    headers = {"Authorization": f"Bearer {admin_env['admin_token']}"}
    traveler_headers = {"Authorization": f"Bearer {admin_env['traveler_token']}"}

    with TestClient(app) as client:
        # Overview KPIs + catalog summary
        ov = client.get("/v1/admin/overview", headers=headers)
        assert ov.status_code == 200
        body = ov.json()
        assert body["metrics"]["accounts"]["total"] == 3
        assert body["metrics"]["accounts"]["admins"] == 1
        assert body["metrics"]["trips"]["total"] == 2
        assert body["metrics"]["trips"]["group_trips"] == 1
        assert body["metrics"]["trips"]["personal_trips"] == 1
        assert body["metrics"]["expenses"]["personal_total_vnd"] == 120000
        assert body["metrics"]["planning"]["completed"] == 1
        assert body["catalog"]["total"] > 0

        # Accounts list + search (no sensitive hashes)
        accs = client.get("/v1/admin/accounts?q=minh", headers=headers)
        assert accs.status_code == 200
        assert accs.json()["total"] == 1
        assert accs.json()["items"][0]["email"] == "traveler@davel.vn"
        assert "password_hash" not in accs.json()["items"][0]

        # Self-demotion & self-suspend blocked (409)
        demote_self = client.put(
            f"/v1/admin/accounts/{admin_env['admin_id']}/roles",
            headers=headers,
            json={"roles": ["traveler"]},
        )
        assert demote_self.status_code == 409

        suspend_self = client.patch(
            f"/v1/admin/accounts/{admin_env['admin_id']}/status",
            headers=headers,
            json={"status": "suspended"},
        )
        assert suspend_self.status_code == 409

        # Promote traveler -> data_curator + administrator, then demote back cleanly
        prom = client.put(
            f"/v1/admin/accounts/{admin_env['traveler_id']}/roles",
            headers=headers,
            json={"roles": ["data_curator", "administrator"]},
        )
        assert prom.status_code == 200
        assert set(prom.json()["roles"]) == {"traveler", "data_curator", "administrator"}

        demote_other = client.put(
            f"/v1/admin/accounts/{admin_env['traveler_id']}/roles",
            headers=headers,
            json={"roles": ["traveler"]},
        )
        assert demote_other.status_code == 200
        assert demote_other.json()["roles"] == ["traveler"]

        # Activate unverified account
        act = client.patch(
            f"/v1/admin/accounts/{admin_env['unverified_id']}/status",
            headers=headers,
            json={"status": "active"},
        )
        assert act.status_code == 200
        assert act.json()["status"] == "active"
        assert act.json()["verified_at"] is not None

        # Suspend traveler revokes their live session immediately
        susp = client.patch(
            f"/v1/admin/accounts/{admin_env['traveler_id']}/status",
            headers=headers,
            json={"status": "suspended"},
        )
        assert susp.status_code == 200
        assert susp.json()["status"] == "suspended"
        assert susp.json()["active_session_count"] == 0
        assert client.get("/v1/account/me", headers=traveler_headers).status_code == 401

        # Trips list (group filter) + detail + archive/restore/purge
        grp_trips = client.get("/v1/admin/trips?scope=group", headers=headers)
        assert grp_trips.status_code == 200
        assert grp_trips.json()["total"] == 1
        assert grp_trips.json()["items"][0]["is_group"] is True
        assert grp_trips.json()["items"][0]["message_count"] == 1

        detail = client.get(f"/v1/admin/trips/{admin_env['personal_trip_id']}", headers=headers)
        assert detail.status_code == 200
        assert detail.json()["days"][0]["activities"][0]["title"] == "Cầu Rồng"
        assert detail.json()["recent_expenses"][0]["amount_vnd"] == 120000

        arch = client.post(
            f"/v1/admin/trips/{admin_env['group_trip_id']}/lifecycle",
            headers=headers,
            json={"action": "archive"},
        )
        assert arch.status_code == 200
        assert arch.json()["lifecycle_state"] == "archived"

        rest = client.post(
            f"/v1/admin/trips/{admin_env['group_trip_id']}/lifecycle",
            headers=headers,
            json={"action": "restore"},
        )
        assert rest.status_code == 200
        assert rest.json()["lifecycle_state"] == "available"
        assert rest.json()["is_group"] is False

        purge = client.post(
            f"/v1/admin/trips/{admin_env['personal_trip_id']}/lifecycle",
            headers=headers,
            json={"action": "purge"},
        )
        assert purge.status_code == 200
        assert purge.json()["lifecycle_state"] == "purged"

        # POIs, planning requests, expenses, audit logs
        pois = client.get("/v1/admin/pois?limit=10", headers=headers)
        assert pois.status_code == 200
        assert pois.json()["total"] > 0

        plans = client.get("/v1/admin/planning-requests", headers=headers)
        assert plans.status_code == 200
        assert plans.json()["total"] == 1
        assert plans.json()["items"][0]["returned_count"] == 3

        exps = client.get("/v1/admin/expenses", headers=headers)
        assert exps.status_code == 200
        assert exps.json()["total"] == 1
        assert exps.json()["items"][0]["amount_vnd"] == 120000

        audits = client.get("/v1/admin/audit-logs", headers=headers)
        assert audits.status_code == 200
        cats = {item["category"] for item in audits.json()["items"]}
        assert "admin_bootstrap" in cats
        assert "admin_account_status" in cats
        assert "admin_trip_purge" in cats
