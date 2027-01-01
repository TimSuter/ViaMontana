"""GPX 1.1 XML and ZIP archive generator for ViaMontana trips."""

from __future__ import annotations

import datetime as dt
import io
import xml.etree.ElementTree as ET
import zipfile

from export_service import (
    ResolvedLeg,
    ResolvedTrip,
    StopWaypoint,
    build_export_basename,
    format_duration_h,
    sac_category_label,
    slugify_filename_part,
)

GPX_NS = "http://www.topografix.com/GPX/1/1"
XSI_NS = "http://www.w3.org/2001/XMLSchema-instance"
GPX_SCHEMA_LOCATION = (
    "http://www.topografix.com/GPX/1/1 "
    "http://www.topografix.com/GPX/1/1/gpx.xsd"
)


def _new_gpx_root() -> ET.Element:
    return ET.Element(
        "gpx",
        {
            "version": "1.1",
            "creator": "ViaMontana",
            "xmlns": GPX_NS,
            "xmlns:xsi": XSI_NS,
            "xsi:schemaLocation": GPX_SCHEMA_LOCATION,
        },
    )


def _append_waypoint(parent: ET.Element, wp: StopWaypoint) -> None:
    wpt = ET.SubElement(
        parent,
        "wpt",
        {"lat": f"{wp.lat:.6f}", "lon": f"{wp.lon:.6f}"},
    )
    if wp.altitude_m is not None:
        ET.SubElement(wpt, "ele").text = f"{wp.altitude_m:.1f}"
    ET.SubElement(wpt, "name").text = wp.name
    ET.SubElement(wpt, "sym").text = "Transport" if wp.is_pt_stop else "Lodging"
    ET.SubElement(wpt, "type").text = "Public Transport Stop" if wp.is_pt_stop else "Mountain Hut"


def _leg_description(rl: ResolvedLeg, trip: ResolvedTrip) -> str:
    parts = [
        f"Duration: {format_duration_h(rl.leg.duration_h)} ({trip.fitness_label})",
        f"Distance: {rl.leg.distance_km:.1f} km",
        f"Ascent: {round(rl.leg.ascent_m)} m",
        f"Descent: {round(rl.leg.descent_m)} m",
        f"Difficulty: {sac_category_label(rl.leg.max_hiking_category)}",
    ]
    if rl.kind in ("arrival", "departure"):
        parts.append(
            "Computed public transport access walk; short connector segments between stop/hut and trail are excluded."
        )
    return " | ".join(parts)


def _append_track(parent: ET.Element, rl: ResolvedLeg, trip: ResolvedTrip) -> None:
    trk = ET.SubElement(parent, "trk")
    ET.SubElement(trk, "name").text = (
        f"{rl.stage_label}: {rl.leg.start_hut} to {rl.leg.destination_hut}"
    )
    ET.SubElement(trk, "desc").text = _leg_description(rl, trip)
    ET.SubElement(trk, "number").text = str(rl.index)
    ET.SubElement(trk, "type").text = sac_category_label(rl.leg.max_hiking_category)
    trkseg = ET.SubElement(trk, "trkseg")
    for lon, lat in rl.coords_lon_lat:
        ET.SubElement(
            trkseg,
            "trkpt",
            {"lat": f"{lat:.6f}", "lon": f"{lon:.6f}"},
        )


def _serialize_xml(root: ET.Element) -> bytes:
    ET.indent(root, space="  ")
    return ET.tostring(root, encoding="utf-8", xml_declaration=True)


def build_leg_gpx(
    resolved_leg: ResolvedLeg,
    trip: ResolvedTrip,
    generated_at: dt.datetime | None = None,
) -> bytes:
    """Build a GPX 1.1 XML file for a single hiking leg."""
    timestamp = (generated_at or dt.datetime.now(dt.timezone.utc)).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )
    root = _new_gpx_root()
    meta = ET.SubElement(root, "metadata")
    ET.SubElement(meta, "name").text = (
        f"{resolved_leg.stage_label}: {resolved_leg.leg.start_hut} to {resolved_leg.leg.destination_hut}"
    )
    ET.SubElement(meta, "desc").text = _leg_description(resolved_leg, trip)
    ET.SubElement(meta, "time").text = timestamp

    _append_waypoint(
        root,
        StopWaypoint(
            name=resolved_leg.leg.start_hut,
            lat=resolved_leg.start_lat_lon[0],
            lon=resolved_leg.start_lat_lon[1],
            altitude_m=resolved_leg.start_altitude_m,
            is_pt_stop=resolved_leg.start_is_pt,
        ),
    )
    _append_waypoint(
        root,
        StopWaypoint(
            name=resolved_leg.leg.destination_hut,
            lat=resolved_leg.end_lat_lon[0],
            lon=resolved_leg.end_lat_lon[1],
            altitude_m=resolved_leg.end_altitude_m,
            is_pt_stop=resolved_leg.end_is_pt,
        ),
    )
    _append_track(root, resolved_leg, trip)
    return _serialize_xml(root)


def build_overall_gpx(
    trip: ResolvedTrip,
    generated_at: dt.datetime | None = None,
) -> bytes:
    """Build a combined multi-track GPX 1.1 XML file covering the full trip."""
    timestamp = (generated_at or dt.datetime.now(dt.timezone.utc)).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )
    root = _new_gpx_root()
    meta = ET.SubElement(root, "metadata")
    ET.SubElement(meta, "name").text = f"ViaMontana: {trip.title}"
    ET.SubElement(meta, "desc").text = (
        f"{len(trip.legs)} stages | "
        f"Total {format_duration_h(trip.total_duration_h)} ({trip.fitness_label}) | "
        f"{trip.total_distance_km:.1f} km | "
        f"Ascent {round(trip.total_ascent_m)} m | "
        f"Descent {round(trip.total_descent_m)} m | "
        f"Max difficulty: {sac_category_label(trip.max_hiking_category)}"
    )
    ET.SubElement(meta, "time").text = timestamp

    for wp in trip.waypoints:
        _append_waypoint(root, wp)
    for rl in trip.legs:
        _append_track(root, rl, trip)
    return _serialize_xml(root)


def leg_gpx_filename(resolved_leg: ResolvedLeg) -> str:
    start_slug = slugify_filename_part(resolved_leg.leg.start_hut, max_len=24)
    end_slug = slugify_filename_part(resolved_leg.leg.destination_hut, max_len=24)
    return f"{resolved_leg.file_prefix}_{start_slug}_to_{end_slug}.gpx"


def build_gpx_zip(
    trip: ResolvedTrip,
    generated_at: dt.datetime | None = None,
) -> tuple[bytes, str]:
    """Return (zip_bytes, filename) containing overall GPX and per-leg GPX files."""
    now = generated_at or dt.datetime.now(dt.timezone.utc)
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, mode="w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("00_overall_trip.gpx", build_overall_gpx(trip, generated_at=now))
        for rl in trip.legs:
            zf.writestr(leg_gpx_filename(rl), build_leg_gpx(rl, trip, generated_at=now))
    filename = f"{build_export_basename(trip)}_gpx.zip"
    return buffer.getvalue(), filename
