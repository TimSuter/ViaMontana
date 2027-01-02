"""Compact geometry encoding, decoding, and simplification for ViaMontana.

Runtime helpers (parse_linestring_wkt, encode_polyline, decode_polyline) use
only the Python standard library so API and lightweight tools never import
geopandas/shapely/pyproj. Simplification imports pyproj and shapely lazily for
offline database builds and benchmarks.
"""

from __future__ import annotations

import argparse
import csv
import sys
from functools import lru_cache
from pathlib import Path
from typing import Sequence

WGS84_CRS = "EPSG:4326"
METRIC_CRS = "EPSG:2056"
DEFAULT_SIMPLIFY_TOLERANCE_M = 10.0
DEFAULT_POLYLINE_PRECISION = 5


def parse_linestring_wkt(geometry_wkt: str) -> list[tuple[float, float]]:
    """Parse a WKT LINESTRING into a list of (lon, lat) float tuples."""
    text = geometry_wkt.strip()
    if not text.upper().startswith("LINESTRING"):
        raise ValueError("Only LINESTRING route geometries are supported.")
    start = text.find("(")
    end = text.rfind(")")
    if start == -1 or end == -1 or end <= start:
        raise ValueError("Malformed LINESTRING geometry.")
    coordinates: list[tuple[float, float]] = []
    for pair in text[start + 1 : end].split(","):
        values = pair.strip().split()
        if len(values) < 2:
            continue
        coordinates.append((float(values[0]), float(values[1])))
    if len(coordinates) < 2:
        raise ValueError("Route geometry does not contain enough coordinates.")
    return coordinates


def _encode_signed_value(value: int, output: list[str]) -> None:
    value = ~(value << 1) if value < 0 else (value << 1)
    while value >= 0x20:
        output.append(chr((0x20 | (value & 0x1F)) + 63))
        value >>= 5
    output.append(chr(value + 63))


def encode_polyline(
    coords: Sequence[tuple[float, float]],
    precision: int = DEFAULT_POLYLINE_PRECISION,
) -> str:
    """Encode (lon, lat) coordinates using Google Encoded Polyline format."""
    if len(coords) < 2:
        raise ValueError("At least two coordinates are required to encode a polyline.")
    factor = 10**precision
    output: list[str] = []
    prev_lat = 0
    prev_lon = 0
    for lon, lat in coords:
        lat_i = round(lat * factor)
        lon_i = round(lon * factor)
        _encode_signed_value(lat_i - prev_lat, output)
        _encode_signed_value(lon_i - prev_lon, output)
        prev_lat = lat_i
        prev_lon = lon_i
    return "".join(output)


def decode_polyline(
    data: str | bytes,
    precision: int = DEFAULT_POLYLINE_PRECISION,
) -> list[tuple[float, float]]:
    """Decode Google Encoded Polyline data into (lon, lat) coordinate tuples."""
    encoded = data.decode("ascii") if isinstance(data, (bytes, bytearray)) else data
    factor = float(10**precision)
    coords: list[tuple[float, float]] = []
    index = 0
    length = len(encoded)
    lat = 0
    lon = 0

    while index < length:
        for is_lon in (False, True):
            shift = 0
            result = 0
            while True:
                if index >= length:
                    raise ValueError("Truncated polyline encoding.")
                byte = ord(encoded[index]) - 63
                index += 1
                result |= (byte & 0x1F) << shift
                shift += 5
                if byte < 0x20:
                    break
            delta = ~(result >> 1) if (result & 1) else (result >> 1)
            if is_lon:
                lon += delta
            else:
                lat += delta
        coords.append((lon / factor, lat / factor))

    if len(coords) < 2:
        raise ValueError("Decoded polyline does not contain enough coordinates.")
    return coords


def encode_polyline_bytes(
    coords: Sequence[tuple[float, float]],
    precision: int = DEFAULT_POLYLINE_PRECISION,
) -> bytes:
    """Encode (lon, lat) coordinates as ASCII bytes suitable for SQLite BLOB."""
    return encode_polyline(coords, precision=precision).encode("ascii")


@lru_cache(maxsize=1)
def _transformers():
    from pyproj import Transformer

    to_metric = Transformer.from_crs(WGS84_CRS, METRIC_CRS, always_xy=True)
    to_wgs84 = Transformer.from_crs(METRIC_CRS, WGS84_CRS, always_xy=True)
    return to_metric, to_wgs84


def simplify_coords_wgs84(
    coords: Sequence[tuple[float, float]],
    tolerance_m: float = DEFAULT_SIMPLIFY_TOLERANCE_M,
) -> list[tuple[float, float]]:
    """Simplify WGS84 (lon, lat) coordinates using Douglas-Peucker in EPSG:2056."""
    if tolerance_m <= 0 or len(coords) <= 2:
        return list(coords)

    from shapely.geometry import LineString

    to_metric, to_wgs84 = _transformers()
    lons, lats = zip(*coords)
    xs, ys = to_metric.transform(lons, lats)
    metric_line = LineString(zip(xs, ys))
    simplified = metric_line.simplify(tolerance_m, preserve_topology=True)
    simp_xs, simp_ys = zip(*simplified.coords)
    simp_lons, simp_lats = to_wgs84.transform(simp_xs, simp_ys)
    return list(zip(simp_lons, simp_lats))


def simplify_and_encode(
    coords: Sequence[tuple[float, float]],
    tolerance_m: float = DEFAULT_SIMPLIFY_TOLERANCE_M,
    precision: int = DEFAULT_POLYLINE_PRECISION,
) -> bytes:
    """Simplify (lon, lat) coordinates in EPSG:2056 and encode as polyline bytes."""
    simplified = simplify_coords_wgs84(coords, tolerance_m=tolerance_m)
    return encode_polyline_bytes(simplified, precision=precision)


def benchmark_csv(csv_path: Path, tolerances_m: list[float], precision: int) -> None:
    """Report raw WKT vs. simplified + encoded polyline byte sizes on a routes CSV."""
    import gzip
    from shapely.geometry import LineString

    csv.field_size_limit(sys.maxsize)
    with csv_path.open(encoding="utf-8-sig", newline="") as handle:
        rows = list(csv.DictReader(handle))

    if not rows:
        print(f"No rows found in {csv_path}.")
        return

    raw_bytes = sum(len(row["geometry_wkt"].encode("utf-8")) for row in rows)
    raw_coords = [parse_linestring_wkt(row["geometry_wkt"]) for row in rows]
    raw_vertices = sum(len(c) for c in raw_coords)
    raw_gzip = len(gzip.compress("\n".join(row["geometry_wkt"] for row in rows).encode("utf-8")))

    print(f"File: {csv_path} ({len(rows)} routes)")
    print(
        f"Raw WKT:            {raw_bytes:>10,} B "
        f"({raw_bytes // len(rows):>6,} B/route, {raw_vertices / len(rows):>6.0f} pts/route, "
        f"gzip {raw_gzip:,} B)"
    )

    to_metric, _ = _transformers()
    metric_lines = [
        LineString(zip(*to_metric.transform(*zip(*coords)))) for coords in raw_coords
    ]

    for tolerance in tolerances_m:
        encoded_list: list[bytes] = []
        vertex_total = 0
        max_error_m = 0.0
        for coords, orig_line in zip(raw_coords, metric_lines):
            blob = simplify_and_encode(coords, tolerance_m=tolerance, precision=precision)
            decoded = decode_polyline(blob, precision=precision)
            encoded_list.append(blob)
            vertex_total += len(decoded)
            dec_line = LineString(zip(*to_metric.transform(*zip(*decoded))))
            err = orig_line.hausdorff_distance(dec_line)
            if err > max_error_m:
                max_error_m = err

        total_bytes = sum(len(b) for b in encoded_list)
        total_gzip = len(gzip.compress(b"\n".join(encoded_list)))
        ratio = raw_bytes / total_bytes if total_bytes else 0.0
        label = f"tol={tolerance:g}m, p={precision}:"
        print(
            f"{label:<20}{total_bytes:>10,} B "
            f"({total_bytes // len(rows):>6,} B/route, {vertex_total / len(rows):>6.0f} pts/route, "
            f"{ratio:>5.1f}x smaller, max_err={max_error_m:>5.1f}m, gzip {total_gzip:,} B)"
        )


def _main() -> None:
    parser = argparse.ArgumentParser(description="ViaMontana geometry codec utilities.")
    parser.add_argument("--benchmark", type=Path, help="Path to hut_hiking_routes.csv to benchmark.")
    parser.add_argument(
        "--tolerance-m",
        type=float,
        nargs="+",
        default=[0.0, 10.0, 20.0, 30.0],
        help="Douglas-Peucker simplification tolerance(s) in meters.",
    )
    parser.add_argument("--precision", type=int, default=DEFAULT_POLYLINE_PRECISION)
    args = parser.parse_args()

    if args.benchmark:
        benchmark_csv(args.benchmark, args.tolerance_m, args.precision)
    else:
        parser.print_help()


if __name__ == "__main__":
    _main()
