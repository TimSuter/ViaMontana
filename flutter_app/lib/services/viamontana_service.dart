import 'dart:typed_data';
import 'dart:ui' show Locale;

import '../models/models.dart';

class ExportedFile {
  const ExportedFile({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String mimeType;
}

abstract class ViaMontanaService {
  Future<List<HutMarker>> fetchHutMarkers();

  Future<Set<String>> fetchAccessHuts();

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
  });

  Future<RouteLeg?> fetchAccessLeg({
    required String hut,
    required String direction,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  });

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
  });

  Future<ExportedFile> exportTripGpx({
    required List<RouteLeg> legs,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
    Locale locale = const Locale('en'),
  });

  Future<ExportedFile> exportTripPdf({
    required List<RouteLeg> legs,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
    String mapSource = 'swisstopo',
    Locale locale = const Locale('en'),
  });

  void dispose();
}
