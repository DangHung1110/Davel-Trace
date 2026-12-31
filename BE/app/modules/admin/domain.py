"""Pure domain rules and serializers for the Admin capability (framework-free)."""

from __future__ import annotations

from typing import Any

ALLOWED_ROLES: tuple[str, ...] = ("traveler", "data_curator", "administrator")
ADMIN_SETTABLE_STATUSES: tuple[str, ...] = ("active", "suspended")
ADMIN_TRIP_ACTIONS: tuple[str, ...] = ("archive", "restore", "purge")

ZONE_LABELS: dict[str, str] = {
    "trung_tam": "Trung tâm Đà Nẵng",
    "son_tra_my_khe": "Sơn Trà – Mỹ Khê",
    "ngu_hanh_son": "Ngũ Hành Sơn",
    "hai_van_lien_chieu": "Hải Vân – Liên Chiểu",
    "ba_na_tay": "Bà Nà – Phía Tây",
    "hoi_an": "Hội An",
}

CATEGORY_LABELS: dict[str, str] = {
    "restaurant": "Ẩm thực / Nhà hàng",
    "cafe": "Cà phê",
    "attraction": "Điểm tham quan",
    "beach": "Bãi biển",
    "temple": "Chùa / Tâm linh",
    "landmark": "Biểu tượng",
    "market": "Chợ / Chợ đêm",
    "museum": "Bảo tàng",
    "park": "Công viên",
    "nature": "Thiên nhiên",
    "viewpoint": "Điểm ngắm cảnh",
    "lodging": "Lưu trú",
    "shop": "Mua sắm",
    "spa": "Spa / Thư giãn",
    "bar": "Bar / Giải trí",
}


def parse_bootstrap_emails(raw: str) -> frozenset[str]:
    """Parse comma/semicolon-separated normalized admin bootstrap email addresses."""
    if not raw:
        return frozenset()
    emails: set[str] = set()
    for chunk in raw.replace(";", ",").split(","):
        cleaned = chunk.strip().lower()
        if cleaned and "@" in cleaned:
            emails.add(cleaned)
    return frozenset(emails)


def normalize_pagination(
    limit: int, offset: int, *, max_limit: int = 100
) -> tuple[int, int]:
    safe_limit = max(1, min(int(limit), max_limit))
    safe_offset = max(0, int(offset))
    return safe_limit, safe_offset


def _extract_visit_min(raw: Any) -> int | None:
    if isinstance(raw, (int, float)):
        return int(raw)
    if isinstance(raw, dict):
        for key in ("p50", "typical", "p25", "p75"):
            value = raw.get(key)
            if isinstance(value, (int, float)):
                return int(value)
    return None


def _extract_price_summary(row: dict[str, Any]) -> tuple[str | None, str | None, str | None]:
    price = row.get("price")
    tier = None
    note = None
    if isinstance(price, dict):
        raw_tier = price.get("tier")
        tier = str(raw_tier) if raw_tier is not None else None
        raw_note = price.get("note")
        note = str(raw_note)[:280] if raw_note else None
    elif row.get("price_level") is not None:
        tier = str(row.get("price_level"))
    if row.get("free_entry") is True and not tier:
        tier = "free"
    fee = row.get("fee")
    if isinstance(fee, (int, float)) and not note:
        note = f"{int(fee):,} đ".replace(",", ".")
    provenance = row.get("provenance")
    price_prov = provenance.get("price") if isinstance(provenance, dict) else None
    verified_by = (
        str(price_prov.get("verified_by"))
        if isinstance(price_prov, dict) and price_prov.get("verified_by")
        else None
    )
    return tier, note, verified_by


def summarize_poi(row: dict[str, Any]) -> dict[str, Any]:
    zone = str(row.get("zone") or "")
    cat = str(row.get("cat") or row.get("category") or "")
    status = str(row.get("status") or "active")
    provenance = row.get("provenance") if isinstance(row.get("provenance"), dict) else {}
    hours_prov = provenance.get("hours") if isinstance(provenance.get("hours"), dict) else {}
    price_prov = provenance.get("price") if isinstance(provenance.get("price"), dict) else {}
    price_tier, price_note, price_verified_by = _extract_price_summary(row)
    opening_hours = row.get("opening_hours")
    if isinstance(opening_hours, list):
        hours_display = ", ".join(str(item) for item in opening_hours[:3])
    elif isinstance(opening_hours, str):
        hours_display = opening_hours
    else:
        hours_display = ""
    evidence_url = price_prov.get("evidence_url") or hours_prov.get("evidence_url")
    return {
        "poi_id": str(row.get("poi_id") or ""),
        "name": str(row.get("name") or ""),
        "name_en": str(row.get("name_en") or ""),
        "zone": zone,
        "zone_label": ZONE_LABELS.get(zone, zone or "Chưa phân khu"),
        "category": cat,
        "category_label": CATEGORY_LABELS.get(cat, cat or "Khác"),
        "type": str(row.get("type") or ""),
        "status": status,
        "status_reason": str(row.get("status_reason") or ""),
        "verified": bool(row.get("verified")),
        "lat": float(row["lat"]) if row.get("lat") is not None else None,
        "lon": float(row["lon"]) if row.get("lon") is not None else None,
        "rating": float(row["rating"]) if isinstance(row.get("rating"), (int, float)) else None,
        "visit_min": _extract_visit_min(row.get("visit_min")),
        "opening_hours": hours_display,
        "price_tier": price_tier,
        "price_note": price_note,
        "source": str(row.get("source") or ""),
        "hours_verified_by": str(hours_prov.get("verified_by") or ""),
        "price_verified_by": price_verified_by or "",
        "evidence_url": str(evidence_url) if evidence_url else None,
    }


def build_catalog_summary(catalog: dict[str, Any]) -> dict[str, Any]:
    rows = catalog.get("pois") or []
    snapshot = str(catalog.get("snapshot") or "")
    total = len(rows)
    active = 0
    excluded = 0
    verified = 0
    zone_counts: dict[str, dict[str, int]] = {}
    cat_counts: dict[str, int] = {}

    for row in rows:
        status = str(row.get("status") or "active")
        is_excluded = status == "excluded"
        if is_excluded:
            excluded += 1
        else:
            active += 1
        if row.get("verified") is True:
            verified += 1
        zone = str(row.get("zone") or "unassigned")
        bucket = zone_counts.setdefault(zone, {"total": 0, "active": 0, "excluded": 0})
        bucket["total"] += 1
        if is_excluded:
            bucket["excluded"] += 1
        else:
            bucket["active"] += 1
        cat = str(row.get("cat") or row.get("category") or "other")
        if not is_excluded:
            cat_counts[cat] = cat_counts.get(cat, 0) + 1

    by_zone = [
        {
            "zone": zone,
            "label": ZONE_LABELS.get(zone, "Chưa phân khu" if zone == "unassigned" else zone),
            **counts,
        }
        for zone, counts in sorted(
            zone_counts.items(), key=lambda item: item[1]["active"], reverse=True
        )
    ]
    by_category = [
        {
            "category": cat,
            "label": CATEGORY_LABELS.get(cat, cat),
            "count": count,
        }
        for cat, count in sorted(cat_counts.items(), key=lambda item: item[1], reverse=True)
    ]
    return {
        "snapshot": snapshot,
        "total": total,
        "active": active,
        "excluded": excluded,
        "verified": verified,
        "by_zone": by_zone,
        "by_category": by_category,
    }
