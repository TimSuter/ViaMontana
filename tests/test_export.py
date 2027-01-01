import io
import sqlite3
import xml.etree.ElementTree as ET
import zipfile

import pytest
from fastapi import HTTPException

import app
import elevation_profile
import map_renderer
from db_schema import (
    access_status_code,
    category_code,
    difficulty_status_code,
    init_schema,
    insert_geometry,
    upsert_hut,
    upsert_pt_stop,
)
from export_service import ExportLegRef, ExportTripRequest, slugify_filename_part
from geometry_codec import encode_polyline_bytes

GPX_NS = {"gpx": "http://www.topografix.com/GPX/1/1"}


@pytest.fixture
def export_database(tmp_path, monkeypatch):
    path = tmp_path / "viamontana.sqlite"
    monkeypatch.setattr(app, "DEFAULT_DATABASE", path)
    with sqlite3.connect(path) as connection:
        init_schema(connection)
        h1 = upsert_hut(connection, "Segneshütte", 46.867668, 9.23983, altitude_m=2102)
        h2 = upsert_hut(connection, "Ela-Hütte", 46.6123, 9.6987, altitude_m=2252)
        h3 = upsert_hut(connection, "Keschhütte", 46.6451, 9.8654, altitude_m=2625)
        s1 = upsert_pt_stop(connection, "Flims Dorf", 46.8300, 9.2800)
        s2 = upsert_pt_stop(connection, "Bergün Station", 46.6290, 9.7460)

        g_arr = insert_geometry(
            connection,
            encode_polyline_bytes([(9.278, 46.832), (9.260, 46.850), (9.240, 46.867)]),
        )
        g_h12 = insert_geometry(
            connection,
            encode_polyline_bytes([(9.240, 46.868), (9.450, 46.740), (9.698, 46.612)]),
        )
        g_h23 = insert_geometry(
            connection,
            encode_polyline_bytes([(9.699, 46.613), (9.780, 46.630), (9.865, 46.645)]),
        )
        g_dep = insert_geometry(
            connection,
            encode_polyline_bytes([(9.748, 46.630), (9.805, 46.638), (9.864, 46.644)]),
        )

        connection.execute(
            """
            INSERT INTO access_routes (
                hut_id, pt_stop_id, status, arrival_duration_h, departure_duration_h,
                distance_km, ascent_m, descent_m, max_category, difficulty_status,
                hut_snap_m, pt_stop_snap_m, geometry_id
            ) VALUES (?, ?, ?, 2.0, 1.5, 4.5, 600, 40, ?, ?, 15, 20, ?)
            """,
            (
                h1,
                s1,
                access_status_code("candidate_computed"),
                category_code("Wanderweg"),
                difficulty_status_code("mapped"),
                g_arr,
            ),
        )
        connection.execute(
            """
            INSERT INTO access_routes (
                hut_id, pt_stop_id, status, arrival_duration_h, departure_duration_h,
                distance_km, ascent_m, descent_m, max_category, difficulty_status,
                hut_snap_m, pt_stop_snap_m, geometry_id
            ) VALUES (?, ?, ?, 3.5, 2.5, 7.2, 1200, 50, ?, ?, 12, 18, ?)
            """,
            (
                h3,
                s2,
                access_status_code("candidate_computed"),
                category_code("Bergwanderweg"),
                difficulty_status_code("partial"),
                g_dep,
            ),
        )
        connection.execute(
            """
            INSERT INTO routes (
                start_hut_id, end_hut_id, duration_h, distance_km, ascent_m, descent_m,
                elevation_change_m, max_category, difficulty_status, geometry_id, is_reversed
            ) VALUES (?, ?, 5.5, 13.4, 980, 830, 1810, ?, ?, ?, 0)
            """,
            (
                h1,
                h2,
                category_code("Bergwanderweg"),
                difficulty_status_code("mapped"),
                g_h12,
            ),
        )
        connection.execute(
            """
            INSERT INTO routes (
                start_hut_id, end_hut_id, duration_h, distance_km, ascent_m, descent_m,
                elevation_change_m, max_category, difficulty_status, geometry_id, is_reversed
            ) VALUES (?, ?, 4.0, 9.8, 720, 350, 1070, ?, ?, ?, 0)
            """,
            (
                h2,
                h3,
                category_code("Alpinwanderweg"),
                difficulty_status_code("mapped"),
                g_h23,
            ),
        )
    return path


def _sample_trip_request(fitness_level: int = 3, map_source: str = "swisstopo") -> ExportTripRequest:
    return ExportTripRequest(
        legs=[
            ExportLegRef(
                kind="arrival",
                start_hut="Flims Dorf",
                destination_hut="Segneshütte",
                access_hut="Segneshütte",
            ),
            ExportLegRef(
                kind="hut_to_hut",
                start_hut="Segneshütte",
                destination_hut="Ela-Hütte",
            ),
            ExportLegRef(
                kind="hut_to_hut",
                start_hut="Ela-Hütte",
                destination_hut="Keschhütte",
            ),
            ExportLegRef(
                kind="departure",
                start_hut="Keschhütte",
                destination_hut="Bergün Station",
                access_hut="Keschhütte",
            ),
        ],
        fitness_level=fitness_level,
        map_source=map_source,
    )


def test_slugify_handles_swiss_umlauts():
    assert slugify_filename_part("Segneshütte") == "segneshuette"
    assert slugify_filename_part("Bergün / Bravuogn") == "berguen-bravuogn"


def test_gpx_export_zip_contains_overall_and_individual_legs(export_database):
    response = app.export_gpx(_sample_trip_request(fitness_level=4))
    assert response.media_type == "application/zip"
    cd = response.headers["Content-Disposition"]
    assert 'filename="viamontana_flims-dorf_to_berguen-station_gpx.zip"' in cd

    with zipfile.ZipFile(io.BytesIO(response.body)) as zf:
        names = zf.namelist()
        assert len(names) == 5
        assert names[0] == "00_overall_trip.gpx"
        assert names[1].startswith("01_arrival_") and names[1].endswith(".gpx")
        assert names[2].startswith("02_hike_1_") and names[2].endswith(".gpx")
        assert names[3].startswith("03_hike_2_") and names[3].endswith(".gpx")
        assert names[4].startswith("04_departure_") and names[4].endswith(".gpx")

        overall_root = ET.fromstring(zf.read("00_overall_trip.gpx"))
        assert overall_root.attrib["version"] == "1.1"
        trks = overall_root.findall("gpx:trk", GPX_NS)
        assert len(trks) == 4
        wpts = overall_root.findall("gpx:wpt", GPX_NS)
        assert [w.find("gpx:name", GPX_NS).text for w in wpts] == [
            "Flims Dorf",
            "Segneshütte",
            "Ela-Hütte",
            "Keschhütte",
            "Bergün Station",
        ]
        # Huts include <ele>, PT stops do not
        assert wpts[0].find("gpx:ele", GPX_NS) is None
        assert wpts[1].find("gpx:ele", GPX_NS).text == "2102.0"

        # Individual leg file has 2 waypoints and 1 track with scaled fitness pace label
        leg_root = ET.fromstring(zf.read(names[2]))
        assert len(leg_root.findall("gpx:wpt", GPX_NS)) == 2
        assert len(leg_root.findall("gpx:trk", GPX_NS)) == 1
        assert "Fit" in leg_root.find("gpx:metadata/gpx:desc", GPX_NS).text
        trkpts = leg_root.findall("gpx:trk/gpx:trkseg/gpx:trkpt", GPX_NS)
        assert len(trkpts) == 3


def test_pdf_export_valid_pdf_with_offline_fallbacks(export_database, monkeypatch):
    # Force offline fallback so tests never depend on external network
    monkeypatch.setattr(map_renderer, "_fetch_tile_bytes", lambda url: None)
    monkeypatch.setattr(elevation_profile, "fetch_elevation_profile", lambda coords, nb_points=100: None)

    response = app.export_pdf(_sample_trip_request(fitness_level=2, map_source="osm"))
    assert response.media_type == "application/pdf"
    assert 'filename="viamontana_flims-dorf_to_berguen-station.pdf"' in response.headers["Content-Disposition"]
    assert response.body.startswith(b"%PDF-")
    # 4 legs -> 1 overview page + 2 compact leg pages = 3 pages
    assert response.body.count(b"/Type /Page\n") + response.body.count(b"/Type /Page ") >= 3


def test_pdf_export_with_mocked_elevation_profile(export_database, monkeypatch):
    monkeypatch.setattr(map_renderer, "_fetch_tile_bytes", lambda url: None)
    monkeypatch.setattr(
        elevation_profile,
        "fetch_elevation_profile",
        lambda coords, nb_points=100: [(0.0, 2100.0), (2.5, 2450.0), (5.0, 2250.0)],
    )
    req = ExportTripRequest(
        legs=[
            ExportLegRef(
                kind="hut_to_hut",
                start_hut="Segneshütte",
                destination_hut="Ela-Hütte",
            ),
        ],
        fitness_level=3,
        map_source="swisstopo",
    )
    response = app.export_pdf(req)
    assert response.media_type == "application/pdf"
    assert response.body.startswith(b"%PDF-")
    assert len(response.body) > 4000


def test_export_missing_leg_returns_404(export_database):
    req = ExportTripRequest(
        legs=[
            ExportLegRef(
                kind="hut_to_hut",
                start_hut="Segneshütte",
                destination_hut="Nonexistent Hut",
            ),
        ]
    )
    with pytest.raises(HTTPException) as err:
        app.export_gpx(req)
    assert err.value.status_code == 404


def test_export_missing_database_returns_503(tmp_path, monkeypatch):
    monkeypatch.setattr(app, "DEFAULT_DATABASE", tmp_path / "missing.sqlite")
    with pytest.raises(HTTPException) as err:
        app.export_pdf(_sample_trip_request())
    assert err.value.status_code == 503
