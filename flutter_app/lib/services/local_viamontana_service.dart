import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:http/http.dart' as http;

import '../l10n/app_localizations.dart';
import '../models/models.dart';
import 'elevation_profile_service.dart';
import 'gpx_export_service.dart';
import 'local_planner.dart';
import 'local_route_repository.dart';
import 'pdf_export_service.dart';
import 'pdf_map_basemap_service.dart';
import 'trip_export_models.dart';
import 'viamontana_service.dart';

/// Pure-Dart implementation of [ViaMontanaService] using bundled static
/// route assets and client-side GPX/PDF generation (no Python backend needed).
class LocalViaMontanaService implements ViaMontanaService {
  LocalViaMontanaService({
    LocalRouteRepository? repository,
    AssetBundle? bundle,
    http.Client? httpClient,
  }) : _ownsHttpClient = httpClient == null {
    final effectiveBundle = bundle ?? rootBundle;
    _httpClient = httpClient ?? http.Client();
    _repository = repository ?? LocalRouteRepository(bundle: effectiveBundle);
    _planner = LocalPlanner(_repository);
    _gpxService = const GpxExportService();
    _elevationService = ElevationProfileService(client: _httpClient);
    _basemapService = PdfMapBasemapService(client: _httpClient);
    _pdfService = PdfExportService(
      elevationService: _elevationService,
      basemapService: _basemapService,
      bundle: effectiveBundle,
    );
  }

  late final http.Client _httpClient;
  final bool _ownsHttpClient;
  late final LocalRouteRepository _repository;
  late final LocalPlanner _planner;
  late final GpxExportService _gpxService;
  late final ElevationProfileService _elevationService;
  late final PdfMapBasemapService _basemapService;
  late final PdfExportService _pdfService;

  LocalRouteRepository get repository => _repository;
  LocalPlanner get planner => _planner;

  @override
  Future<List<HutMarker>> fetchHutMarkers() => _planner.listHutMarkers();

  @override
  Future<Set<String>> fetchAccessHuts() => _planner.listAccessHuts();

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
  }) {
    return _planner.getNextHuts(
      startHut: startHut,
      minDurationH: minDurationH,
      maxDurationH: maxDurationH,
      minElevationChangeM: minElevationChangeM,
      maxElevationChangeM: maxElevationChangeM,
      maxCategory: maxCategory,
      includeSuggestions: includeSuggestions,
      excludedHuts: excludedHuts,
      fitnessLevel: fitnessLevel,
    );
  }

  @override
  Future<RouteLeg?> fetchAccessLeg({
    required String hut,
    required String direction,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) {
    return _planner.getAccessLeg(
      hut: hut,
      direction: direction,
      fitnessLevel: fitnessLevel,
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
  }) {
    return _planner.searchItineraries(
      startHut: startHut,
      days: days,
      minDurationH: minDurationH,
      maxDurationH: maxDurationH,
      minElevationChangeM: minElevationChangeM,
      maxElevationChangeM: maxElevationChangeM,
      maxCategory: maxCategory,
      limit: limit,
      includeGeometry: includeGeometry,
      fitnessLevel: fitnessLevel,
    );
  }

  @override
  Future<ExportedFile> exportTripGpx({
    required List<RouteLeg> legs,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
    Locale locale = const Locale('en'),
  }) async {
    final l10n = lookupAppLocalizations(locale);
    final trip = await resolveTrip(
      repository: _repository,
      planner: _planner,
      requestedLegs: legs,
      fitnessLevel: fitnessLevel,
      l10n: l10n,
    );
    return _gpxService.buildGpxZip(trip, l10n: l10n);
  }

  @override
  Future<ExportedFile> exportTripPdf({
    required List<RouteLeg> legs,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
    String mapSource = 'swisstopo',
    Locale locale = const Locale('en'),
  }) async {
    final l10n = lookupAppLocalizations(locale);
    final trip = await resolveTrip(
      repository: _repository,
      planner: _planner,
      requestedLegs: legs,
      fitnessLevel: fitnessLevel,
      l10n: l10n,
    );
    return _pdfService.buildTripPdf(trip, mapSource: mapSource, l10n: l10n);
  }

  @override
  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}
