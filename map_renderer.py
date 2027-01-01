"""Map tile compositor and vector fallback renderer for ViaMontana PDF exports."""

from __future__ import annotations

import io
import math
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
from typing import Literal, Sequence

import requests
from PIL import Image, ImageDraw, ImageFont

from export_service import ResolvedLeg, ResolvedTrip

USER_AGENT = "ViaMontana/0.1 (Swiss Alpine Hiking Planner)"
TILE_SIZE = 256
MAX_TILES_PER_MAP = 25

SWISSTOPO_BASE_URL = (
    "https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.pixelkarte-farbe/"
    "default/current/3857/{z}/{x}/{y}.jpeg"
)
SWISSTOPO_TRAILS_URL = (
    "https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.swisstlm3d-wanderwege/"
    "default/current/3857/{z}/{x}/{y}.png"
)
OSM_TILE_URL = "https://tile.openstreetmap.org/{z}/{x}/{y}.png"

TRIP_COLOR = (23, 76, 58)  # #174C3A
OVERVIEW_STAGE_COLORS: list[tuple[int, int, int]] = [
    (23, 76, 58),    # Deep Alpine Green
    (0, 114, 178),   # Cobalt Blue
    (184, 74, 24),   # Alpine Rust
    (123, 44, 191),  # Violet
    (0, 135, 108),   # Teal
    (160, 104, 0),   # Ochre
]
PT_BADGE_COLOR = (30, 82, 112)
CONNECTOR_COLOR = (95, 95, 95)


def _lonlat_to_world_px(lon: float, lat: float, zoom: int) -> tuple[float, float]:
    lat_clamped = max(min(lat, 85.05112878), -85.05112878)
    scale = TILE_SIZE * (2**zoom)
    x = (lon + 180.0) / 360.0 * scale
    lat_rad = math.radians(lat_clamped)
    y = (
        (1.0 - math.log(math.tan(lat_rad) + 1.0 / math.cos(lat_rad)) / math.pi)
        / 2.0
        * scale
    )
    return x, y


@lru_cache(maxsize=512)
def _fetch_tile_bytes(url: str) -> bytes | None:
    try:
        response = requests.get(
            url,
            headers={"User-Agent": USER_AGENT},
            timeout=(3, 6),
        )
        if response.status_code == 200 and response.content:
            return response.content
    except Exception:
        return None
    return None


def _load_tile_image(
    map_source: Literal["swisstopo", "osm"], z: int, x: int, y: int
) -> Image.Image | None:
    n = 2**z
    if y < 0 or y >= n:
        return None
    x_wrapped = x % n
    if map_source == "swisstopo":
        base_bytes = _fetch_tile_bytes(
            SWISSTOPO_BASE_URL.format(z=z, x=x_wrapped, y=y)
        )
        if base_bytes is None:
            return None
        try:
            base_img = Image.open(io.BytesIO(base_bytes)).convert("RGBA")
        except Exception:
            return None
        trails_bytes = _fetch_tile_bytes(
            SWISSTOPO_TRAILS_URL.format(z=z, x=x_wrapped, y=y)
        )
        if trails_bytes is not None:
            try:
                trails_img = Image.open(io.BytesIO(trails_bytes)).convert("RGBA")
                if trails_img.size == base_img.size:
                    base_img = Image.alpha_composite(base_img, trails_img)
            except Exception:
                pass
        return base_img

    tile_bytes = _fetch_tile_bytes(OSM_TILE_URL.format(z=z, x=x_wrapped, y=y))
    if tile_bytes is None:
        return None
    try:
        return Image.open(io.BytesIO(tile_bytes)).convert("RGBA")
    except Exception:
        return None


@lru_cache(maxsize=8)
def _load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        ["arialbd.ttf", "DejaVuSans-Bold.ttf", "segoeuib.ttf"]
        if bold
        else ["arial.ttf", "DejaVuSans.ttf", "segoeui.ttf"]
    )
    for name in candidates:
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            continue
    return ImageFont.load_default()


def _compute_bounds(
    points_lon_lat: Sequence[tuple[float, float]]
) -> tuple[float, float, float, float]:
    lons = [p[0] for p in points_lon_lat]
    lats = [p[1] for p in points_lon_lat]
    min_lon, max_lon = min(lons), max(lons)
    min_lat, max_lat = min(lats), max(lats)

    lon_span = max(max_lon - min_lon, 0.008)
    lat_span = max(max_lat - min_lat, 0.006)
    pad_lon = lon_span * 0.16
    pad_lat = lat_span * 0.18
    return min_lon - pad_lon, min_lat - pad_lat, max_lon + pad_lon, max_lat + pad_lat


def _choose_zoom(
    min_lon: float,
    min_lat: float,
    max_lon: float,
    max_lat: float,
    width_px: int,
    height_px: int,
    min_zoom: int,
    max_zoom: int,
) -> int:
    chosen = min_zoom
    for z in range(max_zoom, min_zoom - 1, -1):
        x0, y1 = _lonlat_to_world_px(min_lon, min_lat, z)
        x1, y0 = _lonlat_to_world_px(max_lon, max_lat, z)
        span_x = max(x1 - x0, 1.0)
        span_y = max(y1 - y0, 1.0)
        if span_x <= width_px * 0.92 and span_y <= height_px * 0.92:
            # Estimate tile count for the viewport at this zoom
            cx = (x0 + x1) / 2.0
            cy = (y0 + y1) / 2.0
            tx0 = int(math.floor((cx - width_px / 2.0) / TILE_SIZE))
            tx1 = int(math.floor((cx + width_px / 2.0) / TILE_SIZE))
            ty0 = int(math.floor((cy - height_px / 2.0) / TILE_SIZE))
            ty1 = int(math.floor((cy + height_px / 2.0) / TILE_SIZE))
            tile_count = (tx1 - tx0 + 1) * (ty1 - ty0 + 1)
            if tile_count <= MAX_TILES_PER_MAP:
                chosen = z
                break
    return chosen


def _draw_dashed_line(
    draw: ImageDraw.ImageDraw,
    p1: tuple[float, float],
    p2: tuple[float, float],
    color: tuple[int, int, int],
    width: int = 3,
    dash_px: float = 8.0,
    gap_px: float = 6.0,
) -> None:
    dx = p2[0] - p1[0]
    dy = p2[1] - p1[1]
    dist = math.hypot(dx, dy)
    if dist < 2.0:
        return
    ux, uy = dx / dist, dy / dist
    pos = 0.0
    while pos < dist:
        end = min(pos + dash_px, dist)
        draw.line(
            [
                (p1[0] + ux * pos, p1[1] + uy * pos),
                (p1[0] + ux * end, p1[1] + uy * end),
            ],
            fill=color,
            width=width,
        )
        pos += dash_px + gap_px


def _draw_polyline_with_halo(
    draw: ImageDraw.ImageDraw,
    pts: list[tuple[float, float]],
    color: tuple[int, int, int],
    width: int = 5,
) -> None:
    if len(pts) < 2:
        return
    draw.line(pts, fill=(255, 255, 255, 235), width=width + 4, joint="curve")
    draw.line(pts, fill=color, width=width, joint="curve")


def _draw_marker(
    draw: ImageDraw.ImageDraw,
    pos: tuple[float, float],
    label: str,
    is_pt: bool,
    radius: int = 12,
    fill_color: tuple[int, int, int] = TRIP_COLOR,
) -> None:
    x, y = pos
    fill = PT_BADGE_COLOR if is_pt else fill_color
    draw.ellipse(
        [x - radius - 2, y - radius - 2, x + radius + 2, y + radius + 2],
        fill=(255, 255, 255, 245),
    )
    draw.ellipse(
        [x - radius, y - radius, x + radius, y + radius],
        fill=fill,
    )
    font = _load_font(max(10, radius), bold=True)
    bbox = draw.textbbox((0, 0), label, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.text(
        (x - tw / 2.0, y - th / 2.0 - bbox[1]),
        label,
        fill=(255, 255, 255),
        font=font,
    )


def _draw_label_pill(
    draw: ImageDraw.ImageDraw,
    pos: tuple[float, float],
    text: str,
    img_w: int,
    img_h: int,
    offset_y: int = -26,
) -> None:
    font = _load_font(12, bold=True)
    short = text if len(text) <= 24 else f"{text[:22]}..."
    bbox = draw.textbbox((0, 0), short, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    pad_x, pad_y = 6, 3
    box_w = tw + pad_x * 2
    box_h = th + pad_y * 2

    lx = max(6.0, min(pos[0] - box_w / 2.0, img_w - box_w - 6.0))
    ly = pos[1] + offset_y
    if ly < 6.0:
        ly = pos[1] + 18.0
    ly = max(6.0, min(ly, img_h - box_h - 24.0))

    draw.rounded_rectangle(
        [lx, ly, lx + box_w, ly + box_h],
        radius=5,
        fill=(255, 255, 255, 225),
        outline=(46, 90, 68, 180),
        width=1,
    )
    draw.text(
        (lx + pad_x, ly + pad_y - bbox[1]),
        short,
        fill=(25, 38, 31),
        font=font,
    )


def _draw_scale_and_attribution(
    draw: ImageDraw.ImageDraw,
    img_w: int,
    img_h: int,
    meters_per_px: float,
    attribution: str,
) -> None:
    # Choose a nice round metric bar length ~10-20% of image width
    target_m = meters_per_px * max(70.0, img_w * 0.14)
    nice_steps = [100, 200, 500, 1000, 2000, 5000, 10000, 20000, 50000]
    bar_m = min(nice_steps, key=lambda s: abs(s - target_m))
    bar_px = max(28.0, min(bar_m / max(meters_per_px, 1e-6), img_w * 0.3))
    scale_text = f"{bar_m // 1000} km" if bar_m >= 1000 else f"{bar_m} m"

    font = _load_font(11, bold=False)
    margin = 10
    sb_h = 22
    sb_w = int(bar_px) + 52
    y0 = img_h - margin - sb_h
    draw.rounded_rectangle(
        [margin, y0, margin + sb_w, img_h - margin],
        radius=4,
        fill=(255, 255, 255, 220),
        outline=(180, 188, 183, 200),
        width=1,
    )
    bar_y = y0 + sb_h // 2 + 2
    draw.line([(margin + 8, bar_y), (margin + 8 + bar_px, bar_y)], fill=(30, 41, 35), width=2)
    draw.line([(margin + 8, bar_y - 4), (margin + 8, bar_y + 2)], fill=(30, 41, 35), width=2)
    draw.line(
        [(margin + 8 + bar_px, bar_y - 4), (margin + 8 + bar_px, bar_y + 2)],
        fill=(30, 41, 35),
        width=2,
    )
    draw.text((margin + 14 + bar_px, y0 + 4), scale_text, fill=(30, 41, 35), font=font)

    # Attribution bottom-right
    attr_bbox = draw.textbbox((0, 0), attribution, font=font)
    aw = attr_bbox[2] - attr_bbox[0]
    ah = attr_bbox[3] - attr_bbox[1]
    ax0 = img_w - margin - aw - 12
    ay0 = img_h - margin - ah - 8
    draw.rounded_rectangle(
        [ax0, ay0, img_w - margin, img_h - margin],
        radius=4,
        fill=(255, 255, 255, 220),
    )
    draw.text((ax0 + 6, ay0 + 4 - attr_bbox[1]), attribution, fill=(45, 55, 50), font=font)


def _compose_basemap(
    map_source: Literal["swisstopo", "osm"],
    min_lon: float,
    min_lat: float,
    max_lon: float,
    max_lat: float,
    width_px: int,
    height_px: int,
    min_zoom: int,
    max_zoom: int,
) -> tuple[Image.Image, callable, float, str]:
    """Return (rgba_canvas, project_lonlat_fn, meters_per_px, attribution)."""
    zoom = _choose_zoom(
        min_lon, min_lat, max_lon, max_lat, width_px, height_px, min_zoom, max_zoom
    )
    x0, y1 = _lonlat_to_world_px(min_lon, min_lat, zoom)
    x1, y0 = _lonlat_to_world_px(max_lon, max_lat, zoom)
    center_x = (x0 + x1) / 2.0
    center_y = (y0 + y1) / 2.0
    origin_x = center_x - width_px / 2.0
    origin_y = center_y - height_px / 2.0

    tx0 = int(math.floor(origin_x / TILE_SIZE))
    tx1 = int(math.floor((origin_x + width_px - 1) / TILE_SIZE))
    ty0 = int(math.floor(origin_y / TILE_SIZE))
    ty1 = int(math.floor((origin_y + height_px - 1) / TILE_SIZE))

    coords_grid = [
        (tx, ty) for tx in range(tx0, tx1 + 1) for ty in range(ty0, ty1 + 1)
    ]

    canvas = Image.new("RGBA", (width_px, height_px), (242, 245, 242, 255))
    fetched = 0

    with ThreadPoolExecutor(max_workers=6) as executor:
        futures = {
            (tx, ty): executor.submit(_load_tile_image, map_source, zoom, tx, ty)
            for tx, ty in coords_grid
        }
        for (tx, ty), fut in futures.items():
            tile_img = fut.result()
            if tile_img is not None:
                px = int(round(tx * TILE_SIZE - origin_x))
                py = int(round(ty * TILE_SIZE - origin_y))
                canvas.paste(tile_img, (px, py), tile_img)
                fetched += 1

    center_lat = (min_lat + max_lat) / 2.0
    meters_per_px = (
        156543.03392 * math.cos(math.radians(center_lat)) / (2**zoom)
    )

    def project(lon: float, lat: float) -> tuple[float, float]:
        wx, wy = _lonlat_to_world_px(lon, lat, zoom)
        return wx - origin_x, wy - origin_y

    if fetched < max(1, len(coords_grid) // 2):
        # Clean alpine vector fallback backdrop
        canvas = Image.new("RGBA", (width_px, height_px), (244, 247, 245, 255))
        grid_draw = ImageDraw.Draw(canvas, "RGBA")
        step = max(64, width_px // 8)
        for gx in range(step, width_px, step):
            grid_draw.line([(gx, 0), (gx, height_px)], fill=(220, 228, 223, 255), width=1)
        for gy in range(step, height_px, step):
            grid_draw.line([(0, gy), (width_px, gy)], fill=(220, 228, 223, 255), width=1)
        attribution = "Vector route map (offline)"
    else:
        attribution = (
            "© swisstopo" if map_source == "swisstopo" else "© OpenStreetMap contributors"
        )

    return canvas, project, meters_per_px, attribution


def render_overview_map(
    trip: ResolvedTrip,
    map_source: Literal["swisstopo", "osm"] = "swisstopo",
    width_px: int = 1200,
    height_px: int = 580,
) -> bytes:
    """Render the full-trip overview map as PNG bytes."""
    all_pts: list[tuple[float, float]] = []
    for rl in trip.legs:
        all_pts.extend(rl.coords_lon_lat)
        all_pts.append((rl.start_lat_lon[1], rl.start_lat_lon[0]))
        all_pts.append((rl.end_lat_lon[1], rl.end_lat_lon[0]))

    min_lon, min_lat, max_lon, max_lat = _compute_bounds(all_pts)
    canvas, project, meters_per_px, attribution = _compose_basemap(
        map_source,
        min_lon,
        min_lat,
        max_lon,
        max_lat,
        width_px,
        height_px,
        min_zoom=8,
        max_zoom=14,
    )
    draw = ImageDraw.Draw(canvas, "RGBA")

    # Draw dashed access connectors first, then routes
    for idx, rl in enumerate(trip.legs):
        color = OVERVIEW_STAGE_COLORS[idx % len(OVERVIEW_STAGE_COLORS)]
        pts = [project(lon, lat) for lon, lat in rl.coords_lon_lat]
        if rl.kind in ("arrival", "departure") and pts:
            sp = project(rl.start_lat_lon[1], rl.start_lat_lon[0])
            ep = project(rl.end_lat_lon[1], rl.end_lat_lon[0])
            _draw_dashed_line(draw, sp, pts[0], CONNECTOR_COLOR, width=3)
            _draw_dashed_line(draw, pts[-1], ep, CONNECTOR_COLOR, width=3)
        _draw_polyline_with_halo(draw, pts, color, width=5)

    # Draw waypoints
    hut_counter = 0
    for wp in trip.waypoints:
        pos = project(wp.lon, wp.lat)
        if wp.is_pt_stop:
            _draw_marker(draw, pos, "PT", is_pt=True, radius=13)
        else:
            hut_counter += 1
            _draw_marker(draw, pos, str(hut_counter), is_pt=False, radius=13)
        _draw_label_pill(draw, pos, wp.name, width_px, height_px)

    _draw_scale_and_attribution(draw, width_px, height_px, meters_per_px, attribution)
    out = io.BytesIO()
    canvas.convert("RGB").save(out, format="JPEG", quality=86, optimize=True)
    return out.getvalue()


def render_leg_map(
    resolved_leg: ResolvedLeg,
    map_source: Literal["swisstopo", "osm"] = "swisstopo",
    width_px: int = 680,
    height_px: int = 480,
) -> bytes:
    """Render an individual leg map as PNG bytes."""
    all_pts = list(resolved_leg.coords_lon_lat)
    all_pts.append((resolved_leg.start_lat_lon[1], resolved_leg.start_lat_lon[0]))
    all_pts.append((resolved_leg.end_lat_lon[1], resolved_leg.end_lat_lon[0]))

    min_lon, min_lat, max_lon, max_lat = _compute_bounds(all_pts)
    canvas, project, meters_per_px, attribution = _compose_basemap(
        map_source,
        min_lon,
        min_lat,
        max_lon,
        max_lat,
        width_px,
        height_px,
        min_zoom=10,
        max_zoom=15,
    )
    draw = ImageDraw.Draw(canvas, "RGBA")

    pts = [project(lon, lat) for lon, lat in resolved_leg.coords_lon_lat]
    sp = project(resolved_leg.start_lat_lon[1], resolved_leg.start_lat_lon[0])
    ep = project(resolved_leg.end_lat_lon[1], resolved_leg.end_lat_lon[0])

    if resolved_leg.kind in ("arrival", "departure") and pts:
        _draw_dashed_line(draw, sp, pts[0], CONNECTOR_COLOR, width=3)
        _draw_dashed_line(draw, pts[-1], ep, CONNECTOR_COLOR, width=3)

    _draw_polyline_with_halo(draw, pts, TRIP_COLOR, width=5)

    _draw_marker(
        draw,
        sp,
        "PT" if resolved_leg.start_is_pt else "A",
        is_pt=resolved_leg.start_is_pt,
        radius=12,
    )
    _draw_marker(
        draw,
        ep,
        "PT" if resolved_leg.end_is_pt else "B",
        is_pt=resolved_leg.end_is_pt,
        radius=12,
        fill_color=(0, 114, 178),
    )
    _draw_label_pill(draw, sp, resolved_leg.leg.start_hut, width_px, height_px, offset_y=-25)
    _draw_label_pill(draw, ep, resolved_leg.leg.destination_hut, width_px, height_px, offset_y=16)

    _draw_scale_and_attribution(draw, width_px, height_px, meters_per_px, attribution)
    out = io.BytesIO()
    canvas.convert("RGB").save(out, format="JPEG", quality=86, optimize=True)
    return out.getvalue()
