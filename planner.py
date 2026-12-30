"""Pure-Python query and itinerary planning logic for the unified SQLite schema."""

from __future__ import annotations

import sqlite3
from functools import lru_cache
from math import asin, cos, radians, sin, sqrt
from pathlib import Path
from typing import Literal

from pydantic import BaseModel

from db_schema import (
    DEFAULT_DATABASE_PATH,
    access_status_label,
    category_code,
    category_label,
    difficulty_status_label,
)
from geometry_codec import decode_polyline

MAX_DAYS = 10
DEFAULT_RESULT_LIMIT = 50
MAX_RESULT_LIMIT = 200
MAX_SEARCH_EXPANSIONS = 50_000
EARTH_RADIUS_KM = 6371.0088
GEOMETRY_KEY_PRECISION = 5

DEFAULT_FITNESS_LEVEL = 3
MIN_FITNESS_LEVEL = 1
MAX_FITNESS_LEVEL = 5

FITNESS_DURATION_MULTIPLIERS: dict[int, float] = {
    1: 1.30,  # Leisurely (+30% time)
    2: 1.15,  # Relaxed   (+15% time)
    3: 1.00,  # Standard  (Swiss signpost baseline)
    4: 0.85,  # Fit       (-15% time)
    5: 0.75,  # Fast      (-25% time)
}


def fitness_duration_multiplier(fitness_level: int = DEFAULT_FITNESS_LEVEL) -> float:
    try:
        return FITNESS_DURATION_MULTIPLIERS[fitness_level]
    except KeyError as error:
        raise ValueError(
            f"fitness_level must be between {MIN_FITNESS_LEVEL} and {MAX_FITNESS_LEVEL}."
        ) from error


def scale_duration_h(
    duration_h: float, fitness_level: int = DEFAULT_FITNESS_LEVEL
) -> float:
    return round(float(duration_h) * fitness_duration_multiplier(fitness_level), 3)

HIKING_CATEGORY_RANK = {
    "unknown": 0,
    "Wanderweg": 1,
    "Bergwanderweg": 2,
    "Alpinwanderweg": 3,
}


class DatabaseNotReadyError(FileNotFoundError):
    """Raised when the unified ViaMontana SQLite database does not exist."""


class RouteLeg(BaseModel):
    kind: Literal["hut_to_hut", "arrival", "departure"] = "hut_to_hut"
    access_hut: str | None = None
    start_point: tuple[float, float] | None = None
    end_point: tuple[float, float] | None = None
    start_hut: str
    destination_hut: str
    duration_h: float
    distance_km: float
    ascent_m: float
    descent_m: float
    elevation_change_m: float
    max_hiking_category: str
    difficulty_status: str
    geometry_wkt: str | None = None
    geometry_polyline: str | None = None


class NextHut(RouteLeg):
    is_suggestion: bool = False


class HutMarker(BaseModel):
    hut: str
    latitude: float
    longitude: float
    altitude_m: float | None = None


class Itinerary(BaseModel):
    huts: list[str]
    overnight_stays: int
    days: int
    target_duration_h: float
    duration_match_score: float
    average_daily_duration_h: float
    total_duration_h: float
    total_distance_km: float
    total_ascent_m: float
    total_descent_m: float
    total_elevation_change_m: float
    max_hiking_category: str
    difficulty_status: str
    legs: list[RouteLeg]


class SearchResponse(BaseModel):
    start_hut: str
    days: int
    result_count: int
    itineraries: list[Itinerary]


def connect_readonly(db_path: Path = DEFAULT_DATABASE_PATH) -> sqlite3.Connection:
    if not db_path.exists():
        raise DatabaseNotReadyError(
            f"Route database not found at {db_path}. Run fill_hiking_route_database.py first."
        )
    connection = sqlite3.connect(f"{db_path.resolve().as_uri()}?mode=ro", uri=True)
    connection.row_factory = sqlite3.Row
    return connection


def coords_to_wkt(coords: list[tuple[float, float]]) -> str:
    return "LINESTRING (" + ", ".join(f"{lon} {lat}" for lon, lat in coords) + ")"


def decode_geometry(
    data: bytes | str, is_reversed: bool = False
) -> tuple[str, str]:
    """Return (geometry_wkt, geometry_polyline) for a stored polyline BLOB/text."""
    coords = decode_polyline(data)
    if is_reversed:
        coords = list(reversed(coords))
        from geometry_codec import encode_polyline

        polyline = encode_polyline(coords)
    else:
        polyline = data.decode("ascii") if isinstance(data, (bytes, bytearray)) else data
    return coords_to_wkt(coords), polyline


def haversine_km(start: tuple[float, float], end: tuple[float, float]) -> float:
    start_lon, start_lat = start
    end_lon, end_lat = end
    delta_lat = radians(end_lat - start_lat)
    delta_lon = radians(end_lon - start_lon)
    value = (
        sin(delta_lat / 2) ** 2
        + cos(radians(start_lat)) * cos(radians(end_lat)) * sin(delta_lon / 2) ** 2
    )
    return 2 * EARTH_RADIUS_KM * asin(sqrt(value))


def _segment_key(
    start: tuple[float, float], end: tuple[float, float]
) -> tuple[tuple[float, float], tuple[float, float]]:
    a = (round(start[0], GEOMETRY_KEY_PRECISION), round(start[1], GEOMETRY_KEY_PRECISION))
    b = (round(end[0], GEOMETRY_KEY_PRECISION), round(end[1], GEOMETRY_KEY_PRECISION))
    return (a, b) if a <= b else (b, a)


@lru_cache(maxsize=4096)
def _polyline_segments(
    polyline: str,
) -> tuple[tuple[tuple[tuple[float, float], tuple[float, float]], float], ...]:
    coords = decode_polyline(polyline)
    return tuple(
        (_segment_key(start, end), haversine_km(start, end))
        for start, end in zip(coords, coords[1:])
    )


def route_overlap_ratio(polylines: list[str | None]) -> float:
    segment_lengths: dict[tuple[tuple[float, float], tuple[float, float]], float] = {}
    total_length_km = 0.0
    duplicate_length_km = 0.0

    for polyline in polylines:
        if not polyline:
            continue
        for key, length_km in _polyline_segments(polyline):
            previous = segment_lengths.get(key)
            if previous is None:
                segment_lengths[key] = length_km
            else:
                duplicate_length_km += min(length_km, previous)
            total_length_km += length_km

    if total_length_km == 0:
        return 0.0
    return duplicate_length_km / total_length_km


def _max_hiking_category(categories: list[str]) -> str:
    return max(categories, key=lambda cat: HIKING_CATEGORY_RANK.get(cat, 0))


def _combined_difficulty_status(statuses: list[str]) -> str:
    unique = set(statuses)
    if unique == {"mapped"}:
        return "mapped"
    if "mapped" in unique or "partial" in unique:
        return "partial"
    return "unknown"


def _route_leg_from_row(
    row: sqlite3.Row,
    include_geometry: bool,
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> RouteLeg:
    geom_wkt: str | None = None
    geom_poly: str | None = None
    if include_geometry and row["geometry_data"] is not None:
        geom_wkt, geom_poly = decode_geometry(row["geometry_data"], bool(row["is_reversed"]))
    ascent_m = float(row["ascent_m"])
    descent_m = float(row["descent_m"])
    return RouteLeg(
        start_hut=str(row["start_hut"]),
        destination_hut=str(row["destination_hut"]),
        duration_h=scale_duration_h(float(row["duration_h"]), fitness_level),
        distance_km=float(row["distance_km"]),
        ascent_m=ascent_m,
        descent_m=descent_m,
        elevation_change_m=float(row["elevation_change_m"]),
        max_hiking_category=category_label(row["max_category"]),
        difficulty_status=difficulty_status_label(row["difficulty_status"]),
        geometry_wkt=geom_wkt,
        geometry_polyline=geom_poly,
    )


def list_huts(db_path: Path, search: str = "", limit: int = 50) -> list[str]:
    query = "SELECT name FROM huts"
    params: list[object] = []
    if search.strip():
        query += " WHERE name LIKE ?"
        params.append(f"%{search.strip()}%")
    query += " ORDER BY name LIMIT ?"
    params.append(limit)
    with connect_readonly(db_path) as connection:
        rows = connection.execute(query, params).fetchall()
    return [str(row["name"]) for row in rows]


def list_hut_markers(db_path: Path) -> list[HutMarker]:
    with connect_readonly(db_path) as connection:
        rows = connection.execute(
            "SELECT name, lat, lon, altitude_m FROM huts ORDER BY name"
        ).fetchall()
    return [
        HutMarker(
            hut=str(row["name"]),
            latitude=float(row["lat"]),
            longitude=float(row["lon"]),
            altitude_m=float(row["altitude_m"]) if row["altitude_m"] is not None else None,
        )
        for row in rows
    ]


def list_access_huts(db_path: Path) -> list[str]:
    with connect_readonly(db_path) as connection:
        rows = connection.execute(
            """
            SELECT h.name
            FROM access_routes a
            JOIN huts h ON h.id = a.hut_id
            ORDER BY h.name
            """
        ).fetchall()
    return [str(row["name"]) for row in rows]


def get_access_route_dict(
    db_path: Path,
    hut: str,
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> dict | None:
    fitness_duration_multiplier(fitness_level)
    with connect_readonly(db_path) as connection:
        row = connection.execute(
            """
            SELECT
                h.name AS hut_name,
                h.lat AS hut_latitude,
                h.lon AS hut_longitude,
                p.name AS pt_stop_name,
                p.lat AS pt_stop_latitude,
                p.lon AS pt_stop_longitude,
                a.status,
                a.arrival_duration_h,
                a.departure_duration_h,
                a.distance_km,
                a.ascent_m,
                a.descent_m,
                a.max_category,
                a.difficulty_status,
                a.hut_snap_m,
                a.pt_stop_snap_m,
                g.data AS geometry_data
            FROM access_routes a
            JOIN huts h ON h.id = a.hut_id
            LEFT JOIN pt_stops p ON p.id = a.pt_stop_id
            LEFT JOIN geometries g ON g.id = a.geometry_id
            WHERE h.name = ?
            """,
            (hut,),
        ).fetchone()
    if row is None:
        return None
    geom_wkt: str | None = None
    geom_poly: str | None = None
    if row["geometry_data"] is not None:
        geom_wkt, geom_poly = decode_geometry(row["geometry_data"], is_reversed=False)
    arrival_h = (
        scale_duration_h(row["arrival_duration_h"], fitness_level)
        if row["arrival_duration_h"] is not None
        else None
    )
    departure_h = (
        scale_duration_h(row["departure_duration_h"], fitness_level)
        if row["departure_duration_h"] is not None
        else None
    )
    return {
        "hut_name": row["hut_name"],
        "hut_latitude": row["hut_latitude"],
        "hut_longitude": row["hut_longitude"],
        "pt_stop_name": row["pt_stop_name"],
        "pt_stop_latitude": row["pt_stop_latitude"],
        "pt_stop_longitude": row["pt_stop_longitude"],
        "candidate_status": access_status_label(row["status"]),
        "duration_h": arrival_h,
        "exit_duration_h": departure_h,
        "distance_km": row["distance_km"],
        "ascent_m": row["ascent_m"],
        "descent_m": row["descent_m"],
        "max_hiking_category": category_label(row["max_category"]),
        "difficulty_status": difficulty_status_label(row["difficulty_status"]),
        "hut_snap_m": row["hut_snap_m"],
        "pt_stop_snap_m": row["pt_stop_snap_m"],
        "geometry_wkt": geom_wkt,
        "geometry_polyline": geom_poly,
    }


def _access_leg_from_row(
    row: sqlite3.Row,
    direction: Literal["arrival", "departure"],
    include_geometry: bool = True,
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> RouteLeg | None:
    if row["geometry_data"] is None:
        return None
    departing = direction == "departure"
    duration = row["departure_duration_h"] if departing else row["arrival_duration_h"]
    if duration is None:
        return None

    geom_wkt: str | None = None
    geom_poly: str | None = None
    if include_geometry:
        geom_wkt, geom_poly = decode_geometry(row["geometry_data"], is_reversed=departing)

    hut_point = (float(row["hut_latitude"]), float(row["hut_longitude"]))
    stop_point = (float(row["pt_stop_latitude"]), float(row["pt_stop_longitude"]))
    ascent_m = float(row["descent_m"] if departing else row["ascent_m"])
    descent_m = float(row["ascent_m"] if departing else row["descent_m"])

    return RouteLeg(
        kind=direction,
        access_hut=str(row["hut_name"]),
        start_hut=str(row["hut_name"] if departing else row["pt_stop_name"]),
        destination_hut=str(row["pt_stop_name"] if departing else row["hut_name"]),
        start_point=hut_point if departing else stop_point,
        end_point=stop_point if departing else hut_point,
        duration_h=scale_duration_h(float(duration), fitness_level),
        distance_km=float(row["distance_km"]),
        ascent_m=ascent_m,
        descent_m=descent_m,
        elevation_change_m=ascent_m + descent_m,
        max_hiking_category=category_label(row["max_category"]),
        difficulty_status=difficulty_status_label(row["difficulty_status"]),
        geometry_wkt=geom_wkt,
        geometry_polyline=geom_poly,
    )


def get_access_leg(
    db_path: Path,
    hut: str,
    direction: Literal["arrival", "departure"],
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> RouteLeg | None:
    fitness_duration_multiplier(fitness_level)
    with connect_readonly(db_path) as connection:
        row = connection.execute(
            """
            SELECT
                h.name AS hut_name,
                h.lat AS hut_latitude,
                h.lon AS hut_longitude,
                p.name AS pt_stop_name,
                p.lat AS pt_stop_latitude,
                p.lon AS pt_stop_longitude,
                a.arrival_duration_h,
                a.departure_duration_h,
                a.distance_km,
                a.ascent_m,
                a.descent_m,
                a.max_category,
                a.difficulty_status,
                g.data AS geometry_data
            FROM access_routes a
            JOIN huts h ON h.id = a.hut_id
            LEFT JOIN pt_stops p ON p.id = a.pt_stop_id
            LEFT JOIN geometries g ON g.id = a.geometry_id
            WHERE h.name = ?
            """,
            (hut,),
        ).fetchone()
    if row is None:
        return None
    return _access_leg_from_row(
        row, direction, include_geometry=True, fitness_level=fitness_level
    )


def get_route(
    db_path: Path,
    start_hut: str,
    destination_hut: str,
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> RouteLeg | None:
    fitness_duration_multiplier(fitness_level)
    with connect_readonly(db_path) as connection:
        row = connection.execute(
            """
            SELECT
                hs.name AS start_hut,
                he.name AS destination_hut,
                r.duration_h,
                r.distance_km,
                r.ascent_m,
                r.descent_m,
                r.elevation_change_m,
                r.max_category,
                r.difficulty_status,
                r.is_reversed,
                g.data AS geometry_data
            FROM routes r
            JOIN huts hs ON hs.id = r.start_hut_id
            JOIN huts he ON he.id = r.end_hut_id
            JOIN geometries g ON g.id = r.geometry_id
            WHERE hs.name = ? AND he.name = ?
            """,
            (start_hut, destination_hut),
        ).fetchone()
    if row is None:
        return None
    return _route_leg_from_row(row, include_geometry=True, fitness_level=fitness_level)


def get_next_huts(
    db_path: Path,
    start_hut: str,
    min_duration_h: float = 0,
    max_duration_h: float = 14,
    min_elevation_change_m: float = 0,
    max_elevation_change_m: float = 5000,
    max_category: str | None = None,
    include_suggestions: bool = False,
    excluded_huts: list[str] | None = None,
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> list[NextHut]:
    fitness_duration_multiplier(fitness_level)
    max_cat_code = category_code(max_category) if max_category else None
    with connect_readonly(db_path) as connection:
        rows = connection.execute(
            """
            SELECT
                hs.name AS start_hut,
                he.name AS destination_hut,
                r.duration_h,
                r.distance_km,
                r.ascent_m,
                r.descent_m,
                r.elevation_change_m,
                r.max_category,
                r.difficulty_status,
                r.is_reversed,
                g.data AS geometry_data
            FROM routes r
            JOIN huts hs ON hs.id = r.start_hut_id
            JOIN huts he ON he.id = r.end_hut_id
            JOIN geometries g ON g.id = r.geometry_id
            WHERE hs.name = ? AND r.end_hut_id != r.start_hut_id
            ORDER BY r.duration_h, he.name
            """,
            (start_hut,),
        ).fetchall()

    excluded = set(excluded_huts or [])
    matches: list[NextHut] = []
    alternatives: list[tuple[float, NextHut]] = []

    def deviation(value: float, minimum: float, maximum: float, scale: float) -> float:
        return max(minimum - value, value - maximum, 0) / max(maximum - minimum, scale)

    for row in rows:
        dest = str(row["destination_hut"])
        if dest in excluded or row["geometry_data"] is None:
            continue
        if max_cat_code is not None and int(row["max_category"]) > max_cat_code:
            continue
        leg = NextHut(
            **_route_leg_from_row(
                row, include_geometry=True, fitness_level=fitness_level
            ).model_dump()
        )
        score = deviation(leg.duration_h, min_duration_h, max_duration_h, 1) + deviation(
            leg.elevation_change_m, min_elevation_change_m, max_elevation_change_m, 100
        )
        if score == 0:
            matches.append(leg)
        else:
            leg.is_suggestion = True
            alternatives.append((score, leg))

    if include_suggestions and len(matches) < 3:
        alternatives.sort(key=lambda item: (item[0], item[1].duration_h, item[1].destination_hut))
        matches.extend(leg for _, leg in alternatives[:3])
    return matches


def _build_itinerary(legs: list[RouteLeg], target_duration_h: float) -> Itinerary:
    huts = [leg.destination_hut for leg in legs if leg.kind != "departure"]
    if legs[0].kind != "arrival":
        huts.insert(0, legs[0].start_hut)
    total_duration_h = sum(leg.duration_h for leg in legs)
    score = sum(abs(leg.duration_h - target_duration_h) for leg in legs)
    return Itinerary(
        huts=huts,
        overnight_stays=len(huts),
        days=len(legs),
        target_duration_h=round(target_duration_h, 3),
        duration_match_score=round(score, 3),
        average_daily_duration_h=round(total_duration_h / len(legs), 3),
        total_duration_h=round(total_duration_h, 3),
        total_distance_km=round(sum(leg.distance_km for leg in legs), 3),
        total_ascent_m=round(sum(leg.ascent_m for leg in legs), 1),
        total_descent_m=round(sum(leg.descent_m for leg in legs), 1),
        total_elevation_change_m=round(sum(leg.elevation_change_m for leg in legs), 1),
        max_hiking_category=_max_hiking_category([leg.max_hiking_category for leg in legs]),
        difficulty_status=_combined_difficulty_status([leg.difficulty_status for leg in legs]),
        legs=legs,
    )


def search_itineraries(
    db_path: Path,
    start_hut: str,
    days: int,
    min_duration_h: float = 2.0,
    max_duration_h: float = 14.0,
    min_elevation_change_m: float = 0.0,
    max_elevation_change_m: float = 5000.0,
    max_category: str | None = None,
    limit: int = DEFAULT_RESULT_LIMIT,
    include_geometry: bool = False,
    fitness_level: int = DEFAULT_FITNESS_LEVEL,
) -> SearchResponse:
    """Search multiday itineraries without loading full geometry blobs until ranking."""
    multiplier = fitness_duration_multiplier(fitness_level)
    raw_min_duration_h = max(0.0, min_duration_h / multiplier - 1e-6)
    raw_max_duration_h = max_duration_h / multiplier + 1e-6
    params: list[object] = [
        raw_min_duration_h,
        raw_max_duration_h,
        min_elevation_change_m,
        max_elevation_change_m,
    ]
    max_cat_code = category_code(max_category) if max_category else None
    category_clause = ""
    if max_cat_code is not None:
        category_clause = " AND r.max_category <= ?"
        params.append(max_cat_code)

    with connect_readonly(db_path) as connection:
        route_rows = connection.execute(
            f"""
            SELECT
                hs.name AS start_hut,
                he.name AS destination_hut,
                r.duration_h,
                r.distance_km,
                r.ascent_m,
                r.descent_m,
                r.elevation_change_m,
                r.max_category,
                r.difficulty_status,
                r.geometry_id,
                r.is_reversed
            FROM routes r
            JOIN huts hs ON hs.id = r.start_hut_id
            JOIN huts he ON he.id = r.end_hut_id
            WHERE r.duration_h BETWEEN ? AND ?
              AND r.elevation_change_m BETWEEN ? AND ?
              {category_clause}
            ORDER BY hs.name, r.duration_h, he.name
            """,
            params,
        ).fetchall()

        access_rows = connection.execute(
            """
            SELECT
                h.name AS hut_name,
                h.lat AS hut_latitude,
                h.lon AS hut_longitude,
                p.name AS pt_stop_name,
                p.lat AS pt_stop_latitude,
                p.lon AS pt_stop_longitude,
                a.arrival_duration_h,
                a.departure_duration_h,
                a.distance_km,
                a.ascent_m,
                a.descent_m,
                a.max_category,
                a.difficulty_status,
                a.geometry_id,
                g.data AS geometry_data
            FROM access_routes a
            JOIN huts h ON h.id = a.hut_id
            LEFT JOIN pt_stops p ON p.id = a.pt_stop_id
            LEFT JOIN geometries g ON g.id = a.geometry_id
            """
        ).fetchall()

        access_by_hut = {str(row["hut_name"]): row for row in access_rows}
        arrival_row = access_by_hut.get(start_hut)
        arrival_allowed = arrival_row is not None and (
            max_cat_code is None or int(arrival_row["max_category"] or 0) <= max_cat_code
        )
        arrival = (
            _access_leg_from_row(
                arrival_row,
                "arrival",
                include_geometry=False,
                fitness_level=fitness_level,
            )
            if arrival_allowed
            else None
        )

        if arrival is None:
            return SearchResponse(start_hut=start_hut, days=days, result_count=0, itineraries=[])

        adjacency: dict[str, list[tuple[RouteLeg, int, bool]]] = {}
        for row in route_rows:
            scaled_duration_h = scale_duration_h(float(row["duration_h"]), fitness_level)
            if not (min_duration_h <= scaled_duration_h <= max_duration_h):
                continue
            leg = RouteLeg(
                start_hut=str(row["start_hut"]),
                destination_hut=str(row["destination_hut"]),
                duration_h=scaled_duration_h,
                distance_km=float(row["distance_km"]),
                ascent_m=float(row["ascent_m"]),
                descent_m=float(row["descent_m"]),
                elevation_change_m=float(row["elevation_change_m"]),
                max_hiking_category=category_label(row["max_category"]),
                difficulty_status=difficulty_status_label(row["difficulty_status"]),
            )
            adjacency.setdefault(leg.start_hut, []).append(
                (leg, int(row["geometry_id"]), bool(row["is_reversed"]))
            )

        departures: dict[str, tuple[RouteLeg, int | None] | None] = {}
        candidates: list[tuple[Itinerary, list[tuple[int | None, bool]]]] = []
        target_duration_h = (min_duration_h + max_duration_h) / 2
        expansions = 0

        def expand(
            current_hut: str,
            visited: set[str],
            legs: list[RouteLeg],
            geom_refs: list[tuple[int | None, bool]],
        ) -> None:
            nonlocal expansions
            expansions += 1
            if expansions > MAX_SEARCH_EXPANSIONS:
                return
            if len(legs) == days - 1:
                if current_hut not in departures:
                    dep_row = access_by_hut.get(current_hut)
                    dep_allowed = dep_row is not None and (
                        max_cat_code is None or int(dep_row["max_category"] or 0) <= max_cat_code
                    )
                    dep_leg = (
                        _access_leg_from_row(
                            dep_row,
                            "departure",
                            include_geometry=False,
                            fitness_level=fitness_level,
                        )
                        if dep_allowed
                        else None
                    )
                    dep_geom_id = (
                        int(dep_row["geometry_id"])
                        if dep_allowed and dep_row["geometry_id"] is not None
                        else None
                    )
                    departures[current_hut] = (dep_leg, dep_geom_id) if dep_leg else None
                dep = departures[current_hut]
                if dep is not None:
                    dep_leg, dep_geom_id = dep
                    candidates.append(
                        (
                            _build_itinerary(legs + [dep_leg], target_duration_h),
                            geom_refs + [(dep_geom_id, True)],
                        )
                    )
                return

            for leg, geom_id, is_rev in adjacency.get(current_hut, []):
                if leg.destination_hut in visited:
                    continue
                expand(
                    leg.destination_hut,
                    visited | {leg.destination_hut},
                    legs + [leg],
                    geom_refs + [(geom_id, is_rev)],
                )

        arrival_geom_id = int(arrival_row["geometry_id"]) if arrival_row and arrival_row["geometry_id"] is not None else None
        expand(start_hut, {start_hut}, [arrival], [(arrival_geom_id, False)])

        if not candidates:
            return SearchResponse(start_hut=start_hut, days=days, result_count=0, itineraries=[])

        # Pre-rank without touching geometry blobs, then compute overlap on a bounded pool.
        candidates.sort(
            key=lambda item: (
                item[0].duration_match_score,
                abs(item[0].average_daily_duration_h - target_duration_h),
                item[0].total_distance_km,
            )
        )
        pool = candidates[: max(limit * 4, 200)]

        needed_ids = {
            gid for _, refs in pool for gid, _ in refs if gid is not None
        }
        geom_by_id: dict[int, bytes] = {}
        if needed_ids:
            placeholders = ",".join("?" for _ in needed_ids)
            geom_rows = connection.execute(
                f"SELECT id, data FROM geometries WHERE id IN ({placeholders})",
                tuple(needed_ids),
            ).fetchall()
            geom_by_id = {int(r["id"]): r["data"] for r in geom_rows}

    scored: list[tuple[float, Itinerary, list[tuple[int | None, bool]]]] = []
    for itinerary, refs in pool:
        polys = [
            geom_by_id[gid].decode("ascii") if gid is not None and gid in geom_by_id else None
            for gid, _ in refs
        ]
        overlap = route_overlap_ratio(polys)
        scored.append((overlap, itinerary, refs))

    scored.sort(
        key=lambda item: (
            item[0],
            item[1].duration_match_score,
            abs(item[1].average_daily_duration_h - target_duration_h),
            item[1].total_distance_km,
        )
    )

    limited = scored[:limit]
    if include_geometry:
        for _, itinerary, refs in limited:
            for leg, (gid, is_rev) in zip(itinerary.legs, refs):
                if gid is not None and gid in geom_by_id:
                    wkt_str, poly_str = decode_geometry(geom_by_id[gid], is_reversed=is_rev)
                    leg.geometry_wkt = wkt_str
                    leg.geometry_polyline = poly_str

    itineraries = [itinerary for _, itinerary, _ in limited]
    return SearchResponse(
        start_hut=start_hut,
        days=days,
        result_count=len(itineraries),
        itineraries=itineraries,
    )
