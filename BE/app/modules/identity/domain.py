"""Identity domain values with no HTTP or database dependencies."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from ipaddress import ip_address
from uuid import UUID

_IP_MARKER = " · IP "


def normalize_client_ip(raw: str | None) -> str | None:
    if not raw:
        return None
    for part in raw.split(","):
        candidate = part.strip()
        if not candidate:
            continue
        try:
            parsed = ip_address(candidate)
        except ValueError:
            continue
        return "127.0.0.1" if str(parsed) == "::1" else str(parsed)
    return None


def format_device_label(device_label: str, client_ip: str | None = None) -> str:
    base = (device_label or "").strip() or "Thiết bị không tên"
    ip = normalize_client_ip(client_ip)
    if not ip or _IP_MARKER in base:
        return base[:120]
    suffix = f"{_IP_MARKER}{ip}"
    max_base = max(1, 120 - len(suffix))
    return f"{base[:max_base].rstrip()}{suffix}"


def split_device_label(device_label: str) -> tuple[str, str | None]:
    raw = (device_label or "").strip() or "Thiết bị không tên"
    if _IP_MARKER not in raw:
        return raw, None
    name, _, ip_part = raw.rpartition(_IP_MARKER)
    ip = normalize_client_ip(ip_part)
    if not ip:
        return raw, None
    return (name.strip() or "Thiết bị không tên"), ip


@dataclass(frozen=True)
class Principal:
    account_id: UUID
    session_id: UUID
    roles: frozenset[str]
    correlation_id: str

    def requires(self, *allowed: str) -> "Principal":
        if not self.roles.intersection(allowed):
            raise PermissionError("required role is missing")
        return self


def account_public(
    account,
    roles: list[str],
    session_count: int = 0,
    *,
    google_linked: bool = False,
) -> dict:
    return {
        "account_id": str(account.account_id),
        "email": account.email_normalized,
        "status": account.status,
        "verified_at": account.verified_at.isoformat() if account.verified_at else None,
        "roles": roles,
        "active_session_count": session_count,
        "google_linked": google_linked,
        "created_at": account.created_at.isoformat(),
    }


def session_public(session, *, current: bool = False) -> dict:
    device_name, ip = split_device_label(session.device_label)
    return {
        "session_id": str(session.session_id),
        "device_label": session.device_label,
        "device_name": device_name,
        "ip_address": ip,
        "client_kind": session.client_kind,
        "created_at": session.created_at.isoformat(),
        "last_seen_at": session.last_seen_at.isoformat(),
        "refresh_expires_at": session.refresh_expires_at.isoformat(),
        "current": current,
    }
