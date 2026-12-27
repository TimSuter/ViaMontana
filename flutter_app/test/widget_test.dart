import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:viamontana_app/models/models.dart';
import 'package:viamontana_app/screens/home_screen.dart';
import 'package:viamontana_app/services/api_client.dart';
import 'package:viamontana_app/theme/app_theme.dart';

class _FakeApiClient extends ViaMontanaApiClient {
  _FakeApiClient() : super(baseUrl: 'http://127.0.0.1:8000');

  @override
  Future<List<HutMarker>> fetchHutMarkers() async => const [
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
      ];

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
    bool includeSuggestions = true,
    List<String> excludedHuts = const [],
  }) async {
    if (startHut == 'Segneshütte') {
      return [
        NextHut(
          startHut: 'Segneshütte',
          destinationHut: 'Segnespass Mountain Lodge',
          durationH: 3.5,
          distanceKm: 6.2,
          ascentM: 580,
          descentM: 60,
          elevationChangeM: 640,
          maxHikingCategory: 'Bergwanderweg',
          difficultyStatus: 'known',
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
  }) async {
    if (direction == 'arrival') {
      return RouteLeg(
        kind: 'arrival',
        accessHut: hut,
        startPoint: const LatLng(46.83, 9.28),
        endPoint: const LatLng(46.867668, 9.23983),
        startHut: 'Flims Dorf',
        destinationHut: hut,
        durationH: 2.0,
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
      durationH: 2.5,
      distanceKm: 5.5,
      ascentM: 50,
      descentM: 1100,
      elevationChangeM: 1150,
      maxHikingCategory: 'Bergwanderweg',
      difficultyStatus: 'known',
      geometryWkt: 'LINESTRING (9.224 46.902, 9.18 46.94)',
    );
  }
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
      MaterialApp(
        theme: AppTheme.light(),
        home: HomeScreen(
          isDarkMode: false,
          onToggleTheme: () {},
          apiClient: _FakeApiClient(),
        ),
      ),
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
    // Candidate next hut is shown
    expect(find.text('Segnespass Mountain Lodge'), findsOneWidget);

    // Add the leg
    await tester.ensureVisible(find.text('Add hike'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add hike'));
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
}
