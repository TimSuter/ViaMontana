import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';

const Map<int, String> codeToCategory = {
  0: 'unknown',
  1: 'Wanderweg',
  2: 'Bergwanderweg',
  3: 'Alpinwanderweg',
};

const Map<String, int> categoryToCode = {
  'unknown': 0,
  'Wanderweg': 1,
  'Bergwanderweg': 2,
  'Alpinwanderweg': 3,
};

const Map<int, String> codeToDifficultyStatus = {
  0: 'unknown',
  1: 'partial',
  2: 'mapped',
};

String categoryLabelFromCode(int? code) => codeToCategory[code ?? 0] ?? 'unknown';

int categoryCodeFromLabel(String? label) =>
    categoryToCode[(label ?? 'unknown').trim()] ?? 0;

String difficultyStatusFromCode(int? code) =>
    codeToDifficultyStatus[code ?? 0] ?? 'unknown';

class RawHut {
  const RawHut({
    required this.id,
    required this.name,
    required this.lat,
    required this.lon,
    this.altitudeM,
  });

  final int id;
  final String name;
  final double lat;
  final double lon;
  final double? altitudeM;

  HutMarker toMarker() => HutMarker(
        hut: name,
        latitude: lat,
        longitude: lon,
        altitudeM: altitudeM,
      );
}

class RawPtStop {
  const RawPtStop({
    required this.id,
    required this.name,
    required this.lat,
    required this.lon,
  });

  final int id;
  final String name;
  final double lat;
  final double lon;
}

class RawRouteEdge {
  const RawRouteEdge({
    required this.startHutId,
    required this.endHutId,
    required this.durationH,
    required this.distanceKm,
    required this.ascentM,
    required this.descentM,
    required this.elevationChangeM,
    required this.maxCategory,
    required this.difficultyStatus,
    required this.geometryId,
    required this.isReversed,
  });

  final int startHutId;
  final int endHutId;
  final double durationH;
  final double distanceKm;
  final double ascentM;
  final double descentM;
  final double elevationChangeM;
  final int maxCategory;
  final int difficultyStatus;
  final int geometryId;
  final bool isReversed;
}

class RawAccessRoute {
  const RawAccessRoute({
    required this.hutId,
    this.ptStopId,
    required this.status,
    this.arrivalDurationH,
    this.departureDurationH,
    this.distanceKm,
    this.ascentM,
    this.descentM,
    this.maxCategory,
    this.difficultyStatus,
    this.geometryId,
  });

  final int hutId;
  final int? ptStopId;
  final int status;
  final double? arrivalDurationH;
  final double? departureDurationH;
  final double? distanceKm;
  final double? ascentM;
  final double? descentM;
  final int? maxCategory;
  final int? difficultyStatus;
  final int? geometryId;
}

class RouteGraphData {
  RouteGraphData({
    required this.huts,
    required this.hutsById,
    required this.hutsByName,
    required this.ptStopsById,
    required this.routesByStartHutId,
    required this.routeByPair,
    required this.accessByHutId,
    required this.accessHutNames,
    required this.geomToShard,
  });

  final List<RawHut> huts;
  final Map<int, RawHut> hutsById;
  final Map<String, RawHut> hutsByName;
  final Map<int, RawPtStop> ptStopsById;
  final Map<int, List<RawRouteEdge>> routesByStartHutId;
  final Map<(int, int), RawRouteEdge> routeByPair;
  final Map<int, RawAccessRoute> accessByHutId;
  final Set<String> accessHutNames;
  final Map<int, int> geomToShard;

  factory RouteGraphData.fromJson(Map<String, dynamic> json) {
    final huts = <RawHut>[];
    final hutsById = <int, RawHut>{};
    final hutsByName = <String, RawHut>{};

    for (final raw in (json['huts'] as List<dynamic>)) {
      final row = raw as List<dynamic>;
      final hut = RawHut(
        id: (row[0] as num).toInt(),
        name: row[1] as String,
        lat: (row[2] as num).toDouble(),
        lon: (row[3] as num).toDouble(),
        altitudeM: (row[4] as num?)?.toDouble(),
      );
      huts.add(hut);
      hutsById[hut.id] = hut;
      hutsByName[hut.name] = hut;
    }

    final ptStopsById = <int, RawPtStop>{};
    for (final raw in (json['pt_stops'] as List<dynamic>)) {
      final row = raw as List<dynamic>;
      final stop = RawPtStop(
        id: (row[0] as num).toInt(),
        name: row[1] as String,
        lat: (row[2] as num).toDouble(),
        lon: (row[3] as num).toDouble(),
      );
      ptStopsById[stop.id] = stop;
    }

    final routesByStartHutId = <int, List<RawRouteEdge>>{};
    final routeByPair = <(int, int), RawRouteEdge>{};
    for (final raw in (json['routes'] as List<dynamic>)) {
      final row = raw as List<dynamic>;
      final edge = RawRouteEdge(
        startHutId: (row[0] as num).toInt(),
        endHutId: (row[1] as num).toInt(),
        durationH: (row[2] as num).toDouble(),
        distanceKm: (row[3] as num).toDouble(),
        ascentM: (row[4] as num).toDouble(),
        descentM: (row[5] as num).toDouble(),
        elevationChangeM: (row[6] as num).toDouble(),
        maxCategory: (row[7] as num).toInt(),
        difficultyStatus: (row[8] as num).toInt(),
        geometryId: (row[9] as num).toInt(),
        isReversed: (row[10] as num).toInt() != 0,
      );
      routesByStartHutId.putIfAbsent(edge.startHutId, () => []).add(edge);
      routeByPair[(edge.startHutId, edge.endHutId)] = edge;
    }

    final accessByHutId = <int, RawAccessRoute>{};
    final accessHutNames = <String>{};
    for (final raw in (json['access_routes'] as List<dynamic>)) {
      final row = raw as List<dynamic>;
      final access = RawAccessRoute(
        hutId: (row[0] as num).toInt(),
        ptStopId: (row[1] as num?)?.toInt(),
        status: (row[2] as num).toInt(),
        arrivalDurationH: (row[3] as num?)?.toDouble(),
        departureDurationH: (row[4] as num?)?.toDouble(),
        distanceKm: (row[5] as num?)?.toDouble(),
        ascentM: (row[6] as num?)?.toDouble(),
        descentM: (row[7] as num?)?.toDouble(),
        maxCategory: (row[8] as num?)?.toInt(),
        difficultyStatus: (row[9] as num?)?.toInt(),
        geometryId: (row[10] as num?)?.toInt(),
      );
      accessByHutId[access.hutId] = access;
      final hut = hutsById[access.hutId];
      if (hut != null) {
        accessHutNames.add(hut.name);
      }
    }

    final geomToShard = <int, int>{};
    final rawShards = json['geom_shards'] as Map<String, dynamic>;
    for (final entry in rawShards.entries) {
      geomToShard[int.parse(entry.key)] = (entry.value as num).toInt();
    }

    return RouteGraphData(
      huts: huts,
      hutsById: hutsById,
      hutsByName: hutsByName,
      ptStopsById: ptStopsById,
      routesByStartHutId: routesByStartHutId,
      routeByPair: routeByPair,
      accessByHutId: accessByHutId,
      accessHutNames: accessHutNames,
      geomToShard: geomToShard,
    );
  }
}

/// Loads the bundled ViaMontana graph and lazily fetches/caches spatial
/// geometry shards via Flutter's [AssetBundle].
class LocalRouteRepository {
  LocalRouteRepository({
    AssetBundle? bundle,
    this.assetPrefix = 'assets/data',
  }) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  final String assetPrefix;

  Future<RouteGraphData>? _graphFuture;
  final Map<int, String> _geometryCache = {};
  final Set<int> _loadedShards = {};
  final Map<int, Future<void>> _inFlightShards = {};

  Future<RouteGraphData> loadGraph() {
    return _graphFuture ??= _loadGraphInternal();
  }

  Future<RouteGraphData> _loadGraphInternal() async {
    final byteData = await _bundle.load('$assetPrefix/graph.json.gz');
    final gzBytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    final decoded = const GZipDecoder().decodeBytes(gzBytes);
    final jsonMap = jsonDecode(utf8.decode(decoded)) as Map<String, dynamic>;
    return RouteGraphData.fromJson(jsonMap);
  }

  /// Ensures all requested [geometryIds] are loaded from their spatial shards
  /// and returns a map of available geometryId -> ASCII encoded polyline.
  Future<Map<int, String>> loadGeometries(Iterable<int> geometryIds) async {
    final graph = await loadGraph();
    final neededShards = <int>{};
    for (final gid in geometryIds) {
      if (_geometryCache.containsKey(gid)) continue;
      final shardId = graph.geomToShard[gid];
      if (shardId != null && !_loadedShards.contains(shardId)) {
        neededShards.add(shardId);
      }
    }

    if (neededShards.isNotEmpty) {
      await Future.wait(neededShards.map(_loadShard));
    }

    final result = <int, String>{};
    for (final gid in geometryIds) {
      final poly = _geometryCache[gid];
      if (poly != null) {
        result[gid] = poly;
      }
    }
    return result;
  }

  Future<void> _loadShard(int shardId) {
    if (_loadedShards.contains(shardId)) return Future.value();
    return _inFlightShards.putIfAbsent(shardId, () async {
      try {
        final padded = shardId.toString().padLeft(2, '0');
        final byteData =
            await _bundle.load('$assetPrefix/geom_$padded.json.gz');
        final gzBytes = byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        );
        final decoded = const GZipDecoder().decodeBytes(gzBytes);
        final map = jsonDecode(utf8.decode(decoded)) as Map<String, dynamic>;
        for (final entry in map.entries) {
          _geometryCache[int.parse(entry.key)] = entry.value as String;
        }
        _loadedShards.add(shardId);
      } finally {
        _inFlightShards.remove(shardId);
      }
    });
  }

  /// Exposed for diagnostics/tests.
  int get loadedShardCount => _loadedShards.length;
}
