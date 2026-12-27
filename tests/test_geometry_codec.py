from geometry_codec import (
    decode_polyline,
    encode_polyline,
    encode_polyline_bytes,
    parse_linestring_wkt,
)


def test_parse_linestring_wkt():
    coords = parse_linestring_wkt("LINESTRING (8.1 46.1, 8.2 46.2, 8.3 46.25)")
    assert coords == [(8.1, 46.1), (8.2, 46.2), (8.3, 46.25)]


def test_polyline_roundtrip_precision5():
    original = [(8.12345, 46.54321), (8.12890, 46.55012), (8.13501, 46.54800)]
    encoded = encode_polyline(original, precision=5)
    decoded = decode_polyline(encoded, precision=5)
    assert len(decoded) == len(original)
    for (ol, oa), (dl, da) in zip(original, decoded):
        assert abs(ol - dl) < 1e-5
        assert abs(oa - da) < 1e-5


def test_polyline_bytes_roundtrip():
    original = [(8.0, 46.0), (8.1, 46.1)]
    blob = encode_polyline_bytes(original)
    assert isinstance(blob, bytes)
    assert decode_polyline(blob) == original
