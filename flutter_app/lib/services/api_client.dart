import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

class ViaMontanaApiClient {
  ViaMontanaApiClient({
    String? baseUrl,
    http.Client? client,
    this.requestTimeout = const Duration(seconds: 15),
  })  : baseUrl = baseUrl ??
            const String.fromEnvironment(
              'API_BASE_URL',
              defaultValue: 'http://127.0.0.1:8000',
            ),
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final Duration requestTimeout;

  Future<http.Response> _get(Uri uri) {
    return _client.get(uri).timeout(
          requestTimeout,
          onTimeout: () => throw TimeoutException(
            'Request to $baseUrl timed out after ${requestTimeout.inSeconds}s. '
            'Make sure the backend server is running and responsive.',
            requestTimeout,
          ),
        );
  }

  Uri _uri(String path, [Map<String, dynamic>? queryParameters]) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final parsed = Uri.parse('$normalizedBase$path');
    if (queryParameters == null || queryParameters.isEmpty) {
      return parsed;
    }
    return parsed.replace(
      queryParameters: queryParameters.map((k, v) => MapEntry(k, v)),
    );
  }

  Future<List<HutMarker>> fetchHutMarkers() async {
    final response = await _get(_uri('/api/hut-markers'));
    _ensureOk(response);
    final data = jsonDecode(response.body) as List<dynamic>;
    return data
        .map((item) => HutMarker.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<Set<String>> fetchAccessHuts() async {
    final response = await _get(_uri('/api/access-huts'));
    _ensureOk(response);
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return (data['huts'] as List<dynamic>).cast<String>().toSet();
  }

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
    final params = <String, dynamic>{
      'start_hut': startHut,
      'min_duration_h': minDurationH.toString(),
      'max_duration_h': maxDurationH.toString(),
      'min_elevation_change_m': minElevationChangeM.toString(),
      'max_elevation_change_m': maxElevationChangeM.toString(),
      'max_category': ?maxCategory,
      'include_suggestions': includeSuggestions.toString(),
      if (excludedHuts.isNotEmpty) 'excluded_huts': excludedHuts,
      'fitness_level': fitnessLevel.level.toString(),
    };
    final response = await _get(_uri('/api/next-huts', params));
    _ensureOk(response);
    final data = jsonDecode(response.body) as List<dynamic>;
    return data
        .map(
          (item) => NextHut.fromJson(
            item as Map<String, dynamic>,
            fitnessLevel: fitnessLevel,
          ),
        )
        .toList();
  }

  Future<RouteLeg?> fetchAccessLeg({
    required String hut,
    required String direction,
    FitnessLevel fitnessLevel = FitnessLevel.standard,
  }) async {
    final response = await _get(
      _uri('/api/access-leg', {
        'hut': hut,
        'direction': direction,
        'fitness_level': fitnessLevel.level.toString(),
      }),
    );
    if (response.statusCode == 404) return null;
    _ensureOk(response);
    return RouteLeg.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
      fitnessLevel: fitnessLevel,
    );
  }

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
    final response = await _get(
      _uri('/api/search', {
        'start_hut': startHut,
        'days': days.toString(),
        'min_duration_h': minDurationH.toString(),
        'max_duration_h': maxDurationH.toString(),
        'min_elevation_change_m': minElevationChangeM.toString(),
        'max_elevation_change_m': maxElevationChangeM.toString(),
        'max_category': ?maxCategory,
        'limit': limit.toString(),
        'include_geometry': includeGeometry.toString(),
        'fitness_level': fitnessLevel.level.toString(),
      }),
    );
    _ensureOk(response);
    return SearchResponse.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
      fitnessLevel: fitnessLevel,
    );
  }

  void _ensureOk(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    var message = 'Request failed (${response.statusCode})';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        message = decoded['detail'].toString();
      }
    } catch (_) {
      // Fall back to HTTP status message.
    }
    throw Exception(message);
  }

  void dispose() {
    _client.close();
  }
}
