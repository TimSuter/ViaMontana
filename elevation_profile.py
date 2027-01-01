"""Lightweight Swisstopo elevation profile fetcher with in-memory LRU caching."""

from __future__ import annotations

import hashlib
import json
from functools import lru_cache
from typing import Sequence

import requests

SWISSTOPO_PROFILE_URL = "https://api3.geo.admin.ch/rest/services/profile.json"
USER_AGENT = "ViaMontana/0.1 (Swiss Alpine Hiking Planner)"


def wgs84_to_lv95(lon: float, lat: float) -> tuple[float, float]:
    """Convert WGS84 (lon, lat) in degrees to Swiss LV95 (E, N) in meters.

    Uses swisstopo's official approximate polynomial formula (< 1 m accuracy
    across Switzerland) without importing heavy GIS libraries at API runtime.
    """
    lat_sec = lat * 3600.0
    lon_sec = lon * 3600.0
    phi = (lat_sec - 169028.66) / 10000.0
    lam = (lon_sec - 26782.5) / 10000.0

    easting = (
        2600072.37
        + 211455.93 * lam
        - 10938.51 * lam * phi
        - 0.36 * lam * (phi**2)
        - 44.54 * (lam**3)
    )
    northing = (
        1200147.07
        + 308807.95 * phi
        + 3745.25 * (lam**2)
        + 76.63 * (phi**2)
        - 194.56 * (lam**2) * phi
        + 119.79 * (phi**3)
    )
    return round(easting, 1), round(northing, 1)


def _subsample_coords(
    coords: Sequence[tuple[float, float]], max_vertices: int = 120
) -> list[tuple[float, float]]:
    if len(coords) <= max_vertices:
        return list(coords)
    step = (len(coords) - 1) / (max_vertices - 1)
    sampled = [coords[round(i * step)] for i in range(max_vertices - 1)]
    sampled.append(coords[-1])
    return sampled


@lru_cache(maxsize=256)
def _fetch_profile_cached(
    cache_key: str, geom_json: str, nb_points: int
) -> tuple[tuple[float, float], ...] | None:
    del cache_key  # key is used by lru_cache
    try:
        response = requests.post(
            SWISSTOPO_PROFILE_URL,
            data={"geom": geom_json, "sr": "2056", "nb_points": str(nb_points)},
            headers={"User-Agent": USER_AGENT},
            timeout=(3, 5),
        )
        if not (200 <= response.status_code < 300):
            return None
        payload = response.json()
        if not isinstance(payload, list):
            return None

        points: list[tuple[float, float]] = []
        for item in payload:
            if not isinstance(item, dict):
                continue
            dist_m = item.get("dist")
            alts = item.get("alts")
            if dist_m is None or not isinstance(alts, dict):
                continue
            alt_m = alts.get("COMB")
            if alt_m is None:
                alt_m = alts.get("DTM2")
            if alt_m is None:
                alt_m = alts.get("DTM25")
            if alt_m is None:
                continue
            points.append((round(float(dist_m) / 1000.0, 3), round(float(alt_m), 1)))
        return tuple(points) if len(points) >= 2 else None
    except Exception:
        return None


def fetch_elevation_profile(
    coords_lon_lat: Sequence[tuple[float, float]],
    nb_points: int = 100,
) -> list[tuple[float, float]] | None:
    """Return a list of (distance_km, elevation_m) points from swisstopo, or None."""
    if len(coords_lon_lat) < 2:
        return None
    sampled = _subsample_coords(coords_lon_lat, max_vertices=120)
    lv95_coords = [list(wgs84_to_lv95(lon, lat)) for lon, lat in sampled]
    geom_json = json.dumps(
        {"type": "LineString", "coordinates": lv95_coords},
        separators=(",", ":"),
    )
    cache_key = hashlib.sha1(f"{nb_points}:{geom_json}".encode("ascii")).hexdigest()
    result = _fetch_profile_cached(cache_key, geom_json, nb_points)
    return list(result) if result is not None else None
