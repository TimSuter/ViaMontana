// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'ViaMontana';

  @override
  String get appTagline => 'Trouvez votre chemin à travers les Alpes.';

  @override
  String get aboutTooltip => 'À propos de ViaMontana';

  @override
  String get aboutDescription =>
      'Planificateur de randonnées de cabane en cabane dans les Alpes suisses, conçu avec Flutter Material Design 3 et les données swisstopo.';

  @override
  String get themeLightTooltip => 'Mode clair';

  @override
  String get themeDarkTooltip => 'Mode sombre';

  @override
  String get languageLabel => 'Langue';

  @override
  String get mapSourceOsm => 'OSM';

  @override
  String get mapSourceSwisstopo => 'Swisstopo';

  @override
  String get attributionOsm => '© Contributeurs OpenStreetMap';

  @override
  String get attributionSwisstopo => '© swisstopo';

  @override
  String get attributionOffline => 'Carte vectorielle (hors ligne)';

  @override
  String get resetViewTooltip => 'Réinitialiser la vue';

  @override
  String get loadingHuts => 'Chargement des cabanes alpines…';

  @override
  String get failedToLoadHuts => 'Échec du chargement des cabanes';

  @override
  String failedToLoadRouteData(String error) {
    return 'Échec du chargement des données d\'itinéraire : $error';
  }

  @override
  String get retry => 'Réessayer';

  @override
  String get modeBuildTrip => 'Créer un circuit';

  @override
  String get modeFindItineraries => 'Trouver des itinéraires';

  @override
  String get startingHutLabel => 'Cabane de départ';

  @override
  String get searchHutHint => 'Rechercher une cabane de montagne';

  @override
  String get tapHutHint => 'Ou touchez un symbole de cabane sur la carte.';

  @override
  String get minHoursLabel => 'Heures min.';

  @override
  String get maxHoursLabel => 'Heures max.';

  @override
  String get minElevLabel => 'Déniv. min. (m)';

  @override
  String get maxElevLabel => 'Déniv. max. (m)';

  @override
  String get daysLabel => 'Jours de randonnée (2–10)';

  @override
  String get fitnessLevelLabel => 'Niveau de forme';

  @override
  String get fitnessLeisurely => 'Tranquille';

  @override
  String get fitnessRelaxed => 'Détendu';

  @override
  String get fitnessStandard => 'Standard';

  @override
  String get fitnessFit => 'En forme';

  @override
  String get fitnessFast => 'Rapide';

  @override
  String get fitnessHintLeisurely => '+30% de temps';

  @override
  String get fitnessHintRelaxed => '+15% de temps';

  @override
  String get fitnessHintStandard => 'Allure des indicateurs suisses';

  @override
  String get fitnessHintFit => '−15% de temps';

  @override
  String get fitnessHintFast => '−25% de temps';

  @override
  String get maxTrailDifficultyLabel => 'Difficulté max. du sentier';

  @override
  String get difficultyWanderweg => 'Chemin de randonnée';

  @override
  String get difficultyBergwanderweg => 'Chemin de randonnée de montagne';

  @override
  String get difficultyAlpinwanderweg => 'Chemin de randonnée alpine';

  @override
  String get difficultyUnknown => 'Difficulté inconnue';

  @override
  String get difficultyUnverified => 'Non vérifié';

  @override
  String get difficultyPartialTooltip =>
      'Certains tronçons de cet itinéraire ne disposent pas d\'une classification officielle swisstopo.';

  @override
  String get difficultyUnknownTooltip =>
      'La difficulté du sentier n\'est pas classifiée dans les données swisstopo.';

  @override
  String get alpineWarningBanner =>
      'Inclut un chemin de randonnée alpine (T4–T6). Consultez les descriptions officielles des cabanes, les conditions alpines actuelles et l\'équipement requis avant de partir.';

  @override
  String get alpineWarningTitle => 'Randonnée alpine (T4–T6) sélectionnée';

  @override
  String get alpineWarningSacIntro =>
      'Les sentiers de randonnée suisses suivent l\'échelle CAS :\n• Chemin de randonnée (T1) : balisage jaune\n• Chemin de randonnée de montagne (T2–T3) : balisage blanc-rouge-blanc\n• Chemin de randonnée alpine (T4–T6) : balisage blanc-bleu-blanc';

  @override
  String get alpineWarningSwisstopoNote =>
      'Les données swisstopo regroupent T4 à T6 sans distinguer T4 de T6. Les itinéraires alpins peuvent comporter des passages exposés, hors sentier, d\'escalade ou glaciaires exigeant de l\'expérience et un équipement spécifique.';

  @override
  String get alpineWarningAdvice =>
      'Avant d\'envisager un itinéraire de randonnée alpine, vérifiez toujours les descriptions officielles des cabanes et les conditions alpines actuelles.';

  @override
  String get alpineWarningDontShowAgain => 'Ne plus afficher cet avertissement';

  @override
  String get cancel => 'Annuler';

  @override
  String get alpineWarningConfirm => 'Continuer quand même';

  @override
  String get updateOptions => 'Mettre à jour';

  @override
  String get reset => 'Réinitialiser';

  @override
  String get errorMinMaxLimits =>
      'Les limites minimales ne doivent pas dépasser les limites maximales.';

  @override
  String get errorArrivalUnavailable => 'Marche d\'approche indisponible.';

  @override
  String errorNoPtExit(String hut) {
    return 'Aucun accès en transports publics n\'est cartographié pour $hut. Choisissez une autre cabane ou poursuivez la randonnée.';
  }

  @override
  String get errorSelectStartingHut =>
      'Sélectionnez d\'abord une cabane de départ.';

  @override
  String get builderEmptyPrompt =>
      'Choisissez une cabane de départ pour commencer automatiquement depuis les transports publics et explorer les cabanes accessibles jour après jour.';

  @override
  String get yourTrip => 'Votre circuit';

  @override
  String get yourCompletedTrip => 'Votre circuit terminé';

  @override
  String get arrivalUnavailableNote =>
      'Marche d\'approche indisponible ; les totaux commencent à la première cabane.';

  @override
  String totalSummary(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return 'Total : $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get tripDetails => 'Détails du circuit';

  @override
  String get tripCompletePrompt =>
      'Circuit terminé. Utilisez Annuler ci-dessous pour poursuivre la planification.';

  @override
  String nextHutFrom(String hut) {
    return 'Cabane suivante depuis $hut';
  }

  @override
  String get nextHutHint =>
      'Cliquez sur un itinéraire sur la carte ou sélectionnez une cabane ci-dessous. Les tracés pointillés dépassent vos limites.';

  @override
  String noNextHutsWithDifficulty(String difficulty) {
    return 'Aucune étape suivante disponible dans la limite $difficulty. Annulez, ajustez la difficulté maximale ou terminez en transports publics.';
  }

  @override
  String get noNextHutsGeneric =>
      'Aucune étape suivante disponible. Annulez ou terminez en transports publics.';

  @override
  String get outsideLimits => 'Hors limites';

  @override
  String get addHike => 'Ajouter l\'étape';

  @override
  String hoverDuration(String duration, String distance) {
    return 'Durée : $duration · $distance km';
  }

  @override
  String hoverElevation(String ascent, String descent) {
    return 'Dénivelé : ↑ $ascent m  ↓ $descent m';
  }

  @override
  String get hoverClickToAdd => 'Cliquer pour ajouter cette étape';

  @override
  String get legLabelArrival => 'Arrivée';

  @override
  String get legLabelDeparture => 'Départ';

  @override
  String legLabelHike(int number) {
    return 'Étape $number';
  }

  @override
  String legDetailStats(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return '$duration · $distance km · Montée $ascent m · Descente $descent m';
  }

  @override
  String get accessLegDisclaimer =>
      'Marche d\'accès calculée. Les liaisons en pointillés vers le sentier ne sont pas vérifiées et sont exclues des totaux.';

  @override
  String get undo => 'Annuler';

  @override
  String get finishViaPt => 'Terminer en transports publics';

  @override
  String get startNewTrip => 'Nouveau circuit';

  @override
  String get searchRoutes => 'Rechercher';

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
      other: '$days jours',
      one: '1 jour',
    );
    return '$_temp0 · $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get downloadGpx => 'Télécharger GPX';

  @override
  String get exportingGpx => 'Export…';

  @override
  String get downloadPdf => 'Télécharger PDF';

  @override
  String get buildingPdf => 'Création…';

  @override
  String downloadedFile(String filename) {
    return '$filename téléchargé';
  }

  @override
  String gpxExportFailed(String error) {
    return 'Échec de l\'export GPX : $error';
  }

  @override
  String pdfExportFailed(String error) {
    return 'Échec de l\'export PDF : $error';
  }

  @override
  String ptStopTooltip(String name) {
    return 'Transports publics : $name';
  }

  @override
  String durationHoursOnly(int hours) {
    return '$hours h';
  }

  @override
  String durationMinutesOnly(int minutes) {
    return '$minutes min';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String exportTitleJoin(String start, String end) {
    return '$start à $end';
  }

  @override
  String exportStageArrival(int day) {
    return 'Jour $day · Arrivée';
  }

  @override
  String exportStageDeparture(int day) {
    return 'Jour $day · Départ';
  }

  @override
  String exportStageHike(int day, int hike) {
    return 'Jour $day · Étape $hike';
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
    return 'Durée : $duration ($fitness) | Distance : $distance km | Montée : $ascent m | Descente : $descent m | Difficulté : $difficulty';
  }

  @override
  String get gpxAccessNote =>
      'Marche d\'accès TP calculée ; les courts tronçons de liaison entre arrêt/cabane et sentier sont exclus.';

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
    return '$stages | Total $duration ($fitness) | $distance km | Montée $ascent m | Descente $descent m | Difficulté max. : $difficulty';
  }

  @override
  String get gpxWaypointPtStop => 'Arrêt de transports publics';

  @override
  String get gpxWaypointHut => 'Cabane de montagne';

  @override
  String stagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count étapes',
      one: '1 étape',
    );
    return '$_temp0';
  }

  @override
  String hutsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cabanes',
      one: '1 cabane',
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
    return '$stages · $huts · Allure : $fitness ($hint) · Généré le $date';
  }

  @override
  String get pdfStageOverviewTitle => 'Aperçu par étape';

  @override
  String get pdfUnverifiedFootnote =>
      '* Difficulté swisstopo partielle ou non classifiée sur certains tronçons.';

  @override
  String get pdfKpiTotalTime => 'TEMPS TOTAL';

  @override
  String get pdfKpiDistance => 'DISTANCE';

  @override
  String get pdfKpiTotalAscent => 'MONTÉE TOTALE';

  @override
  String get pdfKpiTotalDescent => 'DESCENTE TOTALE';

  @override
  String get pdfKpiMaxDifficulty => 'DIFFICULTÉ MAX.';

  @override
  String pdfKpiSignpostDuration(String duration) {
    return 'Indicateur : $duration';
  }

  @override
  String get pdfKpiCumulativeClimb => 'Montée cumulée';

  @override
  String get pdfKpiCumulativeDrop => 'Descente cumulée';

  @override
  String get pdfAlpineWarningTitle =>
      'Avertissement alpin (Randonnée alpine T4–T6)';

  @override
  String get pdfAlpineWarningBody =>
      'Inclut un chemin de randonnée alpine (T4–T6). Vérifiez les descriptions officielles des cabanes, les conditions alpines actuelles et l\'équipement requis.';

  @override
  String get pdfTableStage => 'Étape';

  @override
  String get pdfTableRoute => 'Itinéraire';

  @override
  String get pdfTableTime => 'Durée';

  @override
  String get pdfTableDist => 'Dist.';

  @override
  String get pdfTableAscDesc => 'Mont. / Desc.';

  @override
  String get pdfTableDifficulty => 'Difficulté';

  @override
  String get pdfTableTotal => 'Total';

  @override
  String pdfRunningHeader(String title) {
    return 'Détails des étapes · $title';
  }

  @override
  String pdfFooterText(String date) {
    return 'Guide ViaMontana · Généré le $date · Vérifiez toujours les conditions locales et la météo';
  }

  @override
  String pdfPageOf(int page, int total) {
    return 'Page $page sur $total';
  }

  @override
  String get pdfPtBadge => 'TP';

  @override
  String get pdfRolePtStop => 'Arrêt TP';

  @override
  String get pdfRoleStartHut => 'Départ';

  @override
  String get pdfRoleDestHut => 'Arrivée';

  @override
  String pdfDurationStd(String duration, String stdDuration) {
    return '$duration (Std. : $stdDuration)';
  }

  @override
  String get pdfAccessNote =>
      'Marche d\'accès : les liaisons en pointillés ne sont pas vérifiées.';

  @override
  String get pdfAlpineLegNote =>
      'Randonnée alpine (T4–T6) : vérifier les conditions.';

  @override
  String pdfLegMetrics(
    String duration,
    String distance,
    String ascent,
    String descent,
    String altStart,
    String altEnd,
  ) {
    return 'Durée : $duration   |   Dist. : $distance km   |   Montée : +$ascent m   |   Descente : -$descent m   |   Alt. : $altStart -> $altEnd';
  }

  @override
  String get pdfEndpointsTitle => 'Points d\'étape & Coordonnées (WGS84)';

  @override
  String get pdfElevationProfileTitle => 'Profil d\'altitude';

  @override
  String pdfElevationMinMax(String min, String max) {
    return 'Min. $min m / Max. $max m';
  }

  @override
  String pdfElevationStartEnd(String start, String end) {
    return 'Départ : $start  ->  Arrivée : $end';
  }

  @override
  String pdfElevationTotals(String ascent, String descent) {
    return 'Montée totale : +$ascent m   Descente : -$descent m';
  }

  @override
  String get pdfElevationOffline => 'Profil swisstopo indisponible hors ligne.';

  @override
  String get pdfNotAvailable => 'n. d.';
}
