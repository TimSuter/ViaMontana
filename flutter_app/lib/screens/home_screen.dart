import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_extensions.dart';
import '../models/models.dart';
import '../services/file_downloader.dart';
import '../services/local_viamontana_service.dart';
import '../services/viamontana_service.dart';
import '../widgets/difficulty_widgets.dart';
import '../widgets/fitness_level_selector.dart';
import '../widgets/hut_marker_widget.dart';

typedef FileDownloadCallback = Future<void> Function({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
});

enum PlanningMode { builder, search }

enum MapSource { osm, swisstopo }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
    this.onLocaleChanged,
    this.apiClient,
    this.fileDownloader,
  });

  final bool isDarkMode;
  final VoidCallback onToggleTheme;
  final ValueChanged<Locale>? onLocaleChanged;
  final ViaMontanaService? apiClient;
  final FileDownloadCallback? fileDownloader;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const LatLng _swissCenter = LatLng(46.8182, 8.2275);
  static const Color _tripColor = Color(0xFF174C3A);
  static const Color _alpineCasingColor = Color(0xFF1565C0);
  static const List<Color> _optionPalette = [
    Color(0xFF0072B2),
    Color(0xFFD55E00),
    Color(0xFF8E44AD),
    Color(0xFFCC397B),
    Color(0xFFA07800),
    Color(0xFF009EAA),
    Color(0xFF6554C0),
    Color(0xFF85502B),
  ];
  static const List<Color> _searchRouteColors = [
    Color(0xFF7B2CBF),
    Color(0xFF00876C),
    Color(0xFF3F3F46),
    Color(0xFF8B5CF6),
    Color(0xFF2F6F4E),
  ];
  static const List<String> _languages = ['DE', 'EN', 'FR', 'IT'];
  static const String _alpineWarningDismissedPrefKey =
      'viamontana_alpine_warning_dismissed';
  static const String _fitnessLevelPrefKey = 'viamontana_fitness_level';

  late final ViaMontanaService _api;
  late final bool _ownsApi;
  final MapController _mapController = MapController();
  final LayerHitNotifier<NextHut> _candidateHitNotifier = ValueNotifier(null);

  PlanningMode _mode = PlanningMode.builder;
  MapSource _mapSource = MapSource.osm;

  bool _loadingHuts = true;
  String? _loadError;
  List<HutMarker> _huts = const [];
  List<String> _hutNames = const [];
  Map<String, HutMarker> _hutsByName = const {};
  Set<String> _accessHuts = const {};

  // Shared filter controllers
  final _minHoursCtrl = TextEditingController(text: '4');
  final _maxHoursCtrl = TextEditingController(text: '8');
  final _minElevCtrl = TextEditingController(text: '0');
  final _maxElevCtrl = TextEditingController(text: '2400');
  final _daysCtrl = TextEditingController(text: '3');
  FitnessLevel _fitnessLevel = FitnessLevel.standard;
  HikingDifficulty _maxDifficulty = HikingDifficulty.alpinwanderweg;
  bool _alpineWarningDismissed = false;

  // Trip builder state
  int _builderRevision = 0;
  final List<String> _tripHuts = [];
  final List<RouteLeg> _tripLegs = [];
  final Map<String, Color> _optionColors = {};
  RouteLeg? _arrivalLeg;
  bool _arrivalAttempted = false;
  String? _arrivalError;
  RouteLeg? _departureLeg;
  bool _finishingTrip = false;
  List<NextHut> _nextHuts = const [];
  NextHut? _previewNextHut;
  NextHut? _hoveredNextHut;
  Offset? _hoverPosition;
  bool _loadingNextHuts = false;
  String? _builderError;
  bool _detailsExpanded = false;

  // Itinerary search state
  String? _searchStartHut;
  bool _searching = false;
  String? _searchError;
  List<Itinerary> _itineraries = const [];
  Itinerary? _selectedItinerary;

  // Export state
  bool _exportingGpx = false;
  bool _exportingPdf = false;

  bool get _isTripFinished => _departureLeg != null;

  @override
  void initState() {
    super.initState();
    _ownsApi = widget.apiClient == null;
    _api = widget.apiClient ?? LocalViaMontanaService();
    _candidateHitNotifier.addListener(_onCandidatePolylineHit);
    _loadPreferences();
    _loadInitialData();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dismissed = prefs.getBool(_alpineWarningDismissedPrefKey) ?? false;
      final savedFitness = FitnessLevel.fromLevel(
        prefs.getInt(_fitnessLevelPrefKey),
      );
      if (mounted &&
          (dismissed != _alpineWarningDismissed ||
              savedFitness != _fitnessLevel)) {
        setState(() {
          _alpineWarningDismissed = dismissed;
          _fitnessLevel = savedFitness;
        });
      }
    } catch (_) {
      // Fall back to in-memory defaults if SharedPreferences is unavailable.
    }
  }

  void _applyFitnessLevelToTrip(FitnessLevel next) {
    _fitnessLevel = next;
    if (_arrivalLeg != null) {
      _arrivalLeg = _arrivalLeg!.rescaledFor(next);
    }
    for (var i = 0; i < _tripLegs.length; i++) {
      _tripLegs[i] = _tripLegs[i].rescaledFor(next);
    }
    if (_departureLeg != null) {
      _departureLeg = _departureLeg!.rescaledFor(next);
    }
  }

  void _onFitnessLevelPreview(FitnessLevel next) {
    if (next == _fitnessLevel) return;
    setState(() => _applyFitnessLevelToTrip(next));
  }

  Future<void> _onFitnessLevelCommitted(FitnessLevel next) async {
    if (next != _fitnessLevel) {
      setState(() => _applyFitnessLevelToTrip(next));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_fitnessLevelPrefKey, next.level);
    } catch (_) {}

    if (_mode == PlanningMode.builder &&
        _tripHuts.isNotEmpty &&
        !_isTripFinished) {
      await _loadNextHuts();
    } else if (_mode == PlanningMode.search &&
        _itineraries.isNotEmpty &&
        _searchStartHut != null &&
        !_searching) {
      await _runSearch();
    }
  }

  Future<void> _onDifficultySelected(HikingDifficulty next) async {
    if (next == _maxDifficulty) return;
    setState(() => _maxDifficulty = next);

    if (_mode == PlanningMode.builder &&
        _tripHuts.isNotEmpty &&
        !_isTripFinished) {
      await _loadNextHuts();
    }
  }

  Future<bool> _confirmAlpineSelectionIfNeeded(String maxHikingCategory) async {
    if (!isAlpinwanderweg(maxHikingCategory) || _alpineWarningDismissed) {
      return true;
    }
    final result = await showAlpineSelectionWarningDialog(context);
    if (!mounted || !result.confirmed) return false;
    if (result.dontShowAgain) {
      setState(() => _alpineWarningDismissed = true);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_alpineWarningDismissedPrefKey, true);
      } catch (_) {}
    }
    return true;
  }

  @override
  void dispose() {
    _candidateHitNotifier.removeListener(_onCandidatePolylineHit);
    _candidateHitNotifier.dispose();
    _minHoursCtrl.dispose();
    _maxHoursCtrl.dispose();
    _minElevCtrl.dispose();
    _maxElevCtrl.dispose();
    _daysCtrl.dispose();
    _mapController.dispose();
    if (_ownsApi) _api.dispose();
    super.dispose();
  }

  void _onCandidatePolylineHit() {
    final hit = _candidateHitNotifier.value;
    final leg = (hit != null && hit.hitValues.isNotEmpty)
        ? hit.hitValues.first
        : null;
    if (_loadingNextHuts || _finishingTrip || _isTripFinished) {
      if (_hoveredNextHut != null) {
        setState(() {
          _hoveredNextHut = null;
          _hoverPosition = null;
        });
      }
      return;
    }
    if (_hoveredNextHut?.destinationHut != leg?.destinationHut) {
      setState(() {
        _hoveredNextHut = leg;
        _previewNextHut = leg;
      });
    }
  }

  void _onMapTap(TapPosition tapPosition, LatLng point) {
    if (_mode != PlanningMode.builder ||
        _loadingNextHuts ||
        _finishingTrip ||
        _isTripFinished) {
      return;
    }
    final hit = _candidateHitNotifier.value;
    if (hit != null && hit.hitValues.isNotEmpty) {
      _addNextHut(hit.hitValues.first);
    }
  }

  Color _colorForOption(RouteLeg leg) {
    final key = '${leg.startHut}\u0000${leg.destinationHut}';
    return _optionColors.putIfAbsent(key, () {
      final index = _optionColors.length;
      if (index < _optionPalette.length) return _optionPalette[index];
      return HSLColor.fromAHSL(1.0, (index * 137.508) % 360, 0.7, 0.4).toColor();
    });
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _loadingHuts = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait([
        _api.fetchHutMarkers(),
        _api.fetchAccessHuts(),
      ]);
      final huts = List<HutMarker>.from(results[0] as List<HutMarker>);
      final access = results[1] as Set<String>;
      huts.sort((a, b) => a.hut.toLowerCase().compareTo(b.hut.toLowerCase()));
      if (!mounted) return;
      setState(() {
        _huts = huts;
        _hutNames = huts.map((h) => h.hut).toList(growable: false);
        _hutsByName = {for (final h in huts) h.hut: h};
        _accessHuts = access;
        _loadingHuts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _loadingHuts = false;
      });
    }
  }

  double _parseDouble(TextEditingController ctrl, double fallback) {
    return double.tryParse(ctrl.text.trim()) ?? fallback;
  }

  int _parseInt(TextEditingController ctrl, int fallback) {
    return int.tryParse(ctrl.text.trim()) ?? fallback;
  }

  Future<void> _selectStartHut(String hutName) async {
    if (!_hutsByName.containsKey(hutName)) return;
    if (_mode == PlanningMode.search) {
      setState(() {
        _searchStartHut = hutName;
        _selectedItinerary = null;
        _searchError = null;
      });
      _centerOnHut(hutName, zoom: 11);
      return;
    }

    _builderRevision++;
    setState(() {
      _tripHuts
        ..clear()
        ..add(hutName);
      _tripLegs.clear();
      _optionColors.clear();
      _arrivalLeg = null;
      _arrivalAttempted = false;
      _arrivalError = null;
      _departureLeg = null;
      _finishingTrip = false;
      _previewNextHut = null;
      _nextHuts = const [];
      _builderError = null;
      _detailsExpanded = false;
    });
    _centerOnHut(hutName, zoom: 11.5);
    await _loadNextHuts();
  }

  Future<void> _loadNextHuts() async {
    if (_tripHuts.isEmpty) return;
    final minH = _parseDouble(_minHoursCtrl, 0);
    final maxH = _parseDouble(_maxHoursCtrl, 14);
    final minE = _parseDouble(_minElevCtrl, 0);
    final maxE = _parseDouble(_maxElevCtrl, 5000);
    if (minH > maxH || minE > maxE) {
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _builderError = l10n.errorMinMaxLimits;
      });
      return;
    }

    final version = ++_builderRevision;
    final startHut = _tripHuts.first;
    final currentHut = _tripHuts.last;
    final needsArrival = !_arrivalAttempted;

    setState(() {
      _loadingNextHuts = true;
      _builderError = null;
      _previewNextHut = null;
      _hoveredNextHut = null;
      _hoverPosition = null;
      _departureLeg = null;
      _nextHuts = const [];
    });

    try {
      final nextFuture = _api.fetchNextHuts(
        startHut: currentHut,
        minDurationH: minH,
        maxDurationH: maxH,
        minElevationChangeM: minE,
        maxElevationChangeM: maxE,
        maxCategory: _maxDifficulty.apiValue,
        includeSuggestions: true,
        fitnessLevel: _fitnessLevel,
      );

      RouteLeg? fetchedArrival = _arrivalLeg;
      String? fetchedArrivalError = _arrivalError;
      var attemptedArrival = _arrivalAttempted;

      final List<NextHut> nextResults;
      if (needsArrival) {
        attemptedArrival = true;
        final pair = await Future.wait([
          nextFuture,
          _api
              .fetchAccessLeg(
                hut: startHut,
                direction: 'arrival',
                fitnessLevel: _fitnessLevel,
              )
              .then<RouteLeg?>((v) => v)
              .catchError((Object e) {
            fetchedArrivalError = e.toString();
            return null;
          }),
        ]);
        nextResults = pair[0] as List<NextHut>;
        fetchedArrival = pair[1] as RouteLeg?;
        if (fetchedArrival == null && fetchedArrivalError == null && mounted) {
          fetchedArrivalError =
              AppLocalizations.of(context)!.errorArrivalUnavailable;
        }
      } else {
        nextResults = await nextFuture;
      }

      if (!mounted || version != _builderRevision) return;

      setState(() {
        _nextHuts = nextResults;
        _arrivalLeg = fetchedArrival;
        _arrivalAttempted = attemptedArrival;
        _arrivalError = fetchedArrivalError;
        _loadingNextHuts = false;
      });
      _fitCurrentTripAndOptions();
    } catch (e) {
      if (!mounted || version != _builderRevision) return;
      setState(() {
        _builderError = e.toString();
        _loadingNextHuts = false;
      });
    }
  }

  Future<void> _addNextHut(NextHut leg) async {
    if (_loadingNextHuts || _finishingTrip || _isTripFinished) return;
    final proceed = await _confirmAlpineSelectionIfNeeded(leg.maxHikingCategory);
    if (!mounted || !proceed) return;
    if (_loadingNextHuts || _finishingTrip || _isTripFinished) return;
    setState(() {
      _tripHuts.add(leg.destinationHut);
      _tripLegs.add(leg);
      _departureLeg = null;
      _previewNextHut = null;
    });
    await _loadNextHuts();
  }

  Future<void> _undoLastStep() async {
    if (_finishingTrip) return;
    if (_tripLegs.isEmpty && !_isTripFinished) return;
    _builderRevision++;
    setState(() {
      if (_isTripFinished) {
        _departureLeg = null;
      } else {
        _tripLegs.removeLast();
        _tripHuts.removeLast();
      }
      _previewNextHut = null;
      _builderError = null;
    });
    await _loadNextHuts();
  }

  Future<void> _finishViaPublicTransport() async {
    if (_tripHuts.isEmpty || _loadingNextHuts || _finishingTrip || _isTripFinished) {
      return;
    }
    final version = ++_builderRevision;
    final hut = _tripHuts.last;
    setState(() {
      _finishingTrip = true;
      _builderError = null;
      _previewNextHut = null;
      _hoveredNextHut = null;
      _hoverPosition = null;
    });
    try {
      final dep = await _api.fetchAccessLeg(
        hut: hut,
        direction: 'departure',
        fitnessLevel: _fitnessLevel,
      );
      if (!mounted || version != _builderRevision) return;
      if (dep == null) {
        final l10n = AppLocalizations.of(context)!;
        setState(() {
          _finishingTrip = false;
          _builderError = l10n.errorNoPtExit(hut);
        });
        return;
      }
      setState(() {
        _departureLeg = dep;
        _finishingTrip = false;
        _nextHuts = const [];
      });
      _fitCurrentTripAndOptions();
    } catch (e) {
      if (!mounted || version != _builderRevision) return;
      setState(() {
        _finishingTrip = false;
        _builderError = e.toString();
      });
    }
  }

  void _resetBuilder() {
    _builderRevision++;
    setState(() {
      _tripHuts.clear();
      _tripLegs.clear();
      _optionColors.clear();
      _arrivalLeg = null;
      _arrivalAttempted = false;
      _arrivalError = null;
      _departureLeg = null;
      _finishingTrip = false;
      _nextHuts = const [];
      _previewNextHut = null;
      _hoveredNextHut = null;
      _hoverPosition = null;
      _loadingNextHuts = false;
      _builderError = null;
      _detailsExpanded = false;
      _minHoursCtrl.text = '4';
      _maxHoursCtrl.text = '8';
      _minElevCtrl.text = '0';
      _maxElevCtrl.text = '2400';
      _maxDifficulty = HikingDifficulty.alpinwanderweg;
    });
    try {
      _mapController.move(_swissCenter, 8.2);
    } catch (_) {}
  }

  Future<void> _runSearch() async {
    final startHut = _searchStartHut;
    if (startHut == null || startHut.isEmpty) {
      final l10n = AppLocalizations.of(context)!;
      setState(() => _searchError = l10n.errorSelectStartingHut);
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
      _selectedItinerary = null;
    });
    try {
      final response = await _api.searchItineraries(
        startHut: startHut,
        days: _parseInt(_daysCtrl, 3).clamp(2, 10),
        minDurationH: _parseDouble(_minHoursCtrl, 2),
        maxDurationH: _parseDouble(_maxHoursCtrl, 14),
        minElevationChangeM: _parseDouble(_minElevCtrl, 0),
        maxElevationChangeM: _parseDouble(_maxElevCtrl, 5000),
        maxCategory: _maxDifficulty.apiValue,
        limit: 50,
        includeGeometry: true,
        fitnessLevel: _fitnessLevel,
      );
      if (!mounted) return;
      setState(() {
        _itineraries = response.itineraries;
        _selectedItinerary =
            response.itineraries.isNotEmpty ? response.itineraries.first : null;
        _searching = false;
      });
      if (_selectedItinerary != null) {
        final pts = _collectLegBounds(_selectedItinerary!.legs);
        _fitPoints(pts);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searchError = e.toString();
        _searching = false;
      });
    }
  }

  Future<void> _exportTripGpx(List<RouteLeg> legs) async {
    if (legs.isEmpty || _exportingGpx) return;
    final locale = Localizations.localeOf(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _exportingGpx = true);
    try {
      final file = await _api.exportTripGpx(
        legs: legs,
        fitnessLevel: _fitnessLevel,
        locale: locale,
      );
      final downloader = widget.fileDownloader ?? saveDownloadedFile;
      await downloader(
        bytes: file.bytes,
        filename: file.filename,
        mimeType: file.mimeType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.downloadedFile(file.filename))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.gpxExportFailed(e.toString()))),
      );
    } finally {
      if (mounted) setState(() => _exportingGpx = false);
    }
  }

  Future<void> _exportTripPdf(List<RouteLeg> legs) async {
    if (legs.isEmpty || _exportingPdf) return;
    final locale = Localizations.localeOf(context);
    final l10n = AppLocalizations.of(context)!;
    setState(() => _exportingPdf = true);
    try {
      final file = await _api.exportTripPdf(
        legs: legs,
        fitnessLevel: _fitnessLevel,
        mapSource: _mapSource.name,
        locale: locale,
      );
      final downloader = widget.fileDownloader ?? saveDownloadedFile;
      await downloader(
        bytes: file.bytes,
        filename: file.filename,
        mimeType: file.mimeType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.downloadedFile(file.filename))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pdfExportFailed(e.toString()))),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Widget _buildExportActionsRow(List<RouteLeg> legs) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _exportingGpx ? null : () => _exportTripGpx(legs),
              icon: _exportingGpx
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded, size: 17),
              label: Text(_exportingGpx ? l10n.exportingGpx : l10n.downloadGpx),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: _exportingPdf ? null : () => _exportTripPdf(legs),
              icon: _exportingPdf
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded, size: 17),
              label: Text(_exportingPdf ? l10n.buildingPdf : l10n.downloadPdf),
            ),
          ),
        ],
      ),
    );
  }

  void _resetSearch() {
    setState(() {
      _searchStartHut = null;
      _itineraries = const [];
      _selectedItinerary = null;
      _searchError = null;
      _daysCtrl.text = '3';
      _minHoursCtrl.text = '4';
      _maxHoursCtrl.text = '8';
      _minElevCtrl.text = '0';
      _maxElevCtrl.text = '2400';
      _maxDifficulty = HikingDifficulty.alpinwanderweg;
    });
    try {
      _mapController.move(_swissCenter, 8.2);
    } catch (_) {}
  }

  List<LatLng> _collectLegBounds(Iterable<RouteLeg> legs) {
    final pts = <LatLng>[];
    for (final leg in legs) {
      pts.addAll(leg.decodePoints());
      if (leg.startPoint != null) pts.add(leg.startPoint!);
      if (leg.endPoint != null) pts.add(leg.endPoint!);
    }
    return pts;
  }

  void _fitCurrentTripAndOptions() {
    final pts = <LatLng>[];
    if (_tripHuts.isNotEmpty) {
      final startMarker = _hutsByName[_tripHuts.first];
      if (startMarker != null) pts.add(startMarker.point);
    }
    if (_arrivalLeg != null) pts.addAll(_collectLegBounds([_arrivalLeg!]));
    pts.addAll(_collectLegBounds(_tripLegs));
    if (_departureLeg != null) {
      pts.addAll(_collectLegBounds([_departureLeg!]));
    } else {
      pts.addAll(_collectLegBounds(_nextHuts));
    }
    _fitPoints(pts);
  }

  void _onMarkerTap(HutMarker marker) {
    if (_mode == PlanningMode.builder && _tripHuts.isNotEmpty) {
      if (_isTripFinished) return;
      final match = _nextHuts.where((n) => n.destinationHut == marker.hut);
      if (match.isNotEmpty) {
        _addNextHut(match.first);
        return;
      }
      return;
    }
    _selectStartHut(marker.hut);
  }

  void _centerOnHut(String hutName, {double zoom = 11}) {
    final marker = _hutsByName[hutName];
    if (marker == null) return;
    try {
      _mapController.move(marker.point, zoom);
    } catch (_) {}
  }

  void _fitPoints(List<LatLng> points) {
    if (points.isEmpty) return;
    try {
      if (points.length == 1) {
        _mapController.move(points.first, 12.0);
        return;
      }
      final bounds = LatLngBounds.fromPoints(points);
      if (bounds.north == bounds.south && bounds.east == bounds.west) {
        _mapController.move(points.first, 12.0);
        return;
      }
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.all(48),
          maxZoom: 13.0,
        ),
      );
    } catch (_) {}
  }

  void _handlePointerScale(PointerScaleEvent event) {
    try {
      final camera = _mapController.camera;
      final minZoom = 6.5;
      final maxZoom = 17.5;
      final zoomDelta = math.log(event.scale) / math.ln2;
      final newZoom = (camera.zoom + zoomDelta).clamp(minZoom, maxZoom);
      if (newZoom == camera.zoom) return;
      final newCenter =
          camera.focusedZoomCenter(event.localPosition, newZoom);
      _mapController.move(newCenter, newZoom);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final activeLangCode =
        Localizations.localeOf(context).languageCode.toUpperCase();
    final dropdownValue =
        _languages.contains(activeLangCode) ? activeLangCode : 'EN';
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.terrain_rounded,
                color: scheme.onPrimaryContainer,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.appTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  l10n.appTagline,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Tooltip(
            message: l10n.languageLabel,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: dropdownValue,
                borderRadius: BorderRadius.circular(12),
                items: _languages
                    .map(
                      (code) => DropdownMenuItem(
                        value: code,
                        child: Text(
                          code,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    widget.onLocaleChanged?.call(Locale(value.toLowerCase()));
                  }
                },
              ),
            ),
          ),
          IconButton(
            tooltip: widget.isDarkMode
                ? l10n.themeLightTooltip
                : l10n.themeDarkTooltip,
            icon: Icon(
              widget.isDarkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            onPressed: widget.onToggleTheme,
          ),
          IconButton(
            tooltip: l10n.aboutTooltip,
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () {
              showAboutDialog(
                context: context,
                applicationName: l10n.appTitle,
                applicationVersion: '0.1.0',
                applicationIcon: Icon(
                  Icons.terrain_rounded,
                  size: 36,
                  color: scheme.primary,
                ),
                children: [
                  Text(l10n.aboutDescription),
                ],
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 840;
          if (isWide) {
            return Row(
              children: [
                SizedBox(
                  width: 400,
                  child: Material(
                    color: scheme.surface,
                    elevation: 0,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(
                          right: BorderSide(color: scheme.outlineVariant),
                        ),
                      ),
                      child: _buildPanelContent(),
                    ),
                  ),
                ),
                Expanded(child: _buildMap()),
              ],
            );
          }

          return Stack(
            children: [
              Positioned.fill(child: _buildMap()),
              DraggableScrollableSheet(
                initialChildSize: 0.42,
                minChildSize: 0.16,
                maxChildSize: 0.88,
                builder: (context, scrollController) {
                  return Material(
                    color: scheme.surface,
                    elevation: 6,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 4),
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _buildPanelContent(
                            scrollController: scrollController,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMap() {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final tripPolylines = <Polyline>[];
    final candidatePolylines = <Polyline<NextHut>>[];
    final gapPolylines = <Polyline>[];
    final ptStopMarkers = <Marker>[];

    void addAccessConnectors(RouteLeg leg, Color stopColor) {
      final pts = leg.decodePoints();
      if (pts.isEmpty) return;
      if (leg.startPoint != null) {
        gapPolylines.add(
          Polyline(
            points: [leg.startPoint!, pts.first],
            color: const Color(0xFF666666),
            strokeWidth: 2.0,
            pattern: StrokePattern.dashed(segments: const [4, 6]),
          ),
        );
      }
      if (leg.endPoint != null) {
        gapPolylines.add(
          Polyline(
            points: [pts.last, leg.endPoint!],
            color: const Color(0xFF666666),
            strokeWidth: 2.0,
            pattern: StrokePattern.dashed(segments: const [4, 6]),
          ),
        );
      }
      final stopPoint = leg.kind == 'arrival' ? leg.startPoint : leg.endPoint;
      final stopName =
          leg.kind == 'arrival' ? leg.startHut : leg.destinationHut;
      if (stopPoint != null) {
        ptStopMarkers.add(
          Marker(
            point: stopPoint,
            width: 30,
            height: 30,
            child: PtStopMarkerWidget(name: stopName, color: stopColor),
          ),
        );
      }
    }

    void addTripLegPolylines(
      RouteLeg leg, {
      required Color color,
      bool isDashedAccess = false,
    }) {
      final pts = leg.decodePoints();
      if (pts.length < 2) return;
      if (isAlpinwanderweg(leg.maxHikingCategory)) {
        tripPolylines.add(
          Polyline(
            points: pts,
            color: _alpineCasingColor,
            strokeWidth: 6.5,
            borderColor: Colors.white.withValues(alpha: 0.92),
            borderStrokeWidth: 2.0,
            pattern: isDashedAccess
                ? StrokePattern.dashed(segments: const [10, 6])
                : const StrokePattern.solid(),
          ),
        );
        tripPolylines.add(
          Polyline(
            points: pts,
            color: color,
            strokeWidth: 4.0,
            pattern: StrokePattern.dotted(spacingFactor: 2.0),
          ),
        );
      } else {
        tripPolylines.add(
          Polyline(
            points: pts,
            color: color,
            strokeWidth: 5.0,
            borderColor: Colors.white.withValues(alpha: 0.9),
            borderStrokeWidth: 2.0,
            pattern: isDashedAccess
                ? StrokePattern.dashed(segments: const [8, 6])
                : const StrokePattern.solid(),
          ),
        );
      }
    }

    if (_mode == PlanningMode.builder) {
      if (_arrivalLeg != null) {
        addTripLegPolylines(_arrivalLeg!, color: _tripColor);
        addAccessConnectors(_arrivalLeg!, _tripColor);
      }

      for (final leg in _tripLegs) {
        addTripLegPolylines(leg, color: _tripColor);
      }

      if (_departureLeg != null) {
        addTripLegPolylines(_departureLeg!, color: _tripColor);
        addAccessConnectors(_departureLeg!, _tripColor);
      } else {
        for (final next in _nextHuts) {
          final pts = next.decodePoints();
          if (pts.length < 2) continue;
          final isPreview =
              _previewNextHut?.destinationHut == next.destinationHut;
          final color = _colorForOption(next);
          if (isAlpinwanderweg(next.maxHikingCategory)) {
            candidatePolylines.add(
              Polyline<NextHut>(
                points: pts,
                color: isPreview
                    ? _alpineCasingColor
                    : _alpineCasingColor.withValues(alpha: 0.92),
                strokeWidth: isPreview ? 8.0 : 5.5,
                borderColor: Colors.white.withValues(alpha: 0.92),
                borderStrokeWidth: isPreview ? 2.5 : 1.5,
                pattern: next.isSuggestion
                    ? StrokePattern.dashed(segments: const [10, 6])
                    : const StrokePattern.solid(),
                hitValue: next,
              ),
            );
            candidatePolylines.add(
              Polyline<NextHut>(
                points: pts,
                color: isPreview ? color : color.withValues(alpha: 0.95),
                strokeWidth: isPreview ? 5.0 : 3.5,
                pattern: StrokePattern.dotted(spacingFactor: 2.0),
                hitValue: next,
              ),
            );
          } else {
            candidatePolylines.add(
              Polyline<NextHut>(
                points: pts,
                color: isPreview ? color : color.withValues(alpha: 0.88),
                strokeWidth: isPreview ? 6.5 : 4.0,
                borderColor: Colors.white.withValues(alpha: 0.9),
                borderStrokeWidth: isPreview ? 2.5 : 1.5,
                pattern: next.isSuggestion
                    ? StrokePattern.dashed(segments: const [8, 6])
                    : const StrokePattern.solid(),
                hitValue: next,
              ),
            );
          }
        }
      }
    } else if (_selectedItinerary != null) {
      for (var i = 0; i < _selectedItinerary!.legs.length; i++) {
        final leg = _selectedItinerary!.legs[i];
        final color = _searchRouteColors[i % _searchRouteColors.length];
        final isAccess = leg.kind == 'arrival' || leg.kind == 'departure';
        addTripLegPolylines(leg, color: color, isDashedAccess: isAccess);
        if (isAccess) {
          addAccessConnectors(leg, color);
        }
      }
    }

    final hideDefaultHuts =
        _mode == PlanningMode.builder && _tripHuts.isNotEmpty;
    final candidateMap = _mode == PlanningMode.builder && !_isTripFinished
        ? {for (final n in _nextHuts) n.destinationHut: n}
        : const <String, NextHut>{};
    final tripList = _mode == PlanningMode.builder
        ? _tripHuts
        : (_selectedItinerary?.huts ?? const <String>[]);

    final defaultMarkers = <Marker>[];
    final highlightedMarkers = <Marker>[];

    for (final hut in _huts) {
      final tripIndex = tripList.lastIndexOf(hut.hut);
      final isActive = (_mode == PlanningMode.builder &&
              _tripHuts.isNotEmpty &&
              _tripHuts.last == hut.hut) ||
          (_mode == PlanningMode.search && _searchStartHut == hut.hut);
      final isInTrip = tripIndex != -1;
      final candidateLeg = candidateMap[hut.hut];
      final isCandidate = candidateLeg != null;
      final hasAccess = _accessHuts.contains(hut.hut);

      if (hideDefaultHuts && !isActive && !isInTrip && !isCandidate) {
        continue;
      }

      final state = isActive
          ? HutMarkerState.active
          : isInTrip
              ? HutMarkerState.inTrip
              : isCandidate
                  ? HutMarkerState.candidate
                  : hasAccess
                      ? HutMarkerState.hasAccess
                      : HutMarkerState.defaultHut;

      final size = switch (state) {
        HutMarkerState.active => 42.0,
        HutMarkerState.inTrip => 38.0,
        HutMarkerState.candidate => 34.0,
        HutMarkerState.hasAccess => 24.0,
        HutMarkerState.defaultHut => 20.0,
      };

      final marker = Marker(
        point: hut.point,
        width: size,
        height: size,
        child: HutMarkerWidget(
          name: isCandidate
              ? '${hut.hut} · ${l10n.formatDurationLocalized(candidateLeg.durationH)} (${candidateLeg.distanceKm.toStringAsFixed(1)} km)'
              : hut.hut,
          state: state,
          badgeNumber: isInTrip ? tripIndex + 1 : null,
          accentColor: isCandidate ? _colorForOption(candidateLeg) : null,
          isAlpine: isCandidate &&
              isAlpinwanderweg(candidateLeg.maxHikingCategory),
          onTap: () => _onMarkerTap(hut),
        ),
      );

      if (state == HutMarkerState.active ||
          state == HutMarkerState.inTrip ||
          state == HutMarkerState.candidate) {
        highlightedMarkers.add(marker);
      } else {
        defaultMarkers.add(marker);
      }
    }

    return LayoutBuilder(
      builder: (context, mapConstraints) {
        return Stack(
          children: [
            Listener(
              onPointerSignal: (signal) {
                if (signal is PointerScaleEvent) {
                  _handlePointerScale(signal);
                }
              },
              child: MouseRegion(
                cursor: _hoveredNextHut != null
                    ? SystemMouseCursors.click
                    : SystemMouseCursors.basic,
                onHover: (event) {
                  if (_hoveredNextHut != null) {
                    setState(() => _hoverPosition = event.localPosition);
                  } else {
                    _hoverPosition = event.localPosition;
                  }
                },
                onExit: (_) {
                  if (_hoveredNextHut != null || _hoverPosition != null) {
                    setState(() {
                      _hoveredNextHut = null;
                      _previewNextHut = null;
                      _hoverPosition = null;
                    });
                  }
                },
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _swissCenter,
                    initialZoom: 8.2,
                    minZoom: 6.5,
                    maxZoom: 17.5,
                    onTap: _onMapTap,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all,
                      scrollZoomOptions:
                          ScrollZoomOptions.snap(zoomRate: 1 / 120),
                    ),
                  ),
                  children: [
                    if (_mapSource == MapSource.osm)
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'ch.viamontana.app',
                        keepBuffer: 2,
                      )
                    else ...[
                      TileLayer(
                        urlTemplate:
                            'https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.pixelkarte-farbe/default/current/3857/{z}/{x}/{y}.jpeg',
                        userAgentPackageName: 'ch.viamontana.app',
                        keepBuffer: 2,
                      ),
                      TileLayer(
                        urlTemplate:
                            'https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.swisstlm3d-wanderwege/default/current/3857/{z}/{x}/{y}.png',
                        userAgentPackageName: 'ch.viamontana.app',
                        keepBuffer: 2,
                      ),
                    ],
                    PolylineLayer(polylines: gapPolylines),
                    PolylineLayer<NextHut>(
                      polylines: candidatePolylines,
                      hitNotifier: _candidateHitNotifier,
                      minimumHitbox: 12,
                    ),
                    PolylineLayer(polylines: tripPolylines),
                    if (defaultMarkers.isNotEmpty)
                      MarkerLayer(markers: defaultMarkers),
                    if (ptStopMarkers.isNotEmpty)
                      MarkerLayer(markers: ptStopMarkers),
                    if (highlightedMarkers.isNotEmpty)
                      MarkerLayer(markers: highlightedMarkers),
                  ],
                ),
              ),
            ),
            if (_hoveredNextHut != null && _hoverPosition != null)
              _buildHoverTooltip(
                _hoveredNextHut!,
                _hoverPosition!,
                mapConstraints.biggest,
              ),
        Positioned(
          top: 12,
          right: 12,
          child: Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: SegmentedButton<MapSource>(
                showSelectedIcon: false,
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                segments: [
                  ButtonSegment(
                    value: MapSource.osm,
                    label: Text(l10n.mapSourceOsm),
                  ),
                  ButtonSegment(
                    value: MapSource.swisstopo,
                    label: Text(l10n.mapSourceSwisstopo),
                  ),
                ],
                selected: {_mapSource},
                onSelectionChanged: (sel) {
                  setState(() => _mapSource = sel.first);
                },
              ),
            ),
          ),
        ),
        if (_loadingHuts)
          Positioned(
            top: 16,
            left: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(l10n.loadingHuts),
                  ],
                ),
              ),
            ),
          )
        else if (_loadError != null)
          Positioned(
            top: 16,
            left: 16,
            child: Card(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 18,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.failedToLoadHuts,
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    TextButton(
                      onPressed: _loadInitialData,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Positioned(
          left: 8,
          bottom: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                _mapSource == MapSource.osm
                    ? l10n.attributionOsm
                    : l10n.attributionSwisstopo,
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 24,
          child: Column(
            children: [
              FloatingActionButton.small(
                heroTag: 'zoom-in',
                onPressed: () => _mapController.move(
                  _mapController.camera.center,
                  (_mapController.camera.zoom + 1).clamp(6.5, 17.5),
                ),
                child: const Icon(Icons.add_rounded),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.small(
                heroTag: 'zoom-out',
                onPressed: () => _mapController.move(
                  _mapController.camera.center,
                  (_mapController.camera.zoom - 1).clamp(6.5, 17.5),
                ),
                child: const Icon(Icons.remove_rounded),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.small(
                heroTag: 'recenter',
                tooltip: l10n.resetViewTooltip,
                onPressed: () => _mapController.move(_swissCenter, 8.2),
                child: const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
        ),
      ],
    );
      },
    );
  }

  Widget _buildHoverTooltip(NextHut leg, Offset pointer, Size mapSize) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final color = _colorForOption(leg);
    const maxWidth = 250.0;
    const estHeight = 112.0;
    final left = (pointer.dx + 14).clamp(8.0, (mapSize.width - maxWidth - 8).clamp(8.0, double.infinity));
    final top = (pointer.dy - estHeight - 10) < 8
        ? (pointer.dy + 16).clamp(8.0, (mapSize.height - estHeight - 8).clamp(8.0, double.infinity))
        : pointer.dy - estHeight - 10;

    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: maxWidth),
          child: Card(
            elevation: 6,
            color: scheme.surfaceContainerHigh.withValues(alpha: 0.96),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          leg.destinationHut,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.hoverDuration(
                      l10n.formatDurationLocalized(leg.durationH),
                      leg.distanceKm.toStringAsFixed(1),
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.hoverElevation(
                      leg.ascentM.round().toString(),
                      leg.descentM.round().toString(),
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DifficultyBadge(
                        category: leg.maxHikingCategory,
                        difficultyStatus: leg.difficultyStatus,
                        compact: true,
                      ),
                      if (leg.isSuggestion)
                        Text(
                          l10n.outsideLimits,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.hoverClickToAdd,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanelContent({ScrollController? scrollController}) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: SegmentedButton<PlanningMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: PlanningMode.builder,
                icon: const Icon(Icons.route_rounded, size: 18),
                label: Text(l10n.modeBuildTrip),
              ),
              ButtonSegment(
                value: PlanningMode.search,
                icon: const Icon(Icons.search_rounded, size: 18),
                label: Text(l10n.modeFindItineraries),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (selection) {
              setState(() => _mode = selection.first);
            },
          ),
        ),
        if (_loadError != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Card(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: scheme.onErrorContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.failedToLoadRouteData(_loadError!),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadInitialData,
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: _mode == PlanningMode.builder
                ? _buildTripBuilderBody()
                : _buildSearchBody(),
          ),
        ),
        if (_mode == PlanningMode.builder && _tripHuts.isNotEmpty)
          _buildPinnedTripActions(),
      ],
    );
  }

  Widget _buildHutAutocomplete({
    required String label,
    required String? initialValue,
    required ValueChanged<String> onSelected,
  }) {
    return Autocomplete<String>(
      key: ValueKey('${_mode.name}-$initialValue'),
      initialValue: TextEditingValue(text: initialValue ?? ''),
      optionsBuilder: (textEditingValue) {
        final query = textEditingValue.text.trim().toLowerCase();
        if (query.isEmpty) return _hutNames.take(25);
        return _hutNames
            .where((name) => name.toLowerCase().contains(query))
            .take(25);
      },
      onSelected: onSelected,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        final l10n = AppLocalizations.of(context)!;
        return TextField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(
            labelText: label,
            hintText: l10n.searchHutHint,
            prefixIcon: const Icon(Icons.cabin_rounded, size: 18),
          ),
          onSubmitted: (value) {
            final query = value.trim().toLowerCase();
            final exact = _hutNames.where((n) => n.toLowerCase() == query);
            if (exact.isNotEmpty) {
              onSelected(exact.first);
            } else {
              onFieldSubmitted();
            }
          },
        );
      },
    );
  }

  Widget _buildFiltersGrid({VoidCallback? onSubmitted}) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _minHoursCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.minHoursLabel),
                onSubmitted: (_) => onSubmitted?.call(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _maxHoursCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: l10n.maxHoursLabel),
                onSubmitted: (_) => onSubmitted?.call(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _minElevCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.minElevLabel),
                onSubmitted: (_) => onSubmitted?.call(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _maxElevCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.maxElevLabel),
                onSubmitted: (_) => onSubmitted?.call(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FitnessLevelSelector(
          value: _fitnessLevel,
          onChanged: _onFitnessLevelPreview,
          onChangeEnd: _onFitnessLevelCommitted,
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 2,
            children: [
              Text(
                l10n.maxTrailDifficultyLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              Text(
                l10n.hikingDifficultyLabelWithSac(_maxDifficulty),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<HikingDifficulty>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: [
              ButtonSegment(
                value: HikingDifficulty.wanderweg,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    TrailSignageMarker(
                      category: 'Wanderweg',
                      width: 12,
                      height: 8,
                    ),
                    SizedBox(width: 5),
                    Text('T1'),
                  ],
                ),
              ),
              ButtonSegment(
                value: HikingDifficulty.bergwanderweg,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    TrailSignageMarker(
                      category: 'Bergwanderweg',
                      width: 12,
                      height: 8,
                    ),
                    SizedBox(width: 5),
                    Text('T2–T3'),
                  ],
                ),
              ),
              ButtonSegment(
                value: HikingDifficulty.alpinwanderweg,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    TrailSignageMarker(
                      category: 'Alpinwanderweg',
                      width: 12,
                      height: 8,
                    ),
                    SizedBox(width: 5),
                    Text('T4–T6'),
                  ],
                ),
              ),
            ],
            selected: {_maxDifficulty},
            onSelectionChanged: (sel) => _onDifficultySelected(sel.first),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTripBuilderBody() {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final includedLegs = <RouteLeg>[
      ?_arrivalLeg,
      ..._tripLegs,
      ?_departureLeg,
    ];
    final chain = <String>[
      if (_arrivalLeg != null) _arrivalLeg!.startHut,
      ..._tripHuts,
      if (_departureLeg != null) _departureLeg!.destinationHut,
    ];

    return [
      _buildHutAutocomplete(
        label: l10n.startingHutLabel,
        initialValue: _tripHuts.isNotEmpty ? _tripHuts.first : null,
        onSelected: _selectStartHut,
      ),
      const SizedBox(height: 6),
      Text(
        l10n.tapHutHint,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
      const SizedBox(height: 14),
      _buildFiltersGrid(onSubmitted: _loadNextHuts),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.tonalIcon(
            onPressed: _tripHuts.isEmpty || _isTripFinished
                ? null
                : _loadNextHuts,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(l10n.updateOptions),
          ),
          TextButton(
            onPressed: _resetBuilder,
            child: Text(l10n.reset),
          ),
        ],
      ),
      if (_builderError != null) ...[
        const SizedBox(height: 8),
        Card(
          color: scheme.errorContainer,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Text(
              _builderError!,
              style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
            ),
          ),
        ),
      ],
      const SizedBox(height: 16),
      if (_tripHuts.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.touch_app_rounded, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(l10n.builderEmptyPrompt),
                ),
              ],
            ),
          ),
        )
      else ...[
        // Current / completed trip summary card with expandable leg details
        Card(
          color: _isTripFinished
              ? scheme.primaryContainer.withValues(alpha: 0.55)
              : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _isTripFinished
                          ? Icons.flag_rounded
                          : Icons.hiking_rounded,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isTripFinished ? l10n.yourCompletedTrip : l10n.yourTrip,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  chain.join(' → '),
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                if (_arrivalLeg == null &&
                    _arrivalAttempted &&
                    !_loadingNextHuts) ...[
                  const SizedBox(height: 6),
                  Text(
                    l10n.arrivalUnavailableNote,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
                if (includedLegs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.totalSummary(
                      l10n.formatDurationLocalized(
                        includedLegs.fold(0, (s, l) => s + l.durationH),
                      ),
                      includedLegs
                          .fold<double>(0, (s, l) => s + l.distanceKm)
                          .toStringAsFixed(1),
                      includedLegs
                          .fold<double>(0, (s, l) => s + l.ascentM)
                          .round()
                          .toString(),
                      includedLegs
                          .fold<double>(0, (s, l) => s + l.descentM)
                          .round()
                          .toString(),
                    ),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (includedLegs
                      .any((l) => isAlpinwanderweg(l.maxHikingCategory))) ...[
                    const SizedBox(height: 8),
                    const AlpineWarningBanner(),
                  ],
                  _buildExportActionsRow(includedLegs),
                  const SizedBox(height: 4),
                  Theme(
                    data: Theme.of(context)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 4),
                      initiallyExpanded: _detailsExpanded,
                      onExpansionChanged: (v) => _detailsExpanded = v,
                      title: Text(
                        l10n.tripDetails,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: [
                        for (var i = 0; i < includedLegs.length; i++)
                          _buildTripDetailLegRow(includedLegs[i], i),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_isTripFinished)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(l10n.tripCompletePrompt),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Text(
            l10n.nextHutFrom(_tripHuts.last),
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.nextHutHint,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          if (_loadingNextHuts || _finishingTrip)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_nextHuts.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  _maxDifficulty != HikingDifficulty.alpinwanderweg
                      ? l10n.noNextHutsWithDifficulty(
                          l10n.hikingDifficultyLabelWithSac(_maxDifficulty),
                        )
                      : l10n.noNextHutsGeneric,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          else
            ..._nextHuts.map((next) {
              final color = _colorForOption(next);
              final isPreview =
                  _previewNextHut?.destinationHut == next.destinationHut;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  color: isPreview
                      ? scheme.secondaryContainer.withValues(alpha: 0.65)
                      : null,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      setState(() => _previewNextHut = next);
                      _fitPoints(next.decodePoints());
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  next.destinationHut,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              if (next.isSuggestion)
                                Chip(
                                  label: Text(
                                    l10n.outsideLimits,
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${l10n.formatDurationLocalized(next.durationH)} · ${next.distanceKm.toStringAsFixed(1)} km',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              Text(
                                '↑ ${next.ascentM.round()} m · ↓ ${next.descentM.round()} m',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              DifficultyBadge(
                                category: next.maxHikingCategory,
                                difficultyStatus: next.difficultyStatus,
                                compact: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.tonalIcon(
                              onPressed: () => _addNextHut(next),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: Text(l10n.addHike),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ],
    ];
  }

  Widget _buildTripDetailLegRow(RouteLeg leg, int index) {
    final l10n = AppLocalizations.of(context)!;
    final isArrival = leg == _arrivalLeg;
    final isDeparture = leg == _departureLeg;
    final hikeIndex = index + 1 - (_arrivalLeg != null ? 1 : 0);
    final label = isArrival
        ? l10n.legLabelArrival
        : isDeparture
            ? l10n.legLabelDeparture
            : l10n.legLabelHike(hikeIndex);
    return _buildLegDetailRow(
      leg,
      label: label,
      isAccessLeg: isArrival || isDeparture,
    );
  }

  Widget _buildLegDetailRow(
    RouteLeg leg, {
    required String label,
    required bool isAccessLeg,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label: ${leg.startHut} → ${leg.destinationHut}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          Text(
            l10n.legDetailStats(
              l10n.formatDurationLocalized(leg.durationH),
              leg.distanceKm.toStringAsFixed(1),
              leg.ascentM.round().toString(),
              leg.descentM.round().toString(),
            ),
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 3),
          DifficultyBadge(
            category: leg.maxHikingCategory,
            difficultyStatus: leg.difficultyStatus,
            compact: true,
          ),
          if (isAccessLeg)
            Text(
              l10n.accessLegDisclaimer,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  Widget _buildPinnedTripActions() {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final canUndo = (_tripLegs.isNotEmpty || _isTripFinished) && !_finishingTrip;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: canUndo ? _undoLastStep : null,
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: Text(l10n.undo),
          ),
          const SizedBox(width: 8),
          if (!_isTripFinished)
            Expanded(
              child: FilledButton.icon(
                onPressed: _loadingNextHuts || _finishingTrip
                    ? null
                    : _finishViaPublicTransport,
                icon: _finishingTrip
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.directions_transit_rounded, size: 18),
                label: Text(
                  l10n.finishViaPt,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          else
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _resetBuilder,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n.startNewTrip),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildSearchBody() {
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return [
      _buildHutAutocomplete(
        label: l10n.startingHutLabel,
        initialValue: _searchStartHut,
        onSelected: _selectStartHut,
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _daysCtrl,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: l10n.daysLabel,
          prefixIcon: const Icon(Icons.calendar_today_rounded, size: 18),
        ),
      ),
      const SizedBox(height: 10),
      _buildFiltersGrid(onSubmitted: _runSearch),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: _searching ? null : _runSearch,
            icon: _searching
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.search_rounded, size: 18),
            label: Text(l10n.searchRoutes),
          ),
          TextButton(
            onPressed: _resetSearch,
            child: Text(l10n.reset),
          ),
        ],
      ),
      if (_searchError != null) ...[
        const SizedBox(height: 8),
        Text(_searchError!, style: TextStyle(color: scheme.error)),
      ],
      const SizedBox(height: 16),
      if (_itineraries.isNotEmpty) ...[
        Text(
          l10n.searchOptionsCount(_itineraries.length),
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ..._itineraries.asMap().entries.map((entry) {
          final index = entry.key;
          final itinerary = entry.value;
          final isSelected = _selectedItinerary == itinerary;
          final chain = [
            itinerary.legs.first.startHut,
            ...itinerary.legs.map((l) => l.destinationHut),
          ].join(' → ');
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              color: isSelected
                  ? scheme.primaryContainer.withValues(alpha: 0.65)
                  : null,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  if (!isSelected) {
                    final proceed = await _confirmAlpineSelectionIfNeeded(
                      itinerary.maxHikingCategory,
                    );
                    if (!mounted || !proceed) return;
                  }
                  setState(() => _selectedItinerary = itinerary);
                  _fitPoints(_collectLegBounds(itinerary.legs));
                },
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.optionLabel(index + 1),
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(color: scheme.primary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        chain,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.itinerarySummary(
                          itinerary.days,
                          l10n.formatDurationLocalized(
                            itinerary.totalDurationH,
                          ),
                          itinerary.totalDistanceKm.toStringAsFixed(1),
                          itinerary.totalAscentM.round().toString(),
                          itinerary.totalDescentM.round().toString(),
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      DifficultyBadge(
                        category: itinerary.maxHikingCategory,
                        difficultyStatus: itinerary.difficultyStatus,
                        compact: true,
                      ),
                      if (isAlpinwanderweg(itinerary.maxHikingCategory)) ...[
                        const SizedBox(height: 8),
                        const AlpineWarningBanner(compact: true),
                      ],
                      if (isSelected) ...[
                        _buildExportActionsRow(itinerary.legs),
                        Theme(
                          data: Theme.of(context)
                              .copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: const EdgeInsets.only(bottom: 4),
                            title: Text(
                              l10n.tripDetails,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            children: [
                              for (var i = 0; i < itinerary.legs.length; i++)
                                _buildLegDetailRow(
                                  itinerary.legs[i],
                                  label: itinerary.legs[i].kind == 'arrival'
                                      ? l10n.legLabelArrival
                                      : itinerary.legs[i].kind == 'departure'
                                          ? l10n.legLabelDeparture
                                          : l10n.legLabelHike(
                                              i +
                                                  1 -
                                                  (itinerary.legs.first.kind ==
                                                          'arrival'
                                                      ? 1
                                                      : 0),
                                            ),
                                  isAccessLeg:
                                      itinerary.legs[i].kind == 'arrival' ||
                                          itinerary.legs[i].kind == 'departure',
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    ];
  }
}
