import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../models/models.dart';
import 'local_route_repository.dart';

const int maxPlanDays = 10;
const int defaultSearchResultLimit = 50;
const int maxSearchResultLimit = 200;
const int maxSearchExpansions = 50000;
const double _earthRadiusKm = 6371.0088;

const Map<String, int> _hikingCategoryRank = {
  'unknown': 0,
  'Wanderweg': 1,
  'Bergwanderweg': 2,
  'Alpinwanderweg': 3,
};

String maxHikingCategory(Iterable<String> categories) {
  var best = 'unknown';
  var bestRank = -1;
  for (final cat in categories) {
    final rank = _hikingCategoryRank[cat] ?? 0;
    if (rank > bestRank) {
      bestRank = rank;
      best = cat;
    }
  }
  return best;
}

String combinedDifficultyStatus(Iterable<String> statuses) {
  final unique = statuses.toSet();
  if (unique.length == 1 && unique.contains('mapped')) {
    return 'mapped';
  }
  if (unique.contains('mapped') || unique.contains('partial')) {
    return 'partial';
  }
  return 'unknown';
}

double _haversineKm(LatLng start, LatLng end) {
  final dLat = (end.latitude - start.latitude) * math.pi / 180.0;
  final dLon = (end.longitude - start.longitude) * math.pi / 180.0;
  final lat1 = start.latitude * math.pi / 180.0;
  final lat2 = end.latitude * math.pi / 180.0;
  final sinHalfLat = math.sin(dLat / 2.0);
  final sinHalfLon = math.sin(dLon / 2.0);
  final a = sinHalfLat * sinHalfLat +
      math.cos(lat1) * math.cos(lat2) * sinHalfLon * sinHalfLon;
  return 2.0 * _earthRadiusKm * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
}

class _SegmentEntry {
  const _SegmentEntry(this.key, this.lengthKm);

  final String key;
  final double lengthKm;
}

class _PendingNextHut {
  const _PendingNextHut({
    required this.edge,
    required this.destHut,
    required this.scaledDurationH,
    required this.score,
    required this.isSuggestion,
  });

  final RawRouteEdge edge;
  final RawHut destHut;
  final double scaledDurationH;
  final double score;
  final bool isSuggestion;
}

class _SearchCandidate {
  const _SearchCandidate({
    required this.itinerary,
    required this.durationMatchScore,
    required this.averageDailyDurationH,
    required this.geomRefs,
  });

  final Itinerary itinerary;
  final double durationMatchScore;
  final double averageDailyDurationH;
  final List<(int?, bool)> geomRefs;
}

class _ScoredCandidate {
  const _ScoredCandidate({
    required this.overlap,
    required this.candidate,
  });

  final double overlap;
  final _SearchCandidate candidate;
}

/// Pure-Dart implementation of ViaMontana's query and itinerary search engine,
/// mirroring `planner.py` over [LocalRouteRepository].
class LocalPlanner {
  LocalPlanner(this.repository);

  final LocalRouteRepository repository;
  final Map<String, List<_SegmentEntry>> _segmentCache = {};
  static const int _maxSegmentCacheEntries = 4096;

  Future<List<HutMarker>> listHutMarkers() async {
    final graph = await repository.loadGraph();
    return graph.huts.map((h) => h.toMarker()).toList(growable: false);
  }

  Future<Set<String>> listAccessHuts() async {
    final graph = await repository.loadGraph();
    return Set<String>.from(graph.accessHutNames);
  }

  Future<RouteLeg?> getRoute({
    required String startHut,
    required String destinationHut,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    final graph = await repository.loadGraph();
    final start = graph.hutsByName[startHut];
    final dest = graph.hutsByName[destinationHut];
    if (start == null || dest == null) return null;
    final edge = graph.routeByPair[(start.id, dest.id)];
    if (edge == null) return null;
    final geoms = await repository.loadGeometries([edge.geometryId]);
    final rawPoly = geoms[edge.geometryId];
    final poly = rawPoly == null
        ? null
        : (edge.isReversed ? reversePolyline(rawPoly) : rawPoly);
    return RouteLeg(
      startHut: start.name,
      destinationHut: dest.name,
      durationH: scaleDurationH(edge.durationH, fitnessLevel),
      baseDurationH: edge.durationH,
      distanceKm: edge.distanceKm,
      ascentM: edge.ascentM,
      descentM: edge.descentM,
      elevationChangeM: edge.elevationChangeM,
      maxHikingCategory: categoryLabelFromCode(edge.maxCategory),
      difficultyStatus: difficultyStatusFromCode(edge.difficultyStatus),
      geometryPolyline: poly,
    );
  }

  Future<RouteLeg?> getAccessLeg({
    required String hut,
    required String direction,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    final graph = await repository.loadGraph();
    final rawHut = graph.hutsByName[hut];
    if (rawHut == null) return null;
    final access = graph.accessByHutId[rawHut.id];
    if (access == null ||
        access.geometryId == null ||
        access.ptStopId == null) {
      return null;
    }
    final ptStop = graph.ptStopsById[access.ptStopId!];
    if (ptStop == null) return null;

    final departing = direction == 'departure';
    final rawDuration =
        departing ? access.departureDurationH : access.arrivalDurationH;
    if (rawDuration == null) return null;

    final geoms = await repository.loadGeometries([access.geometryId!]);
    final rawPoly = geoms[access.geometryId!];
    if (rawPoly == null) return null;

    final poly = departing ? reversePolyline(rawPoly) : rawPoly;
    return _buildAccessLeg(
      rawHut: rawHut,
      ptStop: ptStop,
      access: access,
      direction: direction,
      fitnessLevel: fitnessLevel,
      polyline: poly,
    );
  }

  RouteLeg? _buildAccessLeg({
    required RawHut rawHut,
    required RawPtStop ptStop,
    required RawAccessRoute access,
    required String direction,
    required FitnessLevel fitnessLevel,
    String? polyline,
  }) {
    if (access.geometryId == null) return null;
    final departing = direction == 'departure';
    final rawDuration =
        departing ? access.departureDurationH : access.arrivalDurationH;
    if (rawDuration == null) return null;

    final hutPoint = LatLng(rawHut.lat, rawHut.lon);
    final stopPoint = LatLng(ptStop.lat, ptStop.lon);
    final rawAscent = access.ascentM ?? 0.0;
    final rawDescent = access.descentM ?? 0.0;
    final ascent = departing ? rawDescent : rawAscent;
    final descent = departing ? rawAscent : rawDescent;

    return RouteLeg(
      kind: direction,
      accessHut: rawHut.name,
      startHut: departing ? rawHut.name : ptStop.name,
      destinationHut: departing ? ptStop.name : rawHut.name,
      startPoint: departing ? hutPoint : stopPoint,
      endPoint: departing ? stopPoint : hutPoint,
      durationH: scaleDurationH(rawDuration, fitnessLevel),
      baseDurationH: rawDuration,
      distanceKm: access.distanceKm ?? 0.0,
      ascentM: ascent,
      descentM: descent,
      elevationChangeM: ascent + descent,
      maxHikingCategory: categoryLabelFromCode(access.maxCategory),
      difficultyStatus: difficultyStatusFromCode(access.difficultyStatus),
      geometryPolyline: polyline,
    );
  }

  Future<List<NextHut>> getNextHuts({
    required String startHut,
    double minDurationH = 0,
    double maxDurationH = 14,
    double minElevationChangeM = 0,
    double maxElevationChangeM = 5000,
    String? maxCategory,
    bool includeSuggestions = false,
    List<String> excludedHuts = const [],
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    if (minDurationH > maxDurationH ||
        minElevationChangeM > maxElevationChangeM) {
      throw ArgumentError('Minimum limits must not exceed maximum limits.');
    }

    final graph = await repository.loadGraph();
    final start = graph.hutsByName[startHut];
    if (start == null) return const [];

    final maxCatCode =
        maxCategory != null ? categoryCodeFromLabel(maxCategory) : null;
    final excluded = excludedHuts.toSet();
    final edges = graph.routesByStartHutId[start.id] ?? const <RawRouteEdge>[];

    double deviation(double value, double minVal, double maxVal, double scale) {
      final delta = math.max(math.max(minVal - value, value - maxVal), 0.0);
      return delta / math.max(maxVal - minVal, scale);
    }

    final matches = <_PendingNextHut>[];
    final alternatives = <_PendingNextHut>[];

    for (final edge in edges) {
      if (edge.endHutId == edge.startHutId) continue;
      final dest = graph.hutsById[edge.endHutId];
      if (dest == null || excluded.contains(dest.name)) continue;
      if (maxCatCode != null && edge.maxCategory > maxCatCode) continue;

      final scaledDur = scaleDurationH(edge.durationH, fitnessLevel);
      final score = deviation(scaledDur, minDurationH, maxDurationH, 1.0) +
          deviation(
            edge.elevationChangeM,
            minElevationChangeM,
            maxElevationChangeM,
            100.0,
          );
      if (score == 0.0) {
        matches.add(
          _PendingNextHut(
            edge: edge,
            destHut: dest,
            scaledDurationH: scaledDur,
            score: 0.0,
            isSuggestion: false,
          ),
        );
      } else {
        alternatives.add(
          _PendingNextHut(
            edge: edge,
            destHut: dest,
            scaledDurationH: scaledDur,
            score: score,
            isSuggestion: true,
          ),
        );
      }
    }

    if (includeSuggestions && matches.length < 3) {
      alternatives.sort((a, b) {
        final s = a.score.compareTo(b.score);
        if (s != 0) return s;
        final d = a.scaledDurationH.compareTo(b.scaledDurationH);
        if (d != 0) return d;
        return a.destHut.name.compareTo(b.destHut.name);
      });
      matches.addAll(alternatives.take(3));
    }

    if (matches.isEmpty) return const [];

    final geoms =
        await repository.loadGeometries(matches.map((m) => m.edge.geometryId));
    final results = <NextHut>[];
    for (final m in matches) {
      final rawPoly = geoms[m.edge.geometryId];
      if (rawPoly == null) continue;
      final poly = m.edge.isReversed ? reversePolyline(rawPoly) : rawPoly;
      results.add(
        NextHut(
          startHut: start.name,
          destinationHut: m.destHut.name,
          durationH: m.scaledDurationH,
          baseDurationH: m.edge.durationH,
          distanceKm: m.edge.distanceKm,
          ascentM: m.edge.ascentM,
          descentM: m.edge.descentM,
          elevationChangeM: m.edge.elevationChangeM,
          maxHikingCategory: categoryLabelFromCode(m.edge.maxCategory),
          difficultyStatus: difficultyStatusFromCode(m.edge.difficultyStatus),
          geometryPolyline: poly,
          isSuggestion: m.isSuggestion,
        ),
      );
    }
    return results;
  }

  Future<SearchResponse> searchItineraries({
    required String startHut,
    required int days,
    double minDurationH = 2.0,
    double maxDurationH = 14.0,
    double minElevationChangeM = 0.0,
    double maxElevationChangeM = 5000.0,
    String? maxCategory,
    int limit = defaultSearchResultLimit,
    bool includeGeometry = false,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    if (days < 2 || days > maxPlanDays) {
      throw ArgumentError('days must be between 2 and $maxPlanDays.');
    }
    if (maxDurationH < minDurationH ||
        maxElevationChangeM < minElevationChangeM) {
      throw ArgumentError('Maximum limits must be >= minimum limits.');
    }
    final effectiveLimit = limit.clamp(1, maxSearchResultLimit);

    // Yield once so Web UI spinners paint before synchronous DFS work.
    await Future<void>.delayed(Duration.zero);

    final graph = await repository.loadGraph();
    final start = graph.hutsByName[startHut];
    if (start == null) {
      return SearchResponse(
        startHut: startHut,
        days: days,
        resultCount: 0,
        itineraries: const [],
      );
    }

    final maxCatCode =
        maxCategory != null ? categoryCodeFromLabel(maxCategory) : null;

    final arrivalAccess = graph.accessByHutId[start.id];
    final arrivalPt = arrivalAccess?.ptStopId != null
        ? graph.ptStopsById[arrivalAccess!.ptStopId!]
        : null;
    final arrivalAllowed = arrivalAccess != null &&
        arrivalPt != null &&
        (maxCatCode == null || (arrivalAccess.maxCategory ?? 0) <= maxCatCode);
    final arrivalLeg = arrivalAllowed
        ? _buildAccessLeg(
            rawHut: start,
            ptStop: arrivalPt,
            access: arrivalAccess,
            direction: 'arrival',
            fitnessLevel: fitnessLevel,
          )
        : null;

    if (arrivalLeg == null) {
      return SearchResponse(
        startHut: startHut,
        days: days,
        resultCount: 0,
        itineraries: const [],
      );
    }

    // Build filtered adjacency list matching planner.py SQL + Python filtering.
    final adjacency = <int, List<(RouteLeg, int, int, bool)>>{};
    for (final entry in graph.routesByStartHutId.entries) {
      final fromHut = graph.hutsById[entry.key];
      if (fromHut == null) continue;
      for (final edge in entry.value) {
        if (edge.elevationChangeM < minElevationChangeM ||
            edge.elevationChangeM > maxElevationChangeM) {
          continue;
        }
        if (maxCatCode != null && edge.maxCategory > maxCatCode) continue;
        final scaledDur = scaleDurationH(edge.durationH, fitnessLevel);
        if (scaledDur < minDurationH || scaledDur > maxDurationH) continue;

        final toHut = graph.hutsById[edge.endHutId];
        if (toHut == null) continue;

        final leg = RouteLeg(
          startHut: fromHut.name,
          destinationHut: toHut.name,
          durationH: scaledDur,
          baseDurationH: edge.durationH,
          distanceKm: edge.distanceKm,
          ascentM: edge.ascentM,
          descentM: edge.descentM,
          elevationChangeM: edge.elevationChangeM,
          maxHikingCategory: categoryLabelFromCode(edge.maxCategory),
          difficultyStatus: difficultyStatusFromCode(edge.difficultyStatus),
        );
        adjacency.putIfAbsent(entry.key, () => []).add(
          (leg, toHut.id, edge.geometryId, edge.isReversed),
        );
      }
    }

    final departures = <int, (RouteLeg, int?)?>{};
    final candidates = <_SearchCandidate>[];
    final targetDurationH = (minDurationH + maxDurationH) / 2.0;
    var expansions = 0;

    _SearchCandidate buildCandidate(
      List<RouteLeg> legs,
      List<(int?, bool)> geomRefs,
    ) {
      final huts = <String>[
        for (final leg in legs)
          if (leg.kind != 'departure') leg.destinationHut,
      ];
      if (legs.first.kind != 'arrival') {
        huts.insert(0, legs.first.startHut);
      }
      final totalDuration =
          legs.fold<double>(0.0, (sum, l) => sum + l.durationH);
      final matchScore = legs.fold<double>(
        0.0,
        (sum, l) => sum + (l.durationH - targetDurationH).abs(),
      );
      final avgDaily = totalDuration / legs.length;
      final totalDist = legs.fold<double>(0.0, (sum, l) => sum + l.distanceKm);
      final totalAsc = legs.fold<double>(0.0, (sum, l) => sum + l.ascentM);
      final totalDesc = legs.fold<double>(0.0, (sum, l) => sum + l.descentM);
      final totalElev =
          legs.fold<double>(0.0, (sum, l) => sum + l.elevationChangeM);

      final itinerary = Itinerary(
        huts: huts,
        overnightStays: huts.length,
        days: legs.length,
        totalDurationH: (totalDuration * 1000.0).round() / 1000.0,
        totalDistanceKm: (totalDist * 1000.0).round() / 1000.0,
        totalAscentM: (totalAsc * 10.0).round() / 10.0,
        totalDescentM: (totalDesc * 10.0).round() / 10.0,
        totalElevationChangeM: (totalElev * 10.0).round() / 10.0,
        maxHikingCategory:
            maxHikingCategory(legs.map((l) => l.maxHikingCategory)),
        difficultyStatus:
            combinedDifficultyStatus(legs.map((l) => l.difficultyStatus)),
        legs: legs,
      );
      return _SearchCandidate(
        itinerary: itinerary,
        durationMatchScore: (matchScore * 1000.0).round() / 1000.0,
        averageDailyDurationH: (avgDaily * 1000.0).round() / 1000.0,
        geomRefs: geomRefs,
      );
    }

    void expand(
      int currentHutId,
      Set<int> visited,
      List<RouteLeg> legs,
      List<(int?, bool)> geomRefs,
    ) {
      expansions++;
      if (expansions > maxSearchExpansions) return;

      if (legs.length == days - 1) {
        if (!departures.containsKey(currentHutId)) {
          final depAccess = graph.accessByHutId[currentHutId];
          final depHut = graph.hutsById[currentHutId];
          final depPt = depAccess?.ptStopId != null
              ? graph.ptStopsById[depAccess!.ptStopId!]
              : null;
          final depAllowed = depAccess != null &&
              depHut != null &&
              depPt != null &&
              (maxCatCode == null ||
                  (depAccess.maxCategory ?? 0) <= maxCatCode);
          final depLeg = depAllowed
              ? _buildAccessLeg(
                  rawHut: depHut,
                  ptStop: depPt,
                  access: depAccess,
                  direction: 'departure',
                  fitnessLevel: fitnessLevel,
                )
              : null;
          departures[currentHutId] =
              depLeg != null ? (depLeg, depAccess?.geometryId) : null;
        }
        final dep = departures[currentHutId];
        if (dep != null) {
          candidates.add(
            buildCandidate(
              [...legs, dep.$1],
              [...geomRefs, (dep.$2, true)],
            ),
          );
        }
        return;
      }

      final nextEdges = adjacency[currentHutId];
      if (nextEdges == null) return;
      for (final (leg, destId, geomId, isRev) in nextEdges) {
        if (visited.contains(destId)) continue;
        visited.add(destId);
        legs.add(leg);
        geomRefs.add((geomId, isRev));
        expand(destId, visited, legs, geomRefs);
        geomRefs.removeLast();
        legs.removeLast();
        visited.remove(destId);
        if (expansions > maxSearchExpansions) return;
      }
    }

    expand(
      start.id,
      <int>{start.id},
      <RouteLeg>[arrivalLeg],
      <(int?, bool)>[(arrivalAccess!.geometryId, false)],
    );

    if (candidates.isEmpty) {
      return SearchResponse(
        startHut: startHut,
        days: days,
        resultCount: 0,
        itineraries: const [],
      );
    }

    // Pre-rank without touching geometry shards.
    candidates.sort((a, b) {
      final s = a.durationMatchScore.compareTo(b.durationMatchScore);
      if (s != 0) return s;
      final avgA = (a.averageDailyDurationH - targetDurationH).abs();
      final avgB = (b.averageDailyDurationH - targetDurationH).abs();
      final avg = avgA.compareTo(avgB);
      if (avg != 0) return avg;
      return a.itinerary.totalDistanceKm.compareTo(b.itinerary.totalDistanceKm);
    });

    final poolSize = math.max(effectiveLimit * 4, 200);
    final pool = candidates.length > poolSize
        ? candidates.sublist(0, poolSize)
        : candidates;

    // Lazy-load only geometries referenced by the top candidate pool.
    final neededIds = <int>{};
    for (final c in pool) {
      for (final (gid, _) in c.geomRefs) {
        if (gid != null) neededIds.add(gid);
      }
    }
    final geomById = await repository.loadGeometries(neededIds);

    final scored = <_ScoredCandidate>[];
    for (final c in pool) {
      final polys = <String?>[
        for (final (gid, _) in c.geomRefs) gid != null ? geomById[gid] : null,
      ];
      final overlap = routeOverlapRatio(polys);
      scored.add(_ScoredCandidate(overlap: overlap, candidate: c));
    }

    scored.sort((a, b) {
      final ov = a.overlap.compareTo(b.overlap);
      if (ov != 0) return ov;
      final s = a.candidate.durationMatchScore
          .compareTo(b.candidate.durationMatchScore);
      if (s != 0) return s;
      final avgA = (a.candidate.averageDailyDurationH - targetDurationH).abs();
      final avgB = (b.candidate.averageDailyDurationH - targetDurationH).abs();
      final avg = avgA.compareTo(avgB);
      if (avg != 0) return avg;
      return a.candidate.itinerary.totalDistanceKm
          .compareTo(b.candidate.itinerary.totalDistanceKm);
    });

    final limited = scored.take(effectiveLimit);
    final itineraries = <Itinerary>[];
    for (final item in limited) {
      final base = item.candidate.itinerary;
      if (!includeGeometry) {
        itineraries.add(base);
        continue;
      }
      final enrichedLegs = <RouteLeg>[];
      for (var i = 0; i < base.legs.length; i++) {
        final leg = base.legs[i];
        final (gid, isRev) = item.candidate.geomRefs[i];
        final rawPoly = gid != null ? geomById[gid] : null;
        final poly = rawPoly == null
            ? null
            : (isRev ? reversePolyline(rawPoly) : rawPoly);
        enrichedLegs.add(
          RouteLeg(
            kind: leg.kind,
            accessHut: leg.accessHut,
            startPoint: leg.startPoint,
            endPoint: leg.endPoint,
            startHut: leg.startHut,
            destinationHut: leg.destinationHut,
            durationH: leg.durationH,
            baseDurationH: leg.baseDurationH,
            distanceKm: leg.distanceKm,
            ascentM: leg.ascentM,
            descentM: leg.descentM,
            elevationChangeM: leg.elevationChangeM,
            maxHikingCategory: leg.maxHikingCategory,
            difficultyStatus: leg.difficultyStatus,
            geometryPolyline: poly,
          ),
        );
      }
      itineraries.add(
        Itinerary(
          huts: base.huts,
          overnightStays: base.overnightStays,
          days: base.days,
          totalDurationH: base.totalDurationH,
          totalDistanceKm: base.totalDistanceKm,
          totalAscentM: base.totalAscentM,
          totalDescentM: base.totalDescentM,
          totalElevationChangeM: base.totalElevationChangeM,
          maxHikingCategory: base.maxHikingCategory,
          difficultyStatus: base.difficultyStatus,
          legs: enrichedLegs,
        ),
      );
    }

    return SearchResponse(
      startHut: startHut,
      days: days,
      resultCount: itineraries.length,
      itineraries: itineraries,
    );
  }

  List<_SegmentEntry> _polylineSegments(String polyline) {
    final cached = _segmentCache[polyline];
    if (cached != null) return cached;

    final pts = decodePolyline(polyline);
    final entries = <_SegmentEntry>[];
    for (var i = 0; i + 1 < pts.length; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final aLon = (a.longitude * 100000).round();
      final aLat = (a.latitude * 100000).round();
      final bLon = (b.longitude * 100000).round();
      final bLat = (b.latitude * 100000).round();
      final forward = aLon < bLon || (aLon == bLon && aLat <= bLat);
      final key = forward
          ? '$aLon,$aLat:$bLon,$bLat'
          : '$bLon,$bLat:$aLon,$aLat';
      entries.add(_SegmentEntry(key, _haversineKm(a, b)));
    }
    if (_segmentCache.length >= _maxSegmentCacheEntries) {
      _segmentCache.clear();
    }
    _segmentCache[polyline] = entries;
    return entries;
  }

  double routeOverlapRatio(List<String?> polylines) {
    final segmentLengths = <String, double>{};
    var totalLengthKm = 0.0;
    var duplicateLengthKm = 0.0;

    for (final poly in polylines) {
      if (poly == null || poly.isEmpty) continue;
      for (final seg in _polylineSegments(poly)) {
        final prev = segmentLengths[seg.key];
        if (prev == null) {
          segmentLengths[seg.key] = seg.lengthKm;
        } else {
          duplicateLengthKm += math.min(seg.lengthKm, prev);
        }
        totalLengthKm += seg.lengthKm;
      }
    }
    if (totalLengthKm == 0.0) return 0.0;
    return duplicateLengthKm / totalLengthKm;
  }
}
