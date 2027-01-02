import 'dart:ui' show Locale;

import 'package:latlong2/latlong.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_extensions.dart';
import '../models/models.dart';
import 'local_planner.dart';
import 'local_route_repository.dart';

const int maxExportLegs = 20;

const Map<String, String> _sacScaleLabels = {
  'Wanderweg': 'Wanderweg (T1)',
  'Bergwanderweg': 'Bergwanderweg (T2-T3)',
  'Alpinwanderweg': 'Alpinwanderweg (T4-T6)',
  'unknown': 'Unknown difficulty',
};

const Map<String, String> _diacriticMap = {
  'ä': 'ae',
  'ö': 'oe',
  'ü': 'ue',
  'Ä': 'Ae',
  'Ö': 'Oe',
  'Ü': 'Ue',
  'ß': 'ss',
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'å': 'a',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ç': 'c',
  'ñ': 'n',
  'À': 'A',
  'Á': 'A',
  'Â': 'A',
  'È': 'E',
  'É': 'E',
  'Ê': 'E',
  'Ì': 'I',
  'Í': 'I',
  'Î': 'I',
  'Ò': 'O',
  'Ó': 'O',
  'Ô': 'O',
  'Ù': 'U',
  'Ú': 'U',
  'Û': 'U',
  'Ç': 'C',
  'Ñ': 'N',
};

String sacCategoryLabel(String category) =>
    _sacScaleLabels[category] ?? 'Unknown difficulty';

/// Returns an ASCII-safe, filesystem-friendly slug matching `export_service.py`.
String slugifyFilenamePart(String text, {int maxLen = 36}) {
  final sb = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    sb.write(_diacriticMap[ch] ?? ch);
  }
  final asciiLower = sb
      .toString()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final slug = asciiLower.isEmpty ? 'stage' : asciiLower;
  final trimmed =
      slug.length > maxLen ? slug.substring(0, maxLen).replaceAll(RegExp(r'-+$'), '') : slug;
  return trimmed.isEmpty ? 'stage' : trimmed;
}

class StopWaypoint {
  const StopWaypoint({
    required this.name,
    required this.lat,
    required this.lon,
    this.altitudeM,
    required this.isPtStop,
  });

  final String name;
  final double lat;
  final double lon;
  final double? altitudeM;
  final bool isPtStop;
}

class ResolvedLeg {
  const ResolvedLeg({
    required this.index,
    required this.stageLabel,
    required this.filePrefix,
    required this.kind,
    required this.leg,
    required this.standardDurationH,
    required this.points,
    required this.startPoint,
    required this.endPoint,
    this.startAltitudeM,
    this.endAltitudeM,
    required this.startIsPt,
    required this.endIsPt,
  });

  final int index; // 1-based
  final String stageLabel;
  final String filePrefix;
  final String kind; // 'arrival' | 'hut_to_hut' | 'departure'
  final RouteLeg leg;
  final double standardDurationH;
  final List<LatLng> points;
  final LatLng startPoint;
  final LatLng endPoint;
  final double? startAltitudeM;
  final double? endAltitudeM;
  final bool startIsPt;
  final bool endIsPt;
}

class ResolvedTrip {
  const ResolvedTrip({
    required this.title,
    required this.legs,
    required this.waypoints,
    required this.hutNames,
    required this.fitnessLevel,
    required this.totalDurationH,
    required this.totalStandardDurationH,
    required this.totalDistanceKm,
    required this.totalAscentM,
    required this.totalDescentM,
    required this.maxHikingCategory,
    required this.difficultyStatus,
  });

  final String title;
  final List<ResolvedLeg> legs;
  final List<StopWaypoint> waypoints;
  final List<String> hutNames;
  final FitnessLevel fitnessLevel;
  final double totalDurationH;
  final double totalStandardDurationH;
  final double totalDistanceKm;
  final double totalAscentM;
  final double totalDescentM;
  final String maxHikingCategory;
  final String difficultyStatus;

  bool get hasAlpineLeg =>
      legs.any((rl) => rl.leg.maxHikingCategory == 'Alpinwanderweg');

  bool get hasUnverifiedDifficulty => legs.any(
        (rl) =>
            rl.leg.difficultyStatus == 'unknown' ||
            rl.leg.difficultyStatus == 'partial',
      );
}

String buildExportBasename(ResolvedTrip trip) {
  final startSlug = slugifyFilenamePart(trip.legs.first.leg.startHut, maxLen: 28);
  final endSlug = slugifyFilenamePart(trip.legs.last.leg.destinationHut, maxLen: 28);
  return 'viamontana_${startSlug}_to_$endSlug';
}

/// Resolves requested legs against [LocalRouteRepository] and enriches them
/// with canonical coordinates, hut altitudes, and totals.
Future<ResolvedTrip> resolveTrip({
  required LocalRouteRepository repository,
  required LocalPlanner planner,
  required List<RouteLeg> requestedLegs,
  required FitnessLevel fitnessLevel,
  AppLocalizations? l10n,
}) async {
  final loc = l10n ?? lookupAppLocalizations(const Locale('en'));
  if (requestedLegs.isEmpty || requestedLegs.length > maxExportLegs) {
    throw ArgumentError(
      'Export requires between 1 and $maxExportLegs legs.',
    );
  }

  final graph = await repository.loadGraph();
  final resolvedLegs = <ResolvedLeg>[];
  var hikeCounter = 0;

  for (var i = 0; i < requestedLegs.length; i++) {
    final idx = i + 1;
    final ref = requestedLegs[i];
    RouteLeg? baseLeg;
    late String stageLabel;
    late String filePrefix;
    late bool startIsPt;
    late bool endIsPt;

    if (ref.kind == 'arrival') {
      final targetHut = ref.accessHut ?? ref.destinationHut;
      baseLeg = await planner.getAccessLeg(
        hut: targetHut,
        direction: 'arrival',
        fitnessLevel: FitnessLevel.standard,
      );
      if (baseLeg == null) {
        throw StateError("Arrival access leg for '$targetHut' was not found.");
      }
      stageLabel = loc.stageLabel(dayIndex: idx, kind: 'arrival', hikeIndex: hikeCounter);
      filePrefix = '${idx.toString().padLeft(2, '0')}_arrival';
      startIsPt = true;
      endIsPt = false;
    } else if (ref.kind == 'departure') {
      final targetHut = ref.accessHut ?? ref.startHut;
      baseLeg = await planner.getAccessLeg(
        hut: targetHut,
        direction: 'departure',
        fitnessLevel: FitnessLevel.standard,
      );
      if (baseLeg == null) {
        throw StateError(
          "Departure access leg for '$targetHut' was not found.",
        );
      }
      stageLabel = loc.stageLabel(dayIndex: idx, kind: 'departure', hikeIndex: hikeCounter);
      filePrefix = '${idx.toString().padLeft(2, '0')}_departure';
      startIsPt = false;
      endIsPt = true;
    } else {
      baseLeg = await planner.getRoute(
        startHut: ref.startHut,
        destinationHut: ref.destinationHut,
        fitnessLevel: FitnessLevel.standard,
      );
      if (baseLeg == null) {
        throw StateError(
          "Route from '${ref.startHut}' to '${ref.destinationHut}' was not found.",
        );
      }
      hikeCounter++;
      stageLabel = loc.stageLabel(dayIndex: idx, kind: 'hut_to_hut', hikeIndex: hikeCounter);
      filePrefix = '${idx.toString().padLeft(2, '0')}_hike_$hikeCounter';
      startIsPt = false;
      endIsPt = false;
    }

    final standardDurationH = baseLeg.baseDurationH;
    final scaledLeg = RouteLeg(
      kind: baseLeg.kind,
      accessHut: baseLeg.accessHut,
      startPoint: baseLeg.startPoint,
      endPoint: baseLeg.endPoint,
      startHut: baseLeg.startHut,
      destinationHut: baseLeg.destinationHut,
      durationH: scaleDurationH(standardDurationH, fitnessLevel),
      baseDurationH: standardDurationH,
      distanceKm: baseLeg.distanceKm,
      ascentM: baseLeg.ascentM,
      descentM: baseLeg.descentM,
      elevationChangeM: baseLeg.elevationChangeM,
      maxHikingCategory: baseLeg.maxHikingCategory,
      difficultyStatus: baseLeg.difficultyStatus,
      geometryWkt: baseLeg.geometryWkt,
      geometryPolyline: baseLeg.geometryPolyline,
    );

    final pts = scaledLeg.decodePoints();
    if (pts.length < 2) {
      throw StateError(
        "Leg '${scaledLeg.startHut} -> ${scaledLeg.destinationHut}' has no stored geometry.",
      );
    }

    LatLng startPt;
    double? startAlt;
    if (startIsPt) {
      startPt = scaledLeg.startPoint ?? pts.first;
      startAlt = null;
    } else {
      final meta = graph.hutsByName[scaledLeg.startHut];
      startPt = scaledLeg.startPoint ??
          (meta != null ? LatLng(meta.lat, meta.lon) : pts.first);
      startAlt = meta?.altitudeM;
    }

    LatLng endPt;
    double? endAlt;
    if (endIsPt) {
      endPt = scaledLeg.endPoint ?? pts.last;
      endAlt = null;
    } else {
      final meta = graph.hutsByName[scaledLeg.destinationHut];
      endPt = scaledLeg.endPoint ??
          (meta != null ? LatLng(meta.lat, meta.lon) : pts.last);
      endAlt = meta?.altitudeM;
    }

    resolvedLegs.add(
      ResolvedLeg(
        index: idx,
        stageLabel: stageLabel,
        filePrefix: filePrefix,
        kind: ref.kind,
        leg: scaledLeg,
        standardDurationH: standardDurationH,
        points: pts,
        startPoint: startPt,
        endPoint: endPt,
        startAltitudeM: startAlt,
        endAltitudeM: endAlt,
        startIsPt: startIsPt,
        endIsPt: endIsPt,
      ),
    );
  }

  final waypoints = <StopWaypoint>[];
  final seenWpKeys = <(String, bool)>{};
  final hutNames = <String>[];
  final seenHuts = <String>{};

  void addWp(String name, LatLng pt, double? alt, bool isPt) {
    final key = (name, isPt);
    if (seenWpKeys.add(key)) {
      waypoints.add(
        StopWaypoint(
          name: name,
          lat: pt.latitude,
          lon: pt.longitude,
          altitudeM: alt,
          isPtStop: isPt,
        ),
      );
    }
    if (!isPt && seenHuts.add(name)) {
      hutNames.add(name);
    }
  }

  for (final rl in resolvedLegs) {
    addWp(rl.leg.startHut, rl.startPoint, rl.startAltitudeM, rl.startIsPt);
    addWp(rl.leg.destinationHut, rl.endPoint, rl.endAltitudeM, rl.endIsPt);
  }

  final totalDur =
      resolvedLegs.fold<double>(0.0, (s, rl) => s + rl.leg.durationH);
  final totalStdDur =
      resolvedLegs.fold<double>(0.0, (s, rl) => s + rl.standardDurationH);
  final totalDist =
      resolvedLegs.fold<double>(0.0, (s, rl) => s + rl.leg.distanceKm);
  final totalAsc =
      resolvedLegs.fold<double>(0.0, (s, rl) => s + rl.leg.ascentM);
  final totalDesc =
      resolvedLegs.fold<double>(0.0, (s, rl) => s + rl.leg.descentM);

  return ResolvedTrip(
    title: loc.exportTitleJoin(
      resolvedLegs.first.leg.startHut,
      resolvedLegs.last.leg.destinationHut,
    ),
    legs: resolvedLegs,
    waypoints: waypoints,
    hutNames: hutNames,
    fitnessLevel: fitnessLevel,
    totalDurationH: (totalDur * 1000.0).round() / 1000.0,
    totalStandardDurationH: (totalStdDur * 1000.0).round() / 1000.0,
    totalDistanceKm: (totalDist * 1000.0).round() / 1000.0,
    totalAscentM: (totalAsc * 10.0).round() / 10.0,
    totalDescentM: (totalDesc * 10.0).round() / 10.0,
    maxHikingCategory:
        maxHikingCategory(resolvedLegs.map((rl) => rl.leg.maxHikingCategory)),
    difficultyStatus: combinedDifficultyStatus(
      resolvedLegs.map((rl) => rl.leg.difficultyStatus),
    ),
  );
}
