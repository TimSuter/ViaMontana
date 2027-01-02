import math

from find_hiking_routes import (
    DEFAULT_TOBLER_MAX_SPEED_KMH,
    edge_seconds,
    tobler_speed_kmh,
)


def test_default_tobler_max_speed():
    assert DEFAULT_TOBLER_MAX_SPEED_KMH == 4.35


def test_flat_speed_matches_sac_baseline():
    flat_speed = tobler_speed_kmh(0.0)
    assert math.isclose(flat_speed, 3.65, abs_tol=0.01)


def test_duration_is_15_percent_slower_than_previous_baseline():
    for dz in (0.0, 150.0, -150.0):
        old_s = edge_seconds((0.0, 0.0, 1000.0), (1000.0, 0.0, 1000.0 + dz), 1000.0, 5.0)
        new_s = edge_seconds(
            (0.0, 0.0, 1000.0),
            (1000.0, 0.0, 1000.0 + dz),
            1000.0,
            DEFAULT_TOBLER_MAX_SPEED_KMH,
        )
        ratio = new_s / old_s
        assert math.isclose(ratio, 1.15, abs_tol=0.001)
