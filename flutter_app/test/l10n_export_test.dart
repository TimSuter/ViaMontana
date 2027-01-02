import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:viamontana_app/l10n/app_localizations.dart';
import 'package:viamontana_app/l10n/l10n_extensions.dart';
import 'package:viamontana_app/models/models.dart';
import 'package:viamontana_app/services/elevation_profile_service.dart';
import 'package:viamontana_app/services/gpx_export_service.dart';
import 'package:viamontana_app/services/pdf_export_service.dart';
import 'package:viamontana_app/services/pdf_map_basemap_service.dart';
import 'package:viamontana_app/services/trip_export_models.dart';

class _OfflineBasemapService extends PdfMapBasemapService {
  @override
  Future<MapBasemapResult> composeBasemap({
    required List<LatLng> points,
    required String mapSource,
    required int widthPx,
    required int heightPx,
    required int minZoom,
    required int maxZoom,
  }) async {
    return MapBasemapResult(
      jpegBytes: null,
      widthPx: widthPx,
      heightPx: heightPx,
      zoom: 12,
      originX: 0,
      originY: 0,
      metersPerPx: 25,
      attribution: 'offline',
      isOfflineFallback: true,
    );
  }
}

class _OfflineElevationService extends ElevationProfileService {
  @override
  Future<List<ElevationPoint>?> fetchProfile(
    List<LatLng> points, {
    int nbPoints = 100,
  }) async {
    return null;
  }
}

ResolvedTrip _sampleTrip(AppLocalizations l10n) {
  final arrivalLeg = RouteLeg(
    kind: 'arrival',
    accessHut: 'Segneshütte',
    startHut: 'Flims Dorf',
    destinationHut: 'Segneshütte',
    startPoint: const LatLng(46.83, 9.28),
    endPoint: const LatLng(46.8676, 9.2398),
    durationH: 2.0,
    distanceKm: 4.5,
    ascentM: 600,
    descentM: 20,
    elevationChangeM: 620,
    maxHikingCategory: 'Wanderweg',
    difficultyStatus: 'mapped',
  );
  final alpineLeg = RouteLeg(
    kind: 'hut_to_hut',
    startHut: 'Segneshütte',
    destinationHut: 'Martinsloch Biwak',
    startPoint: const LatLng(46.8676, 9.2398),
    endPoint: const LatLng(46.91, 9.21),
    durationH: 4.5,
    distanceKm: 7.2,
    ascentM: 820,
    descentM: 120,
    elevationChangeM: 940,
    maxHikingCategory: 'Alpinwanderweg',
    difficultyStatus: 'partial',
  );
  return ResolvedTrip(
    title: l10n.exportTitleJoin('Flims Dorf', 'Martinsloch Biwak'),
    legs: [
      ResolvedLeg(
        index: 1,
        stageLabel: l10n.stageLabel(dayIndex: 1, kind: 'arrival', hikeIndex: 0),
        filePrefix: '01_arrival',
        kind: 'arrival',
        leg: arrivalLeg,
        standardDurationH: 2.0,
        points: const [LatLng(46.83, 9.28), LatLng(46.8676, 9.2398)],
        startPoint: const LatLng(46.83, 9.28),
        endPoint: const LatLng(46.8676, 9.2398),
        startAltitudeM: null,
        endAltitudeM: 2102,
        startIsPt: true,
        endIsPt: false,
      ),
      ResolvedLeg(
        index: 2,
        stageLabel:
            l10n.stageLabel(dayIndex: 2, kind: 'hut_to_hut', hikeIndex: 1),
        filePrefix: '02_hike_1',
        kind: 'hut_to_hut',
        leg: alpineLeg,
        standardDurationH: 4.5,
        points: const [LatLng(46.8676, 9.2398), LatLng(46.91, 9.21)],
        startPoint: const LatLng(46.8676, 9.2398),
        endPoint: const LatLng(46.91, 9.21),
        startAltitudeM: 2102,
        endAltitudeM: 2800,
        startIsPt: false,
        endIsPt: false,
      ),
    ],
    waypoints: const [
      StopWaypoint(
        name: 'Flims Dorf',
        lat: 46.83,
        lon: 9.28,
        isPtStop: true,
      ),
      StopWaypoint(
        name: 'Segneshütte',
        lat: 46.8676,
        lon: 9.2398,
        altitudeM: 2102,
        isPtStop: false,
      ),
      StopWaypoint(
        name: 'Martinsloch Biwak',
        lat: 46.91,
        lon: 9.21,
        altitudeM: 2800,
        isPtStop: false,
      ),
    ],
    hutNames: const ['Segneshütte', 'Martinsloch Biwak'],
    fitnessLevel: FitnessLevel.standard,
    totalDurationH: 6.5,
    totalStandardDurationH: 6.5,
    totalDistanceKm: 11.7,
    totalAscentM: 1420,
    totalDescentM: 140,
    maxHikingCategory: 'Alpinwanderweg',
    difficultyStatus: 'partial',
  );
}

void main() {
  test('lookupAppLocalizations covers EN/DE/FR/IT with Swiss conventions', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final de = lookupAppLocalizations(const Locale('de'));
    final fr = lookupAppLocalizations(const Locale('fr'));
    final it = lookupAppLocalizations(const Locale('it'));

    expect(en.difficultyLabel('Bergwanderweg'), 'Bergwanderweg');
    expect(de.difficultyLabel('Bergwanderweg'), 'Bergwanderweg');
    expect(
      fr.difficultyLabel('Bergwanderweg'),
      'Chemin de randonnée de montagne',
    );
    expect(
      it.difficultyLabel('Bergwanderweg'),
      'Sentiero escursionistico di montagna',
    );

    // Swiss German uses 'ss' instead of 'ß'
    expect(de.outsideLimits, contains('ss'));
    expect(de.outsideLimits, isNot(contains('ß')));
    expect(de.nextHutHint, isNot(contains('ß')));
  });

  test('GpxExportService localizes metadata while preserving ASCII filenames & sym', () {
    const service = GpxExportService();
    final de = lookupAppLocalizations(const Locale('de'));
    final fr = lookupAppLocalizations(const Locale('fr'));
    final it = lookupAppLocalizations(const Locale('it'));

    final deTrip = _sampleTrip(de);
    final deZip = service.buildGpxZip(deTrip, l10n: de);
    expect(deZip.filename, 'viamontana_flims-dorf_to_martinsloch-biwak_gpx.zip');

    final archive = ZipDecoder().decodeBytes(deZip.bytes);
    final overallXml = utf8.decode(
      archive.findFile('00_overall_trip.gpx')!.content as List<int>,
    );
    expect(overallXml, contains('<sym>Transport</sym>'));
    expect(overallXml, contains('<sym>Lodging</sym>'));
    expect(overallXml, contains('<type>ÖV-Haltestelle</type>'));
    expect(overallXml, contains('<type>Berghütte</type>'));
    expect(overallXml, contains('Tag 1 · Anreise'));
    expect(overallXml, contains('Gesamt'));

    final frXml = utf8.decode(
      service.buildOverallGpx(_sampleTrip(fr), l10n: fr),
    );
    expect(frXml, contains('Arrêt de transports publics'));
    expect(frXml, contains('Cabane de montagne'));
    expect(frXml, contains('Jour 1 · Arrivée'));

    final itXml = utf8.decode(
      service.buildOverallGpx(_sampleTrip(it), l10n: it),
    );
    expect(itXml, contains('Fermata dei trasporti pubblici'));
    expect(itXml, contains('Capanna alpina'));
    expect(itXml, contains('Giorno 1 · Arrivo'));
  });

  test('PdfExportService builds valid PDFs in EN, DE, FR, and IT', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final pdfService = PdfExportService(
      elevationService: _OfflineElevationService(),
      basemapService: _OfflineBasemapService(),
    );

    for (final code in ['en', 'de', 'fr', 'it']) {
      final l10n = lookupAppLocalizations(Locale(code));
      final trip = _sampleTrip(l10n);
      final file = await pdfService.buildTripPdf(
        trip,
        mapSource: 'swisstopo',
        generatedAt: DateTime.utc(2027, 1, 2),
        l10n: l10n,
      );
      expect(file.mimeType, 'application/pdf');
      expect(file.filename, 'viamontana_flims-dorf_to_martinsloch-biwak.pdf');
      expect(file.bytes.length, greaterThan(1000));
      expect(utf8.decode(file.bytes.take(5).toList()), '%PDF-');
    }
  });
}
