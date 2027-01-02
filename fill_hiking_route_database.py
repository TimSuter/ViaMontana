from __future__ import annotations

import argparse
import datetime as dt
import sqlite3
from pathlib import Path
from typing import Any

import geopandas as gpd

from db_schema import (
    DEFAULT_DATABASE_PATH,
    category_code,
    difficulty_status_code,
    init_schema,
    insert_geometry,
    optimize_database,
    upsert_hut,
)
from find_hiking_routes import (
    DEFAULT_GPKG,
    DEFAULT_GRAPH,
    DEFAULT_TOBLER_MAX_SPEED_KMH,
    DEFAULT_ZIP,
    SWISSTOPO_WANDERWEGE_URL,
    build_routes_for_source,
    build_routing_index,
    hut_points_metric,
    load_or_build_graph,
    nearest_graph_nodes,
)
from find_nearby_huts import (
    DEFAULT_INPUT,
    filter_huts_by_inclusion_column,
    filter_huts_by_inclusion_csv,
    load_huts,
    marker_points,
)
from geometry_codec import (
    DEFAULT_SIMPLIFY_TOLERANCE_M,
    decode_polyline,
    parse_linestring_wkt,
    simplify_and_encode,
)


DEFAULT_DATABASE = DEFAULT_DATABASE_PATH
DEFAULT_MIN_HOURS = 1.0
DEFAULT_MAX_HOURS = 18.0
DEFAULT_NEIGHBOR_RADIUS_KM = 30.0
REVERSE_ENDPOINT_TOLERANCE_DEG = 0.0005  # ~50 m in Switzerland


def log(message: str) -> None:
    """Print a console log message prefixed with a local timestamp."""
    timestamp = dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    print(f"[{timestamp}] {message}", flush=True)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Precompute single-day hut-to-hut hiking routes for included huts "
            "and write them to a SQLite database."
        )
    )
    parser.add_argument("--huts", type=Path, default=DEFAULT_INPUT)
    parser.add_argument(
        "--inclusion-csv",
        type=Path,
        help=(
            "Optional hut review CSV with include_in_evaluation. "
            "Rows set to 1/true/yes are included in routing."
        ),
    )
    parser.add_argument("--database", type=Path, default=DEFAULT_DATABASE)
    parser.add_argument("--wanderwege-url", default=SWISSTOPO_WANDERWEGE_URL)
    parser.add_argument("--zip-path", type=Path, default=DEFAULT_ZIP)
    parser.add_argument("--gpkg-path", type=Path, default=DEFAULT_GPKG)
    parser.add_argument("--graph-path", type=Path, default=DEFAULT_GRAPH)
    parser.add_argument("--min-hours", type=float, default=DEFAULT_MIN_HOURS)
    parser.add_argument("--max-hours", type=float, default=DEFAULT_MAX_HOURS)
    parser.add_argument("--neighbor-radius-km", type=float, default=DEFAULT_NEIGHBOR_RADIUS_KM)
    parser.add_argument(
        "--tobler-max-speed-kmh",
        type=float,
        default=DEFAULT_TOBLER_MAX_SPEED_KMH,
        help=(
            "Calibrated Tobler maximum walking speed (km/h at -5%% slope). "
            f"Defaults to {DEFAULT_TOBLER_MAX_SPEED_KMH:g} (~3.65 km/h flat)."
        ),
    )
    parser.add_argument(
        "--simplify-tolerance-m",
        type=float,
        default=DEFAULT_SIMPLIFY_TOLERANCE_M,
        help="Douglas-Peucker simplification tolerance in meters (0 disables simplification).",
    )
    parser.add_argument(
        "--rebuild-graph",
        action="store_true",
        help="Rebuild the cached NetworkX graph from the swisstopo GeoPackage.",
    )
    parser.add_argument(
        "--append",
        action="store_true",
        help="Keep existing route rows instead of clearing the generated routes table first.",
    )
    return parser.parse_args()


def _parse_optional_int(*values: object) -> int | None:
    for value in values:
        if value is None:
            continue
        try:
            if value != value:  # NaN
                continue
        except TypeError:
            pass
        try:
            return round(float(str(value).strip().replace(",", ".")))
        except ValueError:
            continue
    return None


def initialize_database(path: Path, append: bool) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(path) as connection:
        init_schema(connection)
        if not append:
            connection.execute("DELETE FROM routes")
            connection.execute(
                """
                DELETE FROM geometries
                WHERE id NOT IN (SELECT geometry_id FROM access_routes WHERE geometry_id IS NOT NULL)
                """
            )


def populate_huts(path: Path, huts: gpd.GeoDataFrame) -> dict[str, int]:
    """Insert or update all included huts and return a {name: hut_id} mapping."""
    points = marker_points(huts)
    hut_ids: dict[str, int] = {}
    with sqlite3.connect(path) as connection:
        for index, row in huts.iterrows():
            name = str(row.get("name"))
            point = points.loc[index]
            altitude_m = _parse_optional_int(
                row.get("ele"), row.get("elevation"), row.get("alt"), row.get("quota")
            )
            source_id = int(index) if str(index).isdigit() else None
            hut_ids[name] = upsert_hut(
                connection,
                name=name,
                lat=float(point.y),
                lon=float(point.x),
                altitude_m=altitude_m,
                source_id=source_id,
            )
    return hut_ids


def write_database_metadata(path: Path, args: argparse.Namespace, huts: gpd.GeoDataFrame) -> None:
    metadata = {
        "last_filled_at": dt.datetime.now(dt.UTC).isoformat(),
        "huts_path": str(args.huts),
        "included_hut_count": str(len(huts)),
        "min_hours": str(args.min_hours),
        "max_hours": str(args.max_hours),
        "neighbor_radius_km": str(args.neighbor_radius_km),
        "hiking_time_model": "tobler_calibrated",
        "tobler_max_speed_kmh": str(args.tobler_max_speed_kmh),
        "simplify_tolerance_m": str(args.simplify_tolerance_m),
        "graph_path": str(args.graph_path),
    }
    with sqlite3.connect(path) as connection:
        connection.executemany(
            """
            INSERT INTO metadata(key, value)
            VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value
            """,
            metadata.items(),
        )


def _coords_close(a: tuple[float, float], b: tuple[float, float]) -> bool:
    return (
        abs(a[0] - b[0]) <= REVERSE_ENDPOINT_TOLERANCE_DEG
        and abs(a[1] - b[1]) <= REVERSE_ENDPOINT_TOLERANCE_DEG
    )


def write_routes(
    path: Path,
    routes: list[dict[str, Any]],
    hut_ids: dict[str, int],
    simplify_tolerance_m: float,
) -> int:
    """Write simplified, encoded routes with A<->B geometry deduplication."""
    if not routes:
        return 0

    deduped = 0
    with sqlite3.connect(path) as connection:
        for route in routes:
            start_id = hut_ids[str(route["source_hut"])]
            end_id = hut_ids[str(route["destination_hut"])]
            coords = parse_linestring_wkt(route["geometry_wkt"])

            geometry_id: int | None = None
            is_reversed = 0

            # Reuse reverse direction geometry when endpoints match closely.
            reverse_row = connection.execute(
                """
                SELECT r.geometry_id, g.data
                FROM routes r
                JOIN geometries g ON g.id = r.geometry_id
                WHERE r.start_hut_id = ? AND r.end_hut_id = ? AND r.is_reversed = 0
                """,
                (end_id, start_id),
            ).fetchone()
            if reverse_row is not None:
                rev_coords = decode_polyline(reverse_row[1])
                if _coords_close(coords[0], rev_coords[-1]) and _coords_close(coords[-1], rev_coords[0]):
                    geometry_id = int(reverse_row[0])
                    is_reversed = 1
                    deduped += 1

            if geometry_id is None:
                blob = simplify_and_encode(coords, tolerance_m=simplify_tolerance_m)
                geometry_id = insert_geometry(connection, blob, encoding="polyline5")

            ascent_m = round(float(route["ascent_m"]))
            descent_m = round(float(route["descent_m"]))
            connection.execute(
                """
                INSERT OR REPLACE INTO routes (
                    start_hut_id,
                    end_hut_id,
                    duration_h,
                    distance_km,
                    ascent_m,
                    descent_m,
                    elevation_change_m,
                    max_category,
                    difficulty_status,
                    geometry_id,
                    is_reversed
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    start_id,
                    end_id,
                    round(float(route["duration_h"]), 2),
                    round(float(route["distance_km"]), 2),
                    ascent_m,
                    descent_m,
                    ascent_m + descent_m,
                    category_code(route["max_hiking_category"]),
                    difficulty_status_code(route["difficulty_status"]),
                    geometry_id,
                    is_reversed,
                ),
            )
    return deduped


def load_included_huts(args: argparse.Namespace) -> gpd.GeoDataFrame:
    log(f"Loading huts from: {args.huts}")
    huts = load_huts(args.huts)
    before_count = len(huts)

    if args.inclusion_csv:
        huts = filter_huts_by_inclusion_csv(huts, args.inclusion_csv)
        log(f"Included {len(huts)} of {before_count} huts from: {args.inclusion_csv}")
    else:
        huts = filter_huts_by_inclusion_column(huts)
        log(f"Included {len(huts)} of {before_count} huts from: {args.huts}")

    if huts.empty:
        raise ValueError("No huts are included for routing.")
    return huts


def main() -> None:
    args = parse_args()
    if args.min_hours < 0:
        raise ValueError("--min-hours must be at least 0.")
    if args.max_hours < args.min_hours:
        raise ValueError("--max-hours must be greater than or equal to --min-hours.")
    if args.neighbor_radius_km <= 0:
        raise ValueError("--neighbor-radius-km must be greater than 0.")

    log("Starting hiking route database fill.")
    log(
        "Route constraints: "
        f"{args.min_hours:g}-{args.max_hours:g} h, "
        f"{args.neighbor_radius_km:g} km neighbor radius."
    )
    log(f"SQLite database: {args.database}")

    huts = load_included_huts(args)
    initialize_database(args.database, args.append)
    hut_ids = populate_huts(args.database, huts)
    write_database_metadata(args.database, args, huts)

    graph = load_or_build_graph(args)

    log("Building compact CSR routing index.")
    routing_index = build_routing_index(graph)

    log("Snapping included huts to the trail graph.")
    snapped_nodes = nearest_graph_nodes(
        graph, hut_points_metric(huts), routing_index=routing_index
    )

    source_indices = huts.index.astype(int).tolist()
    total_routes = 0
    total_deduped = 0
    for count, source_index in enumerate(source_indices, start=1):
        source_name = huts.loc[source_index].get("name")
        log(
            f"[{count}/{len(source_indices)}] Routing from {source_name!r}; "
            f"{total_routes} routes written so far."
        )
        routes = build_routes_for_source(
            graph,
            huts,
            source_index,
            max_hours=args.max_hours,
            min_hours=args.min_hours,
            neighbor_radius_km=args.neighbor_radius_km,
            snapped_nodes=snapped_nodes,
            routing_index=routing_index,
        )
        total_deduped += write_routes(
            args.database, routes, hut_ids, simplify_tolerance_m=args.simplify_tolerance_m
        )
        total_routes += len(routes)
        log(
            f"[{count}/{len(source_indices)}] Wrote {len(routes)} routes for "
            f"{source_name!r}; {total_routes} total routes ({total_deduped} geometries reused)."
        )

    write_database_metadata(args.database, args, huts)
    log("Optimizing SQLite database (ANALYZE + VACUUM)...")
    optimize_database(args.database)
    size_mb = args.database.stat().st_size / (1024 * 1024)
    log("Route database fill complete.")
    log(f"Routes written: {total_routes} ({total_deduped} geometries deduplicated)")
    log(f"Database: {args.database} ({size_mb:.2f} MB)")


if __name__ == "__main__":
    main()
