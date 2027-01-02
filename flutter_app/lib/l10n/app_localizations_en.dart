// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'ViaMontana';

  @override
  String get appTagline => 'Find your way through the Alps.';

  @override
  String get aboutTooltip => 'About ViaMontana';

  @override
  String get aboutDescription =>
      'Hut-to-hut Alpine hiking planner built with Flutter Material Design 3 and powered by swisstopo trail data.';

  @override
  String get themeLightTooltip => 'Light mode';

  @override
  String get themeDarkTooltip => 'Dark mode';

  @override
  String get languageLabel => 'Language';

  @override
  String get mapSourceOsm => 'OSM';

  @override
  String get mapSourceSwisstopo => 'Swisstopo';

  @override
  String get attributionOsm => '© OpenStreetMap contributors';

  @override
  String get attributionSwisstopo => '© swisstopo';

  @override
  String get attributionOffline => 'Vector route map (offline)';

  @override
  String get resetViewTooltip => 'Reset view';

  @override
  String get loadingHuts => 'Loading alpine huts…';

  @override
  String get failedToLoadHuts => 'Failed to load huts';

  @override
  String failedToLoadRouteData(String error) {
    return 'Failed to load route data: $error';
  }

  @override
  String get retry => 'Retry';

  @override
  String get modeBuildTrip => 'Build a trip';

  @override
  String get modeFindItineraries => 'Find itineraries';

  @override
  String get startingHutLabel => 'Starting hut';

  @override
  String get searchHutHint => 'Search for a mountain hut';

  @override
  String get tapHutHint => 'Or tap any hut symbol on the map.';

  @override
  String get minHoursLabel => 'Min hours';

  @override
  String get maxHoursLabel => 'Max hours';

  @override
  String get minElevLabel => 'Min elev (m)';

  @override
  String get maxElevLabel => 'Max elev (m)';

  @override
  String get daysLabel => 'Hiking days (2–10)';

  @override
  String get fitnessLevelLabel => 'Fitness level';

  @override
  String get fitnessLeisurely => 'Leisurely';

  @override
  String get fitnessRelaxed => 'Relaxed';

  @override
  String get fitnessStandard => 'Standard';

  @override
  String get fitnessFit => 'Fit';

  @override
  String get fitnessFast => 'Fast';

  @override
  String get fitnessHintLeisurely => '+30% time';

  @override
  String get fitnessHintRelaxed => '+15% time';

  @override
  String get fitnessHintStandard => 'Swiss signpost pace';

  @override
  String get fitnessHintFit => '−15% time';

  @override
  String get fitnessHintFast => '−25% time';

  @override
  String get maxTrailDifficultyLabel => 'Max trail difficulty';

  @override
  String get difficultyWanderweg => 'Wanderweg';

  @override
  String get difficultyBergwanderweg => 'Bergwanderweg';

  @override
  String get difficultyAlpinwanderweg => 'Alpinwanderweg';

  @override
  String get difficultyUnknown => 'Unknown difficulty';

  @override
  String get difficultyUnverified => 'Unverified';

  @override
  String get difficultyPartialTooltip =>
      'Some trail segments on this route lack official swisstopo classification.';

  @override
  String get difficultyUnknownTooltip =>
      'Trail difficulty is not classified in the swisstopo dataset.';

  @override
  String get alpineWarningBanner =>
      'Includes Alpinwanderweg (T4–T6). Check the official hut route descriptions, current alpine conditions, and required gear before going.';

  @override
  String get alpineWarningTitle => 'Alpinwanderweg (T4–T6) selected';

  @override
  String get alpineWarningSacIntro =>
      'Swiss hiking trails follow the SAC scale:\n• Wanderweg (T1): yellow hiking trails\n• Bergwanderweg (T2–T3): red-white-red mountain trails\n• Alpinwanderweg (T4–T6): blue-white-blue alpine routes';

  @override
  String get alpineWarningSwisstopoNote =>
      'Swisstopo data groups T4 to T6 together and cannot distinguish T4 from T6. Alpinwanderweg routes may involve exposed, pathless, scrambling, or glaciated terrain requiring alpine experience and specialized gear.';

  @override
  String get alpineWarningAdvice =>
      'Before considering any Alpinwanderweg route, always check the official route descriptions for the huts and current alpine conditions.';

  @override
  String get alpineWarningDontShowAgain => 'Don\'t show this warning again';

  @override
  String get cancel => 'Cancel';

  @override
  String get alpineWarningConfirm => 'Continue anyway';

  @override
  String get updateOptions => 'Update options';

  @override
  String get reset => 'Reset';

  @override
  String get errorMinMaxLimits =>
      'Minimum limits must not exceed maximum limits.';

  @override
  String get errorArrivalUnavailable => 'Arrival walk unavailable.';

  @override
  String errorNoPtExit(String hut) {
    return 'No mapped public transport exit is available for $hut. Choose another hut or continue hiking.';
  }

  @override
  String get errorSelectStartingHut => 'Select a starting hut first.';

  @override
  String get builderEmptyPrompt =>
      'Pick a starting hut to automatically start from public transport and explore reachable huts day by day.';

  @override
  String get yourTrip => 'Your trip';

  @override
  String get yourCompletedTrip => 'Your completed trip';

  @override
  String get arrivalUnavailableNote =>
      'Arrival walk unavailable; totals start at the first hut.';

  @override
  String totalSummary(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return 'Total: $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get tripDetails => 'Trip details';

  @override
  String get tripCompletePrompt =>
      'Trip complete. Use Undo below to continue planning.';

  @override
  String nextHutFrom(String hut) {
    return 'Next hut from $hut';
  }

  @override
  String get nextHutHint =>
      'Click a route on the map or select a hut below. Dashed routes are outside your limits.';

  @override
  String noNextHutsWithDifficulty(String difficulty) {
    return 'No next hikes available within $difficulty. Undo, adjust max trail difficulty above, or finish via public transport.';
  }

  @override
  String get noNextHutsGeneric =>
      'No next hikes available. Undo or finish via public transport.';

  @override
  String get outsideLimits => 'Outside limits';

  @override
  String get addHike => 'Add hike';

  @override
  String hoverDuration(String duration, String distance) {
    return 'Duration: $duration · $distance km';
  }

  @override
  String hoverElevation(String ascent, String descent) {
    return 'Elevation: ↑ $ascent m  ↓ $descent m';
  }

  @override
  String get hoverClickToAdd => 'Click to add this hike';

  @override
  String get legLabelArrival => 'Arrival';

  @override
  String get legLabelDeparture => 'Departure';

  @override
  String legLabelHike(int number) {
    return 'Hike $number';
  }

  @override
  String legDetailStats(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return '$duration · $distance km · Ascent $ascent m · Descent $descent m';
  }

  @override
  String get accessLegDisclaimer =>
      'Computed access walk. Dashed connections to the trail are unverified and excluded from totals.';

  @override
  String get undo => 'Undo';

  @override
  String get finishViaPt => 'Finish via public transport';

  @override
  String get startNewTrip => 'Start a new trip';

  @override
  String get searchRoutes => 'Search routes';

  @override
  String searchOptionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count options',
      one: '1 option',
    );
    return '$_temp0';
  }

  @override
  String optionLabel(int number) {
    return 'Option $number';
  }

  @override
  String itinerarySummary(
    int days,
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0 · $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get downloadGpx => 'Download GPX';

  @override
  String get exportingGpx => 'Exporting…';

  @override
  String get downloadPdf => 'Download PDF';

  @override
  String get buildingPdf => 'Building…';

  @override
  String downloadedFile(String filename) {
    return 'Downloaded $filename';
  }

  @override
  String gpxExportFailed(String error) {
    return 'GPX export failed: $error';
  }

  @override
  String pdfExportFailed(String error) {
    return 'PDF export failed: $error';
  }

  @override
  String ptStopTooltip(String name) {
    return 'Public transport: $name';
  }

  @override
  String durationHoursOnly(int hours) {
    return '${hours}h';
  }

  @override
  String durationMinutesOnly(int minutes) {
    return '${minutes}m';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String exportTitleJoin(String start, String end) {
    return '$start to $end';
  }

  @override
  String exportStageArrival(int day) {
    return 'Day $day · Arrival';
  }

  @override
  String exportStageDeparture(int day) {
    return 'Day $day · Departure';
  }

  @override
  String exportStageHike(int day, int hike) {
    return 'Day $day · Hike $hike';
  }

  @override
  String gpxLegDescription(
    String duration,
    String fitness,
    String distance,
    String ascent,
    String descent,
    String difficulty,
  ) {
    return 'Duration: $duration ($fitness) | Distance: $distance km | Ascent: $ascent m | Descent: $descent m | Difficulty: $difficulty';
  }

  @override
  String get gpxAccessNote =>
      'Computed public transport access walk; short connector segments between stop/hut and trail are excluded.';

  @override
  String gpxOverallDescription(
    String stages,
    String duration,
    String fitness,
    String distance,
    String ascent,
    String descent,
    String difficulty,
  ) {
    return '$stages | Total $duration ($fitness) | $distance km | Ascent $ascent m | Descent $descent m | Max difficulty: $difficulty';
  }

  @override
  String get gpxWaypointPtStop => 'Public Transport Stop';

  @override
  String get gpxWaypointHut => 'Mountain Hut';

  @override
  String stagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stages',
      one: '1 stage',
    );
    return '$_temp0';
  }

  @override
  String hutsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count huts',
      one: '1 hut',
    );
    return '$_temp0';
  }

  @override
  String pdfHeaderSubtitle(
    String stages,
    String huts,
    String fitness,
    String hint,
    String date,
  ) {
    return '$stages · $huts · Pace: $fitness ($hint) · Generated $date';
  }

  @override
  String get pdfStageOverviewTitle => 'Stage-by-Stage Overview';

  @override
  String get pdfUnverifiedFootnote =>
      '* Partial or unclassified swisstopo difficulty on some trail segments.';

  @override
  String get pdfKpiTotalTime => 'TOTAL TIME';

  @override
  String get pdfKpiDistance => 'DISTANCE';

  @override
  String get pdfKpiTotalAscent => 'TOTAL ASCENT';

  @override
  String get pdfKpiTotalDescent => 'TOTAL DESCENT';

  @override
  String get pdfKpiMaxDifficulty => 'MAX DIFFICULTY';

  @override
  String pdfKpiSignpostDuration(String duration) {
    return 'Signpost: $duration';
  }

  @override
  String get pdfKpiCumulativeClimb => 'Cumulative climb';

  @override
  String get pdfKpiCumulativeDrop => 'Cumulative drop';

  @override
  String get pdfAlpineWarningTitle =>
      'Alpine Trail Warning (Alpinwanderweg T4–T6)';

  @override
  String get pdfAlpineWarningBody =>
      'Includes Alpinwanderweg (T4–T6). Check official hut route descriptions, current alpine conditions, and required gear before going.';

  @override
  String get pdfTableStage => 'Stage';

  @override
  String get pdfTableRoute => 'Route';

  @override
  String get pdfTableTime => 'Time';

  @override
  String get pdfTableDist => 'Dist';

  @override
  String get pdfTableAscDesc => 'Asc / Desc';

  @override
  String get pdfTableDifficulty => 'Difficulty';

  @override
  String get pdfTableTotal => 'Total';

  @override
  String pdfRunningHeader(String title) {
    return 'Stage Details · $title';
  }

  @override
  String pdfFooterText(String date) {
    return 'ViaMontana Trip Guide · Generated $date · Always verify trail & weather conditions locally';
  }

  @override
  String pdfPageOf(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String get pdfPtBadge => 'PT';

  @override
  String get pdfRolePtStop => 'PT Stop';

  @override
  String get pdfRoleStartHut => 'Start Hut';

  @override
  String get pdfRoleDestHut => 'Dest Hut';

  @override
  String pdfDurationStd(String duration, String stdDuration) {
    return '$duration (Std: $stdDuration)';
  }

  @override
  String get pdfAccessNote =>
      'Access walk: dashed stop/hut connectors are unverified.';

  @override
  String get pdfAlpineLegNote =>
      'Alpinwanderweg (T4–T6): check official alpine conditions.';

  @override
  String pdfLegMetrics(
    String duration,
    String distance,
    String ascent,
    String descent,
    String altStart,
    String altEnd,
  ) {
    return 'Time: $duration   |   Dist: $distance km   |   Ascent: +$ascent m   |   Descent: -$descent m   |   Alt: $altStart -> $altEnd';
  }

  @override
  String get pdfEndpointsTitle => 'Endpoints & Coordinates (WGS84)';

  @override
  String get pdfElevationProfileTitle => 'Elevation Profile';

  @override
  String pdfElevationMinMax(String min, String max) {
    return 'Min $min m / Max $max m';
  }

  @override
  String pdfElevationStartEnd(String start, String end) {
    return 'Start: $start  ->  End: $end';
  }

  @override
  String pdfElevationTotals(String ascent, String descent) {
    return 'Total Ascent: +$ascent m   Descent: -$descent m';
  }

  @override
  String get pdfElevationOffline => 'Swisstopo profile unavailable offline.';

  @override
  String get pdfNotAvailable => 'n/a';
}
