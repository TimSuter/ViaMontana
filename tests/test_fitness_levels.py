import math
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
from find_hiking_routes import (
    DEFAULT_TOBLER_MAX_SPEED_KMH,
    TOBLER_MAX_ABS_SLOPE,
    build_routing_index,
    edge_seconds,
    path_stats,
    path_wgs84,
    reconstruct_path_indices,
    tobler_speed_kmh,
)
from geometry_codec import encode_polyline_bytes
from planner import (
    FITNESS_DURATION_MULTIPLIERS,
    fitness_duration_multiplier,
    scale_duration_h,
)


@pytest.fixture
def fitness_database(tmp_path, monkeypatch):
    path = tmp_path / "viamontana.sqlite"
    monkeypatch.setattr(app, "DEFAULT_DATABASE", path)
    with sqlite3.connect(path) as connection:
        init_schema(connection)
        a_id = upsert_hut(connection, "A", 46.1, 8.1, altitude_m=2100)
        b_id = upsert_hut(connection, "B", 46.2, 8.2, altitude_m=2300)
        c_id = upsert_hut(connection, "C", 46.3, 8.3, altitude_m=2500)
        route_geom = insert_geometry(
            connection, encode_polyline_bytes([(8.1, 46.1), (8.2, 46.2)])
        )
        # Baseline durations: A->B = 4.5 h, A->C = 6.5 h
        for end_id, dur in ((b_id, 4.5), (c_id, 6.5)):
            connection.execute(
                """
                INSERT INTO routes (
                    start_hut_id, end_hut_id, duration_h, distance_km, ascent_m, descent_m,
                    elevation_change_m, max_category, difficulty_status, geometry_id, is_reversed
                ) VALUES (?, ?, ?, 10.0, 600, 300, 900, ?, ?, ?, 0)
                """,
                (
                    a_id,
                    end_id,
                    dur,
                    category_code("Bergwanderweg"),
                    difficulty_status_code("mapped"),
                    route_geom,
                ),
            )

        for hut_id, name, lat, lon in [
            (a_id, "A", 46.1, 8.1),
            (b_id, "B", 46.2, 8.2),
            (c_id, "C", 46.3, 8.3),
        ]:
            stop_id = upsert_pt_stop(connection, f"Stop {name}", 46.0, 8.0)
            acc_geom = insert_geometry(
                connection, encode_polyline_bytes([(8.0, 46.0), (lon, lat)])
            )
            connection.execute(
                """
                INSERT INTO access_routes (
                    hut_id, pt_stop_id, status, arrival_duration_h, departure_duration_h,
                    distance_km, ascent_m, descent_m, max_category, difficulty_status,
                    hut_snap_m, pt_stop_snap_m, geometry_id
                ) VALUES (?, ?, ?, 2.0, 1.5, 4.0, 500, 100, ?, ?, 10, 10, ?)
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


def test_tobler_speed_calibration_and_slope_behavior():
    flat = tobler_speed_kmh(0.0)
    gentle_down = tobler_speed_kmh(-0.05)
    uphill = tobler_speed_kmh(0.20)
    steep_down = tobler_speed_kmh(-0.30)

    # Calibrated to ~4.2 km/h flat (Swiss Wanderwege signpost baseline)
    assert flat == pytest.approx(DEFAULT_TOBLER_MAX_SPEED_KMH * math.exp(-0.175), rel=1e-6)
    assert 4.15 <= flat <= 4.25
    # Peak speed occurs at -5% gentle descent
    assert gentle_down == pytest.approx(DEFAULT_TOBLER_MAX_SPEED_KMH, rel=1e-6)
    assert gentle_down > flat > uphill > 0
    assert flat > steep_down > 0


def test_tobler_clamps_extreme_dem_slopes_and_handles_missing_z():
    clamped_up = tobler_speed_kmh(25.0)
    assert clamped_up == pytest.approx(tobler_speed_kmh(TOBLER_MAX_ABS_SLOPE), rel=1e-6)
    assert clamped_up > 0.1

    clamped_down = tobler_speed_kmh(-25.0)
    assert clamped_down == pytest.approx(tobler_speed_kmh(-TOBLER_MAX_ABS_SLOPE), rel=1e-6)

    # Missing elevation falls back to flat speed
    sec_missing_z = edge_seconds((0.0, 0.0), (1000.0, 0.0), 1000.0)
    sec_flat = edge_seconds((0.0, 0.0, 1500.0), (1000.0, 0.0, 1500.0), 1000.0)
    assert sec_missing_z == pytest.approx(sec_flat, rel=1e-6)
    assert sec_flat == pytest.approx(3600.0 / tobler_speed_kmh(0.0), rel=1e-6)


@pytest.mark.parametrize("level,expected_mult", list(FITNESS_DURATION_MULTIPLIERS.items()))
def test_route_and_access_endpoints_scale_for_all_fitness_levels(
    fitness_database, level, expected_mult
):
    assert fitness_duration_multiplier(level) == expected_mult
    assert scale_duration_h(4.0, level) == pytest.approx(round(4.0 * expected_mult, 3))

    leg = app.route("A", "B", fitness_level=level)
    assert leg.duration_h == pytest.approx(round(4.5 * expected_mult, 3))

    arr = app.access_leg("A", "arrival", fitness_level=level)
    assert arr.duration_h == pytest.approx(round(2.0 * expected_mult, 3))

    dep = app.access_leg("A", "departure", fitness_level=level)
    assert dep.duration_h == pytest.approx(round(1.5 * expected_mult, 3))

    acc_dict = app.access_route("A", fitness_level=level)
    assert acc_dict["duration_h"] == pytest.approx(round(2.0 * expected_mult, 3))
    assert acc_dict["exit_duration_h"] == pytest.approx(round(1.5 * expected_mult, 3))

    exit_dict = app.exit_route("A", fitness_level=level)
    assert exit_dict["duration_h"] == pytest.approx(round(1.5 * expected_mult, 3))


def test_next_huts_filters_using_fitness_adjusted_durations(fitness_database):
    # A->B is 4.5 h baseline, A->C is 6.5 h baseline.
    # Filter: 0..4.0 h -> excluded at Standard (4.5 h), included at Fit (3.825 h)
    assert app.next_huts("A", 0, 4.0, fitness_level=3) == []
    fit_matches = app.next_huts("A", 0, 4.0, fitness_level=4)
    assert [leg.destination_hut for leg in fit_matches] == ["B"]
    assert fit_matches[0].duration_h == pytest.approx(3.825)

    # Filter: 0..8.0 h -> both B (4.5) and C (6.5) match at Standard,
    # but at Leisurely (1.30x), B=5.85 h matches while C=8.45 h is excluded.
    assert [leg.destination_hut for leg in app.next_huts("A", 0, 8.0, fitness_level=3)] == ["B", "C"]
    leisurely = app.next_huts("A", 0, 8.0, fitness_level=1)
    assert [leg.destination_hut for leg in leisurely] == ["B"]
    assert leisurely[0].duration_h == pytest.approx(5.85)


def test_search_itineraries_filters_and_scales_all_legs_including_access(fitness_database):
    # 3-day trip: arrival(2.0) + hut_to_hut(4.5 or 6.5) + departure(1.5)
    # With max_duration_h=4.0: no match at Standard, matches A->B at Fit (4.5 * 0.85 = 3.825)
    assert app.search_routes("A", 3, min_duration_h=1.0, max_duration_h=4.0, fitness_level=3).result_count == 0
    fit_res = app.search_routes("A", 3, min_duration_h=1.0, max_duration_h=4.0, fitness_level=4)
    assert fit_res.result_count == 1
    trip = fit_res.itineraries[0]
    assert trip.huts == ["A", "B"]
    assert [leg.duration_h for leg in trip.legs] == pytest.approx([1.7, 3.825, 1.275])
    assert trip.total_duration_h == pytest.approx(6.8)

    # Leisurely (1.30x) with max_duration_h=8.0 excludes C (8.45 h) and keeps B (5.85 h)
    leis_res = app.search_routes("A", 3, min_duration_h=1.0, max_duration_h=8.0, fitness_level=1)
    assert [it.huts for it in leis_res.itineraries] == [["A", "B"]]
    assert [leg.duration_h for leg in leis_res.itineraries[0].legs] == pytest.approx([2.6, 5.85, 1.95])


@pytest.mark.parametrize("bad_level", [0, 6, -1])
def test_invalid_fitness_level_raises_422(fitness_database, bad_level):
    with pytest.raises(HTTPException) as err:
        app.route("A", "B", fitness_level=bad_level)
    assert err.value.status_code == 422

    with pytest.raises(HTTPException) as err:
        app.next_huts("A", fitness_level=bad_level)
    assert err.value.status_code == 422

    with pytest.raises(HTTPException) as err:
        app.access_leg("A", "arrival", fitness_level=bad_level)
    assert err.value.status_code == 422

    with pytest.raises(HTTPException) as err:
        app.search_routes("A", 3, fitness_level=bad_level)
    assert err.value.status_code == 422


def test_csr_routing_index_matches_networkx_dijkstra_exactly():
    import networkx as nx
    from scipy.sparse.csgraph import dijkstra as scipy_dijkstra

    graph = nx.DiGraph()
    coords = {
        "n0": (2680000.0, 1180000.0, 1200.0),
        "n1": (2681000.0, 1180500.0, 1650.0),
        "n2": (2681200.0, 1181200.0, 1300.0),
        "n3": (2682500.0, 1181000.0, 2100.0),
    }
    for key, (x, y, z) in coords.items():
        graph.add_node(key, x=x, y=y, z=z)

    edges = [
        ("n0", "n1"),
        ("n1", "n3"),
        ("n0", "n2"),
        ("n2", "n3"),
        ("n1", "n2"),
    ]
    for u, v in edges:
        ux, uy, _ = coords[u]
        vx, vy, _ = coords[v]
        length_m = math.hypot(vx - ux, vy - uy)
        graph.add_edge(
            u,
            v,
            length_m=length_m,
            seconds=edge_seconds(coords[u], coords[v], length_m),
            hiking_category_rank=2,
            hiking_category="Bergwanderweg",
            difficulty_source="swisstopo:wanderwege",
        )
        graph.add_edge(
            v,
            u,
            length_m=length_m,
            seconds=edge_seconds(coords[v], coords[u], length_m),
            hiking_category_rank=2,
            hiking_category="Bergwanderweg",
            difficulty_source="swisstopo:wanderwege",
        )

    index = build_routing_index(graph)

    # Forward single-source comparison for every pair
    for src in coords:
        nx_dists, nx_paths = nx.single_source_dijkstra(graph, src, weight="seconds")
        src_idx = index.node_to_idx[src]
        csr_dists, preds = scipy_dijkstra(
            index.csr, directed=True, indices=src_idx, return_predecessors=True
        )
        for dst in coords:
            dst_idx = index.node_to_idx[dst]
            assert float(csr_dists[dst_idx]) == pytest.approx(nx_dists[dst], rel=1e-9)
            path_indices = reconstruct_path_indices(preds, src_idx, dst_idx)
            assert path_indices is not None
            csr_path = [index.node_ids[i] for i in path_indices]
            assert csr_path == nx_paths[dst]
            if len(csr_path) >= 2:
                assert path_stats(graph, csr_path) == path_stats(graph, nx_paths[dst])

    # Transposed CSR PT-stop search matches bidirectional_dijkstra on asymmetric weights
    csr_t = index.csr.T.tocsr()
    hut_idx = index.node_to_idx["n3"]
    stop_idx = index.node_to_idx["n0"]
    dists_t, preds_t = scipy_dijkstra(
        csr_t, directed=True, indices=hut_idx, return_predecessors=True
    )
    nx_sec, nx_stop_path = nx.bidirectional_dijkstra(graph, "n0", "n3", weight="seconds")
    assert float(dists_t[stop_idx]) == pytest.approx(nx_sec, rel=1e-9)
    rev_indices = reconstruct_path_indices(preds_t, hut_idx, stop_idx)
    assert rev_indices is not None
    csr_stop_path = [index.node_ids[i] for i in reversed(rev_indices)]
    assert csr_stop_path == nx_stop_path

    # Vectorized path_wgs84 produces valid Swiss WGS84 coordinates
    line = path_wgs84(graph, csr_stop_path)
    assert len(line.coords) == len(csr_stop_path)
    for lon, lat in line.coords:
        assert 5.5 < lon < 11.0
        assert 45.5 < lat < 48.0


def test_filter_huts_by_inclusion_csv_appends_manual_csv_huts(tmp_path):
    import geopandas as gpd
    from shapely.geometry import Point

    from find_nearby_huts import WGS84_CRS, filter_huts_by_inclusion_csv

    base = gpd.GeoDataFrame(
        {"name": ["Hut One", "Hut Two"], "tourism": ["alpine_hut", "alpine_hut"]},
        index=[0, 1],
        geometry=[Point(9.2, 46.8), Point(9.3, 46.9)],
        crs=WGS84_CRS,
    )
    csv_path = tmp_path / "hut_inclusion.csv"
    csv_path.write_text(
        "hut_index,name,latitude,longitude,tourism,include_in_evaluation\n"
        "0,Hut One,46.8,9.2,alpine_hut,1\n"
        "1,Hut Two,46.9,9.3,alpine_hut,0\n"
        "10000,Berghaus Bargis,46.853796,9.326632,alpine_hut,1\n"
        "10001,Disabled Manual Hut,46.85,9.33,alpine_hut,0\n",
        encoding="utf-8-sig",
    )

    filtered = filter_huts_by_inclusion_csv(base, csv_path)
    assert list(filtered["name"]) == ["Hut One", "Berghaus Bargis"]
    assert list(filtered.index) == [0, 10000]
    bargis_pt = filtered.loc[10000].geometry
    assert bargis_pt.x == pytest.approx(9.326632)
    assert bargis_pt.y == pytest.approx(46.853796)
    assert str(filtered.crs) == WGS84_CRS

