"""POI retrieval/filter (T015 + T024, lane C). Hard filter + uncertainty.

FR-013: unverified POIs are EXCLUDED from the main plan
(`candidates`); they are listed separately under `needs_verification`
("can xac minh"), must-visit flagged (validator decides per FR-031).
FR-024/FR-026: unverified fields (giờ mở cửa/rating/giá/tags) get
`uncertainty` labels and are never presented as fact.

Rules:
- avoid -> always excluded (reason).
- must_visit + verified -> candidates (violations flagged).
- must_visit + unverified -> needs_verification (flagged, NOT main plan).
- other unverified -> needs_verification (reason "chua xac minh").
- lodging/transport -> excluded unless must_visit (not a day activity).
- budget/hours filters apply to candidates as before.

Activities are a soft preference (FR-006/FR-022) and NEVER an exclusion
filter: dropping every non-matching POI also dropped the restaurants a day
needs, so "tắm biển" gave an infeasible (no lunch) or one-stop plan.
`activity_requirements` turns them into optimizer `required_any` groups
("at least one beach") that the planner may relax with a warning.

Activities match the canonical group `cat` (enum in pois.json; seed
POIs without `cat` fall back to canonical_category(type)), never the raw
SerpApi `type`. Activity text is NFC-normalised and matched whole-word,
longest phrase first; a matched phrase is consumed so its sub-words cannot
match again ("yêu cầu" never reads as "cầu"). Multi-word phrases also match
without diacritics ("tam bien").

A category alone is too wide for most wishes: a noodle shop is a restaurant but
not "hải sản", a statue is a landmark but not "chùa". `ACTIVITY_WORDS` narrows a
wish to the POIs whose name, type or tags say so, and a plan only counts as
meeting the wish when one of THOSE POIs is in it.

`plan_tier` (a field of pois.json) keeps the places no traveller would look
for out of a default plan: `local` and `wish_only` POIs come up only when a wish
asks for them, `excluded` ones only as a must_visit.

`trip.areas` (zones the traveller wants to stay in, the `zone` of a danang-v2
POI) drops every other zone with the reason "ngoai khu vuc"; a must_visit is
always kept. A POI without a `zone` (danang-v1 has none) cannot be placed, so it
stays. No areas: nothing changes.
"""

from __future__ import annotations

import os
import re
import threading
import unicodedata
from functools import lru_cache

from BE.app.services.profile_filter import _match_terms, fold
from BE.common import DISHES, load_json, paid_access, party_size, to_min, transfers_version, view_pois, visit_fee
from BE.ml.patm.estimate_duration import canonical_category

# Phrase -> canonical groups. An empty list marks a phrase that only
# blocks its sub-words from matching.
ACTIVITY_TYPE_MAP = {
    "biển": ["beach"], "bãi biển": ["beach"], "tắm biển": ["beach"], "tắm": ["beach"],
    "bơi": ["beach"], "lặn": ["beach"], "lướt sóng": ["beach"],
    "núi": ["nature"], "leo núi": ["nature"], "leo": ["nature"],
    "trekking": ["nature"], "rừng": ["nature"], "thác": ["nature"],
    "suối": ["nature"], "đèo": ["nature"], "hang động": ["nature"],
    "cắm trại": ["nature"], "thiên nhiên": ["nature"], "bán đảo": ["nature"],
    "ăn": ["restaurant"], "nhà hàng": ["restaurant"], "hải sản": ["restaurant"],
    "mì": ["restaurant"], "mì quảng": ["restaurant"], "mỳ quảng": ["restaurant"],
    "bún": ["restaurant"], "phở": ["restaurant"], "bánh xèo": ["restaurant"],
    "lẩu": ["restaurant"], "đồ nướng": ["restaurant"], "ăn chay": ["restaurant"],
    "ẩm thực": ["restaurant"], "buffet": ["restaurant"],
    "đặc sản": ["restaurant", "shop"],
    "quán": ["restaurant", "cafe", "bar"], "quán ăn": ["restaurant"],
    "quán cà phê": ["cafe"], "quán bar": ["bar"], "quán bia": ["bar"],
    "quán nhậu": ["bar"],
    "cà phê": ["cafe"], "cafe": ["cafe"], "coffee": ["cafe"],
    "trà sữa": ["cafe"], "uống trà": ["cafe"], "bánh ngọt": ["cafe"],
    "bar": ["bar"], "pub": ["bar"], "bia": ["bar"], "nhậu": ["bar"],
    "cocktail": ["bar"], "rượu": ["bar"], "karaoke": ["bar"], "club": ["bar"],
    "hộp đêm": ["bar"], "nhạc sống": ["bar"],
    "spa": ["spa"], "massage": ["spa"], "mát xa": ["spa"], "xông hơi": ["spa"],
    "gội đầu": ["spa"], "làm nail": ["spa"],
    "chợ": ["market"], "chợ đêm": ["market"], "mua sắm": ["market", "shop"],
    "shopping": ["market", "shop"], "quà": ["shop"], "lưu niệm": ["shop"],
    "siêu thị": ["shop", "market"], "trung tâm thương mại": ["market", "shop"],
    "văn hóa": ["museum"], "bảo tàng": ["museum"], "triển lãm": ["museum"],
    "nghệ thuật": ["museum"], "phòng trưng bày": ["museum"],
    "lịch sử": ["museum", "landmark", "temple"],
    "check-in": ["landmark", "viewpoint"], "cầu": ["landmark"], "chùa": ["temple"],
    "nhà thờ": ["temple"], "đền": ["temple"], "đình": ["temple"],
    "ngắm cảnh": ["landmark", "viewpoint"], "chụp ảnh": ["landmark", "viewpoint"],
    "sống ảo": ["landmark", "viewpoint"], "ngắm hoàng hôn": ["viewpoint", "beach"],
    "hoàng hôn": ["viewpoint", "beach"], "ngắm bình minh": ["beach", "viewpoint"],
    "bình minh": ["beach", "viewpoint"], "đài quan sát": ["viewpoint"],
    "di tích": ["landmark", "temple"], "tâm linh": ["temple"],
    # Hội An old town: its stops are landmarks, assembly halls, old houses,
    # museums and markets, narrowed by the words below (ACTIVITY_WORDS).
    "phố cổ": ["landmark", "temple", "museum", "market", "attraction"],
    "phố cổ hội an": ["landmark", "temple", "museum", "market", "attraction"],
    "hội an": ["landmark", "temple", "museum", "market", "attraction"],
    "khu phố cổ": ["landmark", "temple", "museum", "market", "attraction"],
    "vui chơi": ["attraction"], "công viên giải trí": ["attraction"],
    "công viên nước": ["attraction"], "thủy cung": ["attraction"],
    "cáp treo": ["attraction"], "du thuyền": ["attraction"],
    "đi thuyền": ["attraction"], "thuyền thúng": ["attraction"],
    "nấu ăn": ["attraction"],
    "công viên": ["park"], "đi dạo": ["park"], "dạo bộ": ["park"],
    "picnic": ["park"],
    "yêu cầu": [], "nhu cầu": [], "gần biển": [], "view biển": [],
}
NON_ACTIVITY_CATS = {"lodging", "transport"}
PAID_CATS = {"restaurant", "cafe", "bar", "spa"}
_HILL_WORDS = ("núi", "bán đảo", "đỉnh", "đèo", "ngũ hành sơn")
# Wishes narrower than their category: words the POI's name, type or tags must hold
# (`_has_word`). A phrase not listed here takes the whole category.
ACTIVITY_WORDS = {
    "hải sản": ("hải sản", "seafood", "ốc", "cua biển", "tôm hùm", "ghẹ"),
    "mì": ("mì", "mỳ", "noodle"), "mì quảng": ("mì quảng", "mỳ quảng"),
    "mỳ quảng": ("mì quảng", "mỳ quảng"), "bún": ("bún",), "phở": ("phở",),
    "bánh xèo": ("bánh xèo",), "lẩu": ("lẩu", "hot pot", "hotpot"),
    "đồ nướng": ("nướng", "bbq", "yakiniku"), "ăn chay": ("chay", "vegan", "vegetarian"),
    "buffet": ("buffet",), "đặc sản": ("đặc sản", "speciality", "specialty"),
    "quà": ("quà", "lưu niệm", "souvenir", "handmade", "gift"),
    "lưu niệm": ("lưu niệm", "souvenir", "quà", "handmade", "gift"),
    "chợ đêm": ("chợ đêm", "night market"),
    "bảo tàng": ("bảo tàng", "museum"), "chùa": ("chùa", "thiền viện", "quốc tự", "pagoda", "tu viện"),
    "nhà thờ": ("nhà thờ", "giáo xứ", "church"), "đền": ("đền",), "đình": ("đình",),
    "cầu": ("cầu", "bridge"), "tâm linh": ("chùa", "thiền viện", "quốc tự", "pagoda", "đền"),
    "núi": _HILL_WORDS, "leo núi": _HILL_WORDS, "leo": _HILL_WORDS,
    "trekking": _HILL_WORDS + ("suối",),
    "thác": ("thác",), "suối": ("suối",), "đèo": ("đèo",), "rừng": ("rừng", "bán đảo"),
    "hang động": ("hang động", "cave", "ngũ hành sơn"), "cắm trại": ("cắm trại", "glamping", "camping"),
    "bán đảo": ("bán đảo", "sơn trà"),
    "công viên nước": ("công viên nước", "water park"), "cáp treo": ("bà nà", "cáp treo"),
    "du thuyền": ("du thuyền", "cruise"), "đi thuyền": ("thuyền",),
    "thuyền thúng": ("thúng",), "thủy cung": ("thủy cung", "aquarium"),
    "nấu ăn": ("nấu ăn", "cooking"), "lặn": ("lặn", "san hô", "diving"),
    "hội an": ("hội an", "hoi an"),
}
# A wish that names a place cluster, not a category: "phố cổ" is the Hội An old
# town (snapshot `cluster_id`), whatever the stop's category.
CLUSTER_WISH = {"phố cổ": "hoi_an_old_town", "phố cổ hội an": "hoi_an_old_town",
                "khu phố cổ": "hoi_an_old_town"}
# Every way to name a dish of `BE.common.DISHES` is a wish too ("ăn bún chả cá",
# "bánh tráng thịt heo"): its category, narrowed to the shops whose name or
# `tags.dishes` (`cuisine`, poi_view) says it. Hand-written entries above win.
for _dish in DISHES.values():
    for _phrase in _dish["aka"]:
        ACTIVITY_TYPE_MAP.setdefault(_phrase, list(_dish.get("cats") or ("restaurant",)))
        ACTIVITY_WORDS.setdefault(_phrase, tuple(_dish["aka"]))
ACTIVITY_TYPE_MAP.setdefault("bánh tráng", ["restaurant"])
ACTIVITY_WORDS.setdefault("bánh tráng", ("bánh tráng",))
# Hiking also counts on a viewpoint or attraction that IS a hill climb; the caves
# of Ngũ Hành Sơn are inside that one attraction.
ACTIVITY_EXTRA_CATS = {"núi": ["viewpoint", "attraction"], "leo núi": ["viewpoint", "attraction"],
                       "leo": ["viewpoint", "attraction"], "trekking": ["viewpoint", "attraction"],
                       "hang động": ["attraction"]}
# Wishes that only mean something at an hour: the stop must start inside this window
# (minutes), or the wish is reported unmet. A sunset at nine in the morning is none.
_SUNSET, _SUNRISE = (16 * 60, 18 * 60), (5 * 60, 7 * 60)
ACTIVITY_START = {"ngắm hoàng hôn": _SUNSET, "hoàng hôn": _SUNSET,
                  "ngắm bình minh": _SUNRISE, "bình minh": _SUNRISE}
# The onboarding catalog's activity codes (FE/onboard.html, frozen) as the wish each
# stands for, so the one matcher below (`poi_fits_wish`) says what a liked activity
# is, exactly as it does for a wish typed into the request. A like is a standing
# preference: it leans the choice (profiles.soft_lean), it is never a required stop.
CATALOG_ACTIVITY_WISH = {
    "beach": "tắm biển", "water_sports": "lướt sóng", "trekking": "trekking",
    "adventure": "leo núi", "viewpoint": "đài quan sát", "sunset_view": "ngắm hoàng hôn",
    "temple": "tâm linh", "museum": "bảo tàng", "old_town": "di tích",
    "market": "mua sắm", "nightlife": "quán bar", "spa": "spa", "park": "công viên",
    "playground": "vui chơi", "cruise": "du thuyền",
    "golf": "",   # no golf course in the data
}
_WISH_TIERS = {"local", "wish_only"}
# A wish opens the local tier only where fewer main POIs than this can serve it: with
# a dozen known pagodas, asking for "chùa" does not mean the one down the lane.
WISH_ENOUGH_MAIN = 3


_POIS_CACHE: dict[str, tuple[tuple, list[dict]]] = {}
_POIS_LOCK = threading.Lock()


# hours.kind == "by_booking" (cooking class, workshop): sold as fixed sessions,
# so it is only suggested when the traveller asks for food/culture experiences
# (or names it as must-visit). Matched as whole words like ACTIVITY_TYPE_MAP.
BOOKING_INTEREST = ("ẩm thực", "nấu ăn", "lớp nấu", "học nấu", "cooking", "văn hóa",
                    "trải nghiệm", "workshop")


def wants_booking(activities: list[str]) -> bool:
    for a in activities or []:
        low = str(a or "").lower()
        if _match_terms(BOOKING_INTEREST, low, fold(low)) is not None:
            return True
    return False


def load_pois_json(path: str) -> list[dict]:
    """Read a snapshot pois.json (T061c: shares BE.common.load_json).

    Parsed once per file version (path, mtime, size), like the matrix: the
    2 MB snapshot was re-parsed on every plan request. The list is SHARED
    between requests; nothing downstream mutates a POI (they are projected
    with `poi_on_date` / `_gate_view`), so callers must keep it that way.
    The version of the snapshot's transfers.json is part of the key: the views
    carry its timetables and access fares.
    """
    path = os.path.abspath(path)
    stat = os.stat(path)
    key = (stat.st_mtime_ns, stat.st_size, transfers_version(os.path.dirname(path)))
    with _POIS_LOCK:
        hit = _POIS_CACHE.get(path)
    if hit is not None and hit[0] == key:
        return hit[1]
    data = load_json(path)
    pois = data["pois"] if isinstance(data, dict) else data
    pois = view_pois(pois, os.path.dirname(path))     # v2.1 -> legacy view (WP1)
    with _POIS_LOCK:
        _POIS_CACHE[path] = (key, pois)
    return pois


def poi_category(p: dict) -> str:
    return p.get("cat") or canonical_category(p.get("type") or "")


def _overlaps(hours: list[str], ws: int, we: int) -> bool:
    for h in hours or []:
        for interval in h.split(","):
            if interval.count("-") != 1:
                # A stray single-time fragment is not an open interval; skip it as closed.
                continue
            o, c = (part.strip() for part in interval.split("-"))
            try:
                o, c = to_min(o), to_min(c)
            except ValueError:
                continue
            if o <= c and o < we and ws < c:
                return True
            if o > c and (ws < c or o < we):
                return True
    return not hours


def _plain(s: str) -> str:
    s = unicodedata.normalize("NFD", s)
    return unicodedata.normalize(
        "NFC", "".join(c for c in s if unicodedata.category(c) != "Mn")
    ).replace("đ", "d")


def _consume(text: str, phrase: str) -> tuple[bool, str]:
    pat = r"(?<!\w)" + re.escape(phrase) + r"(?!\w)"
    out, n = re.subn(pat, " | ", text)
    return n > 0, out


_PHRASES = sorted(ACTIVITY_TYPE_MAP, key=len, reverse=True)


def match_activity(text: str) -> set[str]:
    """One activity string -> canonical groups (empty set = not understood)."""
    rest = " ".join(unicodedata.normalize("NFC", text).lower().split())
    out: set[str] = set()
    for ph in _PHRASES:
        hit, rest = _consume(rest, ph)
        if hit:
            out.update(ACTIVITY_TYPE_MAP[ph])
    rest = _plain(rest)
    for ph in _PHRASES:
        if " " in ph:
            hit, rest = _consume(rest, _plain(ph))
            if hit:
                out.update(ACTIVITY_TYPE_MAP[ph])
    return out


def wanted_types(activities: list[str]) -> set[str]:
    out: set[str] = set()
    for a in activities or []:
        out.update(match_activity(a))
    return out


@lru_cache(maxsize=256)
def _wish_rule(text: str) -> tuple[frozenset[str], tuple[str, ...]]:
    """One activity -> (categories, folded words narrowing them; () = any POI)."""
    rest = " ".join(unicodedata.normalize("NFC", text).lower().split())
    cats: set[str] = set()
    words: list[str] = []
    for ph in _PHRASES:
        hit, rest = _consume(rest, ph)
        if hit and ACTIVITY_TYPE_MAP[ph]:
            cats.update(ACTIVITY_TYPE_MAP[ph])
            cats.update(ACTIVITY_EXTRA_CATS.get(ph, []))
            words.extend(ACTIVITY_WORDS.get(ph, ()))
    return frozenset(cats or match_activity(text)), tuple(words)


def _wish_start(text: str) -> list[int] | None:
    rest = " ".join(unicodedata.normalize("NFC", text).lower().split())
    for phrase, span in ACTIVITY_START.items():
        if _consume(rest, phrase)[0]:
            return list(span)
    return None


def _poi_words(poi: dict) -> tuple[str, str]:
    """Name, type and tags as spaced lower-case words: (accented, folded)."""
    parts = [str(poi.get("name") or ""), str(poi.get("type") or "")]
    parts += [str(t) for t in poi.get("tags") or []]
    parts += [str(t) for t in poi.get("cuisine") or []]     # tags.dishes (poi_view)
    text = unicodedata.normalize("NFC", " ".join(parts)).lower()
    spaced = " ".join(re.sub(r"[^\w/ ]+", " ", text).split())
    return f" {spaced} ", f" {fold(spaced)} "


def _has_word(word: str, accented: str, folded: str) -> bool:
    """One syllable must match with its accents: folded, "phố" reads as "phở" and
    "cửa hàng" as a crab. A phrase is long enough to match a name typed without them."""
    if " " in word:
        return f" {fold(word)} " in folded
    return f" {word} " in accented


def _wish_cluster(text: str) -> str | None:
    rest = " ".join(unicodedata.normalize("NFC", text).lower().split())
    for phrase in sorted(CLUSTER_WISH, key=len, reverse=True):
        if _consume(rest, phrase)[0]:
            return CLUSTER_WISH[phrase]
    return None


def poi_fits_wish(poi: dict, text: str) -> bool:
    """Is this POI really what the activity asks for, not just the same category?"""
    cluster = _wish_cluster(text)
    if cluster:
        return poi.get("cluster_id") == cluster and poi_category(poi) not in NON_ACTIVITY_CATS
    cats, words = _wish_rule(text)
    if poi_category(poi) not in cats - NON_ACTIVITY_CATS:
        return False
    if not words:
        return True
    accented, folded = _poi_words(poi)
    return any(_has_word(word, accented, folded) for word in words)


def liked_wishes(activities: list[str] | None) -> list[str]:
    """A profile's liked activities as wish texts: a catalog code through
    `CATALOG_ACTIVITY_WISH`, anything else as it was typed."""
    out: list[str] = []
    for activity in activities or []:
        text = str(activity or "").strip()
        wish = CATALOG_ACTIVITY_WISH.get(text.lower(), text)
        if wish and wish not in out:
            out.append(wish)
    return out


def poi_is_liked(poi: dict, wishes: list[str]) -> bool:
    """Does this POI answer one of the liked activities (`liked_wishes`)?"""
    return any(poi_fits_wish(poi, wish) for wish in wishes)


def wish_ids(activities: list[str], pois: list[dict]) -> list[str]:
    """The POIs some activity of the trip really asks for."""
    return [p["poi_id"] for p in pois if any(poi_fits_wish(p, a) for a in activities or [])]


def in_areas(poi: dict, areas) -> bool:
    """Is the POI in one of the trip's zones? No areas = anywhere; a POI with no
    `zone` cannot be told apart, so it is kept."""
    zone = poi.get("zone")
    return not areas or not zone or zone in areas


def uncertainty(p: dict) -> list[str]:
    """FR-024/FR-026 labels for unverified fields (never used as fact)."""
    labels = []
    if not p.get("opening_hours"):
        labels.append("gio mo cua chua xac minh")
    elif (p.get("hours") or {}).get("kind") == "safe_window":
        # v2.1 (WP3): inferred group window, never presented as fact
        labels.append("nen kiem tra gio")
    elif (p.get("hours") or {}).get("kind") == "by_booking":
        labels.append("can dat truoc (theo suat)")
    if p.get("rating") is None:
        labels.append("rating chua xac minh")
    if not p.get("tags"):
        labels.append("tags chua xac minh")
    # Spend unknown: a paid group with no price band, or a ticketed POI whose
    # ticket price never landed in `fee`.
    ticketed = (p.get("smart_tags") or {}).get("ticket") is True
    if ((poi_category(p) in PAID_CATS and p.get("price_level") is None)
            or (ticketed and not int(p.get("fee") or 0))):
        labels.append("gia chua xac minh")
    return labels


def retrieve(trip: dict, pois: list[dict], cells: dict | None = None) -> dict:
    """Return {"candidates": [{poi_id, reasons[], uncertainty[]}],
    "needs_verification": [{poi_id, reasons[], uncertainty[], must_visit}],
    "excluded": [{poi_id, reason}], "unmatched_activities": [str]}.

    `cells` (optional matrix cells): a POI without a matrix row cannot be
    routed, so it is excluded with an explicit reason (WP4 eligibility rule).
    """
    ws, we = to_min(trip.get("start_time", "07:00")), to_min(trip.get("end_time", "18:00"))
    budget = int(trip.get("budget", 0))
    party = party_size(trip)
    must = set(trip.get("must_visit", []))
    avoid = set(trip.get("avoid", []))
    soft_priority = trip.get("soft_poi_weights") or {}
    areas = set(trip.get("areas") or [])
    activities = trip.get("activities", []) or []
    types = wanted_types(activities)
    booking_ok = wants_booking(activities)
    # ids that own a matrix row, computed once (dense matrices expose them)
    matrix_ids = ((set(cells.row_ids) if hasattr(cells, "row_ids")
                   else {k.split("->", 1)[0] for k in cells}) if cells else None)
    candidates, needs_verification, excluded = [], [], []

    paid = paid_access(trip)

    def within_trip(p: dict) -> bool:
        return (visit_fee(p, paid) or 0) * party <= budget and _overlaps(p.get("opening_hours", []), ws, we)

    # The local tier opens for a wish the chosen zones cannot serve with main POIs.
    usable_main = [p for p in pois if p.get("verified") and p.get("plan_tier") == "main"
                   and p.get("poi_id") not in avoid and in_areas(p, areas) and within_trip(p)]
    short_of_main = [a for a in activities
                     if sum(poi_fits_wish(p, a) for p in usable_main) < WISH_ENOUGH_MAIN]
    for p in pois:
        pid = p.get("poi_id")
        if pid in avoid:
            excluded.append({"poi_id": pid, "reason": "avoid"})
            continue
        # danang-v2: lodging is a trip base (role=base), never a stop; a POI
        # with status=excluded (e.g. hostess bar) is kept in data only.
        # v1 POIs carry neither field, so v1 behaviour is unchanged.
        if p.get("role") == "base" and pid not in must:
            excluded.append({"poi_id": pid, "reason": "noi luu tru (base)"})
            continue
        if p.get("status") == "excluded":
            excluded.append({"poi_id": pid, "reason": "loai khoi du lieu: " + str(p.get("status_reason") or "")})
            continue
        # Before the verification split: a place outside the chosen zones is not
        # one to verify for this trip either.
        if pid not in must and not in_areas(p, areas):
            excluded.append({"poi_id": pid, "reason": "ngoai khu vuc"})
            continue
        if not p.get("verified"):
            entry = {"poi_id": pid, "uncertainty": uncertainty(p) + ["poi chua xac minh"],
                     "must_visit": pid in must,
                     "reasons": ["must-visit (cho xac minh, ngoai main plan)"] if pid in must
                     else ["chua xac minh (FR-013)"]}
            needs_verification.append(entry)
            continue
        if matrix_ids is not None and pid not in matrix_ids:
            excluded.append({"poi_id": pid, "reason": "chua co ma tran di chuyen"})
            continue
        reasons: list[str] = []
        if pid in must:
            if not _overlaps(p.get("opening_hours", []), ws, we):
                reasons.append("must-visit (ngoai gio mo cua)")
            reasons.append("must-visit")
            candidates.append({"poi_id": pid, "reasons": reasons,
                               "uncertainty": uncertainty(p)})
            continue
        if (p.get("hours") or {}).get("kind") == "by_booking" and not booking_ok:
            excluded.append({"poi_id": pid, "reason": "trai nghiem can dat truoc (chi goi y khi chon am thuc/van hoa)"})
            continue
        cat = poi_category(p)
        if cat in NON_ACTIVITY_CATS:
            excluded.append({"poi_id": pid, "reason": "khong phai hoat dong"})
            continue
        tier = p.get("plan_tier")
        if tier == "excluded":
            excluded.append({"poi_id": pid, "reason": p.get("plan_tier_reason") or "khong xep vao lich"})
            continue
        opened_by = short_of_main if tier == "local" else activities
        if (tier in _WISH_TIERS and pid not in soft_priority
                and not any(poi_fits_wish(p, a) for a in opened_by)):
            excluded.append({"poi_id": pid, "reason": "chi xep khi duoc yeu cau"})
            continue
        # What the visit costs on its own: a summit stop of Bà Nà buys the Sun World
        # ticket, Cù Lao Chàm the cano (BE.common.visit_fee).
        if (visit_fee(p, paid) or 0) * party > budget:
            excluded.append({"poi_id": pid, "reason": "vuot ngan sach"})
            continue
        if not _overlaps(p.get("opening_hours", []), ws, we):
            excluded.append({"poi_id": pid, "reason": "dong cua trong khung gio"})
            continue
        reasons.append(f"khop hoat dong {cat}" if cat in types else f"loai {cat}")
        if pid in soft_priority:
            reasons.append("địa điểm được nhóm đề xuất")
        candidates.append({"poi_id": pid, "reasons": reasons,
                           "uncertainty": uncertainty(p)})
    return {"candidates": candidates, "needs_verification": needs_verification,
            "excluded": excluded,
            "unmatched_activities": [a for a in activities if not match_activity(a)]}


def activity_requirements(activities: list[str], pool: list[dict],
                          banned: list[dict] | None = None,
                          unaffordable: list[dict] | None = None,
                          horizon: tuple[int, int] | None = None,
                          outside: list[dict] | None = None,
                          ) -> tuple[list[dict], list[dict]]:
    """Trip activities -> (`required_any` groups, per-activity report).

    One group per understood activity: "at least one of THESE POIs", the ones
    that really fit the wish, so a wish with no matching POI never costs a solver
    run. `banned` is what the day's profile took out of the pool, `unaffordable`
    what the budget did and `outside` what the trip's areas did: a wish only they
    could meet is reported as such, not as missing data. Report statuses:
    "required" (group emitted; the planner later marks it met/relaxed),
    "blocked_by_profile", "over_budget", "outside_areas", "no_verified_poi"
    (understood, nothing fits), "outside_trip_hours" (a sunrise on a day that starts
    at eight), "not_understood".
    """
    groups: list[dict] = []
    report: list[dict] = []
    for activity in activities or []:
        cats = sorted(match_activity(activity) - NON_ACTIVITY_CATS)
        if not cats:
            report.append({"activity": activity, "categories": [],
                           "status": "not_understood"})
            continue
        ids = [p["poi_id"] for p in pool if poi_fits_wish(p, activity)]
        if not ids:
            status = ("blocked_by_profile" if any(poi_fits_wish(p, activity) for p in banned or [])
                      else "over_budget" if any(poi_fits_wish(p, activity) for p in unaffordable or [])
                      else "outside_areas" if any(poi_fits_wish(p, activity) for p in outside or [])
                      else "no_verified_poi")
            report.append({"activity": activity, "categories": cats, "status": status})
            continue
        usable = sorted({poi_category(p) for p in pool if p["poi_id"] in set(ids)})
        start = _wish_start(activity)
        if start and horizon and (start[1] <= horizon[0] or start[0] >= horizon[1]):
            report.append({"activity": activity, "categories": cats, "status": "outside_trip_hours",
                           "start_between": start})
            continue
        timed = {"start_between": start} if start else {}
        report.append({"activity": activity, "categories": usable,
                       "status": "required", "poi_ids": ids, **timed})
        group = {"count": 1, "categories": usable, "poi_ids": ids, **timed}
        if group not in groups:
            groups.append(group)
    return groups, report
