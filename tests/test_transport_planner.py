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
from geometry_codec import encode_polyline_bytes, parse_linestring_wkt


@pytest.fixture
def planner_data(tmp_path, monkeypatch):
    path = tmp_path / "viamontana.sqlite"
    monkeypatch.setattr(app, "DEFAULT_DATABASE", path)
    with sqlite3.connect(path) as connection:
        init_schema(connection)
        a_id = upsert_hut(connection, "A", 46.1, 8.1, altitude_m=2100)
        b_id = upsert_hut(connection, "B", 46.2, 8.2, altitude_m=2300)
        route_geom = insert_geometry(connection, encode_polyline_bytes([(8.1, 46.1), (8.2, 46.2)]))
        connection.execute(
            """
            INSERT INTO routes (
                start_hut_id, end_hut_id, duration_h, distance_km, ascent_m, descent_m,
                elevation_change_m, max_category, difficulty_status, geometry_id, is_reversed
            ) VALUES (?, ?, 5, 10, 700, 400, 1100, ?, ?, ?, 0)
            """,
            (a_id, b_id, category_code("Bergwanderweg"), difficulty_status_code("mapped"), route_geom),
        )
        for hut_id, name, lat, lon in [(a_id, "A", 46.1, 8.1), (b_id, "B", 46.2, 8.2)]:
            stop_id = upsert_pt_stop(connection, f"Stop {name}", 46.0, 8.0)
            acc_geom = insert_geometry(connection, encode_polyline_bytes([(8.0, 46.0), (lon, lat)]))
            connection.execute(
                """
                INSERT INTO access_routes (
                    hut_id, pt_stop_id, status, arrival_duration_h, departure_duration_h,
                    distance_km, ascent_m, descent_m, max_category, difficulty_status,
                    hut_snap_m, pt_stop_snap_m, geometry_id
                ) VALUES (?, ?, ?, 3, 2, 6, 900, 100, ?, ?, 10, 10, ?)
                """,
                (
                    hut_id,
                    stop_id,
                    access_status_code("candidate_computed"),
                    category_code("Bergwanderweg"),
                    difficulty_status_code("mapped"),
                    acc_geom,
                ),
            )
    return path


def test_two_days_is_one_overnight_and_two_access_legs(planner_data):
    response = app.search_routes("A", 2, include_geometry=True)
    (trip,) = response.itineraries
    assert trip.huts == ["A"]
    assert (trip.days, trip.overnight_stays) == (2, 1)
    assert [leg.kind for leg in trip.legs] == ["arrival", "departure"]
    assert [leg.start_hut for leg in trip.legs] == ["Stop A", "A"]
    assert trip.total_duration_h == 5
    assert trip.total_distance_km == 12
    assert trip.total_ascent_m == trip.total_descent_m == 1000
    assert parse_linestring_wkt(trip.legs[1].geometry_wkt)[0] == (8.1, 46.1)


def test_three_days_adds_one_hut_leg_and_counts_all_totals(planner_data):
    (trip,) = app.search_routes("A", 3).itineraries
    assert trip.huts == ["A", "B"]
    assert (trip.days, trip.overnight_stays) == (3, 2)
    assert [leg.kind for leg in trip.legs] == ["arrival", "hut_to_hut", "departure"]
    assert trip.legs[-1].destination_hut == "Stop B"
    assert trip.total_duration_h == 10
    assert trip.total_distance_km == 22
    assert trip.total_ascent_m == 1700
    assert trip.total_descent_m == 1400
    assert all(leg.geometry_wkt is None for leg in trip.legs)
    assert app.access_leg("B", "departure").geometry_wkt


def test_hut_markers_come_from_sqlite(planner_data):
    markers = app.hut_markers()
    assert [(m.hut, m.altitude_m) for m in markers] == [("A", 2100.0), ("B", 2300.0)]


@pytest.mark.parametrize(
    "limits",
    [
        dict(min_duration_h=2.5),
        dict(max_duration_h=2.5),
        dict(max_elevation_change_m=950),
        dict(min_elevation_change_m=1200),
    ],
)
def test_arrival_and_departure_ignore_daily_limits(planner_data, limits):
    assert app.search_routes("A", 2, **limits).result_count == 1


def test_missing_exit_excludes_incomplete_trip(planner_data):
    with sqlite3.connect(planner_data) as connection:
        connection.execute(
            "DELETE FROM access_routes WHERE hut_id = (SELECT id FROM huts WHERE name = 'B')"
        )
    assert app.search_routes("A", 3).result_count == 0
    assert app.search_routes("A", 2).result_count == 1


def test_missing_arrival_and_no_one_day_trips(planner_data):
    assert app.search_routes("unknown", 2).result_count == 0
    with pytest.raises(HTTPException) as error:
        app.search_routes("A", 1)
    assert error.value.status_code == 422


@pytest.mark.parametrize(
    "limits",
    [
        dict(min_duration_h=6),
        dict(max_duration_h=4),
        dict(min_elevation_change_m=1200),
        dict(max_elevation_change_m=1000),
    ],
)
def test_hut_to_hut_legs_still_meet_limits(planner_data, limits):
    assert app.search_routes("A", 3, **limits).result_count == 0


def test_category_filter_excludes_harder_legs(planner_data):
    assert app.search_routes("A", 3, max_category="Wanderweg").result_count == 0
    assert app.search_routes("A", 3, max_category="Bergwanderweg").result_count == 1


def test_category_filter_excludes_harder_arrival_and_departure_legs(planner_data):
    with sqlite3.connect(planner_data) as connection:
        connection.execute(
            """
            UPDATE access_routes
            SET max_category = ?
            WHERE hut_id = (SELECT id FROM huts WHERE name = 'B')
            """,
            (category_code("Alpinwanderweg"),),
        )
    # Departure from B is Alpinwanderweg: hidden under Bergwanderweg, shown under Alpinwanderweg
    assert app.search_routes("A", 3, max_category="Bergwanderweg").result_count == 0
    assert app.search_routes("A", 3, max_category="Alpinwanderweg").result_count == 1
    # 2-day trip using only A's Bergwanderweg access still succeeds
    assert app.search_routes("A", 2, max_category="Bergwanderweg").result_count == 1

    # Now mark A's access as Alpinwanderweg: arrival is excluded under Bergwanderweg
    with sqlite3.connect(planner_data) as connection:
        connection.execute(
            """
            UPDATE access_routes
            SET max_category = ?
            WHERE hut_id = (SELECT id FROM huts WHERE name = 'A')
            """,
            (category_code("Alpinwanderweg"),),
        )
    assert app.search_routes("A", 2, max_category="Bergwanderweg").result_count == 0
    assert app.search_routes("A", 2, max_category="Alpinwanderweg").result_count == 1


def test_access_below_minimum_does_not_exclude_hut_to_hut_trip(planner_data):
    assert (
        app.search_routes("A", 3, min_duration_h=4, max_duration_h=6, min_elevation_change_m=1050).result_count
        == 1
    )
