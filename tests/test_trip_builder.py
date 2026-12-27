import sqlite3

import pytest
from fastapi import HTTPException

import app
from db_schema import (
    category_code,
    difficulty_status_code,
    init_schema,
    insert_geometry,
    upsert_hut,
)
from geometry_codec import encode_polyline_bytes, parse_linestring_wkt


@pytest.fixture
def route_database(tmp_path, monkeypatch):
    path = tmp_path / "viamontana.sqlite"
    monkeypatch.setattr(app, "DEFAULT_DATABASE", path)
    with sqlite3.connect(path) as connection:
        init_schema(connection)
        ids = {name: upsert_hut(connection, name, 46.0, 8.0) for name in ("A", "B", "C", "D", "E")}
        geom_id = insert_geometry(connection, encode_polyline_bytes([(8.0, 46.0), (8.1, 46.1)]))
        rows = [
            ("A", "B", 4, 500, 100, 0),
            ("A", "C", 8, 900, 200, 0),
            ("A", "D", 9, 500, 100, 0),
            ("A", "E", 5, 1500, 1000, 0),
            ("B", "A", 3, 100, 500, 1),
        ]
        for start, dest, dur, asc, desc, is_rev in rows:
            connection.execute(
                """
                INSERT INTO routes (
                    start_hut_id, end_hut_id, duration_h, distance_km, ascent_m, descent_m,
                    elevation_change_m, max_category, difficulty_status, geometry_id, is_reversed
                ) VALUES (?, ?, ?, 5, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    ids[start],
                    ids[dest],
                    dur,
                    asc,
                    desc,
                    asc + desc,
                    category_code("Wanderweg"),
                    difficulty_status_code("mapped"),
                    geom_id,
                    is_rev,
                ),
            )
    return path


def test_next_huts_apply_inclusive_filters_and_return_geometries(route_database):
    legs = app.next_huts("A", 4, 8, 600, 1100)
    assert [leg.destination_hut for leg in legs] == ["B", "C"]
    assert all(leg.geometry_wkt and leg.geometry_polyline for leg in legs)
    assert app.next_huts("missing") == []


def test_reversed_geometry_flips_endpoints(route_database):
    leg = app.route("B", "A")
    coords = parse_linestring_wkt(leg.geometry_wkt)
    assert coords == [(8.1, 46.1), (8.0, 46.0)]


def test_next_huts_no_search_result_cap(route_database):
    with sqlite3.connect(route_database) as connection:
        many_id = upsert_hut(connection, "Many", 46.0, 8.0)
        geom_id = insert_geometry(connection, encode_polyline_bytes([(8.0, 46.0), (8.1, 46.1)]))
        for i in range(205):
            dest_id = upsert_hut(connection, str(i), 46.0, 8.0)
            connection.execute(
                """
                INSERT INTO routes (
                    start_hut_id, end_hut_id, duration_h, distance_km, ascent_m, descent_m,
                    elevation_change_m, max_category, difficulty_status, geometry_id, is_reversed
                ) VALUES (?, ?, 5, 5, 500, 100, 600, ?, ?, ?, 0)
                """,
                (
                    many_id,
                    dest_id,
                    category_code("Wanderweg"),
                    difficulty_status_code("mapped"),
                    geom_id,
                ),
            )
    assert len(app.next_huts("Many")) == 205


def test_next_huts_invalid_limits(route_database):
    with pytest.raises(HTTPException) as error:
        app.next_huts("A", 8, 4)
    assert error.value.status_code == 400


def test_exit_reverses_geometry_and_uses_outbound_time(monkeypatch):
    inbound = {
        "geometry_wkt": "LINESTRING (8 46, 8.1 46.1)",
        "duration_h": 4,
        "exit_duration_h": 2.5,
        "ascent_m": 900,
        "descent_m": 100,
    }
    monkeypatch.setattr(app, "access_route", lambda hut: dict(inbound))
    outbound = app.exit_route("A")
    assert parse_linestring_wkt(outbound["geometry_wkt"]) == [(8.1, 46.1), (8.0, 46.0)]
    assert (outbound["duration_h"], outbound["ascent_m"], outbound["descent_m"]) == (2.5, 100, 900)


def test_exit_unavailable(monkeypatch):
    monkeypatch.setattr(app, "access_route", lambda hut: {"geometry_wkt": None})
    with pytest.raises(HTTPException) as error:
        app.exit_route("A")
    assert error.value.status_code == 404


def test_suggestions_keep_matches_then_rank_near_misses(route_database):
    legs = app.next_huts("A", 4, 8, 600, 1100, include_suggestions=True)
    assert [(leg.destination_hut, leg.is_suggestion) for leg in legs] == [
        ("B", False),
        ("C", False),
        ("D", True),
        ("E", True),
    ]


def test_no_matches_returns_three_closest_suggestions(route_database):
    legs = app.next_huts("A", 6, 7, 600, 1100, include_suggestions=True)
    assert [leg.destination_hut for leg in legs] == ["C", "B", "D"]
    assert all(leg.is_suggestion and leg.geometry_wkt for leg in legs)


def test_visited_huts_excluded_before_selecting_suggestions(route_database):
    legs = app.next_huts("A", 4, 8, 600, 1100, include_suggestions=True, excluded_huts=["B", "D"])
    assert [leg.destination_hut for leg in legs] == ["C", "E"]
    assert app.next_huts("B", include_suggestions=True, excluded_huts=["A"]) == []


def test_three_matches_need_no_alternatives(route_database):
    legs = app.next_huts("A", 4, 9, 600, 1100, include_suggestions=True)
    assert [leg.destination_hut for leg in legs] == ["B", "C", "D"]
    assert not any(leg.is_suggestion for leg in legs)


def test_next_huts_max_category_filters_alpine_and_keeps_unknown(route_database):
    with sqlite3.connect(route_database) as connection:
        connection.execute(
            """
            UPDATE routes
            SET max_category = ?
            WHERE end_hut_id = (SELECT id FROM huts WHERE name = 'C')
            """,
            (category_code("Alpinwanderweg"),),
        )
        connection.execute(
            """
            UPDATE routes
            SET max_category = ?, difficulty_status = ?
            WHERE end_hut_id = (SELECT id FROM huts WHERE name = 'D')
            """,
            (category_code("unknown"), difficulty_status_code("unknown")),
        )

    berg_legs = app.next_huts(
        "A", 4, 9, 600, 1100, max_category="Bergwanderweg", include_suggestions=True
    )
    assert [leg.destination_hut for leg in berg_legs] == ["B", "D", "E"]

    alpine_legs = app.next_huts(
        "A", 4, 9, 600, 1100, max_category="Alpinwanderweg", include_suggestions=True
    )
    assert [leg.destination_hut for leg in alpine_legs] == ["B", "C", "D"]
