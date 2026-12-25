"""Public, read-only HTTP surface for the versioned Da Nang catalog."""

from fastapi import APIRouter, HTTPException, Query, Request, Response

from BE.app.modules.catalog.application import CatalogNotFound, get_place, search
from BE.app.modules.catalog.domain import CatalogUnavailable

router = APIRouter(tags=["catalog"])


@router.get("/v1/pois")
def list_pois(request: Request, q: str = Query(default="", max_length=120),
              category: str | None = Query(default=None, max_length=80),
              version: str | None = Query(default=None, max_length=128),
              limit: int = Query(default=30, ge=1, le=50),
              offset: int = Query(default=0, ge=0, le=10000)):
    try:
        payload = search(request.app.state.catalog_reader(), q, category,
                         limit=limit, offset=offset)
    except CatalogUnavailable as exc:
        raise HTTPException(status_code=503, detail="Catalog is temporarily unavailable.") from exc
    if version and version != payload["snapshot_version"]:
        raise HTTPException(status_code=404, detail="Catalog version not found.")
    return payload


@router.get("/v1/pois/location-index")
def place_location_index(request: Request, response: Response):
    """Give clients verified, routable public places to find nearby starts on-device."""
    try:
        catalog = request.app.state.catalog_reader()
    except CatalogUnavailable as exc:
        raise HTTPException(status_code=503, detail="Catalog is temporarily unavailable.") from exc
    matrix_ids = None
    matrix_reader = getattr(request.app.state, "matrix_reader", None)
    if matrix_reader is not None:
        try:
            raw_matrix = matrix_reader()
            cells = (
                raw_matrix.get("cells")
                if isinstance(raw_matrix, dict) and "cells" in raw_matrix
                else raw_matrix
            )
            if cells:
                matrix_ids = (
                    set(cells.row_ids)
                    if hasattr(cells, "row_ids")
                    else {key.split("->", 1)[0] for key in cells if isinstance(key, str)}
                )
        except (OSError, CatalogUnavailable, ValueError):
            matrix_ids = None
    response.headers["Cache-Control"] = "public, max-age=300"
    return {
        "snapshot_version": catalog["snapshot"],
        "items": [
            {"poi_id": row["poi_id"], "name": row["name"], "lat": row["lat"], "lon": row["lon"]}
            for row in catalog["pois"]
            if row.get("status") != "excluded"
            and row.get("verified") is True
            and (matrix_ids is None or row["poi_id"] in matrix_ids)
        ],
    }


@router.get("/v1/pois/{poi_id:path}")
def poi_detail(request: Request, poi_id: str):
    try:
        return get_place(request.app.state.catalog_reader(), poi_id)
    except CatalogNotFound as exc:
        raise HTTPException(status_code=404, detail="Place not found.") from exc
    except CatalogUnavailable as exc:
        raise HTTPException(status_code=503, detail="Catalog is temporarily unavailable.") from exc
