import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:viamontana_app/models/models.dart';
import 'package:viamontana_app/services/local_viamontana_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('LocalViaMontanaService matches Python planner.py golden outputs on real assets', () async {
    final offlineHttp = MockClient((_) async => http.Response('offline', 503));
    final service = LocalViaMontanaService(httpClient: offlineHttp);
    addTearDown(service.dispose);

    // 1. Hut markers & access huts
    final markers = await service.fetchHutMarkers();
    final accessHuts = await service.fetchAccessHuts();
    expect(markers.length, 526);
    expect(markers.first.hut, 'Aarbiwak');
    expect(markers.last.hut, 'capanna Sementina');
    expect(accessHuts.length, 526);
    // Graph load alone must not load any geometry shards!
    expect(service.repository.loadedShardCount, 0);

    // 2. getNextHuts parity (matches + suggestions + fitness scaling + category filter)
    final nextStd = await service.fetchNextHuts(
      startHut: 'Segneshütte',
      minDurationH: 4,
      maxDurationH: 8,
      minElevationChangeM: 0,
      maxElevationChangeM: 2400,
      maxCategory: 'Bergwanderweg',
      includeSuggestions: true,
      fitnessLevel: FitnessLevel.standard,
    );
    expect(
      nextStd.map((n) => (n.destinationHut, n.durationH, n.isSuggestion, n.maxHikingCategory)).toList(),
      [
        ('Berghaus Bargis', 4.2, false, 'Bergwanderweg'),
        ('Dieli-Hütte', 7.95, true, 'Bergwanderweg'),
        ('Panixerpasshütte', 8.51, true, 'Bergwanderweg'),
        ('Segnespass Mountain Lodge', 2.34, true, 'Bergwanderweg'),
      ],
    );
    // Every returned next hut must have a decodable polyline
    for (final n in nextStd) {
      expect(n.decodePoints().length, greaterThanOrEqualTo(2));
    }
    // Lazy sharding: only a tiny fraction of the 22 shards should be loaded
    expect(service.repository.loadedShardCount, inInclusiveRange(1, 5));

    final nextFast = await service.fetchNextHuts(
      startHut: 'Segneshütte',
      minDurationH: 4,
      maxDurationH: 8,
      minElevationChangeM: 0,
      maxElevationChangeM: 2400,
      maxCategory: 'Alpinwanderweg',
      includeSuggestions: true,
      fitnessLevel: FitnessLevel.fast,
    );
    expect(nextFast.length, 3);

    // 3. getAccessLeg arrival & departure parity (including geometry reversal & ascent/descent swap)
    final arrival = await service.fetchAccessLeg(
      hut: 'Segneshütte',
      direction: 'arrival',
      fitnessLevel: FitnessLevel.standard,
    );
    expect(arrival, isNotNull);
    expect(arrival!.startHut, 'Segnes');
    expect(arrival.destinationHut, 'Segneshütte');
    expect(arrival.durationH, 0.01);
    expect(arrival.ascentM, 1.0);
    expect(arrival.descentM, 3.0);

    final departure = await service.fetchAccessLeg(
      hut: 'Segneshütte',
      direction: 'departure',
      fitnessLevel: FitnessLevel.fit,
    );
    expect(departure, isNotNull);
    expect(departure!.startHut, 'Segneshütte');
    expect(departure.destinationHut, 'Segnes');
    expect(departure.durationH, 0.009);
    expect(departure.ascentM, 3.0);
    expect(departure.descentM, 1.0);
    expect(
      departure.decodePoints().first.latitude,
      closeTo(arrival.decodePoints().last.latitude, 1e-4),
    );

    // 4. searchItineraries parity (multi-day DFS + overlap ranking)
    final search = await service.searchItineraries(
      startHut: 'Segneshütte',
      days: 3,
      minDurationH: 3,
      maxDurationH: 8,
      minElevationChangeM: 0,
      maxElevationChangeM: 2400,
      maxCategory: 'Bergwanderweg',
      limit: 10,
      includeGeometry: true,
      fitnessLevel: FitnessLevel.standard,
    );
    expect(search.resultCount, 1);
    final top = search.itineraries.first;
    expect(top.huts, ['Segneshütte', 'Berghaus Bargis']);
    expect(top.totalDurationH, 4.21);
    expect(top.totalDistanceKm, 11.32);
    expect(top.maxHikingCategory, 'Bergwanderweg');
    for (final leg in top.legs) {
      expect(leg.decodePoints().length, greaterThanOrEqualTo(2));
    }

    // 5. End-to-end local GPX & PDF export on real resolved itinerary
    final gpxFile = await service.exportTripGpx(
      legs: top.legs,
      fitnessLevel: FitnessLevel.standard,
    );
    expect(gpxFile.bytes.sublist(0, 2), [0x50, 0x4B]);

    final pdfFile = await service.exportTripPdf(
      legs: top.legs,
      fitnessLevel: FitnessLevel.standard,
      mapSource: 'swisstopo',
    );
    expect(utf8.decode(pdfFile.bytes.sublist(0, 5)), '%PDF-');
    expect(pdfFile.bytes.length, greaterThan(4000));
  });
}
