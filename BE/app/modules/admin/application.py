"""Pure application policies for Admin operations (no FastAPI/SQLAlchemy/infrastructure)."""

from __future__ import annotations

from typing import Any
from uuid import UUID

from BE.app.modules.admin.domain import (
    ADMIN_SETTABLE_STATUSES,
    ADMIN_TRIP_ACTIONS,
    ALLOWED_ROLES,
    build_catalog_summary,
    normalize_pagination,
    summarize_poi,
)


class AdminPolicyError(ValueError):
    def __init__(self, code: str, message: str, status: int = 400) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status = status


def validate_role_change(
    *,
    actor_id: UUID,
    target_id: UUID,
    requested_roles: list[str],
    target_is_admin: bool,
    active_admin_count: int,
) -> list[str]:
    normalized = sorted({str(role).strip().lower() for role in requested_roles if str(role).strip()})
    if not normalized:
        raise AdminPolicyError(
            "VALIDATION_ERROR",
            "Tài khoản phải có ít nhất một vai trò.",
            422,
        )
    invalid = [role for role in normalized if role not in ALLOWED_ROLES]
    if invalid:
        raise AdminPolicyError(
            "VALIDATION_ERROR",
            f"Vai trò không hợp lệ: {', '.join(invalid)}.",
            422,
        )
    if "traveler" not in normalized:
        normalized = sorted(set(normalized) | {"traveler"})

    removing_admin = target_is_admin and "administrator" not in normalized
    if removing_admin and actor_id == target_id:
        raise AdminPolicyError(
            "SELF_DEMOTION_FORBIDDEN",
            "Không thể tự gỡ quyền quản trị viên của chính mình.",
            409,
        )
    if removing_admin and active_admin_count <= 1:
        raise AdminPolicyError(
            "LAST_ADMIN_PROTECTED",
            "Hệ thống phải duy trì ít nhất một quản trị viên đang hoạt động.",
            409,
        )
    return normalized


def validate_status_change(
    *,
    actor_id: UUID,
    target_id: UUID,
    current_status: str,
    new_status: str,
    target_is_admin: bool,
    active_admin_count: int,
) -> str:
    clean_new = (new_status or "").strip().lower()
    if clean_new not in ADMIN_SETTABLE_STATUSES:
        raise AdminPolicyError(
            "VALIDATION_ERROR",
            "Trạng thái tài khoản quản trị chỉ hỗ trợ 'active' hoặc 'suspended'.",
            422,
        )
    if current_status in ("anonymized", "purged"):
        raise AdminPolicyError(
            "STATE_CONFLICT",
            "Không thể thay đổi trạng thái tài khoản đã bị xóa vĩnh viễn hoặc ẩn danh.",
            409,
        )
    if clean_new == "suspended":
        if actor_id == target_id:
            raise AdminPolicyError(
                "SELF_SUSPEND_FORBIDDEN",
                "Không thể tự khóa tài khoản của chính mình.",
                409,
            )
        if target_is_admin and current_status == "active" and active_admin_count <= 1:
            raise AdminPolicyError(
                "LAST_ADMIN_PROTECTED",
                "Không thể khóa quản trị viên hoạt động cuối cùng.",
                409,
            )
    return clean_new


def validate_trip_lifecycle_action(current_state: str, action: str) -> str:
    clean_action = (action or "").strip().lower()
    if clean_action not in ADMIN_TRIP_ACTIONS:
        raise AdminPolicyError(
            "VALIDATION_ERROR",
            "Thao tác không hợp lệ. Chỉ hỗ trợ archive, restore hoặc purge.",
            422,
        )
    if current_state == "purged" and clean_action != "purge":
        raise AdminPolicyError(
            "STATE_CONFLICT",
            "Chuyến đi đã bị xóa vĩnh viễn nên không thể thay đổi trạng thái.",
            409,
        )
    if clean_action == "archive" and current_state not in ("available", "archived"):
        raise AdminPolicyError(
            "STATE_CONFLICT",
            "Chỉ có thể lưu trữ chuyến đi đang hoạt động.",
            409,
        )
    if clean_action == "restore" and current_state not in ("archived", "deleted", "available"):
        raise AdminPolicyError(
            "STATE_CONFLICT",
            "Không thể khôi phục chuyến đi ở trạng thái hiện tại.",
            409,
        )
    return clean_action


def filter_pois(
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
    safe_limit, safe_offset = normalize_pagination(limit, offset, max_limit=100)
    rows = catalog.get("pois") or []
    needle = q.strip().lower()
    zone_filter = zone.strip().lower()
    cat_filter = category.strip().lower()
    status_filter = (status or "all").strip().lower()

    matched: list[dict[str, Any]] = []
    for row in rows:
        row_status = str(row.get("status") or "active").lower()
        if status_filter in ("active", "excluded") and row_status != status_filter:
            continue
        row_zone = str(row.get("zone") or "").lower()
        if zone_filter and row_zone != zone_filter:
            continue
        row_cat = str(row.get("cat") or row.get("category") or "").lower()
        if cat_filter and row_cat != cat_filter:
            continue
        if verified is not None and bool(row.get("verified")) is not verified:
            continue
        if needle:
            haystack = " ".join(
                str(row.get(field) or "")
                for field in ("name", "name_en", "poi_id", "type", "status_reason")
            ).lower()
            if needle not in haystack:
                continue
        matched.append(row)

    matched.sort(
        key=lambda item: (
            str(item.get("status") or "active") == "excluded",
            -(float(item["rating"]) if isinstance(item.get("rating"), (int, float)) else 0.0),
            str(item.get("name") or "").lower(),
        )
    )
    page = matched[safe_offset : safe_offset + safe_limit]
    return {
        "snapshot": str(catalog.get("snapshot") or ""),
        "total": len(matched),
        "limit": safe_limit,
        "offset": safe_offset,
        "items": [summarize_poi(row) for row in page],
        "summary": build_catalog_summary(catalog),
    }
