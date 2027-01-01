"""Compact A4 PDF trip guide generator for ViaMontana using ReportLab."""

from __future__ import annotations

import datetime as dt
import io
import math
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Literal

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas as rl_canvas

from elevation_profile import fetch_elevation_profile
from export_service import (
    ResolvedLeg,
    ResolvedTrip,
    build_export_basename,
    format_duration_h,
    sac_category_label,
)
from map_renderer import render_leg_map, render_overview_map

PAGE_W, PAGE_H = A4  # 595.27 x 841.89 pt
MARGIN = 34.0
CONTENT_W = PAGE_W - 2 * MARGIN

# Alpine M3 palette matching flutter_app/lib/theme/app_theme.dart
COLOR_PRIMARY = colors.HexColor("#2E5A44")
COLOR_TRIP = colors.HexColor("#174C3A")
COLOR_SURFACE = colors.HexColor("#F4F7F5")
COLOR_SURFACE_ALT = colors.HexColor("#EBF1ED")
COLOR_BORDER = colors.HexColor("#CFD9D3")
COLOR_TEXT = colors.HexColor("#1B2620")
COLOR_MUTED = colors.HexColor("#54635B")

COLOR_WANDER_BG = colors.HexColor("#FFF8DC")
COLOR_WANDER_FG = colors.HexColor("#6B5200")
COLOR_WANDER_BLAZE = colors.HexColor("#F2C94C")

COLOR_BERG_BG = colors.HexColor("#FDECEC")
COLOR_BERG_FG = colors.HexColor("#8E1B1B")
COLOR_BERG_BLAZE = colors.HexColor("#C62828")

COLOR_ALPIN_BG = colors.HexColor("#EAF3FF")
COLOR_ALPIN_FG = colors.HexColor("#0D3B7A")
COLOR_ALPIN_BORDER = colors.HexColor("#1565C0")

_FONTS_REGISTERED = False
_FONT_REG = "Helvetica"
_FONT_BOLD = "Helvetica-Bold"
_UNICODE_SAFE = False


def _ensure_fonts() -> tuple[str, str, bool]:
    global _FONTS_REGISTERED, _FONT_REG, _FONT_BOLD, _UNICODE_SAFE
    if _FONTS_REGISTERED:
        return _FONT_REG, _FONT_BOLD, _UNICODE_SAFE

    font_pairs = [
        (
            "VM-Sans",
            "VM-Sans-Bold",
            [
                Path("C:/Windows/Fonts/arial.ttf"),
                Path("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"),
                Path("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf"),
            ],
            [
                Path("C:/Windows/Fonts/arialbd.ttf"),
                Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
                Path("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"),
            ],
        ),
    ]
    for reg_name, bold_name, reg_paths, bold_paths in font_pairs:
        reg_file = next((p for p in reg_paths if p.exists()), None)
        bold_file = next((p for p in bold_paths if p.exists()), None)
        if reg_file and bold_file:
            try:
                pdfmetrics.registerFont(TTFont(reg_name, str(reg_file)))
                pdfmetrics.registerFont(TTFont(bold_name, str(bold_file)))
                _FONT_REG = reg_name
                _FONT_BOLD = bold_name
                _UNICODE_SAFE = True
                break
            except Exception:
                continue
    _FONTS_REGISTERED = True
    return _FONT_REG, _FONT_BOLD, _UNICODE_SAFE


def _safe_text(text: str, unicode_safe: bool) -> str:
    if unicode_safe:
        return text
    return (
        text.replace("→", "->")
        .replace("↑", "+")
        .replace("↓", "-")
        .replace("–", "-")
        .replace("·", "|")
    )


def _truncate_to_width(
    c: rl_canvas.Canvas, text: str, font_name: str, font_size: float, max_width: float
) -> str:
    if c.stringWidth(text, font_name, font_size) <= max_width:
        return text
    ellipsis = "..."
    trimmed = text
    while trimmed and c.stringWidth(trimmed + ellipsis, font_name, font_size) > max_width:
        trimmed = trimmed[:-1]
    return (trimmed.rstrip() + ellipsis) if trimmed else ellipsis


def _draw_trail_blaze(
    c: rl_canvas.Canvas, x: float, y: float, w: float, h: float, category: str
) -> None:
    c.saveState()
    if category == "Wanderweg":
        c.setFillColor(COLOR_WANDER_BLAZE)
        c.setStrokeColor(COLOR_WANDER_FG)
        c.setLineWidth(0.5)
        c.roundRect(x, y, w, h, 1.5, fill=1, stroke=1)
    elif category in ("Bergwanderweg", "Alpinwanderweg"):
        stripe = COLOR_ALPIN_BORDER if category == "Alpinwanderweg" else COLOR_BERG_BLAZE
        third = w / 3.0
        c.setFillColor(stripe)
        c.rect(x, y, third, h, fill=1, stroke=0)
        c.setFillColor(colors.white)
        c.rect(x + third, y, third, h, fill=1, stroke=0)
        c.setFillColor(stripe)
        c.rect(x + 2 * third, y, third, h, fill=1, stroke=0)
        c.setStrokeColor(stripe)
        c.setLineWidth(0.5)
        c.rect(x, y, w, h, fill=0, stroke=1)
    else:
        c.setFillColor(COLOR_BORDER)
        c.roundRect(x, y, w, h, 1.5, fill=1, stroke=0)
    c.restoreState()


def _draw_difficulty_badge(
    c: rl_canvas.Canvas,
    x: float,
    y: float,
    category: str,
    difficulty_status: str,
    font_bold: str,
    unicode_safe: bool,
    align_right: bool = False,
) -> float:
    label = sac_category_label(category)
    if difficulty_status in ("partial", "unknown") and category != "unknown":
        label = f"{label} · Unverified"
    label = _safe_text(label, unicode_safe)

    font_size = 7.5
    blaze_w, blaze_h = 11.0, 6.5
    pad_x = 5.5
    text_w = c.stringWidth(label, font_bold, font_size)
    badge_w = pad_x + blaze_w + 4.5 + text_w + pad_x
    badge_h = 14.0
    draw_x = x - badge_w if align_right else x

    if category == "Alpinwanderweg":
        bg, fg, border = COLOR_ALPIN_BG, COLOR_ALPIN_FG, COLOR_ALPIN_BORDER
    elif category == "Bergwanderweg":
        bg, fg, border = COLOR_BERG_BG, COLOR_BERG_FG, COLOR_BERG_BLAZE
    elif category == "Wanderweg":
        bg, fg, border = COLOR_WANDER_BG, COLOR_WANDER_FG, COLOR_WANDER_FG
    else:
        bg, fg, border = COLOR_SURFACE_ALT, COLOR_MUTED, COLOR_BORDER

    c.saveState()
    c.setFillColor(bg)
    c.setStrokeColor(border)
    c.setLineWidth(0.6)
    c.roundRect(draw_x, y, badge_w, badge_h, 4, fill=1, stroke=1)
    _draw_trail_blaze(c, draw_x + pad_x, y + (badge_h - blaze_h) / 2.0, blaze_w, blaze_h, category)
    c.setFillColor(fg)
    c.setFont(font_bold, font_size)
    c.drawString(draw_x + pad_x + blaze_w + 4.5, y + 4.2, label)
    c.restoreState()
    return badge_w


def _draw_footer(
    c: rl_canvas.Canvas,
    date_str: str,
    page_num: int,
    total_pages: int,
    font_reg: str,
    unicode_safe: bool,
) -> None:
    c.saveState()
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.5)
    c.line(MARGIN, 26, PAGE_W - MARGIN, 26)
    c.setFillColor(COLOR_MUTED)
    c.setFont(font_reg, 7.5)
    left_txt = _safe_text(
        f"ViaMontana Trip Guide · Generated {date_str} · Always verify trail & weather conditions locally",
        unicode_safe,
    )
    c.drawString(MARGIN, 15, left_txt)
    c.drawRightString(PAGE_W - MARGIN, 15, f"Page {page_num} of {total_pages}")
    c.restoreState()


def _draw_elevation_chart(
    c: rl_canvas.Canvas,
    x: float,
    y: float,
    w: float,
    h: float,
    profile: list[tuple[float, float]] | None,
    rl: ResolvedLeg,
    font_reg: str,
    font_bold: str,
    unicode_safe: bool,
) -> None:
    c.saveState()
    c.setFillColor(COLOR_SURFACE)
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.6)
    c.roundRect(x, y, w, h, 5, fill=1, stroke=1)

    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 8.0)
    c.drawString(x + 8, y + h - 13, "Elevation Profile")

    if not profile or len(profile) < 2:
        c.setFillColor(COLOR_MUTED)
        c.setFont(font_reg, 7.5)
        start_alt = f"{round(rl.start_altitude_m)} m" if rl.start_altitude_m is not None else "n/a"
        end_alt = f"{round(rl.end_altitude_m)} m" if rl.end_altitude_m is not None else "n/a"
        c.drawString(
            x + 8,
            y + h * 0.56,
            _safe_text(f"Start: {start_alt}  →  End: {end_alt}", unicode_safe),
        )
        c.drawString(
            x + 8,
            y + h * 0.40,
            _safe_text(
                f"Total Ascent: ↑ {round(rl.leg.ascent_m)} m   Descent: ↓ {round(rl.leg.descent_m)} m",
                unicode_safe,
            ),
        )
        c.setFont(font_reg, 6.8)
        c.drawString(x + 8, y + 12, "Swisstopo profile unavailable offline.")
        c.restoreState()
        return

    alts = [p[1] for p in profile]
    dists = [p[0] for p in profile]
    min_alt = min(alts)
    max_alt = max(alts)
    max_dist = max(dists[-1], 0.01)

    # Pad Y range to clean 100 m ticks
    y_min = math.floor((min_alt - 40.0) / 100.0) * 100.0
    y_max = math.ceil((max_alt + 60.0) / 100.0) * 100.0
    if y_max <= y_min:
        y_max = y_min + 200.0

    # Peak/valley summary on top-right
    c.setFillColor(COLOR_MUTED)
    c.setFont(font_reg, 7.0)
    c.drawRightString(
        x + w - 8,
        y + h - 13,
        f"Min {round(min_alt)} m / Max {round(max_alt)} m",
    )

    pad_l, pad_r, pad_t, pad_b = 34.0, 10.0, 22.0, 19.0
    plot_x = x + pad_l
    plot_y = y + pad_b
    plot_w = max(w - pad_l - pad_r, 20.0)
    plot_h = max(h - pad_t - pad_b, 20.0)

    # Horizontal gridlines (3 steps)
    c.setFont(font_reg, 6.5)
    for i in range(4):
        frac = i / 3.0
        gy = plot_y + frac * plot_h
        val = y_min + frac * (y_max - y_min)
        c.setStrokeColor(COLOR_BORDER)
        c.setLineWidth(0.4)
        c.line(plot_x, gy, plot_x + plot_w, gy)
        c.setFillColor(COLOR_MUTED)
        c.drawRightString(plot_x - 3, gy - 2.2, f"{round(val)}m")

    # Build area fill + curve path
    def pt_xy(d_km: float, a_m: float) -> tuple[float, float]:
        px = plot_x + (d_km / max_dist) * plot_w
        py = plot_y + ((a_m - y_min) / (y_max - y_min)) * plot_h
        return px, py

    fill_path = c.beginPath()
    first_x, first_y = pt_xy(profile[0][0], profile[0][1])
    fill_path.moveTo(first_x, plot_y)
    fill_path.lineTo(first_x, first_y)
    last_x = first_x
    for d_km, a_m in profile[1:]:
        last_x, ly = pt_xy(d_km, a_m)
        fill_path.lineTo(last_x, ly)
    fill_path.lineTo(last_x, plot_y)
    fill_path.close()
    c.setFillColor(colors.HexColor("#CDE2D6"))
    c.drawPath(fill_path, fill=1, stroke=0)

    line_path = c.beginPath()
    line_path.moveTo(first_x, first_y)
    for d_km, a_m in profile[1:]:
        line_path.lineTo(*pt_xy(d_km, a_m))
    c.setStrokeColor(COLOR_TRIP)
    c.setLineWidth(1.4)
    c.drawPath(line_path, fill=0, stroke=1)

    # Highlight highest point with a crisp elevation label
    peak_idx = max(range(len(profile)), key=lambda i: profile[i][1])
    pk_x, pk_y = pt_xy(profile[peak_idx][0], profile[peak_idx][1])
    c.setFillColor(COLOR_TRIP)
    c.circle(pk_x, pk_y, 2.3, fill=1, stroke=0)
    peak_label = f"{round(profile[peak_idx][1])} m"
    c.setFont(font_bold, 6.6)
    pl_w = c.stringWidth(peak_label, font_bold, 6.6)
    pl_x = max(plot_x + 2, min(pk_x - pl_w / 2.0, plot_x + plot_w - pl_w - 2))
    pl_y = pk_y + 4.5 if pk_y + 12 <= plot_y + plot_h else pk_y - 10.0
    c.drawString(pl_x, pl_y, peak_label)

    # X-axis distance ticks
    c.setFillColor(COLOR_MUTED)
    c.setFont(font_reg, 6.5)
    c.drawString(plot_x, y + 6, "0 km")
    c.drawCentredString(plot_x + plot_w / 2.0, y + 6, f"{max_dist / 2.0:.1f} km")
    c.drawRightString(plot_x + plot_w, y + 6, f"{max_dist:.1f} km")
    c.restoreState()


def _compute_overview_map_height(trip: ResolvedTrip) -> float:
    """Compute the exact PDF height (pt) reserved for the overview map on Page 1."""
    y = PAGE_H - MARGIN
    y -= 44.0 + 8.0  # brand header
    y -= 40.0 + 8.0  # KPI strip
    if trip.has_alpine_leg:
        y -= 28.0 + 8.0  # Alpine warning banner
    row_count = len(trip.legs) + 2  # header + legs + totals
    row_h = min(19.0, max(13.5, 220.0 / max(row_count, 1)))
    table_needed_h = row_count * row_h + 24.0
    available_for_map = y - (34.0 + table_needed_h)
    return max(165.0, min(260.0, available_for_map))


def _compute_leg_map_box_pt() -> tuple[float, float]:
    """Compute the exact (width_pt, height_pt) of the leg map frame inside a leg card."""
    card_gap = 12.0
    running_header_h = 20.0
    usable_top = PAGE_H - MARGIN - running_header_h
    usable_bottom = 34.0
    card_h = (usable_top - usable_bottom - card_gap) / 2.0
    pad = 8.0
    body_h = card_h - 28.0 - 24.0 - 2 * pad
    left_w = (CONTENT_W - 3 * pad) * 0.55
    return left_w, body_h


def _draw_overview_page(
    c: rl_canvas.Canvas,
    trip: ResolvedTrip,
    overview_map_png: bytes,
    logo_path: Path | None,
    date_str: str,
    total_pages: int,
    font_reg: str,
    font_bold: str,
    unicode_safe: bool,
) -> None:
    y = PAGE_H - MARGIN

    # --- Brand header ---
    header_h = 44.0
    logo_offset_x = MARGIN
    if logo_path and logo_path.exists():
        try:
            c.drawImage(
                ImageReader(str(logo_path)),
                MARGIN,
                y - header_h + 4,
                width=36,
                height=36,
                preserveAspectRatio=True,
                mask="auto",
            )
            logo_offset_x = MARGIN + 44
        except Exception:
            pass

    c.setFillColor(COLOR_PRIMARY)
    c.setFont(font_bold, 10.5)
    c.drawString(logo_offset_x, y - 12, "ViaMontana")

    title_str = _safe_text(
        f"{trip.legs[0].leg.start_hut} → {trip.legs[-1].leg.destination_hut}",
        unicode_safe,
    )
    title_str = _truncate_to_width(
        c, title_str, font_bold, 15.5, PAGE_W - MARGIN - logo_offset_x
    )
    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 15.5)
    c.drawString(logo_offset_x, y - 29, title_str)

    subtitle = _safe_text(
        f"{len(trip.legs)} stages · {len(trip.hut_names)} huts · "
        f"Pace: {trip.fitness_label} ({trip.fitness_hint}) · Generated {date_str}",
        unicode_safe,
    )
    c.setFillColor(COLOR_MUTED)
    c.setFont(font_reg, 8.2)
    c.drawString(logo_offset_x, y - 41, subtitle)

    y -= header_h + 8

    # --- KPI Strip (5 boxes) ---
    kpi_h = 40.0
    kpi_gap = 6.0
    kpi_w = (CONTENT_W - 4 * kpi_gap) / 5.0
    dur_sub = (
        f"Signpost: {format_duration_h(trip.total_standard_duration_h)}"
        if trip.fitness_level != 3
        else "Swiss signpost pace"
    )
    kpis = [
        ("TOTAL TIME", format_duration_h(trip.total_duration_h), dur_sub),
        ("DISTANCE", f"{trip.total_distance_km:.1f} km", f"{len(trip.legs)} stages"),
        ("TOTAL ASCENT", _safe_text(f"↑ {round(trip.total_ascent_m)} m", unicode_safe), "Cumulative climb"),
        ("TOTAL DESCENT", _safe_text(f"↓ {round(trip.total_descent_m)} m", unicode_safe), "Cumulative drop"),
        ("MAX DIFFICULTY", sac_category_label(trip.max_hiking_category).split(" (")[0], ""),
    ]

    for i, (label, val, sub) in enumerate(kpis):
        kx = MARGIN + i * (kpi_w + kpi_gap)
        c.setFillColor(COLOR_SURFACE)
        c.setStrokeColor(COLOR_BORDER)
        c.setLineWidth(0.6)
        c.roundRect(kx, y - kpi_h, kpi_w, kpi_h, 6, fill=1, stroke=1)

        c.setFillColor(COLOR_MUTED)
        c.setFont(font_bold, 6.5)
        c.drawString(kx + 7, y - 11, label)

        if i == 4:
            _draw_trail_blaze(c, kx + 7, y - 24, 12, 7.5, trip.max_hiking_category)
            c.setFillColor(COLOR_TEXT)
            c.setFont(font_bold, 9.0)
            c.drawString(
                kx + 22,
                y - 23.5,
                _truncate_to_width(c, val, font_bold, 9.0, kpi_w - 28),
            )
            sac_part = (
                sac_category_label(trip.max_hiking_category)
                .replace(val, "")
                .strip(" ()")
            )
            if trip.has_unverified_difficulty:
                sac_part = f"{sac_part} · Unverified" if sac_part else "Unverified"
            c.setFillColor(COLOR_MUTED)
            c.setFont(font_reg, 6.8)
            c.drawString(kx + 7, y - 34, _safe_text(sac_part, unicode_safe))
        else:
            c.setFillColor(COLOR_TEXT)
            c.setFont(font_bold, 11.5)
            c.drawString(kx + 7, y - 25, val)
            c.setFillColor(COLOR_MUTED)
            c.setFont(font_reg, 6.8)
            c.drawString(kx + 7, y - 35, _safe_text(sub, unicode_safe))

    y -= kpi_h + 8

    # --- Conditional Alpine Warning Banner ---
    if trip.has_alpine_leg:
        warn_h = 28.0
        c.setFillColor(COLOR_ALPIN_BG)
        c.setStrokeColor(COLOR_ALPIN_BORDER)
        c.setLineWidth(0.8)
        c.roundRect(MARGIN, y - warn_h, CONTENT_W, warn_h, 5, fill=1, stroke=1)
        c.setFillColor(COLOR_ALPIN_FG)
        c.setFont(font_bold, 7.8)
        c.drawString(
            MARGIN + 8,
            y - 11.5,
            "Alpine Trail Warning (Alpinwanderweg T4-T6)",
        )
        c.setFont(font_reg, 7.2)
        c.drawString(
            MARGIN + 8,
            y - 22.0,
            "Includes Alpinwanderweg (T4-T6). Check official hut route descriptions, current alpine conditions, and required gear before going.",
        )
        y -= warn_h + 8

    # --- Overview Map ---
    row_count = len(trip.legs) + 2  # header + legs + totals
    row_h = min(19.0, max(13.5, 220.0 / max(row_count, 1)))
    map_h = _compute_overview_map_height(trip)

    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.8)
    c.drawImage(
        ImageReader(io.BytesIO(overview_map_png)),
        MARGIN,
        y - map_h,
        width=CONTENT_W,
        height=map_h,
        preserveAspectRatio=False,
    )
    c.rect(MARGIN, y - map_h, CONTENT_W, map_h, fill=0, stroke=1)
    y -= map_h + 12

    # --- Stage Summary Table ---
    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 10.0)
    c.drawString(MARGIN, y, "Stage-by-Stage Overview")
    y -= 8

    # Column widths summing to CONTENT_W (527.27 pt)
    col_specs = [
        ("Stage", 78.0, "left"),
        ("Route", 183.27, "left"),
        ("Time", 48.0, "right"),
        ("Dist", 44.0, "right"),
        ("Asc / Desc", 68.0, "right"),
        ("Difficulty", 106.0, "left"),
    ]

    # Table header row
    hdr_y = y - row_h
    c.setFillColor(COLOR_PRIMARY)
    c.rect(MARGIN, hdr_y, CONTENT_W, row_h, fill=1, stroke=0)
    c.setFillColor(colors.white)
    c.setFont(font_bold, 7.6)
    cx = MARGIN
    for col_title, col_w, align in col_specs:
        if align == "right":
            c.drawRightString(cx + col_w - 5, hdr_y + (row_h - 7.5) / 2.0 + 1, col_title)
        else:
            c.drawString(cx + 5, hdr_y + (row_h - 7.5) / 2.0 + 1, col_title)
        cx += col_w
    y = hdr_y

    # Leg rows
    for idx, rl in enumerate(trip.legs):
        ry = y - row_h
        if idx % 2 == 1:
            c.setFillColor(COLOR_SURFACE)
            c.rect(MARGIN, ry, CONTENT_W, row_h, fill=1, stroke=0)
        c.setStrokeColor(COLOR_BORDER)
        c.setLineWidth(0.35)
        c.line(MARGIN, ry, MARGIN + CONTENT_W, ry)

        route_str = _safe_text(
            f"{rl.leg.start_hut} → {rl.leg.destination_hut}", unicode_safe
        )
        elev_str = _safe_text(
            f"+{round(rl.leg.ascent_m)} / -{round(rl.leg.descent_m)}m", unicode_safe
        )
        diff_short = sac_category_label(rl.leg.max_hiking_category)
        if rl.leg.difficulty_status in ("partial", "unknown") and rl.leg.max_hiking_category != "unknown":
            diff_short += " *"

        cells = [
            _safe_text(rl.stage_label, unicode_safe),
            route_str,
            format_duration_h(rl.leg.duration_h),
            f"{rl.leg.distance_km:.1f} km",
            elev_str,
            diff_short,
        ]
        cx = MARGIN
        text_y = ry + (row_h - 7.2) / 2.0 + 1.0
        for col_idx, ((_, col_w, align), val) in enumerate(zip(col_specs, cells)):
            c.setFillColor(COLOR_TEXT)
            c.setFont(font_bold if col_idx == 0 else font_reg, 7.3)
            if col_idx == 5:
                _draw_trail_blaze(c, cx + 5, ry + (row_h - 5.5) / 2.0, 9.0, 5.5, rl.leg.max_hiking_category)
                fitted = _truncate_to_width(c, val, font_reg, 7.0, col_w - 20)
                c.setFont(font_reg, 7.0)
                c.drawString(cx + 17, text_y, fitted)
            elif align == "right":
                c.drawRightString(cx + col_w - 5, text_y, val)
            else:
                fitted = _truncate_to_width(
                    c, val, font_bold if col_idx == 0 else font_reg, 7.3, col_w - 10
                )
                c.drawString(cx + 5, text_y, fitted)
            cx += col_w
        y = ry

    # Totals footer row
    tot_y = y - row_h
    c.setFillColor(COLOR_SURFACE_ALT)
    c.rect(MARGIN, tot_y, CONTENT_W, row_h, fill=1, stroke=0)
    c.setStrokeColor(COLOR_PRIMARY)
    c.setLineWidth(0.7)
    c.line(MARGIN, tot_y + row_h, MARGIN + CONTENT_W, tot_y + row_h)
    c.line(MARGIN, tot_y, MARGIN + CONTENT_W, tot_y)

    tot_cells = [
        "Total",
        f"{len(trip.legs)} stages · {len(trip.hut_names)} huts",
        format_duration_h(trip.total_duration_h),
        f"{trip.total_distance_km:.1f} km",
        f"+{round(trip.total_ascent_m)} / -{round(trip.total_descent_m)}m",
        sac_category_label(trip.max_hiking_category),
    ]
    cx = MARGIN
    text_y = tot_y + (row_h - 7.4) / 2.0 + 1.0
    for col_idx, ((_, col_w, align), val) in enumerate(zip(col_specs, tot_cells)):
        c.setFillColor(COLOR_TEXT)
        c.setFont(font_bold, 7.4)
        val_s = _safe_text(val, unicode_safe)
        if align == "right":
            c.drawRightString(cx + col_w - 5, text_y, val_s)
        else:
            c.drawString(cx + 5, text_y, _truncate_to_width(c, val_s, font_bold, 7.4, col_w - 10))
        cx += col_w

    if trip.has_unverified_difficulty and tot_y - 11 > 30:
        c.setFillColor(COLOR_MUTED)
        c.setFont(font_reg, 6.8)
        c.drawString(
            MARGIN,
            tot_y - 10,
            "* Partial or unclassified swisstopo difficulty on some trail segments.",
        )

    _draw_footer(c, date_str, 1, total_pages, font_reg, unicode_safe)


def _draw_leg_card(
    c: rl_canvas.Canvas,
    x: float,
    y: float,
    w: float,
    h: float,
    rl: ResolvedLeg,
    trip: ResolvedTrip,
    leg_map_png: bytes,
    profile: list[tuple[float, float]] | None,
    font_reg: str,
    font_bold: str,
    unicode_safe: bool,
) -> None:
    """Draw a single detailed leg card inside (x, y, w, h) where y is bottom-left."""
    c.saveState()
    # Outer card border
    c.setFillColor(colors.white)
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.8)
    c.roundRect(x, y, w, h, 7, fill=1, stroke=1)

    # Header band
    hdr_h = 28.0
    hdr_y = y + h - hdr_h
    c.setFillColor(COLOR_SURFACE)
    c.roundRect(x, hdr_y, w, hdr_h, 7, fill=1, stroke=0)
    c.rect(x, hdr_y, w, 7, fill=1, stroke=0)  # square bottom corners of header
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.5)
    c.line(x, hdr_y, x + w, hdr_y)

    # Stage pill
    pill_txt = _safe_text(rl.stage_label, unicode_safe)
    pill_w = c.stringWidth(pill_txt, font_bold, 7.6) + 12
    c.setFillColor(COLOR_PRIMARY)
    c.roundRect(x + 8, hdr_y + 7, pill_w, 14, 4, fill=1, stroke=0)
    c.setFillColor(colors.white)
    c.setFont(font_bold, 7.6)
    c.drawString(x + 14, hdr_y + 11.2, pill_txt)

    # Difficulty badge on right
    badge_w = _draw_difficulty_badge(
        c,
        x + w - 8,
        hdr_y + 7,
        rl.leg.max_hiking_category,
        rl.leg.difficulty_status,
        font_bold,
        unicode_safe,
        align_right=True,
    )

    # Route title between pill and badge
    title_x = x + 8 + pill_w + 8
    title_max_w = max(40.0, (x + w - 8 - badge_w - 8) - title_x)
    route_title = _safe_text(
        f"{rl.leg.start_hut} → {rl.leg.destination_hut}", unicode_safe
    )
    route_title = _truncate_to_width(c, route_title, font_bold, 10.0, title_max_w)
    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 10.0)
    c.drawString(title_x, hdr_y + 10.5, route_title)

    # Compact metrics strip
    met_h = 24.0
    met_y = hdr_y - met_h
    c.setFillColor(colors.HexColor("#FAFBF9"))
    c.rect(x + 1, met_y, w - 2, met_h, fill=1, stroke=0)
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.4)
    c.line(x, met_y, x + w, met_y)

    dur_txt = format_duration_h(rl.leg.duration_h)
    if trip.fitness_level != 3:
        dur_txt += f" (Std: {format_duration_h(rl.standard_duration_h)})"

    alt_start = f"{round(rl.start_altitude_m)}m" if rl.start_altitude_m is not None else "n/a"
    alt_end = f"{round(rl.end_altitude_m)}m" if rl.end_altitude_m is not None else "n/a"
    metrics_str = _safe_text(
        f"Time: {dur_txt}   |   Dist: {rl.leg.distance_km:.1f} km   |   "
        f"Ascent: ↑ {round(rl.leg.ascent_m)} m   |   Descent: ↓ {round(rl.leg.descent_m)} m   |   "
        f"Alt: {alt_start} → {alt_end}",
        unicode_safe,
    )
    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 7.6)
    c.drawString(
        x + 9,
        met_y + 8.5,
        _truncate_to_width(c, metrics_str, font_bold, 7.6, w - 18),
    )

    # Two-column visual body
    pad = 8.0
    body_top = met_y - pad
    body_bottom = y + pad
    body_h = body_top - body_bottom
    left_w = (w - 3 * pad) * 0.55
    right_w = (w - 3 * pad) - left_w
    left_x = x + pad
    right_x = left_x + left_w + pad

    # Left: Leg Map PNG
    c.drawImage(
        ImageReader(io.BytesIO(leg_map_png)),
        left_x,
        body_bottom,
        width=left_w,
        height=body_h,
        preserveAspectRatio=False,
    )
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.6)
    c.rect(left_x, body_bottom, left_w, body_h, fill=0, stroke=1)

    # Right top: Elevation Profile Chart (~58% height)
    chart_h = body_h * 0.57
    chart_y = body_top - chart_h
    _draw_elevation_chart(
        c,
        right_x,
        chart_y,
        right_w,
        chart_h,
        profile,
        rl,
        font_reg,
        font_bold,
        unicode_safe,
    )

    # Right bottom: Endpoints & Notes box
    info_h = body_h - chart_h - 6.0
    info_y = body_bottom
    c.setFillColor(COLOR_SURFACE)
    c.setStrokeColor(COLOR_BORDER)
    c.setLineWidth(0.6)
    c.roundRect(right_x, info_y, right_w, info_h, 5, fill=1, stroke=1)

    iy = info_y + info_h - 12.0
    c.setFillColor(COLOR_PRIMARY)
    c.setFont(font_bold, 7.6)
    c.drawString(right_x + 7, iy, "Endpoints & Coordinates (WGS84)")

    start_role = "PT Stop" if rl.start_is_pt else "Start Hut"
    end_role = "PT Stop" if rl.end_is_pt else "Dest Hut"
    start_alt_s = f" · {round(rl.start_altitude_m)} m" if rl.start_altitude_m is not None else ""
    end_alt_s = f" · {round(rl.end_altitude_m)} m" if rl.end_altitude_m is not None else ""

    iy -= 12.5
    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 7.2)
    c.drawString(
        right_x + 7,
        iy,
        _truncate_to_width(
            c,
            _safe_text(f"{start_role}: {rl.leg.start_hut}{start_alt_s}", unicode_safe),
            font_bold,
            7.2,
            right_w - 14,
        ),
    )
    iy -= 9.5
    c.setFillColor(COLOR_MUTED)
    c.setFont(font_reg, 6.9)
    c.drawString(
        right_x + 7,
        iy,
        f"{rl.start_lat_lon[0]:.5f} N, {rl.start_lat_lon[1]:.5f} E",
    )

    iy -= 12.0
    c.setFillColor(COLOR_TEXT)
    c.setFont(font_bold, 7.2)
    c.drawString(
        right_x + 7,
        iy,
        _truncate_to_width(
            c,
            _safe_text(f"{end_role}: {rl.leg.destination_hut}{end_alt_s}", unicode_safe),
            font_bold,
            7.2,
            right_w - 14,
        ),
    )
    iy -= 9.5
    c.setFillColor(COLOR_MUTED)
    c.setFont(font_reg, 6.9)
    c.drawString(
        right_x + 7,
        iy,
        f"{rl.end_lat_lon[0]:.5f} N, {rl.end_lat_lon[1]:.5f} E",
    )

    # Compact caveat / note if room allows
    notes: list[str] = []
    if rl.kind in ("arrival", "departure"):
        notes.append("Access walk: dashed stop/hut connectors are unverified.")
    if rl.leg.max_hiking_category == "Alpinwanderweg":
        notes.append("Alpinwanderweg (T4-T6): check official alpine conditions.")
    if notes and iy - 13 >= info_y + 4:
        c.setFillColor(
            COLOR_ALPIN_FG if rl.leg.max_hiking_category == "Alpinwanderweg" else COLOR_MUTED
        )
        c.setFont(font_reg, 6.6)
        for note in notes[:2]:
            iy -= 10.5
            if iy < info_y + 4:
                break
            c.drawString(
                right_x + 7,
                iy,
                _truncate_to_width(c, note, font_reg, 6.6, right_w - 14),
            )

    c.restoreState()


def build_trip_pdf(
    trip: ResolvedTrip,
    map_source: Literal["swisstopo", "osm"] = "swisstopo",
    logo_path: Path | None = None,
    generated_at: dt.datetime | None = None,
) -> tuple[bytes, str]:
    """Generate the compact A4 PDF trip guide and return (pdf_bytes, filename)."""
    font_reg, font_bold, unicode_safe = _ensure_fonts()
    date_str = (generated_at or dt.datetime.now(dt.timezone.utc)).strftime("%Y-%m-%d")

    # Match map pixel dimensions exactly to their PDF frame aspect ratios (~180 DPI)
    overview_map_h_pt = _compute_overview_map_height(trip)
    overview_w_px = max(600, round(CONTENT_W * 2.3))
    overview_h_px = max(300, round(overview_map_h_pt * 2.3))

    leg_map_w_pt, leg_map_h_pt = _compute_leg_map_box_pt()
    leg_w_px = max(400, round(leg_map_w_pt * 2.4))
    leg_h_px = max(400, round(leg_map_h_pt * 2.4))

    # Render maps and fetch elevation profiles concurrently
    with ThreadPoolExecutor(max_workers=6) as executor:
        overview_fut = executor.submit(
            render_overview_map, trip, map_source, overview_w_px, overview_h_px
        )
        leg_map_futs = [
            executor.submit(render_leg_map, rl, map_source, leg_w_px, leg_h_px)
            for rl in trip.legs
        ]
        profile_futs = [
            executor.submit(fetch_elevation_profile, rl.coords_lon_lat)
            for rl in trip.legs
        ]
        overview_map_png = overview_fut.result()
        leg_maps = [f.result() for f in leg_map_futs]
        leg_profiles = [f.result() for f in profile_futs]

    leg_pages = math.ceil(len(trip.legs) / 2)
    total_pages = 1 + leg_pages

    buffer = io.BytesIO()
    c = rl_canvas.Canvas(buffer, pagesize=A4)
    c.setTitle(f"ViaMontana — {trip.title}")
    c.setAuthor("ViaMontana")

    # Page 1: Trip Overview
    _draw_overview_page(
        c=c,
        trip=trip,
        overview_map_png=overview_map_png,
        logo_path=logo_path,
        date_str=date_str,
        total_pages=total_pages,
        font_reg=font_reg,
        font_bold=font_bold,
        unicode_safe=unicode_safe,
    )
    c.showPage()

    # Pages 2+: Compact 2 legs per A4 page
    card_gap = 12.0
    running_header_h = 20.0
    usable_top = PAGE_H - MARGIN - running_header_h
    usable_bottom = 34.0
    card_h = (usable_top - usable_bottom - card_gap) / 2.0

    for page_idx in range(leg_pages):
        page_num = 2 + page_idx
        # Compact running header
        c.setFillColor(COLOR_PRIMARY)
        c.setFont(font_bold, 8.5)
        c.drawString(MARGIN, PAGE_H - MARGIN - 8, "ViaMontana")
        c.setFillColor(COLOR_MUTED)
        c.setFont(font_reg, 8.2)
        c.drawRightString(
            PAGE_W - MARGIN,
            PAGE_H - MARGIN - 8,
            _truncate_to_width(
                c,
                _safe_text(f"Stage Details · {trip.title}", unicode_safe),
                font_reg,
                8.2,
                CONTENT_W - 80,
            ),
        )
        c.setStrokeColor(COLOR_BORDER)
        c.setLineWidth(0.5)
        c.line(MARGIN, PAGE_H - MARGIN - 13, PAGE_W - MARGIN, PAGE_H - MARGIN - 13)

        first_i = page_idx * 2
        for slot in range(2):
            leg_i = first_i + slot
            if leg_i >= len(trip.legs):
                break
            card_y = usable_top - (slot + 1) * card_h - slot * card_gap
            _draw_leg_card(
                c=c,
                x=MARGIN,
                y=card_y,
                w=CONTENT_W,
                h=card_h,
                rl=trip.legs[leg_i],
                trip=trip,
                leg_map_png=leg_maps[leg_i],
                profile=leg_profiles[leg_i],
                font_reg=font_reg,
                font_bold=font_bold,
                unicode_safe=unicode_safe,
            )

        _draw_footer(c, date_str, page_num, total_pages, font_reg, unicode_safe)
        c.showPage()

    c.save()
    filename = f"{build_export_basename(trip)}.pdf"
    return buffer.getvalue(), filename
