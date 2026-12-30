"""Identity transaction orchestration over the PostgreSQL adapter."""

from __future__ import annotations

import hashlib
import json
from collections import defaultdict
from threading import RLock
from datetime import datetime, timedelta, timezone
from uuid import UUID, uuid4

from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError

from BE.app.core.config import Settings
from BE.app.db.models import (
    AccountLifecycleEventModel,
    AccountModel,
    BudgetRevisionModel,
    ExpenseAuditEventModel,
    ExpenseEntryModel,
    ExportRequestModel,
    IdentitySessionModel,
    OneTimeActionModel,
    PasswordHistoryModel,
    RoleAssignmentModel,
    SecurityAuditEventModel,
    TravelerProfileModel,
    TripActivityModel,
    TripDayModel,
    TripModel,
)
from BE.app.db.session import session_scope
from BE.app.modules.identity.delivery import send_identity_email
from BE.app.modules.identity.domain import (
    Principal,
    account_public,
    format_device_label,
    session_public,
)
from BE.app.modules.identity.infrastructure import IdentityRepository
from BE.app.modules.identity.provider_models import GoogleIdentityModel
from BE.app.modules.identity.security import (
    hash_password,
    new_secret,
    normalize_email,
    secret_hash,
    validate_password,
    verify_password,
)


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


def _owned_product_export(session, account_id: UUID) -> dict:
    """Serialize durable profile/trip data without importing product modules."""
    profile = session.get(TravelerProfileModel, account_id)
    profile_payload = None
    if profile:
        profile_payload = {
            "display_name": profile.display_name,
            "party_type": profile.party_type,
            "trip_purpose": profile.trip_purpose,
            "pace": profile.pace,
            "fitness": profile.fitness,
            "spending_style": profile.spending_style,
            "food_preferences": list(profile.food_preferences),
            "preferred_activities": list(profile.preferred_activities),
            "usual_transport": list(profile.usual_transport),
            "must_avoid": list(profile.must_avoid),
            "allergies": list(profile.allergies),
            "accessibility_needs": list(profile.accessibility_needs),
            "version": profile.version,
            "created_at": profile.created_at.isoformat(),
            "updated_at": profile.updated_at.isoformat(),
        }
    trips_payload = []
    trips = session.scalars(select(TripModel).where(
        TripModel.account_id == account_id
    ).order_by(TripModel.created_at, TripModel.trip_id))
    for trip in trips:
        days_payload = []
        days = session.scalars(select(TripDayModel).where(
            TripDayModel.trip_id == trip.trip_id
        ).order_by(TripDayModel.position))
        for day in days:
            activities = session.scalars(select(TripActivityModel).where(
                TripActivityModel.day_id == day.day_id
            ).order_by(TripActivityModel.position))
            days_payload.append({
                "id": str(day.day_id),
                "date": day.local_date.isoformat(),
                "position": day.position,
                "version": day.version,
                "activities": [{
                    "id": str(item.activity_id),
                    "kind": item.kind,
                    "poi_id": item.poi_id,
                    "title": item.title,
                    "start_time": item.start_time.isoformat() if item.start_time else None,
                    "end_time": item.end_time.isoformat() if item.end_time else None,
                    "duration_minutes": item.duration_minutes,
                    "estimated_cost": str(item.estimated_cost) if item.estimated_cost is not None else None,
                    "currency": item.currency,
                    "progress_state": item.progress_state,
                    "position": item.position,
                    "notes": item.notes,
                    "version": item.version,
                } for item in activities],
            })
        expenses = list(session.scalars(select(ExpenseEntryModel).where(
            ExpenseEntryModel.trip_id == trip.trip_id
        ).order_by(ExpenseEntryModel.spent_at, ExpenseEntryModel.expense_id)))
        budget_revisions = list(session.scalars(select(BudgetRevisionModel).where(
            BudgetRevisionModel.trip_id == trip.trip_id
        ).order_by(BudgetRevisionModel.changed_at, BudgetRevisionModel.revision_id)))
        expense_audit = list(session.scalars(select(ExpenseAuditEventModel).where(
            ExpenseAuditEventModel.trip_id == trip.trip_id
        ).order_by(ExpenseAuditEventModel.occurred_at, ExpenseAuditEventModel.event_id)))
        trips_payload.append({
            "id": str(trip.trip_id),
            "title": trip.title,
            "destination": trip.destination,
            "start_date": trip.start_date.isoformat(),
            "end_date": trip.end_date.isoformat(),
            "traveler_count": trip.traveler_count,
            "lifecycle_state": trip.lifecycle_state,
            "indicative_budget": str(trip.indicative_budget) if trip.indicative_budget is not None else None,
            "currency": trip.currency,
            "preferred_transport": trip.preferred_transport,
            "day_start": trip.day_start.isoformat(),
            "day_end": trip.day_end.isoformat(),
            "notes": trip.notes,
            "profile_snapshot": trip.profile_snapshot,
            "preference_overrides": trip.preference_overrides,
            "version": trip.version,
            "created_at": trip.created_at.isoformat(),
            "updated_at": trip.updated_at.isoformat(),
            "days": days_payload,
            "expenses": [{
                "id": str(item.expense_id),
                "day_id": str(item.day_id) if item.day_id else None,
                "activity_id": str(item.activity_id) if item.activity_id else None,
                "label": item.label,
                "amount_vnd": int(item.amount),
                "currency": item.currency,
                "category": item.category,
                "spent_at": item.spent_at.isoformat(),
                "notes": item.notes,
                "version": item.version,
                "created_at": item.created_at.isoformat(),
                "updated_at": item.updated_at.isoformat(),
            } for item in expenses],
            "budget_revisions": [{
                "id": str(item.revision_id),
                "previous_amount_vnd": int(item.previous_amount) if item.previous_amount is not None else None,
                "new_amount_vnd": int(item.new_amount),
                "currency": item.currency,
                "reason": item.reason,
                "changed_at": item.changed_at.isoformat(),
            } for item in budget_revisions],
            "expense_audit": [{
                "id": str(item.event_id),
                "expense_id": str(item.expense_id) if item.expense_id else None,
                "event_type": item.event_type,
                "before": item.before_payload,
                "after": item.after_payload,
                "occurred_at": item.occurred_at.isoformat(),
            } for item in expense_audit],
        })
    return {"profile": profile_payload, "trips": trips_payload}


class _RateLimiter:
    """Small-process limiter for the student demo; production can replace the port."""

    def __init__(self) -> None:
        self._events: dict[tuple[str, str], list[datetime]] = defaultdict(list)
        self._lock = RLock()

    def check(self, purpose: str, subject: str, limit: int, minutes: int) -> None:
        cutoff = now_utc() - timedelta(minutes=minutes)
        key = (purpose, secret_hash(subject))
        with self._lock:
            events = [item for item in self._events[key] if item > cutoff]
            self._events[key] = events
            if len(events) >= limit:
                raise IdentityError("RATE_LIMITED", "Bạn thao tác quá nhanh. Hãy thử lại sau.", 429)

    def record(self, purpose: str, subject: str) -> None:
        key = (purpose, secret_hash(subject))
        with self._lock:
            self._events[key].append(now_utc())

    def require(self, purpose: str, subject: str, limit: int, minutes: int) -> None:
        cutoff = now_utc() - timedelta(minutes=minutes)
        key = (purpose, secret_hash(subject))
        with self._lock:
            events = [item for item in self._events[key] if item > cutoff]
            if len(events) >= limit:
                self._events[key] = events
                raise IdentityError("RATE_LIMITED", "Bạn thao tác quá nhanh. Hãy thử lại sau.", 429)
            events.append(now_utc())
            self._events[key] = events


_rate_limiter = _RateLimiter()
_login_idempotency: dict[str, tuple[datetime, UUID, dict]] = {}
_login_idempotency_lock = RLock()


class IdentityError(Exception):
    def __init__(self, code: str, message: str, status: int) -> None:
        super().__init__(message)
        self.code, self.message, self.status = code, message, status


class IdentityService:
    def __init__(self, settings: Settings) -> None:
        if not settings.database_url:
            raise IdentityError("DATABASE_UNAVAILABLE", "Cơ sở dữ liệu chưa được cấu hình.", 503)
        self.settings = settings

    def _audit(self, session, category: str, outcome: str, correlation_id: str,
               account_id=None, session_id=None, metadata: dict | None = None) -> None:
        session.add(SecurityAuditEventModel(
            account_id=account_id, session_id=session_id, category=category,
            outcome=outcome, correlation_id=correlation_id,
            metadata_json=metadata or {},
        ))

    def _lifecycle(self, session, account: AccountModel, event: str,
                   correlation_id: str) -> None:
        session.add(AccountLifecycleEventModel(
            account_id=account.account_id,
            subject_ref=secret_hash(str(account.account_id)),
            event_type=event,
            correlation_id=correlation_id,
            metadata_json={},
        ))

    def _issue_action(self, session, account: AccountModel, purpose: str,
                      correlation_id: str) -> str:
        now = now_utc()
        session.execute(update(OneTimeActionModel).where(
            OneTimeActionModel.account_id == account.account_id,
            OneTimeActionModel.purpose == purpose,
            OneTimeActionModel.used_at.is_(None),
            OneTimeActionModel.superseded_at.is_(None),
        ).values(superseded_at=now))
        token = new_secret()
        expiry = now + (
            timedelta(hours=self.settings.identity_verification_ttl_hours)
            if purpose == "verify_email"
            else timedelta(minutes=self.settings.identity_recovery_ttl_minutes)
        )
        delivery = send_identity_email(self.settings, account.email_normalized,
                                       purpose, token, expiry)
        session.add(OneTimeActionModel(
            account_id=account.account_id, purpose=purpose,
            token_hash=secret_hash(token), expires_at=expiry,
            delivery_status=delivery, correlation_id=correlation_id,
            superseded_at=now if delivery != "sent" else None,
        ))
        return delivery

    def register(self, email: str, password: str, terms_accepted: bool,
                 correlation_id: str) -> dict:
        try:
            normalized = normalize_email(email)
        except ValueError as exc:
            raise IdentityError("VALIDATION_ERROR", "Địa chỉ email chưa hợp lệ.", 422) from exc
        if not terms_accepted:
            raise IdentityError("VALIDATION_ERROR", "Bạn cần đồng ý điều khoản.", 422)
        try:
            encoded = hash_password(password)
        except ValueError as exc:
            raise IdentityError("VALIDATION_ERROR", str(exc), 422) from exc
        try:
            with session_scope(self.settings.database_url) as session:
                if IdentityRepository(session).account_by_email(normalized):
                    raise IdentityError("CONFLICT", "Email đã được sử dụng.", 409)
                account = AccountModel(
                    email_normalized=normalized,
                    password_hash=encoded,
                    consented_at=now_utc(),
                )
                session.add(account)
                session.flush()
                session.add(RoleAssignmentModel(account_id=account.account_id, role="traveler"))
                delivery = self._issue_action(session, account, "verify_email", correlation_id)
                self._lifecycle(session, account, "registered", correlation_id)
                self._audit(session, "registration", "success", correlation_id, account.account_id)
                return {**account_public(account, ["traveler"]), "delivery_status": delivery}
        except IntegrityError as exc:
            raise IdentityError("CONFLICT", "Email đã được sử dụng.", 409) from exc

    def resend_verification(self, email: str, correlation_id: str) -> dict:
        try:
            normalized = normalize_email(email)
        except ValueError as exc:
            raise IdentityError("VALIDATION_ERROR", "Địa chỉ email chưa hợp lệ.", 422) from exc
        _rate_limiter.require("verification_resend", normalized, 3, 15)
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account_by_email(normalized, lock=True)
            if account and account.status == "unverified":
                self._issue_action(session, account, "verify_email", correlation_id)
            return {"message": "Yêu cầu đã được tiếp nhận. Nếu tài khoản hợp lệ, hãy kiểm tra email hoặc thử lại sau."}

    def confirm_verification(self, token: str, correlation_id: str) -> dict:
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            action = repo.usable_action(token, "verify_email", now_utc())
            if not action:
                raise IdentityError("ACTION_INVALID", "Mã xác thực không hợp lệ hoặc đã hết hạn.", 400)
            account = repo.account(action.account_id, lock=True)
            if not account:
                raise IdentityError("ACTION_INVALID", "Mã xác thực không hợp lệ hoặc đã hết hạn.", 400)
            action.used_at = now_utc()
            if account.status == "unverified":
                account.status = "active"
                account.verified_at = now_utc()
                account.updated_at = now_utc()
                account.version += 1
                self._lifecycle(session, account, "verified", correlation_id)
                self._audit(session, "verification", "success", correlation_id, account.account_id)
            return account_public(account, repo.roles(account.account_id))

    def _new_session(self, session, account: AccountModel, device_label: str,
                     client_kind: str, family_id=None, *,
                     client_ip: str | None = None,
                     replace_same_device: bool = False) -> tuple[IdentitySessionModel, str, str]:
        access, refresh = new_secret(), new_secret()
        now = now_utc()
        normalized_label = format_device_label(device_label, client_ip)
        normalized_kind = (client_kind.strip() or "unknown")[:32]
        if replace_same_device:
            session.execute(update(IdentitySessionModel).where(
                IdentitySessionModel.account_id == account.account_id,
                IdentitySessionModel.revoked_at.is_(None),
                IdentitySessionModel.client_kind == normalized_kind,
                IdentitySessionModel.device_label == normalized_label,
            ).values(revoked_at=now, revoke_reason="replaced_same_device"))
        record = IdentitySessionModel(
            account_id=account.account_id,
            family_id=family_id or uuid4(),
            access_hash=secret_hash(access), refresh_hash=secret_hash(refresh),
            access_expires_at=now + timedelta(minutes=self.settings.identity_access_ttl_minutes),
            refresh_expires_at=now + timedelta(days=self.settings.identity_refresh_ttl_days),
            device_label=normalized_label,
            client_kind=normalized_kind, last_seen_at=now,
        )
        session.add(record)
        session.flush()
        return record, access, refresh

    def _has_google_identity(self, session, account_id: UUID) -> bool:
        return session.scalar(select(GoogleIdentityModel.subject).where(
            GoogleIdentityModel.account_id == account_id
        )) is not None

    def _session_payload(self, account, roles, record, access, refresh,
                         *, google_linked: bool = False) -> dict:
        return {
            "account": account_public(account, roles, google_linked=google_linked),
            "access_token": access,
            "refresh_token": refresh,
            "token_type": "bearer",
            "access_expires_at": record.access_expires_at.isoformat(),
            "refresh_expires_at": record.refresh_expires_at.isoformat(),
        }

    def login(self, email: str, password: str, device_label: str,
              client_kind: str, correlation_id: str,
              idempotency_key: str | None = None,
              client_ip: str | None = None) -> dict:
        try:
            normalized = normalize_email(email)
        except ValueError:
            normalized = "invalid@example.invalid"
        _rate_limiter.check("login", normalized, 5, 15)
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account_by_email(normalized)
            if not account or not verify_password(password, account.password_hash):
                _rate_limiter.record("login", normalized)
                self._audit(session, "login", "denied", correlation_id)
                session.commit()
                raise IdentityError("INVALID_CREDENTIALS", "Email hoặc mật khẩu không đúng.", 401)
            if account.status != "active":
                _rate_limiter.record("login", normalized)
                self._audit(session, "login", "ineligible", correlation_id, account.account_id)
                session.commit()
                raise IdentityError("ACCOUNT_NOT_ELIGIBLE", "Tài khoản chưa sẵn sàng đăng nhập.", 403)
            cache_key = f"{account.account_id}:{idempotency_key}" if idempotency_key else None
            now = now_utc()
            if cache_key:
                with _login_idempotency_lock:
                    cached = _login_idempotency.get(cache_key)
                if cached and cached[0] > now:
                    live = session.get(IdentitySessionModel, cached[1])
                    if live and live.revoked_at is None and live.access_expires_at > now:
                        return cached[2]
            record, access, refresh = self._new_session(
                session, account, device_label, client_kind,
                client_ip=client_ip, replace_same_device=True,
            )
            roles = repo.roles(account.account_id)
            self._audit(session, "login", "success", correlation_id,
                        account.account_id, record.session_id)
            payload = self._session_payload(
                account, roles, record, access, refresh,
                google_linked=self._has_google_identity(session, account.account_id),
            )
            if cache_key:
                with _login_idempotency_lock:
                    expired = [k for k, (exp, _, _) in _login_idempotency.items() if exp <= now]
                    for k in expired:
                        _login_idempotency.pop(k, None)
                    _login_idempotency[cache_key] = (
                        now + timedelta(minutes=5), record.session_id, payload,
                    )
            return payload

    def refresh(self, refresh_token: str, correlation_id: str) -> dict:
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            old = repo.session_by_refresh(refresh_token)
            now = now_utc()
            if old and old.rotated_at:
                session.execute(update(IdentitySessionModel).where(
                    IdentitySessionModel.family_id == old.family_id,
                    IdentitySessionModel.revoked_at.is_(None),
                ).values(revoked_at=now, revoke_reason="refresh_replay"))
                # Persist replay revocation before raising: session_scope rolls
                # back exceptions, which otherwise leaves the rotated family active.
                session.commit()
                raise IdentityError("AUTHENTICATION_REQUIRED", "Phiên đăng nhập không còn hợp lệ.", 401)
            if not old or old.revoked_at or old.refresh_expires_at <= now:
                raise IdentityError("AUTHENTICATION_REQUIRED", "Phiên đăng nhập không còn hợp lệ.", 401)
            account = repo.account(old.account_id)
            if not account or account.status != "active":
                raise IdentityError("AUTHENTICATION_REQUIRED", "Phiên đăng nhập không còn hợp lệ.", 401)
            old.rotated_at = now
            old.revoked_at = now
            old.revoke_reason = "rotated"
            record, access, refresh = self._new_session(
                session, account, old.device_label, old.client_kind, old.family_id
            )
            self._audit(session, "refresh", "success", correlation_id,
                        account.account_id, record.session_id)
            return self._session_payload(
                account, repo.roles(account.account_id), record, access, refresh,
                google_linked=self._has_google_identity(session, account.account_id),
            )

    def principal(self, access_token: str, correlation_id: str) -> Principal:
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            record = repo.session_by_access(access_token)
            now = now_utc()
            if not record or record.revoked_at or record.access_expires_at <= now:
                raise IdentityError("AUTHENTICATION_REQUIRED", "Bạn cần đăng nhập lại.", 401)
            account = repo.account(record.account_id)
            if not account or account.status != "active":
                raise IdentityError("AUTHENTICATION_REQUIRED", "Bạn cần đăng nhập lại.", 401)
            record.last_seen_at = now
            return Principal(account.account_id, record.session_id,
                             frozenset(repo.roles(account.account_id)), correlation_id)

    def me(self, principal: Principal) -> dict:
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account(principal.account_id)
            count = session.scalar(select(func.count()).select_from(IdentitySessionModel).where(
                IdentitySessionModel.account_id == principal.account_id,
                IdentitySessionModel.revoked_at.is_(None),
                IdentitySessionModel.refresh_expires_at > now_utc(),
            )) or 0
            return account_public(
                account,
                repo.roles(account.account_id),
                count,
                google_linked=self._has_google_identity(session, account.account_id),
            )

    def change_password(
        self, principal: Principal, current_password: str, new_password: str
    ) -> None:
        try:
            validate_password(new_password)
        except ValueError as exc:
            raise IdentityError("VALIDATION_ERROR", str(exc), 422) from exc
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account(principal.account_id, lock=True)
            if not account or account.status != "active":
                raise IdentityError("AUTHENTICATION_REQUIRED", "Bạn cần đăng nhập lại.", 401)
            if self._has_google_identity(session, account.account_id):
                raise IdentityError(
                    "GOOGLE_ACCOUNT_PASSWORD_MANAGED",
                    "Tài khoản đăng nhập bằng Google quản lý mật khẩu trực tiếp qua Google.",
                    409,
                )
            if not verify_password(current_password, account.password_hash):
                self._audit(session, "password_change", "denied",
                            principal.correlation_id, principal.account_id,
                            principal.session_id)
                session.commit()
                raise IdentityError("INVALID_CREDENTIALS", "Mật khẩu hiện tại không đúng.", 401)
            if verify_password(new_password, account.password_hash):
                raise IdentityError("VALIDATION_ERROR", "Mật khẩu mới phải khác mật khẩu hiện tại.", 422)
            now = now_utc()
            session.add(PasswordHistoryModel(account_id=account.account_id,
                                             password_hash=account.password_hash))
            account.password_hash = hash_password(new_password)
            account.updated_at = now
            account.version += 1
            session.execute(update(IdentitySessionModel).where(
                IdentitySessionModel.account_id == account.account_id,
                IdentitySessionModel.session_id != principal.session_id,
                IdentitySessionModel.revoked_at.is_(None),
            ).values(revoked_at=now, revoke_reason="password_change"))
            self._lifecycle(session, account, "password_changed", principal.correlation_id)
            self._audit(session, "password_change", "success",
                        principal.correlation_id, principal.account_id,
                        principal.session_id)

    def sessions(self, principal: Principal) -> list[dict]:
        with session_scope(self.settings.database_url) as session:
            rows = list(session.scalars(select(IdentitySessionModel).where(
                IdentitySessionModel.account_id == principal.account_id,
                IdentitySessionModel.revoked_at.is_(None),
                IdentitySessionModel.refresh_expires_at > now_utc(),
            ).order_by(IdentitySessionModel.created_at.desc())))
            return [session_public(row, current=row.session_id == principal.session_id) for row in rows]

    def revoke(self, principal: Principal, session_id: UUID | None = None,
               *, others: bool = False, all_sessions: bool = False) -> None:
        with session_scope(self.settings.database_url) as session:
            statement = update(IdentitySessionModel).where(
                IdentitySessionModel.account_id == principal.account_id,
                IdentitySessionModel.revoked_at.is_(None),
            )
            if session_id:
                statement = statement.where(IdentitySessionModel.session_id == session_id)
            elif others:
                statement = statement.where(IdentitySessionModel.session_id != principal.session_id)
            elif not all_sessions:
                statement = statement.where(IdentitySessionModel.session_id == principal.session_id)
            session.execute(statement.values(revoked_at=now_utc(), revoke_reason="user_logout"))
            self._audit(session, "session_revocation", "success",
                        principal.correlation_id, principal.account_id,
                        principal.session_id)

    def request_recovery(self, email: str, correlation_id: str,
                         purpose: str = "recover_password") -> dict:
        try:
            normalized = normalize_email(email)
        except ValueError as exc:
            raise IdentityError("VALIDATION_ERROR", "Địa chỉ email chưa hợp lệ.", 422) from exc
        _rate_limiter.require(purpose, normalized, 3, 15)
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account_by_email(normalized, lock=True)
            now = now_utc()
            eligible = account and (
                (purpose == "recover_password" and account.status == "active") or
                (
                    purpose == "cancel_deletion"
                    and account.status == "deletion_pending"
                    and (account.purge_after is None or account.purge_after > now)
                )
            )
            if eligible:
                self._issue_action(session, account, purpose, correlation_id)
                self._audit(session, purpose, "requested", correlation_id, account.account_id)
            return {"message": "Yêu cầu đã được tiếp nhận. Nếu tài khoản hợp lệ, hãy kiểm tra email hoặc thử lại sau."}

    def confirm_recovery(self, token: str, new_password: str,
                         correlation_id: str) -> None:
        try:
            validate_password(new_password)
        except ValueError as exc:
            raise IdentityError("VALIDATION_ERROR", str(exc), 422) from exc
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            action = repo.usable_action(token, "recover_password", now_utc())
            if not action:
                raise IdentityError("ACTION_INVALID", "Mã khôi phục không hợp lệ hoặc đã hết hạn.", 400)
            account = repo.account(action.account_id, lock=True)
            if not account or account.status != "active":
                raise IdentityError("ACTION_INVALID", "Mã khôi phục không hợp lệ hoặc đã hết hạn.", 400)
            if verify_password(new_password, account.password_hash):
                raise IdentityError("VALIDATION_ERROR", "Mật khẩu mới phải khác mật khẩu hiện tại.", 422)
            session.add(PasswordHistoryModel(account_id=account.account_id,
                                             password_hash=account.password_hash))
            account.password_hash = hash_password(new_password)
            account.updated_at = now_utc()
            account.version += 1
            action.used_at = now_utc()
            session.execute(update(OneTimeActionModel).where(
                OneTimeActionModel.account_id == account.account_id,
                OneTimeActionModel.used_at.is_(None),
            ).values(superseded_at=now_utc()))
            session.execute(update(IdentitySessionModel).where(
                IdentitySessionModel.account_id == account.account_id,
                IdentitySessionModel.revoked_at.is_(None),
            ).values(revoked_at=now_utc(), revoke_reason="password_reset"))
            self._lifecycle(session, account, "password_reset", correlation_id)
            self._audit(session, "password_recovery", "success", correlation_id,
                        account.account_id)

    def create_export(self, principal: Principal) -> dict:
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account(principal.account_id)
            payload = {
                "schema_version": 1,
                "account": account_public(account, repo.roles(account.account_id)),
                "product_data": _owned_product_export(session, account.account_id),
                "exported_at": now_utc().isoformat(),
            }
            canonical = json.dumps(payload, sort_keys=True, ensure_ascii=False).encode("utf-8")
            export = ExportRequestModel(
                account_id=account.account_id, status="ready", payload=payload,
                checksum=hashlib.sha256(canonical).hexdigest(), ready_at=now_utc(),
                expires_at=now_utc() + timedelta(days=7),
                correlation_id=principal.correlation_id,
            )
            session.add(export)
            session.flush()
            self._audit(session, "account_export", "success",
                        principal.correlation_id, principal.account_id,
                        principal.session_id)
            return self.export(principal, export.export_id, session=session)

    def confirm_current_password(self, principal: Principal, password: str) -> None:
        with session_scope(self.settings.database_url) as session:
            account = IdentityRepository(session).account(principal.account_id)
            if not account or not verify_password(password, account.password_hash):
                self._audit(session, "recent_auth", "denied", principal.correlation_id,
                            principal.account_id, principal.session_id)
                session.commit()
                raise IdentityError("INVALID_CREDENTIALS", "Mật khẩu không đúng.", 401)

    def export(self, principal: Principal, export_id: UUID, session=None) -> dict:
        if session is None:
            with session_scope(self.settings.database_url) as own:
                return self.export(principal, export_id, session=own)
        record = session.scalar(select(ExportRequestModel).where(
            ExportRequestModel.export_id == export_id,
            ExportRequestModel.account_id == principal.account_id,
        ))
        if not record:
            raise IdentityError("NOT_FOUND", "Không tìm thấy bản xuất dữ liệu.", 404)
        if record.expires_at and record.expires_at <= now_utc():
            raise IdentityError("EXPORT_EXPIRED", "Bản xuất dữ liệu đã hết hạn.", 410)
        return {
            "export_id": str(record.export_id), "status": record.status,
            "checksum": record.checksum,
            "created_at": record.created_at.isoformat(),
            "expires_at": record.expires_at.isoformat() if record.expires_at else None,
            "payload": record.payload,
        }

    def request_deletion(self, principal: Principal, current_password: str,
                         confirmation: str) -> None:
        if confirmation != "XÓA TÀI KHOẢN":
            raise IdentityError("VALIDATION_ERROR", "Cụm từ xác nhận chưa đúng.", 422)
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            account = repo.account(principal.account_id, lock=True)
            if not verify_password(current_password, account.password_hash):
                raise IdentityError("INVALID_CREDENTIALS", "Mật khẩu không đúng.", 401)
            now = now_utc()
            account.status = "deletion_pending"
            account.deletion_requested_at = now
            account.purge_after = now + timedelta(days=30)
            account.updated_at = now
            account.version += 1
            session.execute(update(IdentitySessionModel).where(
                IdentitySessionModel.account_id == account.account_id,
                IdentitySessionModel.revoked_at.is_(None),
            ).values(revoked_at=now, revoke_reason="account_deletion"))
            self._lifecycle(session, account, "deletion_requested", principal.correlation_id)
            self._audit(session, "account_deletion", "success",
                        principal.correlation_id, account.account_id,
                        principal.session_id)

    def cancel_deletion(self, token: str, correlation_id: str) -> dict:
        with session_scope(self.settings.database_url) as session:
            repo = IdentityRepository(session)
            action = repo.usable_action(token, "cancel_deletion", now_utc())
            if not action:
                raise IdentityError("ACTION_INVALID", "Mã khôi phục không hợp lệ hoặc đã hết hạn.", 400)
            account = repo.account(action.account_id, lock=True)
            now = now_utc()
            if (
                not account
                or account.status != "deletion_pending"
                or (account.purge_after is not None and account.purge_after <= now)
            ):
                raise IdentityError("ACTION_INVALID", "Mã khôi phục không hợp lệ hoặc đã hết hạn.", 400)
            action.used_at = now_utc()
            account.status = "active"
            account.deletion_requested_at = None
            account.purge_after = None
            account.updated_at = now_utc()
            account.version += 1
            self._lifecycle(session, account, "deletion_cancelled", correlation_id)
            self._audit(session, "deletion_cancelled", "success", correlation_id,
                        account.account_id)
            return account_public(account, repo.roles(account.account_id))
