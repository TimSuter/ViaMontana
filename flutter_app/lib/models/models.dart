import 'package:latlong2/latlong.dart';

enum HikingDifficulty {
  wanderweg('Wanderweg', 'Wanderweg', 'T1'),
  bergwanderweg('Bergwanderweg', 'Bergwanderweg', 'T2–T3'),
  alpinwanderweg('Alpinwanderweg', 'Alpinwanderweg', 'T4–T6');

  const HikingDifficulty(this.apiValue, this.label, this.sacScale);

  final String apiValue;
  final String label;
  final String sacScale;
}

enum FitnessLevel {
  leisurely(1, 'Leisurely', 1.30, '+30% time'),
  relaxed(2, 'Relaxed', 1.15, '+15% time'),
  standard(3, 'Standard', 1.00, 'Swiss signpost pace'),
  fit(4, 'Fit', 0.85, '−15% time'),
  fast(5, 'Fast', 0.75, '−25% time');

  const FitnessLevel(
    this.level,
    this.label,
    this.durationMultiplier,
    this.paceHint,
  );

  final int level;
  final String label;
  final double durationMultiplier;
  final String paceHint;

  static FitnessLevel fromLevel(int? value) {
    for (final item in FitnessLevel.values) {
      if (item.level == value) return item;
    }
    return FitnessLevel.standard;
  }
}

bool isAlpinwanderweg(String category) => category == 'Alpinwanderweg';

bool isUnverifiedDifficulty(String status) =>
    status == 'unknown' || status == 'partial';

class HutMarker {
  const HutMarker({
    required this.hut,
    required this.latitude,
    required this.longitude,
    this.altitudeM,
  });

  final String hut;
  final double latitude;
  final double longitude;
  final double? altitudeM;

  LatLng get point => LatLng(latitude, longitude);

  factory HutMarker.fromJson(Map<String, dynamic> json) {
    return HutMarker(
      hut: json['hut'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      altitudeM: (json['altitude_m'] as num?)?.toDouble(),
    );
  }
}

LatLng? _parseLatLngTuple(dynamic raw) {
  if (raw is List && raw.length >= 2) {
    final lat = (raw[0] as num?)?.toDouble();
    final lon = (raw[1] as num?)?.toDouble();
    if (lat != null && lon != null) {
      return LatLng(lat, lon);
    }
  }
  return null;
}

class RouteLeg {
  RouteLeg({
    this.kind = 'hut_to_hut',
    this.accessHut,
    this.startPoint,
    this.endPoint,
    required this.startHut,
    required this.destinationHut,
    required this.durationH,
    double? baseDurationH,
    required this.distanceKm,
    required this.ascentM,
    required this.descentM,
    required this.elevationChangeM,
    required this.maxHikingCategory,
    required this.difficultyStatus,
    this.geometryWkt,
    this.geometryPolyline,
  }) : baseDurationH = baseDurationH ?? durationH;

  final String kind;
  final String? accessHut;
  final LatLng? startPoint;
  final LatLng? endPoint;
  final String startHut;
  final String destinationHut;
  final double durationH;
  final double baseDurationH;
  final double distanceKm;
  final double ascentM;
  final double descentM;
  final double elevationChangeM;
  final String maxHikingCategory;
  final String difficultyStatus;
  final String? geometryWkt;
  final String? geometryPolyline;

  List<LatLng>? _cachedPoints;

  factory RouteLeg.fromJson(
    Map<String, dynamic> json, {
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) {
    final durationH = (json['duration_h'] as num).toDouble();
    return RouteLeg(
      kind: (json['kind'] as String?) ?? 'hut_to_hut',
      accessHut: json['access_hut'] as String?,
      startPoint: _parseLatLngTuple(json['start_point']),
      endPoint: _parseLatLngTuple(json['end_point']),
      startHut: json['start_hut'] as String,
      destinationHut: json['destination_hut'] as String,
      durationH: durationH,
      baseDurationH: durationH / fitnessLevel.durationMultiplier,
      distanceKm: (json['distance_km'] as num).toDouble(),
      ascentM: (json['ascent_m'] as num).toDouble(),
      descentM: (json['descent_m'] as num).toDouble(),
      elevationChangeM: (json['elevation_change_m'] as num).toDouble(),
      maxHikingCategory: (json['max_hiking_category'] as String?) ?? 'unknown',
      difficultyStatus: (json['difficulty_status'] as String?) ?? 'unknown',
      geometryWkt: json['geometry_wkt'] as String?,
      geometryPolyline: json['geometry_polyline'] as String?,
    );
  }

  RouteLeg rescaledFor(FitnessLevel fitnessLevel) {
    final copy = RouteLeg(
      kind: kind,
      accessHut: accessHut,
      startPoint: startPoint,
      endPoint: endPoint,
      startHut: startHut,
      destinationHut: destinationHut,
      durationH: baseDurationH * fitnessLevel.durationMultiplier,
      baseDurationH: baseDurationH,
      distanceKm: distanceKm,
      ascentM: ascentM,
      descentM: descentM,
      elevationChangeM: elevationChangeM,
      maxHikingCategory: maxHikingCategory,
      difficultyStatus: difficultyStatus,
      geometryWkt: geometryWkt,
      geometryPolyline: geometryPolyline,
    );
    copy._cachedPoints = _cachedPoints;
    return copy;
  }

  List<LatLng> decodePoints() {
    if (_cachedPoints != null) return _cachedPoints!;
    if (geometryPolyline != null && geometryPolyline!.isNotEmpty) {
      final decoded = decodePolyline(geometryPolyline!);
      if (decoded.length >= 2) {
        _cachedPoints = decoded;
        return _cachedPoints!;
      }
    }
    if (geometryWkt != null && geometryWkt!.isNotEmpty) {
      _cachedPoints = parseLineStringWkt(geometryWkt!);
      return _cachedPoints!;
    }
    _cachedPoints = const [];
    return _cachedPoints!;
  }
}

class NextHut extends RouteLeg {
  NextHut({
    super.kind,
    super.accessHut,
    super.startPoint,
    super.endPoint,
    required super.startHut,
    required super.destinationHut,
    required super.durationH,
    super.baseDurationH,
    required super.distanceKm,
    required super.ascentM,
    required super.descentM,
    required super.elevationChangeM,
    required super.maxHikingCategory,
    required super.difficultyStatus,
    super.geometryWkt,
    super.geometryPolyline,
    this.isSuggestion = false,
  });

  final bool isSuggestion;

  factory NextHut.fromJson(
    Map<String, dynamic> json, {
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) {
    final durationH = (json['duration_h'] as num).toDouble();
    return NextHut(
      kind: (json['kind'] as String?) ?? 'hut_to_hut',
      accessHut: json['access_hut'] as String?,
      startPoint: _parseLatLngTuple(json['start_point']),
      endPoint: _parseLatLngTuple(json['end_point']),
      startHut: json['start_hut'] as String,
      destinationHut: json['destination_hut'] as String,
      durationH: durationH,
      baseDurationH: durationH / fitnessLevel.durationMultiplier,
      distanceKm: (json['distance_km'] as num).toDouble(),
      ascentM: (json['ascent_m'] as num).toDouble(),
      descentM: (json['descent_m'] as num).toDouble(),
      elevationChangeM: (json['elevation_change_m'] as num).toDouble(),
      maxHikingCategory: (json['max_hiking_category'] as String?) ?? 'unknown',
      difficultyStatus: (json['difficulty_status'] as String?) ?? 'unknown',
      geometryWkt: json['geometry_wkt'] as String?,
      geometryPolyline: json['geometry_polyline'] as String?,
      isSuggestion: (json['is_suggestion'] as bool?) ?? false,
    );
  }
}

class Itinerary {
  const Itinerary({
    required this.huts,
    required this.overnightStays,
    required this.days,
    required this.totalDurationH,
    required this.totalDistanceKm,
    required this.totalAscentM,
    required this.totalDescentM,
    required this.totalElevationChangeM,
    required this.maxHikingCategory,
    required this.difficultyStatus,
    required this.legs,
  });

  final List<String> huts;
  final int overnightStays;
  final int days;
  final double totalDurationH;
  final double totalDistanceKm;
  final double totalAscentM;
  final double totalDescentM;
  final double totalElevationChangeM;
  final String maxHikingCategory;
  final String difficultyStatus;
  final List<RouteLeg> legs;

  factory Itinerary.fromJson(
    Map<String, dynamic> json, {
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) {
    return Itinerary(
      huts: (json['huts'] as List<dynamic>).cast<String>(),
      overnightStays: (json['overnight_stays'] as num).toInt(),
      days: (json['days'] as num).toInt(),
      totalDurationH: (json['total_duration_h'] as num).toDouble(),
      totalDistanceKm: (json['total_distance_km'] as num).toDouble(),
      totalAscentM: (json['total_ascent_m'] as num).toDouble(),
      totalDescentM: (json['total_descent_m'] as num).toDouble(),
      totalElevationChangeM: (json['total_elevation_change_m'] as num).toDouble(),
      maxHikingCategory: (json['max_hiking_category'] as String?) ?? 'unknown',
      difficultyStatus: (json['difficulty_status'] as String?) ?? 'unknown',
      legs: (json['legs'] as List<dynamic>)
          .map(
            (item) => RouteLeg.fromJson(
              item as Map<String, dynamic>,
              fitnessLevel: fitnessLevel,
            ),
          )
          .toList(),
    );
  }
}

class SearchResponse {
  const SearchResponse({
    required this.startHut,
    required this.days,
    required this.resultCount,
    required this.itineraries,
  });

  final String startHut;
  final int days;
  final int resultCount;
  final List<Itinerary> itineraries;

  factory SearchResponse.fromJson(
    Map<String, dynamic> json, {
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) {
    return SearchResponse(
      startHut: json['start_hut'] as String,
      days: (json['days'] as num).toInt(),
      resultCount: (json['result_count'] as num).toInt(),
      itineraries: (json['itineraries'] as List<dynamic>)
          .map(
            (item) => Itinerary.fromJson(
              item as Map<String, dynamic>,
              fitnessLevel: fitnessLevel,
            ),
          )
          .toList(),
    );
  }
}

/// Decodes a Google Encoded Polyline string with precision 1e5 (matching geometry_codec.py).
///
/// Uses pure integer arithmetic instead of bitwise `~` so negative deltas decode
/// identically on both Dart VM and Dart2JS (where `~x` produces an unsigned 32-bit int).
List<LatLng> decodePolyline(String encoded, {int precision = 5}) {
  final factor = _pow10(precision);
  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lng = 0;

  while (index < encoded.length) {
    var result = 0;
    var shift = 0;
    int byte;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    final dLat = result.isOdd ? -(result ~/ 2) - 1 : result ~/ 2;
    lat += dLat;

    result = 0;
    shift = 0;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    final dLng = result.isOdd ? -(result ~/ 2) - 1 : result ~/ 2;
    lng += dLng;

    final latVal = lat / factor;
    final lngVal = lng / factor;
    if (latVal >= -90 && latVal <= 90 && lngVal >= -180 && lngVal <= 180) {
      points.add(LatLng(latVal, lngVal));
    }
  }
  return points;
}

double _pow10(int n) {
  var value = 1.0;
  for (var i = 0; i < n; i++) {
    value *= 10.0;
  }
  return value;
}

void _encodeSignedValue(int value, StringBuffer output) {
  // Pure arithmetic avoids bitwise `~` on negative ints (unsigned 32-bit in Dart2JS).
  var encoded = value < 0 ? -(value * 2) - 1 : value * 2;
  while (encoded >= 0x20) {
    output.writeCharCode((0x20 | (encoded & 0x1f)) + 63);
    encoded = encoded ~/ 32;
  }
  output.writeCharCode(encoded + 63);
}

/// Encodes LatLng points using Google Encoded Polyline format (precision 1e5).
///
/// Uses pure integer arithmetic so negative deltas encode identically on both
/// Dart VM and Dart2JS.
String encodePolyline(List<LatLng> points, {int precision = 5}) {
  if (points.length < 2) return '';
  final factor = _pow10(precision);
  final out = StringBuffer();
  var prevLat = 0;
  var prevLng = 0;
  for (final pt in points) {
    final latI = (pt.latitude * factor).round();
    final lngI = (pt.longitude * factor).round();
    _encodeSignedValue(latI - prevLat, out);
    _encodeSignedValue(lngI - prevLng, out);
    prevLat = latI;
    prevLng = lngI;
  }
  return out.toString();
}

/// Reverses a Google Encoded Polyline string.
String reversePolyline(String encoded, {int precision = 5}) {
  final pts = decodePolyline(encoded, precision: precision);
  if (pts.length < 2) return encoded;
  return encodePolyline(pts.reversed.toList(growable: false), precision: precision);
}

/// Scales a base hiking duration by [fitnessLevel], rounded to 3 decimals
/// (matching Python's `planner.scale_duration_h`).
double scaleDurationH(double durationH, FitnessLevel fitnessLevel) {
  return (durationH * fitnessLevel.durationMultiplier * 1000.0).round() / 1000.0;
}

/// Parses a WKT LINESTRING (lon lat, ...) into LatLng points.
List<LatLng> parseLineStringWkt(String wkt) {
  final start = wkt.indexOf('(');
  final end = wkt.lastIndexOf(')');
  if (start == -1 || end == -1 || end <= start) {
    return const [];
  }
  final inner = wkt.substring(start + 1, end);
  final points = <LatLng>[];
  for (final pair in inner.split(',')) {
    final parts = pair.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      final lon = double.tryParse(parts[0]);
      final lat = double.tryParse(parts[1]);
      if (lon != null && lat != null) {
        points.add(LatLng(lat, lon));
      }
    }
  }
  return points;
}

String formatDuration(double hours) {
  final totalMinutes = (hours * 60).round();
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  if (h == 0) return '${m}m';
  if (m == 0) return '${h}h';
  return '${h}h ${m}m';
}
