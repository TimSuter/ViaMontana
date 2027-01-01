from __future__ import annotations

from pathlib import Path
from typing import Annotated, Literal

from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import Response
from fastapi.staticfiles import StaticFiles

from db_schema import DEFAULT_DATABASE_PATH
from export_service import ExportTripRequest, LegNotFoundError, resolve_trip
from gpx_export import build_gpx_zip
from pdf_export import build_trip_pdf
from planner import (
    DEFAULT_FITNESS_LEVEL,
    DEFAULT_RESULT_LIMIT,
    MAX_DAYS,
    MAX_FITNESS_LEVEL,
    MAX_RESULT_LIMIT,
    MIN_FITNESS_LEVEL,
    DatabaseNotReadyError,
    HutMarker,
    NextHut,
    RouteLeg,
    SearchResponse,
    get_access_leg,
    get_next_huts,
    list_access_huts,
    list_hut_markers,
    search_itineraries,
)

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_DATABASE = DEFAULT_DATABASE_PATH
MEDIA_DIR = BASE_DIR / "media"

app = FastAPI(title="ViaMontana API")
app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["Content-Disposition"],
)
if MEDIA_DIR.exists():
    app.mount("/media", StaticFiles(directory=MEDIA_DIR), name="media")


def normalize_result_limit(value: str | None) -> int:
    if value in (None, "", "null"):
        return DEFAULT_RESULT_LIMIT
    try:
        limit = int(value)
    except ValueError as error:
        raise HTTPException(status_code=422, detail="limit must be an integer.") from error
    if not 1 <= limit <= MAX_RESULT_LIMIT:
        raise HTTPException(
            status_code=422, detail=f"limit must be between 1 and {MAX_RESULT_LIMIT}."
        )
    return limit


def database_path() -> Path:
    return DEFAULT_DATABASE


def _handle_db_call(fn, *args, **kwargs):
    try:
        return fn(*args, **kwargs)
    except DatabaseNotReadyError as error:
        raise HTTPException(status_code=503, detail=str(error)) from error


def _validate_fitness_level(fitness_level: int) -> int:
    if not MIN_FITNESS_LEVEL <= fitness_level <= MAX_FITNESS_LEVEL:
        raise HTTPException(
            status_code=422,
            detail=f"fitness_level must be between {MIN_FITNESS_LEVEL} and {MAX_FITNESS_LEVEL}.",
        )
    return fitness_level


@app.get("/")
def root() -> dict[str, str]:
    return {"name": "ViaMontana API", "status": "ok", "docs": "/docs"}


@app.get("/api/access-huts")
def access_huts() -> dict[str, list[str]]:
    return {"huts": _handle_db_call(list_access_huts, database_path())}


@app.get("/api/hut-markers", response_model=list[HutMarker])
def hut_markers() -> list[HutMarker]:
    return _handle_db_call(list_hut_markers, database_path())


@app.get("/api/next-huts", response_model=list[NextHut])
def next_huts(
    start_hut: str,
    min_duration_h: Annotated[float, Query(ge=0)] = 0,
    max_duration_h: Annotated[float, Query(ge=0)] = 14,
    min_elevation_change_m: Annotated[float, Query(ge=0)] = 0,
    max_elevation_change_m: Annotated[float, Query(ge=0)] = 5000,
    max_category: str | None = None,
    include_suggestions: bool = False,
    excluded_huts: Annotated[list[str] | None, Query()] = None,
    fitness_level: Annotated[
        int, Query(ge=MIN_FITNESS_LEVEL, le=MAX_FITNESS_LEVEL)
    ] = DEFAULT_FITNESS_LEVEL,
) -> list[NextHut]:
    _validate_fitness_level(fitness_level)
    if min_duration_h > max_duration_h or min_elevation_change_m > max_elevation_change_m:
        raise HTTPException(
            status_code=400, detail="Minimum limits must not exceed maximum limits."
        )
    return _handle_db_call(
        get_next_huts,
        database_path(),
        start_hut=start_hut,
        min_duration_h=min_duration_h,
        max_duration_h=max_duration_h,
        min_elevation_change_m=min_elevation_change_m,
        max_elevation_change_m=max_elevation_change_m,
        max_category=max_category,
        include_suggestions=include_suggestions,
        excluded_huts=excluded_huts,
        fitness_level=fitness_level,
    )


@app.get("/api/access-leg", response_model=RouteLeg)
def access_leg(
    hut: str,
    direction: Literal["arrival", "departure"],
    fitness_level: Annotated[
        int, Query(ge=MIN_FITNESS_LEVEL, le=MAX_FITNESS_LEVEL)
    ] = DEFAULT_FITNESS_LEVEL,
) -> RouteLeg:
    _validate_fitness_level(fitness_level)
    leg = _handle_db_call(
        get_access_leg,
        database_path(),
        hut,
        direction,
        fitness_level=fitness_level,
    )
    if leg is None:
        raise HTTPException(
            status_code=404, detail="No mapped access leg is available in this direction."
        )
    return leg


@app.get("/api/search", response_model=SearchResponse)
def search_routes(
    start_hut: str,
    days: Annotated[int, Query(ge=2, le=MAX_DAYS)],
    min_duration_h: Annotated[float, Query(ge=0)] = 2.0,
    max_duration_h: Annotated[float, Query(ge=0)] = 14.0,
    min_elevation_change_m: Annotated[float, Query(ge=0)] = 0.0,
    max_elevation_change_m: Annotated[float, Query(ge=0)] = 5000.0,
    max_category: str | None = None,
    limit: str | None = None,
    include_geometry: bool = False,
    fitness_level: Annotated[
        int, Query(ge=MIN_FITNESS_LEVEL, le=MAX_FITNESS_LEVEL)
    ] = DEFAULT_FITNESS_LEVEL,
) -> SearchResponse:
    _validate_fitness_level(fitness_level)
    result_limit = normalize_result_limit(limit)
    if not 2 <= days <= MAX_DAYS:
        raise HTTPException(
            status_code=422,
            detail=f"days must be between 2 and {MAX_DAYS}, including arrival and departure.",
        )
    if max_duration_h < min_duration_h:
        raise HTTPException(status_code=400, detail="max_duration_h must be >= min_duration_h.")
    if max_elevation_change_m < min_elevation_change_m:
        raise HTTPException(
            status_code=400,
            detail="max_elevation_change_m must be >= min_elevation_change_m.",
        )
    return _handle_db_call(
        search_itineraries,
        database_path(),
        start_hut=start_hut,
        days=days,
        min_duration_h=min_duration_h,
        max_duration_h=max_duration_h,
        min_elevation_change_m=min_elevation_change_m,
        max_elevation_change_m=max_elevation_change_m,
        max_category=max_category,
        limit=result_limit,
        include_geometry=include_geometry,
        fitness_level=fitness_level,
    )


def _resolve_trip_or_http(request: ExportTripRequest):
    try:
        return resolve_trip(database_path(), request)
    except DatabaseNotReadyError as error:
        raise HTTPException(status_code=503, detail=str(error)) from error
    except LegNotFoundError as error:
        raise HTTPException(status_code=404, detail=str(error)) from error


@app.post("/api/export/gpx")
def export_gpx(request: ExportTripRequest) -> Response:
    trip = _resolve_trip_or_http(request)
    zip_bytes, filename = build_gpx_zip(trip)
    return Response(
        content=zip_bytes,
        media_type="application/zip",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@app.post("/api/export/pdf")
def export_pdf(request: ExportTripRequest) -> Response:
    trip = _resolve_trip_or_http(request)
    pdf_bytes, filename = build_trip_pdf(
        trip,
        map_source=request.map_source,
        logo_path=MEDIA_DIR / "logo.png",
    )
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )
