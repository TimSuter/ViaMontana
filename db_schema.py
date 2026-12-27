"""Unified compact SQLite schema and enum mappings for ViaMontana."""

from __future__ import annotations

import sqlite3
from pathlib import Path

DEFAULT_DATABASE_NAME = "viamontana.sqlite"
DEFAULT_DATABASE_PATH = Path(__file__).resolve().parent / "data" / DEFAULT_DATABASE_NAME
SCHEMA_VERSION = "2"

CATEGORY_TO_CODE: dict[str, int] = {
    "unknown": 0,
    "Wanderweg": 1,
    "Bergwanderweg": 2,
    "Alpinwanderweg": 3,
}
CODE_TO_CATEGORY: dict[int, str] = {code: label for label, code in CATEGORY_TO_CODE.items()}

DIFFICULTY_STATUS_TO_CODE: dict[str, int] = {
    "unknown": 0,
    "partial": 1,
    "mapped": 2,
}
CODE_TO_DIFFICULTY_STATUS: dict[int, str] = {
    code: label for label, code in DIFFICULTY_STATUS_TO_CODE.items()
}

ACCESS_STATUS_TO_CODE: dict[str, int] = {
    "no_route": 0,
    "candidate_computed": 1,
    "no_mapped_walking_segment": 2,
    "no_connected_route": 3,
}
CODE_TO_ACCESS_STATUS: dict[int, str] = {
    code: label for label, code in ACCESS_STATUS_TO_CODE.items()
}

SCHEMA_DDL = """
CREATE TABLE IF NOT EXISTS metadata (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS huts (
    id         INTEGER PRIMARY KEY,
    source_id  INTEGER,
    name       TEXT NOT NULL UNIQUE,
    lat        REAL NOT NULL,
    lon        REAL NOT NULL,
    altitude_m INTEGER
);

CREATE TABLE IF NOT EXISTS pt_stops (
    id   INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    lat  REAL NOT NULL,
    lon  REAL NOT NULL,
    UNIQUE (name, lat, lon)
);

CREATE TABLE IF NOT EXISTS geometries (
    id       INTEGER PRIMARY KEY,
    encoding TEXT NOT NULL DEFAULT 'polyline5',
    data     BLOB NOT NULL
);

CREATE TABLE IF NOT EXISTS routes (
    start_hut_id       INTEGER NOT NULL REFERENCES huts(id),
    end_hut_id         INTEGER NOT NULL REFERENCES huts(id),
    duration_h         REAL NOT NULL,
    distance_km        REAL NOT NULL,
    ascent_m           INTEGER NOT NULL,
    descent_m          INTEGER NOT NULL,
    elevation_change_m INTEGER NOT NULL,
    max_category       INTEGER NOT NULL,
    difficulty_status  INTEGER NOT NULL,
    geometry_id        INTEGER NOT NULL REFERENCES geometries(id),
    is_reversed        INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (start_hut_id, end_hut_id)
);

CREATE TABLE IF NOT EXISTS access_routes (
    hut_id               INTEGER PRIMARY KEY REFERENCES huts(id),
    pt_stop_id           INTEGER REFERENCES pt_stops(id),
    status               INTEGER NOT NULL,
    arrival_duration_h   REAL,
    departure_duration_h REAL,
    distance_km          REAL,
    ascent_m             INTEGER,
    descent_m            INTEGER,
    max_category         INTEGER,
    difficulty_status    INTEGER,
    hut_snap_m           INTEGER,
    pt_stop_snap_m       INTEGER,
    geometry_id          INTEGER REFERENCES geometries(id)
);

CREATE INDEX IF NOT EXISTS idx_routes_filter
    ON routes(start_hut_id, duration_h, elevation_change_m);
CREATE INDEX IF NOT EXISTS idx_routes_category
    ON routes(start_hut_id, max_category, duration_h);
"""


def init_schema(connection: sqlite3.Connection) -> None:
    """Create the unified ViaMontana schema tables and indexes."""
    connection.executescript(SCHEMA_DDL)
    connection.execute(
        """
        INSERT INTO metadata(key, value)
        VALUES ('schema_version', ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        """,
        (SCHEMA_VERSION,),
    )


def category_code(label: str | None) -> int:
    return CATEGORY_TO_CODE.get((label or "unknown").strip(), 0)


def category_label(code: int | None) -> str:
    return CODE_TO_CATEGORY.get(int(code or 0), "unknown")


def difficulty_status_code(label: str | None) -> int:
    return DIFFICULTY_STATUS_TO_CODE.get((label or "unknown").strip(), 0)


def difficulty_status_label(code: int | None) -> str:
    return CODE_TO_DIFFICULTY_STATUS.get(int(code or 0), "unknown")


def access_status_code(label: str | None) -> int:
    return ACCESS_STATUS_TO_CODE.get((label or "no_route").strip(), 0)


def access_status_label(code: int | None) -> str:
    return CODE_TO_ACCESS_STATUS.get(int(code or 0), "no_route")


def upsert_hut(
    connection: sqlite3.Connection,
    name: str,
    lat: float,
    lon: float,
    altitude_m: int | None = None,
    source_id: int | None = None,
) -> int:
    connection.execute(
        """
        INSERT INTO huts(source_id, name, lat, lon, altitude_m)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(name) DO UPDATE SET
            source_id = COALESCE(excluded.source_id, huts.source_id),
            lat = excluded.lat,
            lon = excluded.lon,
            altitude_m = COALESCE(excluded.altitude_m, huts.altitude_m)
        """,
        (source_id, name, round(float(lat), 6), round(float(lon), 6), altitude_m),
    )
    row = connection.execute("SELECT id FROM huts WHERE name = ?", (name,)).fetchone()
    assert row is not None
    return int(row[0])


def upsert_pt_stop(
    connection: sqlite3.Connection,
    name: str,
    lat: float,
    lon: float,
) -> int:
    lat_r = round(float(lat), 6)
    lon_r = round(float(lon), 6)
    connection.execute(
        """
        INSERT INTO pt_stops(name, lat, lon)
        VALUES (?, ?, ?)
        ON CONFLICT(name, lat, lon) DO NOTHING
        """,
        (name, lat_r, lon_r),
    )
    row = connection.execute(
        "SELECT id FROM pt_stops WHERE name = ? AND lat = ? AND lon = ?",
        (name, lat_r, lon_r),
    ).fetchone()
    assert row is not None
    return int(row[0])


def insert_geometry(
    connection: sqlite3.Connection,
    data: bytes,
    encoding: str = "polyline5",
) -> int:
    cursor = connection.execute(
        "INSERT INTO geometries(encoding, data) VALUES (?, ?)",
        (encoding, data),
    )
    assert cursor.lastrowid is not None
    return int(cursor.lastrowid)


def optimize_database(path: Path) -> None:
    """Run ANALYZE and VACUUM to compact the SQLite database file."""
    with sqlite3.connect(path) as connection:
        connection.execute("ANALYZE")
        connection.execute("VACUUM")
