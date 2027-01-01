"""Export selected PT candidates into the unified ViaMontana SQLite database.

Usage:
    python -m research.export_pt_access_routes
"""

from __future__ import annotations

import argparse
import csv
import pickle
import sqlite3
from pathlib import Path

import networkx as nx
import numpy as np
from pyproj import Transformer
from scipy.sparse.csgraph import dijkstra as scipy_dijkstra
from scipy.spatial import cKDTree

from db_schema import (
    DEFAULT_DATABASE_PATH,
    access_status_code,
    category_code,
    difficulty_status_code,
    init_schema,
    insert_geometry,
    optimize_database,
    upsert_hut,
    upsert_pt_stop,
)
from find_hiking_routes import (
    DEFAULT_GRAPH,
    GRAPH_SCHEMA_VERSION,
    METRIC_CRS,
    WGS84_CRS,
    build_routing_index,
    path_stats,
    path_wgs84,
    reconstruct_path_indices,
)
from geometry_codec import DEFAULT_SIMPLIFY_TOLERANCE_M, simplify_and_encode

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CANDIDATES = ROOT / "research" / "hut_pt_access_candidates.csv"


def _opt_float(row: dict[str, str], key: str) -> float | None:
    value = row.get(key)
    return float(value) if value else None


def _opt_int(row: dict[str, str], key: str) -> int | None:
    value = _opt_float(row, key)
    return round(value) if value is not None else None


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Export PT access routes into viamontana.sqlite.")
    parser.add_argument("--candidates", type=Path, default=DEFAULT_CANDIDATES)
    parser.add_argument("--database", type=Path, default=DEFAULT_DATABASE_PATH)
    parser.add_argument("--graph-path", type=Path, default=ROOT / DEFAULT_GRAPH)
    parser.add_argument("--simplify-tolerance-m", type=float, default=DEFAULT_SIMPLIFY_TOLERANCE_M)
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    with args.candidates.open(encoding="utf-8-sig", newline="") as source:
        candidates = list(csv.DictReader(source))

    print("Loading hiking graph…", flush=True)
    with args.graph_path.open("rb") as source:
        graph = pickle.load(source)
    if graph.graph.get("schema_version") != GRAPH_SCHEMA_VERSION:
        raise RuntimeError(
            f"Cached graph schema_version={graph.graph.get('schema_version')!r} does not match "
            f"expected {GRAPH_SCHEMA_VERSION!r}. Rebuild the graph first by running "
            "fill_hiking_route_database.py."
        )

    routing_index = build_routing_index(graph)
    tree = cKDTree(np.column_stack((routing_index.node_x, routing_index.node_y)))
    transformer = Transformer.from_crs(WGS84_CRS, METRIC_CRS, always_xy=True)

    args.database.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(args.database) as connection:
        init_schema(connection)
        connection.execute("DELETE FROM access_routes")
        connection.execute(
            """
            DELETE FROM geometries
            WHERE id NOT IN (SELECT geometry_id FROM routes)
            """
        )

        for index, row in enumerate(candidates, 1):
            hut_name = row["hut_name"]
            hut_lat = float(row["hut_latitude"])
            hut_lon = float(row["hut_longitude"])
            hut_id = upsert_hut(connection, name=hut_name, lat=hut_lat, lon=hut_lon)

            pt_stop_id: int | None = None
            if row.get("pt_stop_name") and row.get("pt_stop_latitude") and row.get("pt_stop_longitude"):
                pt_stop_id = upsert_pt_stop(
                    connection,
                    name=row["pt_stop_name"],
                    lat=float(row["pt_stop_latitude"]),
                    lon=float(row["pt_stop_longitude"]),
                )

            status = row.get("candidate_status") or "no_route"
            geometry_id: int | None = None
            exit_duration_h: float | None = None

            if status == "candidate_computed":
                coordinates = [
                    transformer.transform(
                        float(row[f"{prefix}_longitude"]), float(row[f"{prefix}_latitude"])
                    )
                    for prefix in ("pt_stop", "hut")
                ]
                _, positions = tree.query(coordinates)
                stop_idx, hut_idx = int(positions[0]), int(positions[1])
                expected_h = _opt_float(row, "duration_h")
                limit_s = (
                    expected_h * 3600.0 * 1.05 + 60.0
                    if expected_h is not None
                    else 18.0 * 3600.0
                )
                _, predecessors = scipy_dijkstra(
                    routing_index.csr,
                    directed=True,
                    indices=stop_idx,
                    limit=limit_s,
                    return_predecessors=True,
                )
                path_indices = reconstruct_path_indices(predecessors, stop_idx, hut_idx)
                if path_indices is None:
                    # Retry without tight limit in case snapped endpoint shifted slightly.
                    _, predecessors = scipy_dijkstra(
                        routing_index.csr,
                        directed=True,
                        indices=stop_idx,
                        limit=18.0 * 3600.0,
                        return_predecessors=True,
                    )
                    path_indices = reconstruct_path_indices(predecessors, stop_idx, hut_idx)

                if path_indices is None:
                    status = "no_connected_route"
                elif len(path_indices) > 1:
                    path = [routing_index.node_ids[idx] for idx in path_indices]
                    line = path_wgs84(graph, path)
                    blob = simplify_and_encode(
                        list(line.coords), tolerance_m=args.simplify_tolerance_m
                    )
                    geometry_id = insert_geometry(connection, blob, encoding="polyline5")
                    stats = path_stats(graph, list(reversed(path)))
                    exit_duration_h = round(float(stats[1]), 2)
                else:
                    status = "no_mapped_walking_segment"

            arrival_duration_h = _opt_float(row, "duration_h")
            distance_km = _opt_float(row, "distance_km")
            connection.execute(
                """
                INSERT OR REPLACE INTO access_routes (
                    hut_id,
                    pt_stop_id,
                    status,
                    arrival_duration_h,
                    departure_duration_h,
                    distance_km,
                    ascent_m,
                    descent_m,
                    max_category,
                    difficulty_status,
                    hut_snap_m,
                    pt_stop_snap_m,
                    geometry_id
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    hut_id,
                    pt_stop_id,
                    access_status_code(status),
                    round(arrival_duration_h, 2) if arrival_duration_h is not None else None,
                    exit_duration_h,
                    round(distance_km, 2) if distance_km is not None else None,
                    _opt_int(row, "ascent_m"),
                    _opt_int(row, "descent_m"),
                    category_code(row.get("max_hiking_category")),
                    difficulty_status_code(row.get("difficulty_status")),
                    _opt_int(row, "hut_snap_m"),
                    _opt_int(row, "pt_stop_snap_m"),
                    geometry_id,
                ),
            )
            print(f"{index}/{len(candidates)} {hut_name}", flush=True)

    optimize_database(args.database)
    size_mb = args.database.stat().st_size / (1024 * 1024)
    print(f"Saved {args.database} ({size_mb:.2f} MB)", flush=True)


if __name__ == "__main__":
    main()
