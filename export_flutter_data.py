"""Export precomputed ViaMontana SQLite data to compact static Flutter assets.

Generates:
  - flutter_app/assets/data/graph.json.gz       (~340 KB; all huts, PT stops,
                                                 access routes, route edges,
                                                 and geometry -> shard map)
  - flutter_app/assets/data/geom_XX.json.gz     (spatially sharded polylines,
                                                 loaded lazily on demand)
  - flutter_app/assets/images/logo.png          (256x256 PNG resized from media/logo.png)

Gzip output uses deterministic headers (mtime=0) so repeated runs produce
identical bytes for clean version control diffs.
"""

from __future__ import annotations

import argparse
import gzip
import io
import json
import sqlite3
from pathlib import Path

from PIL import Image

from db_schema import DEFAULT_DATABASE_PATH

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_DATA_OUT_DIR = BASE_DIR / "flutter_app" / "assets" / "data"
DEFAULT_LOGO_SRC = BASE_DIR / "media" / "logo.png"
DEFAULT_LOGO_OUT = BASE_DIR / "flutter_app" / "assets" / "images" / "logo.png"

GRID_COLS = 6
GRID_ROWS = 4
FORMAT_VERSION = 1


def _gzip_deterministic(payload: bytes, compresslevel: int = 9) -> bytes:
    buf = io.BytesIO()
    with gzip.GzipFile(filename="", mode="wb", fileobj=buf, compresslevel=compresslevel, mtime=0) as gz:
        gz.write(payload)
    return buf.getvalue()


def _write_json_gz(path: Path, obj: object) -> tuple[int, int]:
    raw = json.dumps(obj, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    compressed = _gzip_deterministic(raw)
    path.write_bytes(compressed)
    return len(raw), len(compressed)


def _export_logo(src: Path, dst: Path, max_size: int = 256) -> int | None:
    if not src.exists():
        return None
    dst.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(src) as img:
        rgba = img.convert("RGBA")
        rgba.thumbnail((max_size, max_size), Image.Resampling.LANCZOS)
        out = io.BytesIO()
        rgba.save(out, format="PNG", optimize=True)
        data = out.getvalue()
    dst.write_bytes(data)
    return len(data)


def export_flutter_assets(
    db_path: Path = DEFAULT_DATABASE_PATH,
    out_dir: Path = DEFAULT_DATA_OUT_DIR,
    logo_src: Path = DEFAULT_LOGO_SRC,
    logo_out: Path = DEFAULT_LOGO_OUT,
) -> dict[str, int]:
    if not db_path.exists():
        raise FileNotFoundError(f"SQLite database not found at {db_path}")

    out_dir.mkdir(parents=True, exist_ok=True)
    # Remove stale shard files from previous exports
    for stale in out_dir.glob("geom_*.json.gz"):
        stale.unlink()

    with sqlite3.connect(f"{db_path.resolve().as_uri()}?mode=ro", uri=True) as conn:
        conn.row_factory = sqlite3.Row

        hut_rows = conn.execute(
            "SELECT id, name, lat, lon, altitude_m FROM huts ORDER BY name"
        ).fetchall()
        pt_rows = conn.execute(
            "SELECT id, name, lat, lon FROM pt_stops ORDER BY id"
        ).fetchall()
        route_rows = conn.execute(
            """
            SELECT
                r.start_hut_id,
                r.end_hut_id,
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
            ORDER BY hs.name, r.duration_h, he.name
            """
        ).fetchall()
        access_rows = conn.execute(
            """
            SELECT
                a.hut_id,
                a.pt_stop_id,
                a.status,
                a.arrival_duration_h,
                a.departure_duration_h,
                a.distance_km,
                a.ascent_m,
                a.descent_m,
                a.max_category,
                a.difficulty_status,
                a.geometry_id
            FROM access_routes a
            JOIN huts h ON h.id = a.hut_id
            ORDER BY h.name
            """
        ).fetchall()
        geom_rows = conn.execute("SELECT id, data FROM geometries ORDER BY id").fetchall()

    huts_by_id: dict[int, tuple[float, float]] = {
        int(r["id"]): (float(r["lat"]), float(r["lon"])) for r in hut_rows
    }
    lats = [lat for lat, _ in huts_by_id.values()]
    lons = [lon for _, lon in huts_by_id.values()]
    min_lat, max_lat = min(lats), max(lats)
    min_lon, max_lon = min(lons), max(lons)

    def shard_for_hut(hut_id: int) -> int:
        lat, lon = huts_by_id[hut_id]
        gx = min(GRID_COLS - 1, max(0, int((lon - min_lon) / (max_lon - min_lon + 1e-9) * GRID_COLS)))
        gy = min(GRID_ROWS - 1, max(0, int((lat - min_lat) / (max_lat - min_lat + 1e-9) * GRID_ROWS)))
        return gy * GRID_COLS + gx

    # Assign each geometry_id to a representative hut's spatial shard
    geom_rep_hut: dict[int, int] = {}
    for r in route_rows:
        if int(r["is_reversed"]) == 0:
            geom_rep_hut.setdefault(int(r["geometry_id"]), int(r["start_hut_id"]))
    for r in route_rows:
        geom_rep_hut.setdefault(int(r["geometry_id"]), int(r["start_hut_id"]))
    for r in access_rows:
        if r["geometry_id"] is not None:
            geom_rep_hut.setdefault(int(r["geometry_id"]), int(r["hut_id"]))

    shards: dict[int, dict[str, str]] = {}
    geom_to_shard: dict[str, int] = {}
    for r in geom_rows:
        gid = int(r["id"])
        rep_hut = geom_rep_hut.get(gid)
        shard_id = shard_for_hut(rep_hut) if rep_hut is not None else 0
        geom_to_shard[str(gid)] = shard_id
        data = r["data"]
        poly = data.decode("ascii") if isinstance(data, (bytes, bytearray)) else str(data)
        shards.setdefault(shard_id, {})[str(gid)] = poly

    # Build compact graph payload
    graph_payload = {
        "v": FORMAT_VERSION,
        "huts": [
            [
                int(r["id"]),
                str(r["name"]),
                float(r["lat"]),
                float(r["lon"]),
                int(r["altitude_m"]) if r["altitude_m"] is not None else None,
            ]
            for r in hut_rows
        ],
        "pt_stops": [
            [int(r["id"]), str(r["name"]), float(r["lat"]), float(r["lon"])]
            for r in pt_rows
        ],
        "routes": [
            [
                int(r["start_hut_id"]),
                int(r["end_hut_id"]),
                round(float(r["duration_h"]), 4),
                round(float(r["distance_km"]), 3),
                int(r["ascent_m"]),
                int(r["descent_m"]),
                int(r["elevation_change_m"]),
                int(r["max_category"]),
                int(r["difficulty_status"]),
                int(r["geometry_id"]),
                int(r["is_reversed"]),
            ]
            for r in route_rows
        ],
        "access_routes": [
            [
                int(r["hut_id"]),
                int(r["pt_stop_id"]) if r["pt_stop_id"] is not None else None,
                int(r["status"]),
                round(float(r["arrival_duration_h"]), 4) if r["arrival_duration_h"] is not None else None,
                round(float(r["departure_duration_h"]), 4) if r["departure_duration_h"] is not None else None,
                round(float(r["distance_km"]), 3) if r["distance_km"] is not None else None,
                int(r["ascent_m"]) if r["ascent_m"] is not None else None,
                int(r["descent_m"]) if r["descent_m"] is not None else None,
                int(r["max_category"]) if r["max_category"] is not None else None,
                int(r["difficulty_status"]) if r["difficulty_status"] is not None else None,
                int(r["geometry_id"]) if r["geometry_id"] is not None else None,
            ]
            for r in access_rows
        ],
        "geom_shards": geom_to_shard,
    }

    graph_raw, graph_gz = _write_json_gz(out_dir / "graph.json.gz", graph_payload)

    shards_raw = 0
    shards_gz = 0
    for shard_id in sorted(shards):
        raw_b, gz_b = _write_json_gz(out_dir / f"geom_{shard_id:02d}.json.gz", shards[shard_id])
        shards_raw += raw_b
        shards_gz += gz_b

    logo_bytes = _export_logo(logo_src, logo_out)

    stats = {
        "huts": len(hut_rows),
        "pt_stops": len(pt_rows),
        "routes": len(route_rows),
        "access_routes": len(access_rows),
        "geometries": len(geom_rows),
        "shards": len(shards),
        "graph_raw_bytes": graph_raw,
        "graph_gz_bytes": graph_gz,
        "shards_raw_bytes": shards_raw,
        "shards_gz_bytes": shards_gz,
        "total_gz_bytes": graph_gz + shards_gz,
        "logo_bytes": logo_bytes or 0,
    }
    return stats


def main() -> None:
    parser = argparse.ArgumentParser(description="Export ViaMontana SQLite DB to Flutter static assets.")
    parser.add_argument("--db", type=Path, default=DEFAULT_DATABASE_PATH)
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_DATA_OUT_DIR)
    parser.add_argument("--logo-src", type=Path, default=DEFAULT_LOGO_SRC)
    parser.add_argument("--logo-out", type=Path, default=DEFAULT_LOGO_OUT)
    args = parser.parse_args()

    stats = export_flutter_assets(
        db_path=args.db,
        out_dir=args.out_dir,
        logo_src=args.logo_src,
        logo_out=args.logo_out,
    )
    print("Exported ViaMontana Flutter assets:")
    print(f"  Huts: {stats['huts']}, PT stops: {stats['pt_stops']}, Routes: {stats['routes']}, Access: {stats['access_routes']}, Geometries: {stats['geometries']}")
    print(f"  graph.json.gz:  {stats['graph_gz_bytes']:,} B (raw {stats['graph_raw_bytes']:,} B)")
    print(f"  {stats['shards']} geom shards: {stats['shards_gz_bytes']:,} B (raw {stats['shards_raw_bytes']:,} B)")
    print(f"  Total data gz:  {stats['total_gz_bytes']:,} B")
    if stats["logo_bytes"]:
        print(f"  logo.png:       {stats['logo_bytes']:,} B")


if __name__ == "__main__":
    main()
