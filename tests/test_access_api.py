import sqlite3

import pytest
from fastapi import HTTPException

import app
from db_schema import (
    access_status_code,
    category_code,
    difficulty_status_code,
    init_schema,
    insert_geometry,
    upsert_hut,
    upsert_pt_stop,
)
from geometry_codec import encode_polyline_bytes


@pytest.fixture
def access_database(tmp_path, monkeypatch):
    path = tmp_path / "viamontana.sqlite"
    monkeypatch.setattr(app, "DEFAULT_DATABASE", path)
    with sqlite3.connect(path) as connection:
        init_schema(connection)
        valley_id = upsert_hut(connection, "Valley hut", 46.0, 8.0)
        ridge_id = upsert_hut(connection, "Ridge hut", 46.2, 8.2)
        stop_id = upsert_pt_stop(connection, "Valley stop", 45.95, 7.95)
        geom_id = insert_geometry(connection, encode_polyline_bytes([(8.0, 46.0), (8.1, 46.1)]))
        connection.execute(
            """
            INSERT INTO access_routes (
                hut_id, pt_stop_id, status, arrival_duration_h, departure_duration_h,
                distance_km, ascent_m, descent_m, max_category, difficulty_status,
                hut_snap_m, pt_stop_snap_m, geometry_id
            ) VALUES (?, ?, ?, 2.0, 1.5, 4.0, 500, 100, ?, ?, 10, 10, ?)
            """,
            (
                valley_id,
                stop_id,
                access_status_code("candidate_computed"),
                category_code("Wanderweg"),
                difficulty_status_code("mapped"),
                geom_id,
            ),
        )
        connection.execute(
            """
            INSERT INTO access_routes (hut_id, status)
            VALUES (?, ?)
            """,
            (ridge_id, access_status_code("no_connected_route")),
        )
    return path


def test_access_huts_include_results_without_paths(access_database):
    assert app.access_huts() == {"huts": ["Ridge hut", "Valley hut"]}
    leg = app.access_leg("Valley hut", "arrival")
    assert leg.geometry_wkt.startswith("LINESTRING")
    assert leg.geometry_polyline
    with pytest.raises(HTTPException) as error:
        app.access_leg("Ridge hut", "arrival")
    assert error.value.status_code == 404


def test_unknown_hut_uses_exact_parameterized_lookup(access_database):
    with pytest.raises(HTTPException) as error:
        app.access_leg("' OR 1=1 --", "arrival")
    assert error.value.status_code == 404


def test_missing_database_does_not_create_empty_file(tmp_path, monkeypatch):
    path = tmp_path / "missing.sqlite"
    monkeypatch.setattr(app, "DEFAULT_DATABASE", path)
    with pytest.raises(HTTPException) as error:
        app.access_huts()
    assert error.value.status_code == 503
    assert not path.exists()
