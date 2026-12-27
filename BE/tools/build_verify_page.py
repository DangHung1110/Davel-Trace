#!/usr/bin/env python3
"""Build the self-contained human-review pages for POI verification.

One template, two pages (stdlib only: no CDN, no fetch, opens from file://
and can be emailed):

``--mode review`` (default) -> FE/verify_review.html
    1. recheck: VERIFIED POIs the planner already uses that a second source or
       a data rule flags (OSM category/hours conflict, OSM duplicate, hours
       with no common window, inferred or missing hours, unknown ticket, not
       a destination). Shown first: they are in plans today. A POI already
       reviewed "dung" is left out until its reviewed fields change
       (``review.row_hash``, written by the ingest).
    2. queue: ``auto_verify_queue.jsonl`` rows (spotcheck_v2 could not decide),
       lodging/transport dropped (retrieval never plans them), sightseeing
       first. The file fixes which rows; their reasons are re-judged with
       spotcheck_v2 on today's data.
    Every card shows the OSM cross-check (``osm_crosscheck.json``) and has
    edit fields for hours, category, visit p50, ticket and price band.

``--mode sample --size 80 --seed N`` -> FE/verify_sample.html
    A blind, category-stratified random sample of auto-verified POIs for the
    precision gate: no machine verdict, reason or OSM status is shown. Two
    reviewers grade it independently; ``BE/ml/data/verify_precision.py``
    scores the two files. 80 rows, not 50: the gate (>= 95% with a Wilson
    lower bound >= 90%) tolerates 0 errors in 50 rows but 2 in 80.

Export format (``verify_verdicts_<page>_YYYYMMDD.jsonl``)
--------------------------------------------------------
UTF-8, no BOM, LF, one JSON object per line::

    {"poi_id": "ChIJ...", "verdict": "dung", "note": "", "reviewer": "Lan",
     "ts": "2026-10-29T14:03:11.482Z", "page": "review", "page_hash": "...",
     "row_hash": "...", "edits": {"opening_hours": ["07:00-17:00"]}}

- ``verdict``: review page ``"dung"`` (keep, mark verified) or ``"loai"``
  (drop from the pool); sample page ``"dung"`` or ``"sai"`` plus ``flags``
  (the wrong fields: exists, location, category, hours, duration, price,
  duplicate, not_destination). Rows skipped in the UI ("Bỏ qua") are NOT
  exported.
- ``note`` / ``reviewer`` / ``ts``: free text, the name typed in the header,
  ISO-8601 UTC time of the verdict.
- ``row_hash``: hash of the POI fields the card showed. The ingest
  (``BE/ml/data/ingest_verdicts.py``) rejects a line whose POI changed since.
- ``edits`` (review page, optional): only fields the reviewer changed:
  ``opening_hours`` [str], ``cat`` str, ``visit_p50`` int minutes,
  ``ticket_vnd`` int VND, ``price_band`` cheap|medium|expensive.

Hashes are taken over parsed, canonical JSON, never raw file bytes: a page
built on Windows (CRLF) and one built on macOS (LF) agree.

Usage (from repo root)::

    python BE/tools/build_verify_page.py
    python BE/tools/build_verify_page.py --mode sample --size 80 --seed 20261030

Stdlib only, Python 3.10+.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import math
import random
import re
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from BE.common import SAFE_HOURS, hours_group, open_windows  # noqa: E402
from BE.ml.data.spotcheck_v2 import build_plan as spotcheck_plan  # noqa: E402

DEFAULT_SNAPSHOT = REPO_ROOT / "BE" / "data" / "snapshots" / "danang-v1"
DEFAULT_OUT = {"review": REPO_ROOT / "FE" / "verify_review.html",
               "sample": REPO_ROOT / "FE" / "verify_sample.html"}

# Sightseeing first (docs/data/verify-proposal.md 6.4): bar/spa already got most
# of their rows from the auto batch.
PRIORITY_CATS = ["landmark", "attraction", "nature", "park", "museum", "beach",
                 "viewpoint"]
# retrieval.NON_ACTIVITY_CATS: never planned, so never worth a review.
EXCLUDED_CATS = {"lodging", "transport"}
KNOWN_CATS = ["restaurant", "cafe", "bar", "spa", "market", "shop", "attraction", "landmark",
              "temple", "museum", "beach", "nature", "park", "viewpoint", "lodging", "transport"]
PRICE_BANDS = ["cheap", "medium", "expensive"]
TICKET_CATS = {"museum", "attraction", "landmark", "temple"}
NOT_DESTINATION = re.compile(r"\bonline\b|giao hàng|điện hoa", re.I)
SAMPLE_VERIFIED_BY = "auto-verify-v1"
SAMPLE_FLAGS = ["exists", "location", "category", "hours", "duration", "price",
                "duplicate", "not_destination"]
# The POI fields a card shows: a change to any of them invalidates a verdict.
REVIEWED_FIELDS = ("name", "cat", "type", "lat", "lon", "opening_hours", "visit_min",
                   "ticket_vnd")


def _load_json(path: Path) -> Any:
    with path.open(encoding="utf-8") as fh:
        return json.load(fh)


def _load_jsonl(path: Path) -> list[dict]:
    rows: list[dict] = []
    with path.open(encoding="utf-8") as fh:
        for lineno, line in enumerate(fh, 1):
            line = line.strip()
            if not line:
                continue
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError as exc:  # pragma: no cover - bad data
                raise SystemExit(f"{path}:{lineno}: invalid JSON: {exc}") from exc
    return rows


def canonical_hash(value: Any, length: int = 16) -> str:
    """sha256 of canonical JSON (sorted keys, no whitespace): OS-independent."""
    text = json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:length]


def row_hash(poi: dict) -> str:
    view = {k: poi.get(k) for k in REVIEWED_FIELDS}
    view["price_band"] = (poi.get("smart_tags") or {}).get("price_band")
    return canonical_hash(view, 12)


def haversine_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371008.8
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _first(mapping: dict, *keys: str) -> Any:
    for key in keys:
        value = mapping.get(key)
        if value not in (None, "", [], {}):
            return value
    return None


def osm_url(osm_id: str | None) -> str:
    """openstreetmap.org link for an osmium type_id (n/w id, a = 2*way or 2*rel+1)."""
    m = re.fullmatch(r"([nwra])(\d+)", str(osm_id or ""))
    if not m:
        return ""
    kind, num = m.group(1), int(m.group(2))
    if kind == "a":
        kind, num = ("w", num // 2) if num % 2 == 0 else ("r", (num - 1) // 2)
    return f"https://www.openstreetmap.org/{ {'n': 'node', 'w': 'way', 'r': 'relation'}[kind]}/{num}"


def recheck_reasons(poi: dict, xc: dict | None) -> list[str]:
    """Why a VERIFIED POI still needs a human ([] = nothing flagged)."""
    out: list[str] = []
    fields = (xc or {}).get("fields", {})
    if fields.get("category") == "conflict":
        out.append("osm_category_conflict")
    if fields.get("hours") == "conflict":
        out.append("osm_hours_conflict")
    if fields.get("hours") == "osm_only":
        out.append("osm_hours_only")
    if (xc or {}).get("duplicate_of"):
        out.append("osm_duplicate")
    hours, source = poi.get("opening_hours") or [], poi.get("hours_source")
    if source == "inferred_dropped":
        out.append("hours_inferred_dropped")
    elif not hours:
        out.append("hours_missing")
    elif open_windows(hours) == []:
        out.append("hours_no_common_window")
    if source == "inferred":
        out.append("hours_inferred")
    if poi.get("cat") in TICKET_CATS and (poi.get("smart_tags") or {}).get("ticket") is None:
        out.append("ticket_unknown")
    if "Văn phòng công ty" in " ".join(poi.get("tags") or []) or \
            NOT_DESTINATION.search(poi.get("name") or ""):
        out.append("not_destination")
    return out


def _osm_view(xc: dict | None, pois: dict) -> dict | None:
    if not xc:
        return None
    match = xc.get("match") or {}
    hours = (xc.get("evidence") or {}).get("hours") or {}
    return {
        "fields": xc.get("fields") or {},
        "osm": match.get("osm"), "url": osm_url(match.get("osm")),
        "name": match.get("name"), "dist_m": match.get("dist_m"),
        "matched_name": match.get("matched_name"),
        # the OSM tags themselves, not the categories derived from them
        "tags": [f"{k}={v}" for k, v in sorted((match.get("tags") or {}).items())
                 if k not in ("opening_hours", "fee")],
        "hours_raw": hours.get("osm_raw"), "closed": hours.get("osm_closed_days") or [],
        "dups": [pois[d]["name"] for d in xc.get("duplicate_of") or [] if d in pois],
    }


def _siblings(poi: dict, ids: list[str], pois: dict) -> list[dict]:
    out = []
    for sid in ids:
        sib = pois.get(sid)
        if not sib:
            out.append({"poi_id": sid, "name": sid, "cat": "", "dist_m": None})
            continue
        dist = None
        if all(isinstance(poi.get(k), (int, float)) for k in ("lat", "lon")) and all(
                isinstance(sib.get(k), (int, float)) for k in ("lat", "lon")):
            dist = round(haversine_m(poi["lat"], poi["lon"], sib["lat"], sib["lon"]), 1)
        out.append({"poi_id": sid, "name": sib.get("name") or sid, "cat": sib.get("cat") or "",
                    "dist_m": dist, "hours": list(sib.get("opening_hours") or []),
                    "lat": sib.get("lat"), "lon": sib.get("lon"),
                    "verified": bool(sib.get("verified"))})
    return out


def card(poi: dict, *, pois: dict, xc: dict | None, decision: str, hard=(), queue=(),
         siblings=(), blind: bool = False) -> dict:
    """One card's data. `blind` (sample page) drops every machine signal."""
    web_evidence = poi.get("web_evidence")
    if isinstance(web_evidence, dict):
        web_evidence = "; ".join(f"{k}: {v}" for k, v in web_evidence.items() if v)
    elif not isinstance(web_evidence, str):
        web_evidence = None
    visit = poi.get("visit_min") if isinstance(poi.get("visit_min"), dict) else {}
    group = hours_group(poi.get("cat") or "")
    row = {
        "poi_id": poi["poi_id"], "row_hash": row_hash(poi),
        "name": poi.get("name") or "", "cat": poi.get("cat") or "",
        "type": poi.get("type") or "",
        "address": _first(poi, "address", "addr", "formatted_address"),
        "hours": list(poi.get("opening_hours") or []),
        "safe_hours": SAFE_HOURS.get(group) if group else None,
        "rating": poi.get("rating"), "lat": poi.get("lat"), "lon": poi.get("lon"),
        "ticket_vnd": poi.get("ticket_vnd"),
        "price_band": (poi.get("smart_tags") or {}).get("price_band"),
        "dur_p50": visit.get("p50"), "dur_source": poi.get("dur_source") or "",
        "tags": list(poi.get("tags") or [])[:5], "decision": decision,
    }
    if blind:
        return row
    row.update({
        "hours_note": poi.get("hours_note") or "",
        "hours_source": poi.get("hours_source") or "",
        "source": poi.get("source") or "",
        "verified": bool(poi.get("verified")), "verified_by": poi.get("verified_by") or "",
        "hard": list(hard), "queue": list(queue),
        "siblings": _siblings(poi, list(siblings), pois),
        "access_note": poi.get("access_note") or "",
        "web_evidence": web_evidence, "osm": _osm_view(xc, pois),
    })
    return row


def load_drafts(snapshot: Path) -> dict[str, dict]:
    """review_drafts.jsonl: suggestions (verdict, edits, evidence) a reviewer
    confirms or overrides on the page. Never applied on their own."""
    path = snapshot / "review_drafts.jsonl"
    return {d["poi_id"]: d for d in _load_jsonl(path)} if path.is_file() else {}


def _load(snapshot: Path) -> tuple[dict, list[dict], dict]:
    pois_doc = _load_json(snapshot / "pois.json")
    xc_path = snapshot / "osm_crosscheck.json"
    xc = _load_json(xc_path)["pois"] if xc_path.is_file() else {}
    return pois_doc, pois_doc.get("pois", []), xc


def _meta(mode: str, pois_doc: dict, poi_list: list[dict], rows: list[dict],
          snapshot: Path, **extra) -> dict:
    return {
        "mode": mode,
        "snapshot": pois_doc.get("snapshot") or snapshot.name,
        "fetched_at": pois_doc.get("fetched_at") or "",
        "generated": datetime.date.today().isoformat(),
        "page_hash": canonical_hash([[r["poi_id"], r["row_hash"]] for r in rows]),
        "poi_total": len(poi_list), "priority_cats": PRIORITY_CATS,
        "cats": KNOWN_CATS, "price_bands": PRICE_BANDS, "flags": SAMPLE_FLAGS,
        **extra,
    }


def build_rows(snapshot: Path) -> tuple[list[dict], dict]:
    """Review page: recheck rows (verified, flagged) then the queue."""
    pois_doc, poi_list, xc = _load(snapshot)
    pois = {p["poi_id"]: p for p in poi_list}
    queue = _load_jsonl(snapshot / "auto_verify_queue.jsonl")
    missing = [q["poi_id"] for q in queue if q["poi_id"] not in pois]
    if missing:
        raise SystemExit(
            f"{len(missing)} queue rows have no POI in pois.json, e.g. {missing[:3]}")

    rows: list[dict] = []
    for poi in poi_list:
        if not poi.get("verified") or poi.get("cat") in EXCLUDED_CATS:
            continue
        review = poi.get("review") or {}
        if review.get("verdict") == "dung" and review.get("row_hash") == row_hash(poi):
            continue  # reviewed with these flags; back only if the data changes
        reasons = recheck_reasons(poi, xc.get(poi["poi_id"]))
        if reasons:
            rows.append(card(poi, pois=pois, xc=xc.get(poi["poi_id"]), decision="recheck",
                             queue=reasons))
    # The queue file fixes WHICH rows need a human; the reasons are re-judged
    # on today's data (normalize_fields changed durations after the file).
    live = {v["poi_id"]: v for v in spotcheck_plan(poi_list)[0]}
    excluded = 0
    for item in queue:
        poi = pois[item["poi_id"]]
        if poi.get("cat") in EXCLUDED_CATS or poi.get("verified") or \
                (poi.get("review") or {}).get("verdict") == "loai":
            excluded += 1
            continue
        verdict = live.get(item["poi_id"], item)
        hard, soft = verdict.get("hard") or [], verdict.get("queue") or []
        rows.append(card(poi, pois=pois, xc=xc.get(poi["poi_id"]),
                         decision="fail" if hard else "queue", hard=hard,
                         queue=soft or ([] if hard else ["structure_only"]),
                         siblings=verdict.get("siblings") or []))

    def sort_key(row: dict) -> tuple:
        cat = row["cat"]
        rank = PRIORITY_CATS.index(cat) if cat in PRIORITY_CATS else len(PRIORITY_CATS)
        stage = {"fail": 0, "recheck": 1}.get(row["decision"], 2)
        return (stage, rank, cat, row["name"].lower())

    rows.sort(key=sort_key)
    drafts = load_drafts(snapshot)
    for row in rows:
        if row["poi_id"] in drafts:
            row["draft"] = {k: v for k, v in drafts[row["poi_id"]].items() if k != "poi_id"}
    meta = _meta("review", pois_doc, poi_list, rows, snapshot,
                 drafts=sum(1 for r in rows if "draft" in r),
                 queue_hash=canonical_hash(sorted(queue, key=lambda q: q["poi_id"])),
                 queue_total=len(queue), queue_excluded=excluded,
                 recheck=sum(1 for r in rows if r["decision"] == "recheck"),
                 osm_crosscheck=bool(xc))
    return rows, meta


def allocate(sizes: dict[str, int], n: int) -> dict[str, int]:
    """Proportional stratified allocation, >= 1 per non-empty stratum,
    largest remainder; never more than a stratum holds."""
    total = sum(sizes.values())
    if total == 0 or n <= 0:
        return {k: 0 for k in sizes}
    n = min(n, total)
    quota = {k: n * v / total for k, v in sizes.items()}
    out = {k: min(v, max(1, math.floor(quota[k]))) for k, v in sizes.items() if v}
    while sum(out.values()) > n:  # the >=1 floor overshot: trim the largest
        k = max(out, key=lambda c: (out[c] - quota[c], out[c]))
        out[k] -= 1
    for k in sorted(out, key=lambda c: (quota[c] - out[c], c), reverse=True):
        if sum(out.values()) >= n:
            break
        if out[k] < sizes[k]:
            out[k] += 1
    while sum(out.values()) < n:  # every stratum full at its quota: top up
        k = max((c for c in out if out[c] < sizes[c]), key=lambda c: sizes[c] - out[c])
        out[k] += 1
    return out


def build_sample(snapshot: Path, size: int, seed: int) -> tuple[list[dict], dict]:
    """Sample page: blind, category-stratified draw from auto-verified POIs."""
    pois_doc, poi_list, _ = _load(snapshot)
    pois = {p["poi_id"]: p for p in poi_list}
    strata: dict[str, list[dict]] = defaultdict(list)
    for poi in poi_list:
        if poi.get("verified") and poi.get("verified_by") == SAMPLE_VERIFIED_BY:
            strata[poi.get("cat") or ""].append(poi)
    plan = allocate({k: len(v) for k, v in strata.items()}, size)
    rng = random.Random(seed)
    picked: list[dict] = []
    for cat in sorted(strata):
        members = sorted(strata[cat], key=lambda p: p["poi_id"])
        picked += rng.sample(members, plan.get(cat, 0))
    rng.shuffle(picked)  # no category runs: reviewers judge each row cold
    rows = [card(p, pois=pois, xc=None, decision="sample", blind=True) for p in picked]
    meta = _meta("sample", pois_doc, poi_list, rows, snapshot, seed=seed,
                 population=sum(len(v) for v in strata.values()),
                 strata={k: [plan.get(k, 0), len(v)] for k, v in sorted(strata.items())},
                 sample_of=SAMPLE_VERIFIED_BY)
    return rows, meta


def _script_json(payload: Any) -> str:
    """JSON safe to inline inside a <script type="application/json"> block."""
    text = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
    return text.replace("</", "<\\/").replace(" ", "\\u2028").replace(
        " ", "\\u2029"
    )


PAGE_TEMPLATE = r"""<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>__TITLE__ · __SNAPSHOT__ · Davel-Trace</title>
<style>
  :root{
    --bg:#f4f6f8; --card:#ffffff; --ink:#121a24; --muted:#5c6b7a;
    --line:#dde4ec; --brand:#0f6ab4; --brand-ink:#0a4f87;
    --ok:#137a4b; --ok-bg:#e6f6ee; --no:#b3261e; --no-bg:#fdeceb;
    --skip:#6b7280; --skip-bg:#eef1f4; --warn:#8a5a00; --warn-bg:#fff4d6;
    --fail:#7f1d1d; --fail-bg:#fbe3e3;
    --radius:10px; --shadow:0 1px 2px rgba(16,24,40,.06),0 1px 3px rgba(16,24,40,.08);
  }
  *{box-sizing:border-box}
  html,body{margin:0;padding:0}
  body{
    background:var(--bg); color:var(--ink);
    font:15px/1.55 "Segoe UI",system-ui,-apple-system,"Helvetica Neue",Arial,sans-serif;
    -webkit-font-smoothing:antialiased;
  }
  a{color:var(--brand);text-decoration:none}
  a:hover{text-decoration:underline}
  .wrap{max-width:1040px;margin:0 auto;padding:0 18px 80px}
  header.top{background:var(--card);border-bottom:1px solid var(--line);position:sticky;top:0;z-index:20;box-shadow:var(--shadow)}
  .top-inner{max-width:1040px;margin:0 auto;padding:12px 18px 10px}
  .top-row{display:flex;align-items:center;gap:14px;flex-wrap:wrap}
  .brand{font-weight:700;font-size:15px;letter-spacing:.2px}
  .brand span{color:var(--muted);font-weight:500}
  .spacer{flex:1 1 auto}
  .rev{display:flex;align-items:center;gap:6px;font-size:13px;color:var(--muted)}
  .rev input{border:1px solid var(--line);border-radius:7px;padding:6px 9px;font:inherit;font-size:13px;width:150px;background:#fff;color:var(--ink)}
  .bar-row{display:flex;align-items:center;gap:12px;margin-top:9px;flex-wrap:wrap}
  .bar{flex:1 1 240px;height:9px;background:#e3e9f0;border-radius:99px;overflow:hidden;min-width:160px}
  .bar > i{display:block;height:100%;width:0;background:linear-gradient(90deg,#0f6ab4,#25a06b);transition:width .18s ease}
  .counts{font-size:13px;color:var(--muted);white-space:nowrap;font-variant-numeric:tabular-nums}
  .counts b{color:var(--ink)}
  .btn{
    appearance:none;border:1px solid var(--line);background:#fff;color:var(--ink);
    border-radius:8px;padding:7px 12px;font:inherit;font-size:13.5px;font-weight:600;
    cursor:pointer;transition:background .12s,border-color .12s,transform .06s;
  }
  .btn:hover{background:#f7f9fb;border-color:#c7d2de}
  .btn:active{transform:translateY(1px)}
  .btn.primary{background:var(--brand);border-color:var(--brand);color:#fff}
  .btn.primary:hover{background:var(--brand-ink);border-color:var(--brand-ink)}
  .btn.ghost{background:transparent}
  .btn:disabled{opacity:.5;cursor:not-allowed}
  .intro{background:var(--card);border:1px solid var(--line);border-radius:var(--radius);margin:18px 0;box-shadow:var(--shadow)}
  .intro summary{cursor:pointer;padding:14px 18px;font-weight:700;font-size:15px;list-style:none;display:flex;align-items:center;gap:8px}
  .intro summary::-webkit-details-marker{display:none}
  .intro summary::before{content:"▸";color:var(--muted);font-size:12px;transition:transform .15s}
  .intro[open] summary::before{transform:rotate(90deg)}
  .intro .body{padding:0 18px 18px;border-top:1px solid var(--line);margin-top:2px}
  .intro h3{font-size:13px;text-transform:uppercase;letter-spacing:.6px;color:var(--muted);margin:16px 0 7px}
  .intro ol,.intro ul{margin:0;padding-left:20px}
  .intro li{margin:4px 0}
  .crit{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:10px;margin:8px 0 0}
  .crit div{background:#f8fafc;border:1px solid var(--line);border-radius:8px;padding:9px 11px;font-size:13.5px}
  .crit b{display:block;margin-bottom:2px}
  .note{font-size:13px;color:var(--muted)}
  .callout{background:var(--warn-bg);border:1px solid #f0dca4;border-radius:8px;padding:10px 12px;font-size:13.5px;margin-top:12px}
  .filters{background:var(--card);border:1px solid var(--line);border-radius:var(--radius);padding:12px 14px;display:flex;gap:10px;flex-wrap:wrap;align-items:center;box-shadow:var(--shadow);margin-bottom:14px}
  .filters label{font-size:12.5px;color:var(--muted);display:flex;flex-direction:column;gap:3px}
  .filters select,.filters input[type=search]{
    border:1px solid var(--line);border-radius:7px;padding:6px 9px;font:inherit;font-size:13.5px;background:#fff;color:var(--ink);
  }
  .filters input[type=search]{min-width:210px}
  .filters .chk{flex-direction:row;align-items:center;gap:6px;font-size:13.5px;color:var(--ink)}
  .filters .chk input{width:15px;height:15px}
  .hits{margin-left:auto;font-size:13px;color:var(--muted);font-variant-numeric:tabular-nums}
  .card{background:var(--card);border:1px solid var(--line);border-left:5px solid #c9d4e0;border-radius:var(--radius);padding:14px 16px;margin-bottom:12px;box-shadow:var(--shadow);scroll-margin-top:96px}
  .card.v-dung{border-left-color:var(--ok)}
  .card.v-loai,.card.v-sai{border-left-color:var(--no)}
  .card.v-skip{border-left-color:#9aa6b2}
  .card.hide{display:none}
  .card h2{font-size:17px;line-height:1.3;margin:0 0 3px;font-weight:700;word-break:break-word}
  .card .pid{font:11.5px/1.4 ui-monospace,Consolas,monospace;color:#8b98a6;word-break:break-all}
  .badges{display:flex;gap:6px;flex-wrap:wrap;margin:7px 0 0}
  .badge{font-size:11.5px;font-weight:700;letter-spacing:.2px;border-radius:99px;padding:2px 9px;background:#eef2f6;color:#41505f;border:1px solid #e0e7ef}
  .badge.cat{background:#eaf3fb;color:#0a4f87;border-color:#cfe4f5}
  .badge.prio{background:var(--warn-bg);color:var(--warn);border-color:#f0dca4}
  .badge.fail{background:var(--fail-bg);color:var(--fail);border-color:#f3c7c7}
  .badge.ok{background:var(--ok-bg);color:var(--ok);border-color:#bfe6d2}
  .badge.recheck{background:#fdeceb;color:var(--no);border-color:#f3c7c7}
  .grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:6px 18px;margin:11px 0 0;font-size:13.5px}
  .grid .k{color:var(--muted);font-size:11.5px;text-transform:uppercase;letter-spacing:.4px;display:block}
  .mono{font-family:ui-monospace,Consolas,monospace;font-size:12.5px}
  .reasons{margin:12px 0 0;padding:10px 12px;background:#fbfcfd;border:1px solid var(--line);border-radius:8px}
  .reasons .ttl,.osm .ttl{font-size:11.5px;text-transform:uppercase;letter-spacing:.5px;color:var(--muted);margin-bottom:7px}
  .chip{display:block;margin:0 0 7px}
  .chip:last-child{margin-bottom:0}
  .chip .tag{display:inline-block;font:600 12px/1.5 ui-monospace,Consolas,monospace;border-radius:6px;padding:1px 7px;background:var(--warn-bg);color:var(--warn);border:1px solid #f0dca4;margin-right:7px;vertical-align:top}
  .chip.hard .tag{background:var(--fail-bg);color:var(--fail);border-color:#f3c7c7}
  .chip .hint{font-size:13px;color:#3d4a58}
  .draft{margin:10px 0 0;padding:10px 12px;background:#f3f0fb;border:1px solid #ddd3f3;border-radius:8px;font-size:13.5px}
  .draft .ttl{font-size:11.5px;text-transform:uppercase;letter-spacing:.5px;color:#5b4a8a;margin-bottom:6px}
  .draft .sv{font-weight:700}
  .vbtn.sugg:not(.on){border:2px dashed #7c5cc4}
  .osm{margin:10px 0 0;padding:10px 12px;background:#f5f9f6;border:1px solid #d5e8dc;border-radius:8px;font-size:13.5px}
  .osm .st{display:inline-block;font:600 11.5px/1.6 ui-monospace,Consolas,monospace;border-radius:6px;padding:0 6px;margin:0 6px 4px 0;border:1px solid var(--line);background:#fff}
  .osm .st.confirmed{color:var(--ok);border-color:#bfe6d2;background:var(--ok-bg)}
  .osm .st.conflict{color:var(--no);border-color:#f3c7c7;background:var(--no-bg)}
  .osm .st.osm_only{color:var(--warn);border-color:#f0dca4;background:var(--warn-bg)}
  .siblings{margin:10px 0 0;padding:10px 12px;background:#f8fafc;border:1px dashed #cfd9e3;border-radius:8px;font-size:13.5px}
  .siblings .ttl{font-size:11.5px;text-transform:uppercase;letter-spacing:.5px;color:var(--muted);margin-bottom:5px}
  .siblings ul{margin:0;padding-left:18px}
  .siblings li{margin:2px 0}
  .extra{margin:9px 0 0;font-size:13px;color:#3d4a58}
  .extra .k{color:var(--muted);font-weight:600}
  .edit{margin:11px 0 0;border:1px solid var(--line);border-radius:8px;background:#fbfcfd}
  .edit summary{cursor:pointer;padding:8px 12px;font-size:13px;font-weight:600;color:var(--brand)}
  .edit .eg{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:8px 14px;padding:4px 12px 12px}
  .edit label{display:flex;flex-direction:column;gap:3px;font-size:12px;color:var(--muted)}
  .edit input,.edit select{border:1px solid var(--line);border-radius:7px;padding:6px 8px;font:inherit;font-size:13.5px;background:#fff;color:var(--ink)}
  .edit input.bad{border-color:var(--no);background:var(--no-bg)}
  .edit .changed{font-size:12px;color:var(--warn);padding:0 12px 10px}
  .flags{display:none;flex-wrap:wrap;gap:6px 14px;margin-top:9px;font-size:13px}
  .card.v-sai .flags{display:flex}
  .flags label{display:flex;gap:5px;align-items:center}
  .actions{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-top:13px;padding-top:12px;border-top:1px solid var(--line)}
  .vbtn{min-width:86px}
  .vbtn.dung.on{background:var(--ok);border-color:var(--ok);color:#fff}
  .vbtn.loai.on,.vbtn.sai.on{background:var(--no);border-color:var(--no);color:#fff}
  .vbtn.skip.on{background:var(--skip);border-color:var(--skip);color:#fff}
  .vbtn.dung:hover:not(.on){background:var(--ok-bg);border-color:#bfe6d2;color:var(--ok)}
  .vbtn.loai:hover:not(.on),.vbtn.sai:hover:not(.on){background:var(--no-bg);border-color:#f3c7c7;color:var(--no)}
  .actions .note-in{flex:1 1 260px;min-width:200px}
  .actions textarea{
    width:100%;border:1px solid var(--line);border-radius:7px;padding:6px 9px;font:inherit;font-size:13px;
    resize:vertical;min-height:34px;background:#fff;color:var(--ink);
  }
  .actions textarea:focus,.filters select:focus,.filters input:focus,.rev input:focus,.edit input:focus,.edit select:focus{outline:2px solid #bcdaf3;outline-offset:1px}
  .empty{background:var(--card);border:1px dashed var(--line);border-radius:var(--radius);padding:28px;text-align:center;color:var(--muted)}
  footer{margin-top:22px;font-size:12px;color:#8b98a6;line-height:1.7;text-align:center}
  .toast{
    position:fixed;left:50%;bottom:22px;transform:translateX(-50%) translateY(12px);
    background:#121a24;color:#fff;padding:10px 16px;border-radius:9px;font-size:13.5px;
    opacity:0;pointer-events:none;transition:opacity .18s,transform .18s;z-index:50;max-width:90vw;
  }
  .toast.show{opacity:1;transform:translateX(-50%) translateY(0)}
  .hide{display:none!important}
  @media (max-width:640px){
    .top-inner{padding:10px 12px 9px}
    .wrap{padding:0 12px 70px}
    .rev input{width:120px}
    .actions .note-in{flex-basis:100%}
    .grid{grid-template-columns:1fr 1fr}
  }
  @media print{
    header.top,.filters,.actions,.intro,.edit{display:none!important}
    .card{break-inside:avoid;box-shadow:none}
    body{background:#fff}
  }
</style>
</head>
<body>
<header class="top">
  <div class="top-inner">
    <div class="top-row">
      <div class="brand">__TITLE__ <span>· __SNAPSHOT__ · __GENERATED__</span></div>
      <div class="spacer"></div>
      <div class="rev">
        <label for="reviewer">Người duyệt</label>
        <input id="reviewer" type="text" placeholder="Tên của bạn" autocomplete="off">
      </div>
      <button class="btn primary" id="export" type="button">Xuất JSONL</button>
    </div>
    <div class="bar-row">
      <div class="bar" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow="0" id="bar"><i id="barfill"></i></div>
      <div class="counts" id="counts">Đã làm <b>0</b>/__TOTAL__</div>
      <div class="counts" id="breakdown"></div>
    </div>
  </div>
</header>

<div class="wrap">
  <details class="intro" open>
    <summary>Việc cần làm &amp; tiêu chí (đọc 1 lần, ~2 phút)</summary>
    <div class="body">__INTRO__</div>
  </details>

  <div class="filters">
    <label>Category
      <select id="f-cat"><option value="">Tất cả</option></select>
    </label>
    <label class="review-only">Nhóm
      <select id="f-stage"><option value="">Tất cả</option><option value="recheck">Đã verified, cần xem lại</option><option value="queue">Hàng chờ</option></select>
    </label>
    <label class="review-only">Lý do
      <select id="f-reason"><option value="">Tất cả</option></select>
    </label>
    <label>Tìm kiếm
      <input id="f-q" type="search" placeholder="tên, type, poi_id, ghi chú…" autocomplete="off">
    </label>
    <label class="chk"><input id="f-todo" type="checkbox"> Chỉ chưa xử lý</label>
    <button class="btn ghost" id="f-reset" type="button">Xoá lọc</button>
    <div class="hits" id="hits"></div>
  </div>

  <div id="list"></div>
  <div class="empty hide" id="empty">Không có dòng nào khớp bộ lọc.</div>

  <footer>
    Snapshot <b>__SNAPSHOT__</b> · page hash <span class="mono">__HASH__</span> · tạo __GENERATED__ · __TOTAL__ dòng<br>
    Tiến độ lưu tại key <span class="mono" id="storekey"></span>
  </footer>
</div>

<div class="toast" id="toast" role="status" aria-live="polite"></div>

<script type="application/json" id="verify-data">__DATA__</script>
<script type="application/json" id="verify-meta">__META__</script>
<script>
(function () {
  "use strict";

  var DATA = JSON.parse(document.getElementById("verify-data").textContent);
  var META = JSON.parse(document.getElementById("verify-meta").textContent);
  var SAMPLE = META.mode === "sample";
  var VERDICTS = SAMPLE ? ["dung", "sai", "skip"] : ["dung", "loai", "skip"];
  var VLABEL = { dung: "Đúng", loai: "LOẠI", sai: "Sai", skip: "Bỏ qua" };
  var STORE_KEY = "davel-trace-verify:" + META.mode + ":" + META.snapshot + ":" + META.page_hash;
  var REASON_LABEL = {
    hours_missing: "Thiếu giờ mở cửa",
    rating_perfect: "Rating 5.0 tuyệt đối",
    near_duplicate: "Nghi trùng gần (<100 m)",
    duplicate_name: "Trùng tên",
    duration_outlier: "Thời lượng lệch bất thường",
    name_generic: "Tên chung chung / 1 token",
    ticket_unverified: "Giá vé chưa xác minh",
    type_unmapped: "Type không map được",
    type_cat_mismatch: "Type lệch category",
    coords_outside_bbox: "Toạ độ ngoài Đà Nẵng",
    coords_missing: "Thiếu toạ độ",
    name_missing: "Thiếu tên",
    source_missing: "Thiếu nguồn",
    type_missing: "Thiếu type",
    cat_missing: "Thiếu category",
    cat_unknown: "Category lạ",
    duplicate_poi_id: "Trùng poi_id",
    hours_format_invalid: "Giờ sai format",
    hours_out_of_range: "Giờ ngoài 00:00–23:59",
    hours_zero_length: "Giờ bắt đầu = kết thúc",
    osm_category_conflict: "OSM ghi loại hình khác",
    osm_hours_conflict: "Giờ lệch OSM > 30 phút",
    osm_hours_only: "Chỉ OSM có giờ dùng được",
    osm_duplicate: "Trùng POI khác (cùng đối tượng OSM)",
    hours_no_common_window: "Các ngày không có giờ mở chung",
    hours_inferred: "Giờ là suy luận",
    hours_inferred_dropped: "Giờ suy luận đã bị bỏ",
    ticket_unknown: "Chưa biết có vé không",
    not_destination: "Có thể không phải điểm đến",
    structure_only: "Máy hết cờ sau chuẩn hoá"
  };
  var REASON_HINT = {
    hours_missing: "Kiểm giờ thật trên Google Maps/website rồi nhập vào ô Giờ. Không có giờ: planner dùng khung an toàn của nhóm (xem dưới), chợ thì không xếp.",
    rating_perfect: "5.0 tuyệt đối thường do ít review hoặc review ảo — mở Maps xem số lượng review.",
    near_duplicate: "So với sibling bên dưới (tên + khoảng cách). Nếu là cùng một chỗ: giữ 1, LOẠI phần còn lại.",
    duplicate_name: "Trùng tên sau chuẩn hoá — xác nhận có phải cùng một điểm hay 2 chi nhánh khác nhau.",
    duration_outlier: "p50 lệch >60% median của category. Nếu vô lý, nhập thời lượng đúng vào ô Thời lượng.",
    name_generic: "Tên 1 token hoặc quá chung, dễ junk/trùng. Kiểm tên thật, nếu là quán nhỏ không phải điểm du lịch thì LOẠI.",
    ticket_unverified: "Có thể có vé nhưng chưa xác minh. Nếu là điểm thu vé, nhập giá vé người lớn vào ô Giá vé.",
    type_unmapped: "Nhãn type thô không map được sang 14 category. Chọn đúng Loại hình trước khi Đúng.",
    type_cat_mismatch: "Type và cat lệch nhau. Xem tên thật rồi chọn đúng Loại hình.",
    coords_outside_bbox: "Toạ độ nằm ngoài bbox cũ. Từ 1/7/2025 Hội An thuộc TP Đà Nẵng: điểm ở Hội An vẫn có thể giữ.",
    coords_missing: "Không có toạ độ → không dùng được cho route. LOẠI.",
    name_missing: "Không có tên → LOẠI.",
    source_missing: "Không có nguồn → LOẠI nếu không xác minh được.",
    type_missing: "Thiếu type → chọn Loại hình.",
    cat_missing: "Thiếu category → chọn Loại hình.",
    cat_unknown: "Category ngoài 14 nhóm → chọn Loại hình hoặc LOẠI.",
    duplicate_poi_id: "poi_id lặp trong snapshot — báo lại người ingest, không tự sửa.",
    hours_format_invalid: "Chuỗi giờ không khớp HH:MM-HH:MM → nhập lại giờ.",
    hours_out_of_range: "Giờ ngoài 00:00–23:59 → nhập lại giờ.",
    hours_zero_length: "Giờ bắt đầu trùng giờ kết thúc → nhập lại giờ.",
    osm_category_conflict: "OpenStreetMap ghi loại hình khác (xem khối OSM). Bên nào đúng? Sửa Loại hình nếu cần.",
    osm_hours_conflict: "Giờ của mình và của OSM lệch hơn 30 phút. Kiểm Google Maps, nhập giờ đúng.",
    osm_hours_only: "Giờ của mình không dùng được, OSM có giờ (xem khối OSM). Kiểm rồi nhập giờ.",
    osm_duplicate: "Hai POI cùng trỏ vào một đối tượng OSM. Nếu là cùng một chỗ: giữ 1, LOẠI cái còn lại.",
    hours_no_common_window: "Các biến thể giờ theo ngày không có giờ nào mở chung, planner không xếp được. Nhập giờ thường ngày.",
    hours_inferred: "Giờ được suy ra (\"suy luận\"), không có nguồn. Kiểm và nhập giờ thật nếu khác.",
    hours_inferred_dropped: "Giờ suy luận sai loại (vd quán ăn bị coi là bãi biển) đã bị bỏ. Nhập giờ thật.",
    ticket_unknown: "Điểm tham quan chưa rõ có thu vé không. Có vé: nhập giá vé; miễn phí: nhập 0.",
    not_destination: "Tên/tag giống văn phòng, shop online, dịch vụ giao hàng. Không phải điểm đến cho khách thì LOẠI.",
    structure_only: "Sau khi chuẩn hoá thời lượng, luật máy không còn cờ nào — nhưng luật chỉ kiểm cấu trúc. Kiểm như mọi dòng khác."
  };
  var FLAG_LABEL = {
    exists: "Không tồn tại / đã đóng", location: "Sai vị trí", category: "Sai loại hình",
    hours: "Sai giờ", duration: "Thời lượng vô lý", price: "Sai giá / vé",
    duplicate: "Trùng điểm khác", not_destination: "Không phải điểm đến"
  };
  var OSM_FIELD = { exists: "tồn tại", location: "vị trí", category: "loại hình", hours: "giờ" };
  var CAT_LABEL = {
    restaurant: "Nhà hàng", cafe: "Cà phê", attraction: "Điểm tham quan", landmark: "Di tích",
    temple: "Chùa, nhà thờ", shop: "Cửa hàng",
    spa: "Spa", lodging: "Lưu trú", bar: "Bar", market: "Chợ", beach: "Biển",
    nature: "Thiên nhiên", museum: "Bảo tàng", park: "Công viên", viewpoint: "Ngắm cảnh",
    transport: "Giao thông"
  };
  var BAND_LABEL = { cheap: "Rẻ (< 100k/người)", medium: "Trung bình (100–500k)", expensive: "Đắt (> 500k)" };
  var HOURS_RE = /^\d{1,2}:\d{2}\s*-\s*\d{1,2}:\d{2}(\s*,\s*\d{1,2}:\d{2}\s*-\s*\d{1,2}:\d{2})*$/;

  function $(id) { return document.getElementById(id); }
  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }
  function fmtCoord(v) { return (typeof v === "number" && isFinite(v)) ? v.toFixed(6) : "—"; }
  function mapsUrl(row) {
    if (typeof row.lat !== "number" || typeof row.lon !== "number") return "";
    return "https://www.google.com/maps/search/?api=1&query=" + row.lat + "," + row.lon;
  }
  function reasonLabel(key) { return REASON_LABEL[key] || key; }
  function catLabel(cat) { return CAT_LABEL[cat] ? CAT_LABEL[cat] + " (" + cat + ")" : (cat || "—"); }
  function money(v) { return typeof v === "number" ? v.toLocaleString("vi-VN") + " đ" : "—"; }

  var state = loadState();
  var byId = {};

  function loadState() {
    try {
      var raw = localStorage.getItem(STORE_KEY);
      if (!raw) return { reviewer: "", verdicts: {} };
      var parsed = JSON.parse(raw);
      if (!parsed || typeof parsed !== "object") return { reviewer: "", verdicts: {} };
      return {
        reviewer: typeof parsed.reviewer === "string" ? parsed.reviewer : "",
        verdicts: parsed.verdicts && typeof parsed.verdicts === "object" ? parsed.verdicts : {}
      };
    } catch (e) {
      return { reviewer: "", verdicts: {} };
    }
  }
  var saveTimer = null;
  function saveNow() {
    try { localStorage.setItem(STORE_KEY, JSON.stringify(state)); }
    catch (e) { toast("Không lưu được tiến độ (localStorage bị chặn)."); }
  }
  function saveSoon() {
    if (saveTimer) clearTimeout(saveTimer);
    saveTimer = setTimeout(function () { saveTimer = null; saveNow(); }, 250);
  }
  function toast(msg) {
    var el = $("toast");
    el.textContent = msg;
    el.classList.add("show");
    clearTimeout(toast._t);
    toast._t = setTimeout(function () { el.classList.remove("show"); }, 3200);
  }
  function entry(poiId) {
    if (!state.verdicts[poiId]) state.verdicts[poiId] = { verdict: null, note: "", ts: "" };
    return state.verdicts[poiId];
  }

  function verdictOf(row) {
    var v = state.verdicts[row.poi_id];
    return v && VERDICTS.indexOf(v.verdict) !== -1 ? v : null;
  }

  function reasonsOf(row) {
    var out = [];
    (row.hard || []).forEach(function (r) { out.push({ key: r, hard: true }); });
    (row.queue || []).forEach(function (r) { out.push({ key: r, hard: false }); });
    return out;
  }

  /* ---------- edits ---------- */
  function normHours(text) {
    // Google Maps copies use "–"/"—" and "h": accept them as plain "-" / ":".
    var t = String(text || "").trim().replace(/[‒-―−~]/g, "-")
      .replace(/(\d)\s*h\s*(\d{2})/gi, "$1:$2").replace(/;/g, ",");
    if (!t) return null;
    if (!HOURS_RE.test(t)) return false;
    var ok = true;
    var spans = t.split(",").map(function (part) {
      var ends = part.split("-").map(function (x) {
        var hm = x.trim().split(":");
        var h = Number(hm[0]), m = Number(hm[1]);
        if (h > 24 || m > 59 || (h === 24 && m > 0)) ok = false;
        return (h < 10 ? "0" : "") + h + ":" + hm[1];
      });
      if (ends[0] === ends[1]) ok = false;
      return ends[0] + "-" + ends[1];
    });
    // sessions of one day must not overlap (two weekday variants typed with a comma)
    var mins = spans.map(function (s) {
      var m = s.split("-").map(function (x) { var hm = x.split(":"); return Number(hm[0]) * 60 + Number(hm[1]); });
      return [m[0], m[1] > m[0] ? m[1] : m[1] + 1440];
    }).sort(function (a, b) { return a[0] - b[0]; });
    for (var i = 1; i < mins.length; i++) if (mins[i][0] <= mins[i - 1][1]) ok = false;
    return ok ? [spans.join(", ")] : false;
  }
  function intIn(text, lo, hi) {
    var t = String(text || "").trim();
    if (!t) return null;
    if (!/^\d+$/.test(t)) return false;
    var n = Number(t);
    return n >= lo && n <= hi ? n : false;
  }
  // field -> parsed value (null = unchanged, false = invalid)
  function parseEdit(field, raw) {
    if (field === "opening_hours") return normHours(raw);
    if (field === "visit_p50") return intIn(raw, 5, 600);
    if (field === "ticket_vnd") return intIn(raw, 0, 5000000);
    return raw ? raw : null;  // cat, price_band selects
  }
  function editsOf(poiId) {
    var v = state.verdicts[poiId];
    var raw = (v && v.raw) || {};
    var row = byId[poiId] ? byId[poiId].row : {};
    var current = { opening_hours: JSON.stringify(row.hours || []), cat: row.cat,
                    visit_p50: row.dur_p50, ticket_vnd: row.ticket_vnd, price_band: row.price_band };
    var out = {}, bad = [];
    Object.keys(raw).forEach(function (f) {
      var val = parseEdit(f, raw[f]);
      if (val === false) bad.push(f);
      else if (val !== null && (f === "opening_hours" ? JSON.stringify(val) : val) !== current[f]) out[f] = val;
    });
    return { edits: out, bad: bad };
  }

  function draftBlock(row) {
    var d = row.draft;
    if (!d) return "";
    var g = d.google || {};
    var lines = ['<span class="sv">Gợi ý: ' + esc(VLABEL[d.suggest] || d.suggest) + "</span> — " + esc(d.note || "")];
    var facts = [];
    if (g.status) facts.push("<b>" + esc(g.status) + "</b>");
    if (g.name && g.name !== row.name) facts.push("tên trên Google: <b>" + esc(g.name) + "</b>");
    if (g.rating) facts.push(esc(g.rating) + "★ (" + esc(g.reviews) + " đánh giá)");
    if (g.category) facts.push(esc(String(g.category).replace(/·$/, "")));
    if (facts.length) lines.push("Google Maps: " + facts.join(" · "));
    if (g.hours && g.hours.length) {
      var spans = g.hours.map(function (h) { return h.slice(h.indexOf(",") + 1).replace(/ đến /g, "–"); });
      var same = g.hours.length === 7 && spans.every(function (x) { return x === spans[0]; });
      lines.push('Giờ Google: <span class="mono">' + esc(same ? "mọi ngày " + spans[0]
        : g.hours.map(function (h) { return h.replace(/ đến /g, "–"); }).join(" | ")) + "</span>");
    }
    var keys = Object.keys(d.edits || {});
    if (keys.length) lines.push("Đã điền sẵn vào ô sửa: " + esc(keys.map(function (k) {
      var v = d.edits[k]; return k + " = " + (Array.isArray(v) ? v.join(", ") : v); }).join("; ")));
    return '<div class="draft"><div class="ttl">Gợi ý, tra Google Maps ngày ' + esc(d.checked_at || "") +
      " — bấm nút để xác nhận</div>" + lines.join("<br>") + "</div>";
  }

  function osmBlock(row) {
    var o = row.osm;
    if (!o) return "";
    var st = Object.keys(OSM_FIELD).map(function (f) {
      var s = (o.fields || {})[f] || "—";
      return '<span class="st ' + esc(s) + '">' + esc(OSM_FIELD[f]) + ": " + esc(s) + "</span>";
    }).join("");
    var lines = [];
    if (o.osm) {
      lines.push("Khớp <b>" + esc(o.name) + "</b> cách " + esc(o.dist_m) + " m" +
        (o.matched_name && o.matched_name !== o.name ? " (qua tên phụ <b>" + esc(o.matched_name) + "</b>)" : "") +
        (o.url ? ' · <a href="' + esc(o.url) + '" target="_blank" rel="noopener">OSM ↗</a>' : ""));
      if (o.tags && o.tags.length) lines.push('Tag OSM: <span class="mono">' + esc(o.tags.join(", ")) + "</span>");
    } else {
      lines.push('<span class="note">Không tìm thấy đối tượng OSM cùng tên trong 150 m (chỉ có 1 nguồn).</span>');
    }
    if (o.hours_raw) lines.push("Giờ OSM: <span class=\"mono\">" + esc(o.hours_raw) + "</span>" +
      (o.closed && o.closed.length ? " · nghỉ: " + esc(o.closed.join(", ")) : ""));
    if (o.dups && o.dups.length) lines.push("Cùng đối tượng OSM với: <b>" + esc(o.dups.join(" · ")) + "</b>");
    return '<div class="osm"><div class="ttl">Đối chiếu OpenStreetMap</div>' + st + "<div>" + lines.join("<br>") + "</div></div>";
  }

  function editBlock(row) {
    var v = state.verdicts[row.poi_id];
    var raw = (v && v.raw) || {};
    var catOpts = '<option value="">— giữ: ' + esc(catLabel(row.cat)) + " —</option>" +
      META.cats.map(function (c) {
        return '<option value="' + c + '"' + (raw.cat === c ? " selected" : "") + ">" + esc(catLabel(c)) + "</option>";
      }).join("");
    var bandOpts = '<option value="">— giữ: ' + esc(row.price_band ? BAND_LABEL[row.price_band] : "chưa có") + " —</option>" +
      META.price_bands.map(function (b) {
        return '<option value="' + b + '"' + (raw.price_band === b ? " selected" : "") + ">" + esc(BAND_LABEL[b]) + "</option>";
      }).join("");
    function inp(field, ph, type) {
      return '<input data-f="' + field + '" type="' + (type || "text") + '" placeholder="' + esc(ph) +
        '" value="' + esc(raw[field] || "") + '" autocomplete="off">';
    }
    var open = Object.keys(raw).some(function (k) { return raw[k]; });
    return '<details class="edit"' + (open ? " open" : "") + "><summary>Sửa dữ liệu (để trống = giữ nguyên)</summary>" +
      '<div class="eg">' +
        "<label>Giờ mở cửa (HH:MM-HH:MM, nhiều ca cách bằng dấu phẩy)" +
          inp("opening_hours", row.hours.length ? row.hours.join(" · ") : "vd 07:00-11:30, 13:30-17:00") + "</label>" +
        '<label>Loại hình<select data-f="cat">' + catOpts + "</select></label>" +
        "<label>Thời lượng ghé (phút)" + inp("visit_p50", row.dur_p50 ? "hiện " + row.dur_p50 : "vd 60", "text") + "</label>" +
        "<label>Giá vé người lớn (đ, miễn phí = 0)" + inp("ticket_vnd", typeof row.ticket_vnd === "number" ? "hiện " + row.ticket_vnd : "vd 60000", "text") + "</label>" +
        '<label>Mức giá<select data-f="price_band">' + bandOpts + "</select></label>" +
      "</div>" + '<div class="changed" data-changed></div></details>';
  }

  function flagBlock(row) {
    var v = state.verdicts[row.poi_id];
    var on = (v && v.flags) || [];
    return '<div class="flags"><span class="note">Sai ở đâu?</span>' + META.flags.map(function (f) {
      return '<label><input type="checkbox" data-flag="' + f + '"' + (on.indexOf(f) !== -1 ? " checked" : "") + ">" + esc(FLAG_LABEL[f]) + "</label>";
    }).join("") + "</div>";
  }

  function renderCard(row, idx) {
    var v = verdictOf(row);
    var cls = "card" + (v ? " v-" + v.verdict : "");
    var url = mapsUrl(row);
    var hours = row.hours && row.hours.length ? row.hours.join(" · ") : null;
    var safe = !hours && row.safe_hours ? (row.safe_hours.length ? row.safe_hours.join(", ") : "không có — chưa xếp được") : null;

    var reasons = "";
    if (!SAMPLE) {
      var rs = reasonsOf(row);
      reasons = rs.length ? '<div class="reasons"><div class="ttl">' + (row.decision === "recheck" ? "Vì sao cần xem lại" : "Lý do bị queue — cần kiểm gì") + "</div>" +
        rs.map(function (r) {
          return '<div class="chip' + (r.hard ? " hard" : "") + '">' +
            '<span class="tag">' + esc(r.key) + "</span>" +
            '<span class="hint"><b>' + esc(reasonLabel(r.key)) + ":</b> " +
            esc(REASON_HINT[r.key] || "Máy không tự quyết được — cần người xem.") + "</span></div>";
        }).join("") + "</div>" : "";
    }

    var sib = "";
    if (row.siblings && row.siblings.length) {
      sib = '<div class="siblings"><div class="ttl">Sibling nghi trùng (' + row.siblings.length + ")</div><ul>" +
        row.siblings.map(function (s) {
          var extra = [];
          if (s.dist_m != null) extra.push("≈ " + s.dist_m + " m");
          if (s.cat) extra.push(esc(s.cat));
          if (s.hours && s.hours.length) extra.push("giờ: " + esc(s.hours.join(" · ")));
          if (s.verified) extra.push("đã verified");
          var link = (typeof s.lat === "number" && typeof s.lon === "number")
            ? ' · <a href="https://www.google.com/maps/search/?api=1&query=' + s.lat + "," + s.lon + '" target="_blank" rel="noopener">Maps</a>'
            : "";
          return "<li><b>" + esc(s.name) + "</b>" +
            (extra.length ? ' <span class="note">(' + extra.join(" · ") + ")</span>" : "") + link +
            '<br><span class="pid">' + esc(s.poi_id) + "</span></li>";
        }).join("") + "</ul></div>";
    }

    var extras = [];
    if (row.access_note) extras.push('<div><span class="k">Ghi chú truy cập:</span> ' + esc(row.access_note) + "</div>");
    if (row.hours_note) extras.push('<div><span class="k">Ghi chú giờ:</span> ' + esc(row.hours_note) + "</div>");
    if (row.hours_source) extras.push('<div><span class="k">Nguồn giờ:</span> ' + esc(row.hours_source) + "</div>");
    if (row.web_evidence) extras.push('<div><span class="k">Bằng chứng web:</span> ' + esc(row.web_evidence) + "</div>");

    var badges = '<span class="badge cat">' + esc(catLabel(row.cat)) + "</span>";
    if (row.decision === "fail") badges += '<span class="badge fail">FAIL · vi phạm cứng</span>';
    if (row.decision === "recheck") badges += '<span class="badge recheck">đã verified · đang có trong plan</span>';
    if (!SAMPLE && META.priority_cats.indexOf(row.cat) !== -1) badges += '<span class="badge prio">ưu tiên</span>';

    var sugg = row.draft ? row.draft.suggest : null;
    var buttons = VERDICTS.map(function (k) {
      return '<button class="btn vbtn ' + k + (v && v.verdict === k ? " on" : "") + (sugg === k ? " sugg" : "") +
        '" type="button" data-verdict="' + k + '"' + (sugg === k ? ' title="Gợi ý"' : "") + ">" + VLABEL[k] + "</button>";
    }).join("");

    return '<article class="' + cls + '" id="row-' + idx + '" data-id="' + esc(row.poi_id) + '">' +
        "<h2>" + esc(row.name || "(không tên)") + "</h2>" +
        '<div class="pid">' + esc(row.poi_id) + "</div>" +
        '<div class="badges">' + badges + "</div>" +
        '<div class="grid">' +
          '<div><span class="k">Giờ mở cửa</span>' + (hours ? esc(hours) : '<span class="note">— (thiếu)' +
            (safe ? " · planner dùng khung an toàn: " + esc(safe) : "") + "</span>") + "</div>" +
          '<div><span class="k">Thời lượng ghé</span>' + (row.dur_p50 ? esc(row.dur_p50) + " phút" +
            (row.dur_source === "human" ? " (người nhập)" : ' <span class="note">(ước lượng theo loại)</span>') : "—") + "</div>" +
          '<div><span class="k">Vé / mức giá</span>' + money(row.ticket_vnd) + " · " + esc(row.price_band ? BAND_LABEL[row.price_band] : "chưa có mức giá") + "</div>" +
          '<div><span class="k">Rating</span>' + (typeof row.rating === "number" ? row.rating.toFixed(1) : "—") + "</div>" +
          '<div><span class="k">Type (nhãn thô)</span>' + esc(row.type || "—") + "</div>" +
          '<div><span class="k">Toạ độ</span><span class="mono">' + fmtCoord(row.lat) + ", " + fmtCoord(row.lon) + "</span>" +
            (url ? ' · <a href="' + url + '" target="_blank" rel="noopener">Google Maps ↗</a>' : "") + "</div>" +
        "</div>" +
        reasons + (SAMPLE ? "" : draftBlock(row) + osmBlock(row)) + sib +
        (extras.length ? '<div class="extra">' + extras.join("") + "</div>" : "") +
        (SAMPLE ? "" : editBlock(row)) +
        '<div class="actions">' + buttons +
          '<div class="note-in"><textarea rows="1" placeholder="Ghi chú (tuỳ chọn) — vd: trùng quán bên cạnh, giờ lấy từ Maps…" aria-label="Ghi chú cho ' + esc(row.name) + '">' + esc(v ? v.note || "" : (state.verdicts[row.poi_id] || {}).note || "") + "</textarea></div>" +
        "</div>" + (SAMPLE ? flagBlock(row) : "") +
      "</article>";
  }

  function buildList() {
    var parts = [];
    DATA.forEach(function (row, idx) {
      byId[row.poi_id] = { row: row, idx: idx };
      // a draft pre-fills the edit fields once; the reviewer's own input wins
      if (row.draft && row.draft.edits && Object.keys(row.draft.edits).length &&
          !(state.verdicts[row.poi_id] && state.verdicts[row.poi_id].raw)) {
        entry(row.poi_id).raw = {};
        Object.keys(row.draft.edits).forEach(function (k) {
          var val = row.draft.edits[k];
          state.verdicts[row.poi_id].raw[k] = Array.isArray(val) ? val.join(", ") : String(val);
        });
      }
      parts.push(renderCard(row, idx));
    });
    $("list").innerHTML = parts.join("");
    DATA.forEach(function (row) { refreshEdits(row.poi_id); });
  }

  function cardOf(poiId) {
    var e = byId[poiId];
    return e ? document.getElementById("row-" + e.idx) : null;
  }

  function setVerdict(poiId, verdict) {
    var cur = entry(poiId);
    var card = cardOf(poiId);
    var textarea = card ? card.querySelector("textarea") : null;
    if (textarea) cur.note = textarea.value;
    cur.verdict = cur.verdict === verdict ? null : verdict;
    cur.ts = new Date().toISOString();
    saveNow();
    updateCardUI(poiId);
    updateProgress();
    applyFilters();
  }

  function updateCardUI(poiId) {
    var e = byId[poiId];
    var card = cardOf(poiId);
    if (!e || !card) return;
    var v = verdictOf(e.row);
    VERDICTS.forEach(function (k) { card.classList.toggle("v-" + k, !!v && v.verdict === k); });
    card.querySelectorAll(".vbtn").forEach(function (b) {
      b.classList.toggle("on", !!v && b.getAttribute("data-verdict") === v.verdict);
    });
  }

  function refreshEdits(poiId) {
    var card = cardOf(poiId);
    if (!card || SAMPLE) return;
    var parsed = editsOf(poiId);
    card.querySelectorAll("[data-f]").forEach(function (el) {
      el.classList.toggle("bad", parsed.bad.indexOf(el.getAttribute("data-f")) !== -1);
    });
    var keys = Object.keys(parsed.edits);
    var box = card.querySelector("[data-changed]");
    if (box) box.textContent = parsed.bad.length ? "Ô đỏ chưa đúng định dạng — sửa trước khi xuất."
      : (keys.length ? "Sẽ ghi: " + keys.join(", ") : "");
  }

  function updateProgress() {
    var n = {};
    VERDICTS.forEach(function (k) { n[k] = 0; });
    DATA.forEach(function (row) {
      var v = verdictOf(row);
      if (v) n[v.verdict]++;
    });
    var done = VERDICTS.reduce(function (s, k) { return s + n[k]; }, 0);
    var total = DATA.length;
    var pct = total ? Math.round(done / total * 100) : 0;
    $("barfill").style.width = pct + "%";
    $("bar").setAttribute("aria-valuenow", String(pct));
    $("counts").innerHTML = "Đã làm <b>" + done + "</b>/" + total + " (" + pct + "%)";
    $("breakdown").textContent = VERDICTS.map(function (k) { return VLABEL[k] + " " + n[k]; }).join(" · ");
  }

  function updateHits() {
    var visible = document.querySelectorAll("#list .card:not(.hide)").length;
    $("hits").textContent = "Hiện " + visible + "/" + DATA.length;
    $("empty").classList.toggle("hide", visible !== 0);
  }

  function applyFilters() {
    var cat = $("f-cat").value;
    var stage = $("f-stage").value;
    var reason = $("f-reason").value;
    var q = $("f-q").value.trim().toLowerCase();
    var todoOnly = $("f-todo").checked;
    DATA.forEach(function (row, idx) {
      var card = document.getElementById("row-" + idx);
      if (!card) return;
      var ok = true;
      if (cat && row.cat !== cat) ok = false;
      if (ok && stage && (stage === "recheck") !== (row.decision === "recheck")) ok = false;
      if (ok && reason && (row.hard || []).concat(row.queue || []).indexOf(reason) === -1) ok = false;
      if (ok && todoOnly && verdictOf(row)) ok = false;
      if (ok && q) {
        var v = state.verdicts[row.poi_id];
        var hay = [row.name, row.type, row.poi_id, row.cat, row.source || "", (v && v.note) || ""]
          .join(" ").toLowerCase();
        if (hay.indexOf(q) === -1) ok = false;
      }
      card.classList.toggle("hide", !ok);
    });
    updateHits();
  }

  function fillFilters() {
    var cats = {}, reasons = {};
    DATA.forEach(function (row) {
      cats[row.cat] = (cats[row.cat] || 0) + 1;
      (row.hard || []).concat(row.queue || []).forEach(function (r) { reasons[r] = (reasons[r] || 0) + 1; });
    });
    var catSel = $("f-cat");
    Object.keys(cats).sort().forEach(function (cat) {
      var o = document.createElement("option");
      o.value = cat;
      o.textContent = (CAT_LABEL[cat] || cat) + " — " + cats[cat];
      catSel.appendChild(o);
    });
    var rSel = $("f-reason");
    Object.keys(reasons).sort(function (a, b) { return reasons[b] - reasons[a]; }).forEach(function (r) {
      var o = document.createElement("option");
      o.value = r;
      o.textContent = reasonLabel(r) + " — " + reasons[r];
      rSel.appendChild(o);
    });
    if (SAMPLE) document.querySelectorAll(".review-only").forEach(function (el) { el.classList.add("hide"); });
  }

  function pad(n) { return (n < 10 ? "0" : "") + n; }
  function exportJsonl() {
    var rows = [], bad = [];
    DATA.forEach(function (row) {
      var v = verdictOf(row);
      if (!v || v.verdict === "skip") return;
      var line = {
        poi_id: row.poi_id, verdict: v.verdict, note: v.note || "",
        reviewer: state.reviewer || "", ts: v.ts || new Date().toISOString(),
        page: META.mode, page_hash: META.page_hash, row_hash: row.row_hash
      };
      if (row.draft) line.draft_by = row.draft.by + "@" + row.draft.checked_at;
      if (SAMPLE) {
        if (v.verdict === "sai") line.flags = (v.flags || []).slice();
      } else {
        var parsed = editsOf(row.poi_id);
        if (parsed.bad.length) { bad.push(row.name); return; }
        if (Object.keys(parsed.edits).length) line.edits = parsed.edits;
      }
      rows.push(line);
    });
    if (bad.length) {
      toast("Còn " + bad.length + " thẻ có ô sửa sai định dạng (vd " + bad[0] + "). Sửa rồi xuất lại.");
      return;
    }
    if (!state.reviewer.trim()) {
      toast("Nhập tên người duyệt ở góc trên trước khi xuất.");
      $("reviewer").focus();
      return;
    }
    if (!rows.length) {
      toast("Chưa có dòng nào để xuất. (Bỏ qua không được xuất.)");
      return;
    }
    var now = new Date();
    var name = "verify_verdicts_" + META.mode + "_" + now.getFullYear() + pad(now.getMonth() + 1) + pad(now.getDate()) +
      "_" + state.reviewer.trim().replace(/[^A-Za-z0-9_-]+/g, "") + ".jsonl";
    var text = rows.map(function (r) { return JSON.stringify(r); }).join("\n") + "\n";
    var blob = new Blob([text], { type: "application/x-ndjson;charset=utf-8" });
    var a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = name;
    document.body.appendChild(a);
    a.click();
    setTimeout(function () {
      URL.revokeObjectURL(a.href);
      a.remove();
    }, 1500);
    toast("Đã xuất " + rows.length + " dòng → " + name);
  }

  /* ---------- wiring ---------- */
  $("reviewer").value = state.reviewer || "";
  $("reviewer").addEventListener("input", function () {
    state.reviewer = this.value;
    saveSoon();
  });
  $("export").addEventListener("click", exportJsonl);

  $("list").addEventListener("click", function (ev) {
    var btn = ev.target.closest(".vbtn");
    if (!btn) return;
    var card = btn.closest(".card");
    if (card) setVerdict(card.getAttribute("data-id"), btn.getAttribute("data-verdict"));
  });
  $("list").addEventListener("input", function (ev) {
    var card = ev.target.closest(".card");
    if (!card) return;
    var id = card.getAttribute("data-id");
    var cur = entry(id);
    if (ev.target.tagName === "TEXTAREA") {
      cur.note = ev.target.value;
    } else if (ev.target.hasAttribute("data-f")) {
      cur.raw = cur.raw || {};
      cur.raw[ev.target.getAttribute("data-f")] = ev.target.value;
      refreshEdits(id);
    } else if (ev.target.hasAttribute("data-flag")) {
      var f = ev.target.getAttribute("data-flag");
      cur.flags = (cur.flags || []).filter(function (x) { return x !== f; });
      if (ev.target.checked) cur.flags.push(f);
    }
    saveSoon();
  });
  $("list").addEventListener("change", function (ev) {
    if (ev.target.tagName === "SELECT" || ev.target.type === "checkbox") {
      ev.target.dispatchEvent(new Event("input", { bubbles: true }));
    }
  });

  ["f-cat", "f-stage", "f-reason", "f-q", "f-todo"].forEach(function (id) {
    $(id).addEventListener("input", applyFilters);
    $(id).addEventListener("change", applyFilters);
  });
  $("f-reset").addEventListener("click", function () {
    ["f-cat", "f-stage", "f-reason", "f-q"].forEach(function (id) { $(id).value = ""; });
    $("f-todo").checked = false;
    applyFilters();
  });

  $("storekey").textContent = STORE_KEY;
  buildList();
  fillFilters();
  updateProgress();
  applyFilters();
  if (Object.keys(state.verdicts).length) {
    toast("Đã khôi phục tiến độ đã lưu cho trang này.");
  }
})();
</script>
</body>
</html>
"""

INTRO = {
    "review": """
<h3>1. Việc cần làm</h3>
<ol>
  <li><b>Nhóm "đã verified, cần xem lại"</b> (lên đầu): POI planner <u>đang xếp vào lịch</u> nhưng OpenStreetMap
    hoặc luật dữ liệu báo có vấn đề (loại hình lệch, giờ lệch, trùng, giờ suy luận…). Xem khối lý do + khối OSM.</li>
  <li><b>Nhóm hàng chờ</b>: POI máy chưa tự quyết được. Lưu trú đã được bỏ khỏi trang (planner không xếp lưu trú).</li>
  <li>Bấm <b>Đúng</b> nếu giữ được trong pool (POI hàng chờ sẽ được bật <code>verified</code>);
    <b>LOẠI</b> nếu không phải điểm đến / sai nặng / trùng (POI đã verified sẽ bị tắt);
    <b>Bỏ qua</b> nếu chưa đủ căn cứ — dòng Bỏ qua <u>không</u> được xuất.</li>
  <li>Thấy dữ liệu sai thì mở <b>"Sửa dữ liệu"</b> và nhập giá trị đúng: giờ, loại hình, thời lượng, giá vé, mức giá.
    Để trống = giữ nguyên. Ô sai định dạng sẽ đỏ và chặn xuất file.</li>
  <li>Tiến độ tự lưu trong trình duyệt (localStorage), theo đúng file + đúng dữ liệu.</li>
</ol>
<h3>2. Tiêu chí ngắn gọn (chi tiết: <code>docs/data/verify-criteria.md</code>, <code>docs/data/verify-samples.md</code>)</h3>
<div class="crit">
  <div><b>Tồn tại &amp; vị trí</b>Mở Google Maps: điểm còn hoạt động và đúng chỗ. Từ 1/7/2025 Hội An thuộc TP Đà Nẵng.</div>
  <div><b>Giờ mở cửa</b>Nhập giờ thường ngày, nhiều ca cách bằng dấu phẩy (vd <code>10:30-14:00, 17:00-22:00</code>). Qua đêm vẫn được (<code>18:00-02:00</code>).</div>
  <div><b>Loại hình</b>Bãi biển là <code>beach</code>, không phải <code>attraction</code>; đình/chùa/nhà thờ là <code>temple</code>, cầu/tượng là <code>landmark</code>, cửa hàng quà là <code>shop</code>.</div>
  <div><b>Thời lượng</b>Thời gian một khách thường ở lại (đình làng ~30 phút, bảo tàng ~90 phút). Số đang hiện là ước lượng theo loại.</div>
</div>
<div class="callout"><b>Nhắc lại:</b> mỗi dòng xuất ra có <code>row_hash</code>. Nếu dữ liệu POI đổi sau khi tạo trang,
  tool ingest sẽ từ chối dòng đó thay vì ghi đè. Đừng Đúng chỉ để đủ số.</div>
<h3>3. Xuất file &amp; gửi lại</h3>
<ol>
  <li>Nhập tên ở góc trên, bấm <b>Xuất JSONL</b>: tải về <code>verify_verdicts_review_YYYYMMDD_&lt;tên&gt;.jsonl</code>.</li>
  <li>Gửi file cho người phụ trách ingest (<code>python BE/ml/data/ingest_verdicts.py</code>) — <u>không</u> sửa tay <code>pois.json</code>.</li>
</ol>
""",
    "sample": """
<h3>1. Việc cần làm (đo độ chính xác của đợt tự verify)</h3>
<ol>
  <li>Mỗi thẻ là một POI <b>đã được máy bật verified</b>, rút ngẫu nhiên theo loại hình. Trang cố ý <u>không</u>
    hiện lý do của máy hay kết quả OSM, để bạn chấm độc lập.</li>
  <li>Mở Google Maps, kiểm: còn tồn tại, đúng vị trí, đúng loại hình, giờ đúng, thời lượng hợp lý, giá/vé hợp lý,
    không trùng điểm khác, là điểm đến cho khách du lịch.</li>
  <li>Tất cả đều ổn: <b>Đúng</b>. Có ít nhất một chỗ sai: <b>Sai</b> và tick chỗ sai. Không đủ căn cứ: <b>Bỏ qua</b>.</li>
  <li><b>Hai người chấm riêng</b>, không bàn với nhau trước khi xuất file — độ đồng thuận giữa hai người cũng được đo.</li>
</ol>
<div class="callout"><b>Gate:</b> đợt tự verify chỉ được tin khi độ chính xác ≥ 95% và cận dưới khoảng tin cậy ≥ 90%
  (<code>python BE/ml/data/verify_precision.py file1.jsonl file2.jsonl</code>).</div>
<h3>2. Xuất file</h3>
<ol><li>Nhập tên, bấm <b>Xuất JSONL</b>: <code>verify_verdicts_sample_YYYYMMDD_&lt;tên&gt;.jsonl</code>, gửi lại.</li></ol>
""",
}
TITLE = {"review": "Duyệt POI", "sample": "Mẫu đo độ chính xác"}


def render(rows: list[dict], meta: dict) -> str:
    html = PAGE_TEMPLATE
    html = html.replace("__DATA__", _script_json(rows))
    html = html.replace("__META__", _script_json(meta))
    html = html.replace("__INTRO__", INTRO[meta["mode"]])
    html = html.replace("__TITLE__", TITLE[meta["mode"]])
    html = html.replace("__SNAPSHOT__", _esc_html(meta["snapshot"]))
    html = html.replace("__GENERATED__", _esc_html(meta["generated"]))
    html = html.replace("__HASH__", _esc_html(meta["page_hash"]))
    html = html.replace("__TOTAL__", str(len(rows)))
    return html


def _esc_html(value: Any) -> str:
    return (
        str(value)
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--snapshot", type=Path, default=DEFAULT_SNAPSHOT)
    parser.add_argument("--mode", choices=("review", "sample"), default="review")
    parser.add_argument("--size", type=int, default=80, help="sample size (--mode sample)")
    parser.add_argument("--seed", type=int, default=20261030, help="sample seed (--mode sample)")
    parser.add_argument("--out", type=Path, default=None)
    args = parser.parse_args(argv)

    snapshot = args.snapshot
    if not (snapshot / "pois.json").is_file():
        raise SystemExit(f"missing {snapshot / 'pois.json'}")
    if args.mode == "review":
        if not (snapshot / "auto_verify_queue.jsonl").is_file():
            raise SystemExit(f"missing {snapshot / 'auto_verify_queue.jsonl'}")
        rows, meta = build_rows(snapshot)
    else:
        rows, meta = build_sample(snapshot, args.size, args.seed)
    out = args.out or DEFAULT_OUT[args.mode]
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(render(rows, meta), encoding="utf-8", newline="\n")

    counts: dict[str, int] = {}
    reasons: dict[str, int] = {}
    for row in rows:
        counts[row["cat"]] = counts.get(row["cat"], 0) + 1
        for key in row.get("hard", []) + row.get("queue", []):
            reasons[key] = reasons.get(key, 0) + 1
    print(f"wrote {out} ({out.stat().st_size:,} bytes)")
    print(f"mode={args.mode} rows={len(rows)} snapshot={meta['snapshot']} "
          f"page_hash={meta['page_hash']}")
    if args.mode == "review":
        print(f"recheck={meta['recheck']} queue_hash={meta['queue_hash']} "
              f"queue_excluded={meta['queue_excluded']}")
    else:
        print(f"population={meta['population']} seed={meta['seed']} strata={meta['strata']}")
    print("cats: " + ", ".join(f"{k}={v}" for k, v in sorted(counts.items())))
    if reasons:
        print("reasons: " + ", ".join(f"{k}={v}" for k, v in sorted(reasons.items())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
