"""Shared trip resolution, metadata enrichment, and filename utilities for exports."""

from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Literal

from pydantic import BaseModel, Field

from geometry_codec import decode_polyline, parse_linestring_wkt
from planner import (
    DEFAULT_FITNESS_LEVEL,
    MAX_FITNESS_LEVEL,
    MIN_FITNESS_LEVEL,
    RouteLeg,
    _combined_difficulty_status,
    _max_hiking_category,
    connect_readonly,
    get_access_leg,
    get_route,
    scale_duration_h,
)

MAX_EXPORT_LEGS = 20

FITNESS_LEVEL_INFO: dict[int, tuple[str, str]] = {
    1: ("Leisurely", "+30% time"),
    2: ("Relaxed", "+15% time"),
    3: ("Standard", "Swiss signpost pace"),
    4: ("Fit", "-15% time"),
    5: ("Fast", "-25% time"),
}

SAC_SCALE_LABELS: dict[str, str] = {
    "Wanderweg": "Wanderweg (T1)",
    "Bergwanderweg": "Bergwanderweg (T2-T3)",
    "Alpinwanderweg": "Alpinwanderweg (T4-T6)",
    "unknown": "Unknown difficulty",
}

_UMLAUT_MAP = str.maketrans(
    {
        "ä": "ae",
        "ö": "oe",
        "ü": "ue",
        "Ä": "Ae",
        "Ö": "Oe",
        "Ü": "Ue",
        "ß": "ss",
    }
)


class LegNotFoundError(LookupError):
    """Raised when a requested leg cannot be resolved from the SQLite database."""


class ExportLegRef(BaseModel):
    kind: Literal["arrival", "hut_to_hut", "departure"] = "hut_to_hut"
    start_hut: str
    destination_hut: str
    access_hut: str | None = None


class ExportTripRequest(BaseModel):
    legs: list[ExportLegRef] = Field(min_length=1, max_length=MAX_EXPORT_LEGS)
    fitness_level: int = Field(
        default=DEFAULT_FITNESS_LEVEL,
        ge=MIN_FITNESS_LEVEL,
        le=MAX_FITNESS_LEVEL,
    )
    map_source: Literal["swisstopo", "osm"] = "swisstopo"


@dataclass(frozen=True)
class StopWaypoint:
    name: str
    lat: float
    lon: float
    altitude_m: float | None
    is_pt_stop: bool


@dataclass(frozen=True)
class ResolvedLeg:
    index: int  # 1-based stage number
    stage_label: str
    file_prefix: str
    kind: Literal["arrival", "hut_to_hut", "departure"]
    leg: RouteLeg
    standard_duration_h: float
    coords_lon_lat: list[tuple[float, float]]
    start_lat_lon: tuple[float, float]
    end_lat_lon: tuple[float, float]
    start_altitude_m: float | None
    end_altitude_m: float | None
    start_is_pt: bool
    end_is_pt: bool


@dataclass(frozen=True)
class ResolvedTrip:
    title: str
    legs: list[ResolvedLeg]
    waypoints: list[StopWaypoint]
    hut_names: list[str]
    fitness_level: int
    fitness_label: str
    fitness_hint: str
    total_duration_h: float
    total_standard_duration_h: float
    total_distance_km: float
    total_ascent_m: float
    total_descent_m: float
    max_hiking_category: str
    difficulty_status: str

    @property
    def has_alpine_leg(self) -> bool:
        return any(item.leg.max_hiking_category == "Alpinwanderweg" for item in self.legs)

    @property
    def has_unverified_difficulty(self) -> bool:
        return any(
            item.leg.difficulty_status in ("unknown", "partial") for item in self.legs
        )


def format_duration_h(hours: float) -> str:
    """Format decimal hours as 'Xh Ym' matching the Flutter app."""
    total_minutes = round(hours * 60)
    h, m = divmod(total_minutes, 60)
    if h == 0:
        return f"{m}m"
    if m == 0:
        return f"{h}h"
    return f"{h}h {m}m"


def sac_category_label(category: str) -> str:
    return SAC_SCALE_LABELS.get(category, "Unknown difficulty")


def slugify_filename_part(text: str, max_len: int = 36) -> str:
    """Return an ASCII-safe, filesystem-friendly slug for filenames."""
    normalized = unicodedata.normalize("NFKD", text.translate(_UMLAUT_MAP))
    ascii_text = normalized.encode("ascii", "ignore").decode("ascii").lower()
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_text).strip("-")
    if not slug:
        slug = "stage"
    return slug[:max_len].rstrip("-") or "stage"


def build_export_basename(trip: ResolvedTrip) -> str:
    start_slug = slugify_filename_part(trip.legs[0].leg.start_hut, max_len=28)
    end_slug = slugify_filename_part(trip.legs[-1].leg.destination_hut, max_len=28)
    return f"viamontana_{start_slug}_to_{end_slug}"


def _decode_leg_coords(leg: RouteLeg) -> list[tuple[float, float]]:
    if leg.geometry_polyline:
        return decode_polyline(leg.geometry_polyline)
    if leg.geometry_wkt:
        return parse_linestring_wkt(leg.geometry_wkt)
    raise LegNotFoundError(
        f"Leg '{leg.start_hut} -> {leg.destination_hut}' has no stored geometry."
    )


def _load_hut_metadata(
    db_path: Path, hut_names: set[str]
) -> dict[str, tuple[float, float, float | None]]:
    if not hut_names:
        return {}
    placeholders = ",".join("?" for _ in hut_names)
    with connect_readonly(db_path) as connection:
        rows = connection.execute(
            f"SELECT name, lat, lon, altitude_m FROM huts WHERE name IN ({placeholders})",
            tuple(hut_names),
        ).fetchall()
    return {
        str(row["name"]): (
            float(row["lat"]),
            float(row["lon"]),
            float(row["altitude_m"]) if row["altitude_m"] is not None else None,
        )
        for row in rows
    }


def resolve_trip(db_path: Path, request: ExportTripRequest) -> ResolvedTrip:
    """Resolve all requested legs from SQLite and enrich with hut metadata."""
    candidate_huts: set[str] = set()
    for ref in request.legs:
        if ref.kind == "arrival":
            candidate_huts.add(ref.access_hut or ref.destination_hut)
        elif ref.kind == "departure":
            candidate_huts.add(ref.access_hut or ref.start_hut)
        else:
            candidate_huts.add(ref.start_hut)
            candidate_huts.add(ref.destination_hut)

    hut_meta = _load_hut_metadata(db_path, candidate_huts)

    resolved_legs: list[ResolvedLeg] = []
    hike_counter = 0

    for idx, ref in enumerate(request.legs, start=1):
        if ref.kind == "arrival":
            target_hut = ref.access_hut or ref.destination_hut
            base_leg = get_access_leg(
                db_path, target_hut, "arrival", fitness_level=DEFAULT_FITNESS_LEVEL
            )
            if base_leg is None:
                raise LegNotFoundError(
                    f"Arrival access leg for '{target_hut}' was not found."
                )
            stage_label = f"Day {idx} · Arrival"
            file_prefix = f"{idx:02d}_arrival"
            start_is_pt = True
            end_is_pt = False
        elif ref.kind == "departure":
            target_hut = ref.access_hut or ref.start_hut
            base_leg = get_access_leg(
                db_path, target_hut, "departure", fitness_level=DEFAULT_FITNESS_LEVEL
            )
            if base_leg is None:
                raise LegNotFoundError(
                    f"Departure access leg for '{target_hut}' was not found."
                )
            stage_label = f"Day {idx} · Departure"
            file_prefix = f"{idx:02d}_departure"
            start_is_pt = False
            end_is_pt = True
        else:
            base_leg = get_route(
                db_path,
                ref.start_hut,
                ref.destination_hut,
                fitness_level=DEFAULT_FITNESS_LEVEL,
            )
            if base_leg is None:
                raise LegNotFoundError(
                    f"Route from '{ref.start_hut}' to '{ref.destination_hut}' was not found."
                )
            hike_counter += 1
            stage_label = f"Day {idx} · Hike {hike_counter}"
            file_prefix = f"{idx:02d}_hike_{hike_counter}"
            start_is_pt = False
            end_is_pt = False

        standard_duration_h = float(base_leg.duration_h)
        scaled_leg = base_leg.model_copy(
            update={"duration_h": scale_duration_h(standard_duration_h, request.fitness_level)}
        )
        coords = _decode_leg_coords(scaled_leg)

        # Resolve start point & altitude
        if start_is_pt:
            start_lat_lon = scaled_leg.start_point or (coords[0][1], coords[0][0])
            start_alt = None
        else:
            meta = hut_meta.get(scaled_leg.start_hut)
            start_lat_lon = (
                scaled_leg.start_point
                or ((meta[0], meta[1]) if meta else (coords[0][1], coords[0][0]))
            )
            start_alt = meta[2] if meta else None

        # Resolve end point & altitude
        if end_is_pt:
            end_lat_lon = scaled_leg.end_point or (coords[-1][1], coords[-1][0])
            end_alt = None
        else:
            meta = hut_meta.get(scaled_leg.destination_hut)
            end_lat_lon = (
                scaled_leg.end_point
                or ((meta[0], meta[1]) if meta else (coords[-1][1], coords[-1][0]))
            )
            end_alt = meta[2] if meta else None

        resolved_legs.append(
            ResolvedLeg(
                index=idx,
                stage_label=stage_label,
                file_prefix=file_prefix,
                kind=ref.kind,
                leg=scaled_leg,
                standard_duration_h=standard_duration_h,
                coords_lon_lat=coords,
                start_lat_lon=start_lat_lon,
                end_lat_lon=end_lat_lon,
                start_altitude_m=start_alt,
                end_altitude_m=end_alt,
                start_is_pt=start_is_pt,
                end_is_pt=end_is_pt,
            )
        )

    # Ordered deduplicated waypoints & hut names
    waypoints: list[StopWaypoint] = []
    seen_wp_keys: set[tuple[str, bool]] = set()
    hut_names: list[str] = []
    seen_huts: set[str] = set()

    def _add_wp(
        name: str,
        lat_lon: tuple[float, float],
        alt: float | None,
        is_pt: bool,
    ) -> None:
        key = (name, is_pt)
        if key not in seen_wp_keys:
            seen_wp_keys.add(key)
            waypoints.append(
                StopWaypoint(
                    name=name,
                    lat=lat_lon[0],
                    lon=lat_lon[1],
                    altitude_m=alt,
                    is_pt_stop=is_pt,
                )
            )
        if not is_pt and name not in seen_huts:
            seen_huts.add(name)
            hut_names.append(name)

    for rl in resolved_legs:
        _add_wp(rl.leg.start_hut, rl.start_lat_lon, rl.start_altitude_m, rl.start_is_pt)
        _add_wp(rl.leg.destination_hut, rl.end_lat_lon, rl.end_altitude_m, rl.end_is_pt)

    fitness_label, fitness_hint = FITNESS_LEVEL_INFO[request.fitness_level]
    title = f"{resolved_legs[0].leg.start_hut} to {resolved_legs[-1].leg.destination_hut}"

    return ResolvedTrip(
        title=title,
        legs=resolved_legs,
        waypoints=waypoints,
        hut_names=hut_names,
        fitness_level=request.fitness_level,
        fitness_label=fitness_label,
        fitness_hint=fitness_hint,
        total_duration_h=round(sum(rl.leg.duration_h for rl in resolved_legs), 3),
        total_standard_duration_h=round(
            sum(rl.standard_duration_h for rl in resolved_legs), 3
        ),
        total_distance_km=round(sum(rl.leg.distance_km for rl in resolved_legs), 3),
        total_ascent_m=round(sum(rl.leg.ascent_m for rl in resolved_legs), 1),
        total_descent_m=round(sum(rl.leg.descent_m for rl in resolved_legs), 1),
        max_hiking_category=_max_hiking_category(
            [rl.leg.max_hiking_category for rl in resolved_legs]
        ),
        difficulty_status=_combined_difficulty_status(
            [rl.leg.difficulty_status for rl in resolved_legs]
        ),
    )
