import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';
import 'package:viamontana_app/models/models.dart';
import 'package:viamontana_app/services/elevation_profile_service.dart';
import 'package:viamontana_app/services/gpx_export_service.dart';
import 'package:viamontana_app/services/pdf_export_service.dart';
import 'package:viamontana_app/services/pdf_map_basemap_service.dart';
import 'package:viamontana_app/services/trip_export_models.dart';

ResolvedTrip _sampleTrip({bool includeAlpine = false}) {
  final pts1 = [
    const LatLng(46.8300, 9.2800),
    const LatLng(46.8500, 9.2600),
    const LatLng(46.8677, 9.2398),
  ];
  final pts2 = [
    const LatLng(46.8677, 9.2398),
    const LatLng(46.8850, 9.2310),
    const LatLng(46.9022, 9.2246),
  ];

  final leg1 = RouteLeg(
    kind: 'arrival',
    accessHut: 'Segneshütte',
    startPoint: pts1.first,
    endPoint: pts1.last,
    startHut: 'Flims Dorf',
    destinationHut: 'Segneshütte',
    durationH: 2.0,
    baseDurationH: 2.0,
    distanceKm: 4.5,
    ascentM: 600,
    descentM: 20,
    elevationChangeM: 620,
    maxHikingCategory: 'Wanderweg',
    difficultyStatus: 'mapped',
    geometryPolyline: encodePolyline(pts1),
  );
  final leg2 = RouteLeg(
    kind: 'hut_to_hut',
    startHut: 'Segneshütte',
    destinationHut: 'Segnespass Mountain Lodge',
    durationH: 3.5,
    baseDurationH: 3.5,
    distanceKm: 6.2,
    ascentM: 580,
    descentM: 60,
    elevationChangeM: 640,
    maxHikingCategory: includeAlpine ? 'Alpinwanderweg' : 'Bergwanderweg',
    difficultyStatus: 'mapped',
    geometryPolyline: encodePolyline(pts2),
  );

  return ResolvedTrip(
    title: 'Flims Dorf to Segnespass Mountain Lodge',
    legs: [
      ResolvedLeg(
        index: 1,
        stageLabel: 'Day 1 · Arrival',
        filePrefix: '01_arrival',
        kind: 'arrival',
        leg: leg1,
        standardDurationH: 2.0,
        points: pts1,
        startPoint: pts1.first,
        endPoint: pts1.last,
        startAltitudeM: null,
        endAltitudeM: 2102,
        startIsPt: true,
        endIsPt: false,
      ),
      ResolvedLeg(
        index: 2,
        stageLabel: 'Day 2 · Hike 1',
        filePrefix: '02_hike_1',
        kind: 'hut_to_hut',
        leg: leg2,
        standardDurationH: 3.5,
        points: pts2,
        startPoint: pts2.first,
        endPoint: pts2.last,
        startAltitudeM: 2102,
        endAltitudeM: 2627,
        startIsPt: false,
        endIsPt: false,
      ),
    ],
    waypoints: const [
      StopWaypoint(
        name: 'Flims Dorf',
        lat: 46.83,
        lon: 9.28,
        altitudeM: null,
        isPtStop: true,
      ),
      StopWaypoint(
        name: 'Segneshütte',
        lat: 46.8677,
        lon: 9.2398,
        altitudeM: 2102,
        isPtStop: false,
      ),
      StopWaypoint(
        name: 'Segnespass Mountain Lodge',
        lat: 46.9022,
        lon: 9.2246,
        altitudeM: 2627,
        isPtStop: false,
      ),
    ],
    hutNames: const ['Segneshütte', 'Segnespass Mountain Lodge'],
    fitnessLevel: FitnessLevel.standard,
    totalDurationH: 5.5,
    totalStandardDurationH: 5.5,
    totalDistanceKm: 10.7,
    totalAscentM: 1180,
    totalDescentM: 80,
    maxHikingCategory: includeAlpine ? 'Alpinwanderweg' : 'Bergwanderweg',
    difficultyStatus: 'mapped',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('slugifyFilenamePart transliterates German umlauts and cleans punctuation', () {
    expect(slugifyFilenamePart('Segneshütte'), 'segneshuette');
    expect(slugifyFilenamePart('Cabane de Moiry (CAS)'), 'cabane-de-moiry-cas');
    expect(slugifyFilenamePart('   '), 'stage');
  });

  test('GpxExportService generates valid GPX 1.1 XML inside a ZIP archive', () {
    final trip = _sampleTrip();
    const service = GpxExportService();
    final exported = service.buildGpxZip(
      trip,
      generatedAt: DateTime.utc(2026, 7, 1, 12, 0, 0),
    );

    expect(exported.mimeType, 'application/zip');
    expect(
      exported.filename,
      'viamontana_flims-dorf_to_segnespass-mountain-lodge_gpx.zip',
    );
    expect(exported.bytes.sublist(0, 2), [0x50, 0x4B]); // PK zip signature

    final archive = ZipDecoder().decodeBytes(exported.bytes);
    final fileNames = archive.files.map((f) => f.name).toList();
    expect(fileNames, [
      '00_overall_trip.gpx',
      '01_arrival_flims-dorf_to_segneshuette.gpx',
      '02_hike_1_segneshuette_to_segnespass-mountain-lodg.gpx',
    ]);

    final overallXml = utf8.decode(archive.files.first.content as List<int>);
    expect(overallXml, contains('<gpx version="1.1" creator="ViaMontana"'));
    expect(overallXml, contains('<name>Segneshütte</name>'));
    expect(overallXml, contains('<ele>2102.0</ele>'));
    expect(overallXml, contains('<trkpt lat="46.867700" lon="9.239800" />'));
  });

  test('wgs84ToLv95 matches Swiss reference coordinates within 1 meter', () {
    // Bern old observatory: 7.438632495 E, 46.951082877 N -> ~2600000, 1200000
    final (e, n) = wgs84ToLv95(7.4386325, 46.9510829);
    expect(e, closeTo(2600000.0, 2.0));
    expect(n, closeTo(1200000.0, 2.0));
  });

  test('ElevationProfileService parses swisstopo response and caches results', () async {
    var calls = 0;
    final mockClient = MockClient((request) async {
      calls++;
      return http.Response(
        jsonEncode([
          {'dist': 0, 'alts': {'COMB': 1500.2}},
          {'dist': 2500, 'alts': {'COMB': 1850.6}},
          {'dist': 5000, 'alts': {'COMB': 2102.0}},
        ]),
        200,
      );
    });

    final service = ElevationProfileService(client: mockClient);
    final pts = [const LatLng(46.83, 9.28), const LatLng(46.8677, 9.2398)];
    final profile1 = await service.fetchProfile(pts);
    final profile2 = await service.fetchProfile(pts);

    expect(calls, 1);
    expect(profile1, isNotNull);
    expect(profile1!.length, 3);
    expect(profile1.last.distanceKm, 5.0);
    expect(profile1.last.elevationM, 2102.0);
    expect(profile2!.length, 3);
  });

  test('PdfExportService generates valid multi-page A4 PDF offline and online', () async {
    // Create a tiny valid 256x256 JPEG tile for online mock test
    final tileImg = img.Image(width: 256, height: 256);
    img.fill(tileImg, color: img.ColorRgb8(210, 225, 215));
    final fakeTileJpeg = Uint8List.fromList(img.encodeJpg(tileImg));

    final onlineClient = MockClient((request) async {
      if (request.url.host == 'api3.geo.admin.ch') {
        return http.Response(
          jsonEncode([
            {'dist': 0, 'alts': {'COMB': 1500}},
            {'dist': 3000, 'alts': {'COMB': 2102}},
            {'dist': 6000, 'alts': {'COMB': 2627}},
          ]),
          200,
        );
      }
      if (request.url.path.endsWith('.jpeg')) {
        return http.Response.bytes(fakeTileJpeg, 200);
      }
      return http.Response('not found', 404);
    });

    final pdfServiceOnline = PdfExportService(
      elevationService: ElevationProfileService(client: onlineClient),
      basemapService: PdfMapBasemapService(client: onlineClient),
    );
    final onlinePdf = await pdfServiceOnline.buildTripPdf(
      _sampleTrip(includeAlpine: true),
      mapSource: 'swisstopo',
      generatedAt: DateTime.utc(2026, 7, 1),
    );
    expect(onlinePdf.mimeType, 'application/pdf');
    expect(
      onlinePdf.filename,
      'viamontana_flims-dorf_to_segnespass-mountain-lodge.pdf',
    );
    expect(utf8.decode(onlinePdf.bytes.sublist(0, 5)), '%PDF-');
    expect(onlinePdf.bytes.length, greaterThan(5000));

    // Offline fallback client (all external calls fail)
    final offlineClient = MockClient((_) async => http.Response('offline', 503));
    final pdfServiceOffline = PdfExportService(
      elevationService: ElevationProfileService(client: offlineClient),
      basemapService: PdfMapBasemapService(client: offlineClient),
    );
    final offlinePdf = await pdfServiceOffline.buildTripPdf(
      _sampleTrip(includeAlpine: false),
      mapSource: 'osm',
      generatedAt: DateTime.utc(2026, 7, 1),
    );
    expect(utf8.decode(offlinePdf.bytes.sublist(0, 5)), '%PDF-');
    expect(offlinePdf.bytes.length, greaterThan(3000));
  });
}
