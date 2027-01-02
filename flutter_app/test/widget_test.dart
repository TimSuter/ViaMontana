import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viamontana_app/l10n/app_localizations.dart';
import 'package:viamontana_app/main.dart' show resolveAppLocale;
import 'package:viamontana_app/models/models.dart';
import 'package:viamontana_app/screens/home_screen.dart';
import 'package:viamontana_app/services/viamontana_service.dart';
import 'package:viamontana_app/theme/app_theme.dart';
import 'package:viamontana_app/widgets/difficulty_widgets.dart';

class _FakeApiClient implements ViaMontanaService {

  String? lastNextHutsMaxCategory;
  String? lastSearchMaxCategory;
  FitnessLevel? lastNextHutsFitnessLevel;
  FitnessLevel? lastAccessFitnessLevel;
  FitnessLevel? lastSearchFitnessLevel;
  List<String> lastExcludedHuts = const [];
  bool failInitialLoadOnce = false;
  List<RouteLeg>? lastExportedGpxLegs;
  List<RouteLeg>? lastExportedPdfLegs;
  String? lastExportedPdfMapSource;
  Locale? lastExportedGpxLocale;
  Locale? lastExportedPdfLocale;

  @override
  Future<List<HutMarker>> fetchHutMarkers() async {
    if (failInitialLoadOnce) {
      failInitialLoadOnce = false;
      throw TimeoutException('Request timed out');
    }
    return const [
        HutMarker(
          hut: 'Segneshütte',
          latitude: 46.867668,
          longitude: 9.23983,
          altitudeM: 2102,
        ),
        HutMarker(
          hut: 'Segnespass Mountain Lodge',
          latitude: 46.902215,
          longitude: 9.224646,
          altitudeM: 2627,
        ),
        HutMarker(
          hut: 'Martinsloch Biwak',
          latitude: 46.91,
          longitude: 9.21,
          altitudeM: 2800,
        ),
      ];
  }

  @override
  Future<Set<String>> fetchAccessHuts() async =>
      const {'Segneshütte', 'Segnespass Mountain Lodge'};

  @override
  Future<List<NextHut>> fetchNextHuts({
    required String startHut,
    double minDurationH = 0,
    double maxDurationH = 14,
    double minElevationChangeM = 0,
    double maxElevationChangeM = 5000,
    String? maxCategory,
    bool includeSuggestions = true,
    List<String> excludedHuts = const [],
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    lastNextHutsMaxCategory = maxCategory;
    lastNextHutsFitnessLevel = fitnessLevel;
    lastExcludedHuts = excludedHuts;
    final m = fitnessLevel.durationMultiplier;
    if (startHut == 'Segneshütte') {
      return [
        NextHut(
          startHut: 'Segneshütte',
          destinationHut: 'Segnespass Mountain Lodge',
          durationH: 3.5 * m,
          baseDurationH: 3.5,
          distanceKm: 6.2,
          ascentM: 580,
          descentM: 60,
          elevationChangeM: 640,
          maxHikingCategory: 'Bergwanderweg',
          difficultyStatus: 'mapped',
          geometryPolyline:
              r'yz`}G_skw@OwA{DvDeB_AaT`@eFxBoQh@mC~EiGbFeChH{HnKaNrNuLnIKfBwL}@cOwFcGT{@{AsFoAuG`CmL_DmUzFkK~GAjIjChFgAjA',
        ),
        if (maxCategory == 'Alpinwanderweg')
          NextHut(
            startHut: 'Segneshütte',
            destinationHut: 'Martinsloch Biwak',
            durationH: 5.0 * m,
            baseDurationH: 5.0,
            distanceKm: 8.0,
            ascentM: 900,
            descentM: 200,
            elevationChangeM: 1100,
            maxHikingCategory: 'Alpinwanderweg',
            difficultyStatus: 'mapped',
            geometryPolyline:
                r'yz`}G_skw@OwA{DvDeB_AaT`@eFxBoQh@mC~EiGbFeChH{HnKaNrNuLnIKfBwL}@cOwFcGT{@{AsFoAuG`CmL_DmUzFkK~GAjIjChFgAjA',
          ),
      ];
    }
    if (startHut == 'Segnespass Mountain Lodge' &&
        !excludedHuts.contains('Segneshütte')) {
      return [
        NextHut(
          startHut: 'Segnespass Mountain Lodge',
          destinationHut: 'Segneshütte',
          durationH: 2.5 * m,
          baseDurationH: 2.5,
          distanceKm: 6.2,
          ascentM: 60,
          descentM: 580,
          elevationChangeM: 640,
          maxHikingCategory: 'Bergwanderweg',
          difficultyStatus: 'mapped',
          geometryPolyline:
              r'yz`}G_skw@OwA{DvDeB_AaT`@eFxBoQh@mC~EiGbFeChH{HnKaNrNuLnIKfBwL}@cOwFcGT{@{AsFoAuG`CmL_DmUzFkK~GAjIjChFgAjA',
        ),
      ];
    }
    return const [];
  }

  @override
  Future<RouteLeg?> fetchAccessLeg({
    required String hut,
    required String direction,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    lastAccessFitnessLevel = fitnessLevel;
    final m = fitnessLevel.durationMultiplier;
    if (direction == 'arrival') {
      return RouteLeg(
        kind: 'arrival',
        accessHut: hut,
        startPoint: const LatLng(46.83, 9.28),
        endPoint: const LatLng(46.867668, 9.23983),
        startHut: 'Flims Dorf',
        destinationHut: hut,
        durationH: 2.0 * m,
        baseDurationH: 2.0,
        distanceKm: 4.5,
        ascentM: 600,
        descentM: 20,
        elevationChangeM: 620,
        maxHikingCategory: 'Wanderweg',
        difficultyStatus: 'known',
        geometryWkt: 'LINESTRING (9.28 46.83, 9.24 46.867)',
      );
    }
    return RouteLeg(
      kind: 'departure',
      accessHut: hut,
      startPoint: const LatLng(46.902215, 9.224646),
      endPoint: const LatLng(46.94, 9.18),
      startHut: hut,
      destinationHut: 'Elm Station',
      durationH: 2.5 * m,
      baseDurationH: 2.5,
      distanceKm: 5.5,
      ascentM: 50,
      descentM: 1100,
      elevationChangeM: 1150,
      maxHikingCategory: 'Bergwanderweg',
      difficultyStatus: 'known',
      geometryWkt: 'LINESTRING (9.224 46.902, 9.18 46.94)',
    );
  }

  @override
  Future<SearchResponse> searchItineraries({
    required String startHut,
    required int days,
    double minDurationH = 2,
    double maxDurationH = 14,
    double minElevationChangeM = 0,
    double maxElevationChangeM = 5000,
    String? maxCategory,
    int limit = 25,
    bool includeGeometry = true,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    lastSearchMaxCategory = maxCategory;
    lastSearchFitnessLevel = fitnessLevel;
    final leg1 = RouteLeg(
      kind: 'arrival',
      accessHut: startHut,
      startHut: 'Flims Dorf',
      destinationHut: startHut,
      durationH: 2.0,
      distanceKm: 4.5,
      ascentM: 600,
      descentM: 20,
      elevationChangeM: 620,
      maxHikingCategory: 'Wanderweg',
      difficultyStatus: 'mapped',
      geometryWkt: 'LINESTRING (9.28 46.83, 9.24 46.867)',
    );
    final leg2 = RouteLeg(
      kind: 'departure',
      accessHut: startHut,
      startHut: startHut,
      destinationHut: 'Flims Dorf',
      durationH: 1.5,
      distanceKm: 4.5,
      ascentM: 20,
      descentM: 600,
      elevationChangeM: 620,
      maxHikingCategory: 'Wanderweg',
      difficultyStatus: 'mapped',
      geometryWkt: 'LINESTRING (9.24 46.867, 9.28 46.83)',
    );
    return SearchResponse(
      startHut: startHut,
      days: 2,
      resultCount: 1,
      itineraries: [
        Itinerary(
          huts: [startHut],
          overnightStays: 1,
          days: 2,
          totalDurationH: 3.5,
          totalDistanceKm: 9.0,
          totalAscentM: 620,
          totalDescentM: 620,
          totalElevationChangeM: 1240,
          maxHikingCategory: 'Wanderweg',
          difficultyStatus: 'mapped',
          legs: [leg1, leg2],
        ),
      ],
    );
  }

  @override
  Future<ExportedFile> exportTripGpx({
    required List<RouteLeg> legs,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
    Locale locale = const Locale('en'),
  }) async {
    lastExportedGpxLegs = legs;
    lastExportedGpxLocale = locale;
    return ExportedFile(
      bytes: Uint8List.fromList([80, 75, 3, 4]),
      filename: 'viamontana_test_gpx.zip',
      mimeType: 'application/zip',
    );
  }

  @override
  Future<ExportedFile> exportTripPdf({
    required List<RouteLeg> legs,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
    String mapSource = 'swisstopo',
    Locale locale = const Locale('en'),
  }) async {
    lastExportedPdfLegs = legs;
    lastExportedPdfMapSource = mapSource;
    lastExportedPdfLocale = locale;
    return ExportedFile(
      bytes: Uint8List.fromList([37, 80, 68, 70, 45]),
      filename: 'viamontana_test.pdf',
      mimeType: 'application/pdf',
    );
  }

  @override
  void dispose() {}
}

Widget _buildTestApp({
  required ViaMontanaService apiClient,
  Locale locale = const Locale('en'),
  ValueChanged<Locale>? onLocaleChanged,
  FileDownloadCallback? fileDownloader,
}) {
  return MaterialApp(
    theme: AppTheme.light(),
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: HomeScreen(
      isDarkMode: false,
      onToggleTheme: () {},
      onLocaleChanged: onLocaleChanged,
      apiClient: apiClient,
      fileDownloader: fileDownloader,
    ),
  );
}

void main() {
  test('decodePolyline decodes precision-5 coordinates', () {
    final points = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(points.length, 3);
    expect(points[0].latitude, closeTo(38.5, 1e-4));
    expect(points[0].longitude, closeTo(-120.2, 1e-4));
    expect(points[2].latitude, closeTo(43.252, 1e-4));
    expect(points[2].longitude, closeTo(-126.453, 1e-4));
  });

  test('decodePolyline decodes real Swiss route polyline', () {
    final points = decodePolyline(
      r'yz`}G_skw@OwA{DvDeB_AaT`@eFxBoQh@mC~EiGbFeChH{HnKaNrNuLnIKfBwL}@cOwFcGT{@{AsFoAuG`CmL_DmUzFkK~GAjIjChFgAjA',
    );
    expect(points.length, 26);
    expect(points.first.latitude, closeTo(46.86781, 1e-4));
    expect(points.first.longitude, closeTo(9.23968, 1e-4));
    expect(points.last.latitude, closeTo(46.90215, 1e-4));
    expect(points.last.longitude, closeTo(9.22462, 1e-4));
  });

  test('formatDuration formats hours and minutes cleanly', () {
    expect(formatDuration(2.5), '2h 30m');
    expect(formatDuration(4.0), '4h');
    expect(formatDuration(0.75), '45m');
  });

  testWidgets('HomeScreen auto-loads PT arrival and supports finish + undo', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _buildTestApp(apiClient: _FakeApiClient()),
    );
    await tester.pumpAndSettle();

    expect(find.text('ViaMontana'), findsOneWidget);
    expect(find.text('Build a trip'), findsOneWidget);

    // Select starting hut via autocomplete
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Arrival PT stop is automatically added to the trip chain
    expect(find.textContaining('Flims Dorf → Segneshütte'), findsOneWidget);
    // Scroll down to reveal candidate next hut card
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.text('Segnespass Mountain Lodge'), findsOneWidget);

    // Add the leg
    await tester.ensureVisible(find.text('Add hike'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add hike'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Flims Dorf → Segneshütte → Segnespass Mountain Lodge'),
      findsOneWidget,
    );

    // Finish via public transport
    await tester.tap(find.text('Finish via public transport'));
    await tester.pumpAndSettle();
    expect(find.text('Your completed trip'), findsOneWidget);
    expect(find.textContaining('Elm Station'), findsOneWidget);

    // Undo resumes planning
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Your trip'), findsOneWidget);
  });

  testWidgets('Trip builder allows revisiting previously visited huts', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient();
    await tester.pumpWidget(_buildTestApp(apiClient: fakeApi));
    await tester.pumpAndSettle();

    // Start at Segneshütte
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Hike to Segnespass Mountain Lodge
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add hike'));
    await tester.pumpAndSettle();

    // Segneshütte is not excluded and is suggested again for revisiting
    expect(fakeApi.lastExcludedHuts, isEmpty);
    expect(find.text('Add hike'), findsOneWidget);

    await tester.tap(find.text('Add hike'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Flims Dorf → Segneshütte → Segnespass Mountain Lodge → Segneshütte',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'Alpinwanderweg defaults hidden, requires one-time disclaimer, and shows inline warning',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient();
    await tester.pumpWidget(_buildTestApp(apiClient: fakeApi));
    await tester.pumpAndSettle();

    // Select starting hut
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Defaults to Bergwanderweg; Alpinwanderweg candidate is hidden
    expect(fakeApi.lastNextHutsMaxCategory, 'Bergwanderweg');
    expect(find.text('Martinsloch Biwak'), findsNothing);

    // Tapping T4–T6 opens the safety disclaimer dialog
    await tester.tap(find.text('T4–T6'));
    await tester.pumpAndSettle();
    expect(find.text('Enable Alpinwanderweg (T4–T6)?'), findsOneWidget);
    expect(find.textContaining('official route descriptions'), findsOneWidget);

    // Cancelling keeps Bergwanderweg
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(fakeApi.lastNextHutsMaxCategory, 'Bergwanderweg');
    expect(find.text('Martinsloch Biwak'), findsNothing);

    // Confirming enables Alpinwanderweg, persists preference, and loads alpine candidate
    await tester.tap(find.text('T4–T6'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand, enable'));
    await tester.pumpAndSettle();
    expect(fakeApi.lastNextHutsMaxCategory, 'Alpinwanderweg');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('viamontana_alpine_disclaimer_accepted'), isTrue);

    // Scroll down to reveal the Alpinwanderweg candidate card and add it
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Martinsloch Biwak'), findsOneWidget);

    final addButtons = find.text('Add hike');
    await tester.ensureVisible(addButtons.last);
    await tester.pumpAndSettle();
    await tester.tap(addButtons.last);
    await tester.pumpAndSettle();

    // Scroll back up to inspect the trip summary card and its inline warning banner
    await tester.drag(find.byType(ListView).first, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byType(AlpineWarningBanner), findsOneWidget);
    expect(
      find.textContaining('Check the official hut route descriptions'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Persisted disclaimer skips popup on fresh launch while defaulting to Bergwanderweg',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'viamontana_alpine_disclaimer_accepted': true,
    });
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient();
    await tester.pumpWidget(_buildTestApp(apiClient: fakeApi));
    await tester.pumpAndSettle();

    // Still defaults to Bergwanderweg on fresh launch
    expect(find.text('Bergwanderweg (T2–T3)'), findsOneWidget);

    // Switching to T4–T6 does not show the disclaimer dialog again
    await tester.tap(find.text('T4–T6'));
    await tester.pumpAndSettle();
    expect(find.text('Enable Alpinwanderweg (T4–T6)?'), findsNothing);
    expect(find.text('Alpinwanderweg (T4–T6)'), findsOneWidget);
  });

  testWidgets('HomeScreen shows Retry on initial load timeout and recovers', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient()..failInitialLoadOnce = true;
    await tester.pumpWidget(_buildTestApp(apiClient: fakeApi));
    await tester.pumpAndSettle();

    expect(find.text('Loading alpine huts…'), findsNothing);
    expect(find.text('Failed to load huts'), findsOneWidget);
    expect(find.text('Retry'), findsWidgets);

    await tester.tap(find.text('Retry').first);
    await tester.pumpAndSettle();

    expect(find.text('Failed to load huts'), findsNothing);
    expect(find.textContaining('Could not connect to API'), findsNothing);
  });

  test('FitnessLevel.fromLevel and RouteLeg.rescaledFor are drift-free', () {
    expect(FitnessLevel.fromLevel(null), FitnessLevel.standard);
    expect(FitnessLevel.fromLevel(99), FitnessLevel.standard);
    expect(FitnessLevel.fromLevel(1), FitnessLevel.leisurely);
    expect(FitnessLevel.fromLevel(5), FitnessLevel.fast);

    final leg = RouteLeg(
      startHut: 'A',
      destinationHut: 'B',
      durationH: 4.0,
      distanceKm: 10.0,
      ascentM: 500,
      descentM: 200,
      elevationChangeM: 700,
      maxHikingCategory: 'Bergwanderweg',
      difficultyStatus: 'mapped',
    );
    final fast = leg.rescaledFor(FitnessLevel.fast);
    expect(fast.durationH, closeTo(3.0, 1e-9));
    final leisurely = fast.rescaledFor(FitnessLevel.leisurely);
    expect(leisurely.durationH, closeTo(5.2, 1e-9));
    final backToStandard = leisurely.rescaledFor(FitnessLevel.standard);
    expect(backToStandard.durationH, closeTo(4.0, 1e-9));
  });

  testWidgets(
      'Fitness slider rescales active trip, reloads next huts, persists, and survives Reset',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient();
    await tester.pumpWidget(_buildTestApp(apiClient: fakeApi));
    await tester.pumpAndSettle();

    expect(find.text('Standard · Swiss signpost pace'), findsOneWidget);

    // Select starting hut (arrival = 2.0h at Standard)
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(fakeApi.lastNextHutsFitnessLevel, FitnessLevel.standard);
    expect(find.textContaining('Total: 2h ·'), findsOneWidget);

    // Move slider all the way right to Fast (5, 0.75x -> arrival becomes 1h 30m)
    final slider = find.byType(Slider);
    final sliderRect = tester.getRect(slider);
    await tester.tapAt(Offset(sliderRect.right - 8, sliderRect.center.dy));
    await tester.pumpAndSettle();

    expect(find.text('Fast · −25% time'), findsOneWidget);
    expect(fakeApi.lastNextHutsFitnessLevel, FitnessLevel.fast);
    expect(find.textContaining('Total: 1h 30m ·'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('viamontana_fitness_level'), 5);

    // Reset keeps the chosen fitness level
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Fast · −25% time'), findsOneWidget);
  });

  testWidgets('Persisted fitness level restores on fresh launch', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'viamontana_fitness_level': 1,
    });
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildTestApp(apiClient: _FakeApiClient()));
    await tester.pumpAndSettle();

    expect(find.text('Leisurely · +30% time'), findsOneWidget);
  });

  testWidgets('GPX and PDF download buttons work in Build a trip and Find itineraries', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient();
    final downloadedFiles = <String>[];

    await tester.pumpWidget(
      _buildTestApp(
        apiClient: fakeApi,
        fileDownloader: ({
          required Uint8List bytes,
          required String filename,
          required String mimeType,
        }) async {
          downloadedFiles.add('$filename|$mimeType|${bytes.length}');
        },
      ),
    );
    await tester.pumpAndSettle();

    // Select starting hut in Build a trip (gives 1 arrival leg)
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Download GPX'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);

    await tester.tap(find.text('Download GPX'));
    await tester.pumpAndSettle();
    expect(fakeApi.lastExportedGpxLegs?.length, 1);
    expect(fakeApi.lastExportedGpxLocale, const Locale('en'));
    expect(downloadedFiles, contains('viamontana_test_gpx.zip|application/zip|4'));

    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    expect(fakeApi.lastExportedPdfLegs?.length, 1);
    expect(fakeApi.lastExportedPdfMapSource, 'osm');
    expect(fakeApi.lastExportedPdfLocale, const Locale('en'));
    expect(downloadedFiles, contains('viamontana_test.pdf|application/pdf|5'));

    // Switch to Find itineraries and run a search
    await tester.tap(find.text('Find itineraries'));
    await tester.pumpAndSettle();

    final searchInput = find.byType(TextField).first;
    await tester.tap(searchInput);
    await tester.pumpAndSettle();
    await tester.enterText(searchInput, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search routes'));
    await tester.pumpAndSettle();

    expect(find.text('Option 1'), findsOneWidget);
    expect(find.text('Download GPX'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);

    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    expect(fakeApi.lastExportedPdfLegs?.length, 2);
  });

  test('resolveAppLocale maps Swiss/regional locales and falls back to en', () {
    const supported = AppLocalizations.supportedLocales;
    expect(resolveAppLocale(const Locale('de', 'CH'), supported), const Locale('de'));
    expect(resolveAppLocale(const Locale('fr', 'CH'), supported), const Locale('fr'));
    expect(resolveAppLocale(const Locale('it', 'CH'), supported), const Locale('it'));
    expect(resolveAppLocale(const Locale('en', 'US'), supported), const Locale('en'));
    expect(resolveAppLocale(const Locale('ja', 'JP'), supported), const Locale('en'));
    expect(resolveAppLocale(null, supported), const Locale('en'));
  });

  testWidgets(
      'Language switcher translates UI without placeholder banner and passes locale to exports',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeApi = _FakeApiClient();
    Locale activeLocale = const Locale('en');

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return _buildTestApp(
            apiClient: fakeApi,
            locale: activeLocale,
            onLocaleChanged: (next) => setState(() => activeLocale = next),
            fileDownloader: ({
              required Uint8List bytes,
              required String filename,
              required String mimeType,
            }) async {},
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    // Open dropdown and select DE
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    expect(find.text('DE · Deutsch'), findsOneWidget);
    expect(find.text('FR · Français'), findsOneWidget);
    expect(find.text('IT · Italiano'), findsOneWidget);
    await tester.tap(find.text('DE · Deutsch'));
    await tester.pumpAndSettle();

    expect(find.text('Translations are coming soon'), findsNothing);
    expect(find.text('Tour planen'), findsOneWidget);
    expect(find.text('Routen finden'), findsOneWidget);
    expect(find.text('Starthütte'), findsOneWidget);

    // Select starting hut and verify export receives DE locale
    final input = find.byType(TextField).first;
    await tester.tap(input);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Segneshütte');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('GPX herunterladen'));
    await tester.pumpAndSettle();
    expect(fakeApi.lastExportedGpxLocale, const Locale('de'));

    // Switch to FR and check localized French difficulty name
    await tester.tap(find.text('DE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FR · Français'));
    await tester.pumpAndSettle();
    expect(find.text('Créer un circuit'), findsOneWidget);
    expect(
      find.text('Chemin de randonnée de montagne (T2–T3)'),
      findsOneWidget,
    );

    // Switch to IT and check localized Italian difficulty name
    await tester.tap(find.text('FR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('IT · Italiano'));
    await tester.pumpAndSettle();
    expect(find.text('Crea tour'), findsOneWidget);
    expect(
      find.text('Sentiero escursionistico di montagna (T2–T3)'),
      findsOneWidget,
    );
  });
}
