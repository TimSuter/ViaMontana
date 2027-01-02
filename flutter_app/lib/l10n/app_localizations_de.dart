// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'ViaMontana';

  @override
  String get appTagline => 'Finde deinen Weg durch die Alpen.';

  @override
  String get aboutTooltip => 'Über ViaMontana';

  @override
  String get aboutDescription =>
      'Hütten-zu-Hütten-Tourenplaner für die Schweizer Alpen, entwickelt mit Flutter Material Design 3 und swisstopo-Wanderwegdaten.';

  @override
  String get themeLightTooltip => 'Heller Modus';

  @override
  String get themeDarkTooltip => 'Dunkler Modus';

  @override
  String get languageLabel => 'Sprache';

  @override
  String get mapSourceOsm => 'OSM';

  @override
  String get mapSourceSwisstopo => 'Swisstopo';

  @override
  String get attributionOsm => '© OpenStreetMap-Mitwirkende';

  @override
  String get attributionSwisstopo => '© swisstopo';

  @override
  String get attributionOffline => 'Vektor-Routenkarte (offline)';

  @override
  String get resetViewTooltip => 'Ansicht zurücksetzen';

  @override
  String get loadingHuts => 'Alpenhütten werden geladen…';

  @override
  String get failedToLoadHuts => 'Hütten konnten nicht geladen werden';

  @override
  String failedToLoadRouteData(String error) {
    return 'Routendaten konnten nicht geladen werden: $error';
  }

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get modeBuildTrip => 'Tour planen';

  @override
  String get modeFindItineraries => 'Routen finden';

  @override
  String get startingHutLabel => 'Starthütte';

  @override
  String get searchHutHint => 'Nach einer Berghütte suchen';

  @override
  String get tapHutHint => 'Oder tippe auf ein Hüttensymbol auf der Karte.';

  @override
  String get minHoursLabel => 'Min. Stunden';

  @override
  String get maxHoursLabel => 'Max. Stunden';

  @override
  String get minElevLabel => 'Min. Hm';

  @override
  String get maxElevLabel => 'Max. Hm';

  @override
  String get daysLabel => 'Wandertage (2–10)';

  @override
  String get fitnessLevelLabel => 'Fitnessniveau';

  @override
  String get fitnessLeisurely => 'Gemütlich';

  @override
  String get fitnessRelaxed => 'Entspannt';

  @override
  String get fitnessStandard => 'Standard';

  @override
  String get fitnessFit => 'Fit';

  @override
  String get fitnessFast => 'Schnell';

  @override
  String get fitnessHintLeisurely => '+30% Zeit';

  @override
  String get fitnessHintRelaxed => '+15% Zeit';

  @override
  String get fitnessHintStandard => 'Schweizer Wegweiser-Zeit';

  @override
  String get fitnessHintFit => '−15% Zeit';

  @override
  String get fitnessHintFast => '−25% Zeit';

  @override
  String get maxTrailDifficultyLabel => 'Max. Wegschwierigkeit';

  @override
  String get difficultyWanderweg => 'Wanderweg';

  @override
  String get difficultyBergwanderweg => 'Bergwanderweg';

  @override
  String get difficultyAlpinwanderweg => 'Alpinwanderweg';

  @override
  String get difficultyUnknown => 'Unbekannte Schwierigkeit';

  @override
  String get difficultyUnverified => 'Nicht verifiziert';

  @override
  String get difficultyPartialTooltip =>
      'Einige Wegabschnitte auf dieser Route haben keine offizielle swisstopo-Klassifizierung.';

  @override
  String get difficultyUnknownTooltip =>
      'Die Wegschwierigkeit ist im swisstopo-Datensatz nicht klassifiziert.';

  @override
  String get alpineWarningBanner =>
      'Enthält Alpinwanderweg (T4–T6). Prüfe vor dem Aufbruch die offiziellen Routenbeschreibungen der Hütten, die aktuellen Verhältnisse und die benötigte Ausrüstung.';

  @override
  String get alpineWarningTitle => 'Alpinwanderweg (T4–T6) ausgewählt';

  @override
  String get alpineWarningSacIntro =>
      'Schweizer Wanderwege folgen der SAC-Wanderskala:\n• Wanderweg (T1): gelbe Wanderwege\n• Bergwanderweg (T2–T3): weiss-rot-weisse Bergwanderwege\n• Alpinwanderweg (T4–T6): weiss-blau-weisse Alpinrouten';

  @override
  String get alpineWarningSwisstopoNote =>
      'swisstopo fasst T4 bis T6 zusammen und unterscheidet nicht zwischen T4 und T6. Alpinwanderwege können ausgesetzte, weglose, Kletter- oder Gletscherpassagen enthalten, die alpine Erfahrung und spezielle Ausrüstung erfordern.';

  @override
  String get alpineWarningAdvice =>
      'Prüfe vor jeder Alpinwanderweg-Route stets die offiziellen Routenbeschreibungen der Hütten und die aktuellen Verhältnisse im Gebirge.';

  @override
  String get alpineWarningDontShowAgain => 'Diese Warnung nicht mehr anzeigen';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get alpineWarningConfirm => 'Trotzdem fortfahren';

  @override
  String get updateOptions => 'Optionen aktualisieren';

  @override
  String get reset => 'Zurücksetzen';

  @override
  String get errorMinMaxLimits =>
      'Minimalwerte dürfen Maximalwerte nicht überschreiten.';

  @override
  String get errorArrivalUnavailable => 'Anreiseweg nicht verfügbar.';

  @override
  String errorNoPtExit(String hut) {
    return 'Für $hut ist kein kartierter ÖV-Ausstieg verfügbar. Wähle eine andere Hütte oder wandere weiter.';
  }

  @override
  String get errorSelectStartingHut => 'Wähle zuerst eine Starthütte.';

  @override
  String get builderEmptyPrompt =>
      'Wähle eine Starthütte, um automatisch vom öffentlichen Verkehr aus zu starten und erreichbare Hütten Tag für Tag zu entdecken.';

  @override
  String get yourTrip => 'Deine Tour';

  @override
  String get yourCompletedTrip => 'Deine fertige Tour';

  @override
  String get arrivalUnavailableNote =>
      'Anreiseweg nicht verfügbar; die Gesamtwerte beginnen bei der ersten Hütte.';

  @override
  String totalSummary(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return 'Gesamt: $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get tripDetails => 'Tourdetails';

  @override
  String get tripCompletePrompt =>
      'Tour abgeschlossen. Nutze unten Rückgängig, um weiter zu planen.';

  @override
  String nextHutFrom(String hut) {
    return 'Nächste Hütte ab $hut';
  }

  @override
  String get nextHutHint =>
      'Klicke auf eine Route auf der Karte oder wähle unten eine Hütte. Gestrichelte Routen liegen ausserhalb deiner Limits.';

  @override
  String noNextHutsWithDifficulty(String difficulty) {
    return 'Keine weiteren Etappen innerhalb $difficulty verfügbar. Gehe zurück, passe die max. Wegschwierigkeit an oder beende die Tour per ÖV.';
  }

  @override
  String get noNextHutsGeneric =>
      'Keine weiteren Etappen verfügbar. Gehe zurück oder beende die Tour per ÖV.';

  @override
  String get outsideLimits => 'Ausserhalb Limits';

  @override
  String get addHike => 'Etappe hinzufügen';

  @override
  String hoverDuration(String duration, String distance) {
    return 'Dauer: $duration · $distance km';
  }

  @override
  String hoverElevation(String ascent, String descent) {
    return 'Höhenmeter: ↑ $ascent m  ↓ $descent m';
  }

  @override
  String get hoverClickToAdd => 'Klicken, um diese Etappe hinzuzufügen';

  @override
  String get legLabelArrival => 'Anreise';

  @override
  String get legLabelDeparture => 'Abreise';

  @override
  String legLabelHike(int number) {
    return 'Etappe $number';
  }

  @override
  String legDetailStats(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return '$duration · $distance km · Aufstieg $ascent m · Abstieg $descent m';
  }

  @override
  String get accessLegDisclaimer =>
      'Berechneter Zustieg/Abstieg. Gestrichelte Verbindungen zum Weg sind nicht verifiziert und nicht in den Gesamtwerten enthalten.';

  @override
  String get undo => 'Rückgängig';

  @override
  String get finishViaPt => 'Mit ÖV beenden';

  @override
  String get startNewTrip => 'Neue Tour starten';

  @override
  String get searchRoutes => 'Routen suchen';

  @override
  String searchOptionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Optionen',
      one: '1 Option',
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
      other: '$days Tage',
      one: '1 Tag',
    );
    return '$_temp0 · $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get downloadGpx => 'GPX herunterladen';

  @override
  String get exportingGpx => 'Exportiere…';

  @override
  String get downloadPdf => 'PDF herunterladen';

  @override
  String get buildingPdf => 'Erstelle…';

  @override
  String downloadedFile(String filename) {
    return '$filename heruntergeladen';
  }

  @override
  String gpxExportFailed(String error) {
    return 'GPX-Export fehlgeschlagen: $error';
  }

  @override
  String pdfExportFailed(String error) {
    return 'PDF-Export fehlgeschlagen: $error';
  }

  @override
  String ptStopTooltip(String name) {
    return 'ÖV-Haltestelle: $name';
  }

  @override
  String durationHoursOnly(int hours) {
    return '$hours Std.';
  }

  @override
  String durationMinutesOnly(int minutes) {
    return '$minutes Min.';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours Std. $minutes Min.';
  }

  @override
  String exportTitleJoin(String start, String end) {
    return '$start bis $end';
  }

  @override
  String exportStageArrival(int day) {
    return 'Tag $day · Anreise';
  }

  @override
  String exportStageDeparture(int day) {
    return 'Tag $day · Abreise';
  }

  @override
  String exportStageHike(int day, int hike) {
    return 'Tag $day · Etappe $hike';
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
    return 'Dauer: $duration ($fitness) | Distanz: $distance km | Aufstieg: $ascent m | Abstieg: $descent m | Schwierigkeit: $difficulty';
  }

  @override
  String get gpxAccessNote =>
      'Berechneter ÖV-Zustieg/Abstieg; kurze Verbindungsstücke zwischen Haltestelle/Hütte und Weg sind ausgeschlossen.';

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
    return '$stages | Gesamt $duration ($fitness) | $distance km | Aufstieg $ascent m | Abstieg $descent m | Max. Schwierigkeit: $difficulty';
  }

  @override
  String get gpxWaypointPtStop => 'ÖV-Haltestelle';

  @override
  String get gpxWaypointHut => 'Berghütte';

  @override
  String stagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Etappen',
      one: '1 Etappe',
    );
    return '$_temp0';
  }

  @override
  String hutsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Hütten',
      one: '1 Hütte',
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
    return '$stages · $huts · Tempo: $fitness ($hint) · Erstellt $date';
  }

  @override
  String get pdfStageOverviewTitle => 'Etappenübersicht';

  @override
  String get pdfUnverifiedFootnote =>
      '* Teilweise oder nicht klassifizierte swisstopo-Schwierigkeit auf einzelnen Abschnitten.';

  @override
  String get pdfKpiTotalTime => 'GESAMTZEIT';

  @override
  String get pdfKpiDistance => 'DISTANZ';

  @override
  String get pdfKpiTotalAscent => 'AUFSTIEG GESAMT';

  @override
  String get pdfKpiTotalDescent => 'ABSTIEG GESAMT';

  @override
  String get pdfKpiMaxDifficulty => 'MAX. SCHWIERIGKEIT';

  @override
  String pdfKpiSignpostDuration(String duration) {
    return 'Wegweiser: $duration';
  }

  @override
  String get pdfKpiCumulativeClimb => 'Kumulierter Aufstieg';

  @override
  String get pdfKpiCumulativeDrop => 'Kumulierter Abstieg';

  @override
  String get pdfAlpineWarningTitle => 'Alpinwarnung (Alpinwanderweg T4–T6)';

  @override
  String get pdfAlpineWarningBody =>
      'Enthält Alpinwanderweg (T4–T6). Prüfe die offiziellen Routenbeschreibungen der Hütten, die aktuellen Verhältnisse und die benötigte Ausrüstung.';

  @override
  String get pdfTableStage => 'Etappe';

  @override
  String get pdfTableRoute => 'Route';

  @override
  String get pdfTableTime => 'Zeit';

  @override
  String get pdfTableDist => 'Dist.';

  @override
  String get pdfTableAscDesc => 'Auf / Ab';

  @override
  String get pdfTableDifficulty => 'Schwierigkeit';

  @override
  String get pdfTableTotal => 'Gesamt';

  @override
  String pdfRunningHeader(String title) {
    return 'Etappendetails · $title';
  }

  @override
  String pdfFooterText(String date) {
    return 'ViaMontana Tourenführer · Erstellt $date · Weg- und Wetterverhältnisse stets lokal prüfen';
  }

  @override
  String pdfPageOf(int page, int total) {
    return 'Seite $page von $total';
  }

  @override
  String get pdfPtBadge => 'ÖV';

  @override
  String get pdfRolePtStop => 'ÖV-Halt';

  @override
  String get pdfRoleStartHut => 'Starthütte';

  @override
  String get pdfRoleDestHut => 'Zielhütte';

  @override
  String pdfDurationStd(String duration, String stdDuration) {
    return '$duration (Std.: $stdDuration)';
  }

  @override
  String get pdfAccessNote =>
      'Zustieg/Abstieg: gestrichelte Verbindungen sind nicht verifiziert.';

  @override
  String get pdfAlpineLegNote =>
      'Alpinwanderweg (T4–T6): aktuelle Verhältnisse prüfen.';

  @override
  String pdfLegMetrics(
    String duration,
    String distance,
    String ascent,
    String descent,
    String altStart,
    String altEnd,
  ) {
    return 'Zeit: $duration   |   Dist.: $distance km   |   Aufstieg: +$ascent m   |   Abstieg: -$descent m   |   Höhe: $altStart -> $altEnd';
  }

  @override
  String get pdfEndpointsTitle => 'Endpunkte & Koordinaten (WGS84)';

  @override
  String get pdfElevationProfileTitle => 'Höhenprofil';

  @override
  String pdfElevationMinMax(String min, String max) {
    return 'Min. $min m / Max. $max m';
  }

  @override
  String pdfElevationStartEnd(String start, String end) {
    return 'Start: $start  ->  Ziel: $end';
  }

  @override
  String pdfElevationTotals(String ascent, String descent) {
    return 'Aufstieg gesamt: +$ascent m   Abstieg: -$descent m';
  }

  @override
  String get pdfElevationOffline =>
      'swisstopo-Höhenprofil offline nicht verfügbar.';

  @override
  String get pdfNotAvailable => 'k. A.';
}
