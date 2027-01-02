import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

const String _swisstopoProfileUrl =
    'https://api3.geo.admin.ch/rest/services/profile.json';
const String _userAgent = 'ViaMontana/0.1 (Swiss Alpine Hiking Planner)';

class ElevationPoint {
  const ElevationPoint({
    required this.distanceKm,
    required this.elevationM,
  });

  final double distanceKm;
  final double elevationM;
}

/// Converts WGS84 (lon, lat) in degrees to Swiss LV95 (E, N) in meters
/// using swisstopo's official approximate polynomial (< 1 m accuracy).
(double, double) wgs84ToLv95(double lon, double lat) {
  final latSec = lat * 3600.0;
  final lonSec = lon * 3600.0;
  final phi = (latSec - 169028.66) / 10000.0;
  final lam = (lonSec - 26782.5) / 10000.0;

  final easting = 2600072.37 +
      211455.93 * lam -
      10938.51 * lam * phi -
      0.36 * lam * (phi * phi) -
      44.54 * (lam * lam * lam);
  final northing = 1200147.07 +
      308807.95 * phi +
      3745.25 * (lam * lam) +
      76.63 * (phi * phi) -
      194.56 * (lam * lam) * phi +
      119.79 * (phi * phi * phi);

  return (
    (easting * 10.0).round() / 10.0,
    (northing * 10.0).round() / 10.0,
  );
}

List<LatLng> _subsampleCoords(List<LatLng> coords, {int maxVertices = 120}) {
  if (coords.length <= maxVertices) return coords;
  final step = (coords.length - 1) / (maxVertices - 1);
  final sampled = <LatLng>[
    for (var i = 0; i < maxVertices - 1; i++) coords[(i * step).round()],
    coords.last,
  ];
  return sampled;
}

/// Lightweight Swisstopo elevation profile fetcher with in-memory caching.
class ElevationProfileService {
  ElevationProfileService({
    http.Client? client,
    this.timeout = const Duration(seconds: 6),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;

  final Map<String, List<ElevationPoint>?> _cache = {};
  static const int _maxCacheEntries = 256;

  Future<List<ElevationPoint>?> fetchProfile(
    List<LatLng> points, {
    int nbPoints = 100,
  }) async {
    if (points.length < 2) return null;
    final sampled = _subsampleCoords(points, maxVertices: 120);
    final lv95Coords = <List<double>>[
      for (final pt in sampled)
        (() {
          final (e, n) = wgs84ToLv95(pt.longitude, pt.latitude);
          return <double>[e, n];
        })(),
    ];
    final geomJson = jsonEncode({
      'type': 'LineString',
      'coordinates': lv95Coords,
    });
    final cacheKey = '$nbPoints:$geomJson';
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey];
    }

    List<ElevationPoint>? result;
    try {
      final headers = <String, String>{
        if (!kIsWeb) 'User-Agent': _userAgent,
      };
      final response = await _client
          .post(
            Uri.parse(_swisstopoProfileUrl),
            headers: headers,
            body: {
              'geom': geomJson,
              'sr': '2056',
              'nb_points': nbPoints.toString(),
            },
          )
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          final parsed = <ElevationPoint>[];
          for (final item in decoded) {
            if (item is! Map) continue;
            final distM = item['dist'];
            final alts = item['alts'];
            if (distM is! num || alts is! Map) continue;
            final altRaw = alts['COMB'] ?? alts['DTM2'] ?? alts['DTM25'];
            if (altRaw is! num) continue;
            parsed.add(
              ElevationPoint(
                distanceKm: (distM.toDouble() / 1000.0 * 1000.0).round() / 1000.0,
                elevationM: (altRaw.toDouble() * 10.0).round() / 10.0,
              ),
            );
          }
          if (parsed.length >= 2) {
            result = parsed;
          }
        }
      }
    } catch (_) {
      result = null;
    }

    if (_cache.length >= _maxCacheEntries) {
      _cache.clear();
    }
    _cache[cacheKey] = result;
    return result;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
