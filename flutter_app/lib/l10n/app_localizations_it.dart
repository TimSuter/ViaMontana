// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'ViaMontana';

  @override
  String get appTagline => 'Trova la tua via attraverso le Alpi.';

  @override
  String get aboutTooltip => 'Informazioni su ViaMontana';

  @override
  String get aboutDescription =>
      'Pianificatore di escursioni da capanna a capanna nelle Alpi svizzere, realizzato con Flutter Material Design 3 e dati swisstopo.';

  @override
  String get themeLightTooltip => 'Modalità chiara';

  @override
  String get themeDarkTooltip => 'Modalità scura';

  @override
  String get languageLabel => 'Lingua';

  @override
  String get mapSourceOsm => 'OSM';

  @override
  String get mapSourceSwisstopo => 'Swisstopo';

  @override
  String get attributionOsm => '© Collaboratori OpenStreetMap';

  @override
  String get attributionSwisstopo => '© swisstopo';

  @override
  String get attributionOffline => 'Mappa vettoriale (offline)';

  @override
  String get resetViewTooltip => 'Reimposta vista';

  @override
  String get loadingHuts => 'Caricamento capanne alpine…';

  @override
  String get failedToLoadHuts => 'Impossibile caricare le capanne';

  @override
  String failedToLoadRouteData(String error) {
    return 'Impossibile caricare i dati del percorso: $error';
  }

  @override
  String get retry => 'Riprova';

  @override
  String get modeBuildTrip => 'Crea tour';

  @override
  String get modeFindItineraries => 'Trova itinerari';

  @override
  String get startingHutLabel => 'Capanna di partenza';

  @override
  String get searchHutHint => 'Cerca una capanna alpina';

  @override
  String get tapHutHint => 'Oppure tocca un simbolo di capanna sulla mappa.';

  @override
  String get minHoursLabel => 'Ore min.';

  @override
  String get maxHoursLabel => 'Ore max.';

  @override
  String get minElevLabel => 'Disl. min. (m)';

  @override
  String get maxElevLabel => 'Disl. max. (m)';

  @override
  String get daysLabel => 'Giorni di escursione (2–10)';

  @override
  String get fitnessLevelLabel => 'Livello di allenamento';

  @override
  String get fitnessLeisurely => 'Comodo';

  @override
  String get fitnessRelaxed => 'Rilassato';

  @override
  String get fitnessStandard => 'Standard';

  @override
  String get fitnessFit => 'Allenato';

  @override
  String get fitnessFast => 'Veloce';

  @override
  String get fitnessHintLeisurely => '+30% tempo';

  @override
  String get fitnessHintRelaxed => '+15% tempo';

  @override
  String get fitnessHintStandard => 'Passo segnaletica svizzera';

  @override
  String get fitnessHintFit => '−15% tempo';

  @override
  String get fitnessHintFast => '−25% tempo';

  @override
  String get maxTrailDifficultyLabel => 'Difficoltà max. sentiero';

  @override
  String get difficultyWanderweg => 'Sentiero escursionistico';

  @override
  String get difficultyBergwanderweg => 'Sentiero escursionistico di montagna';

  @override
  String get difficultyAlpinwanderweg => 'Sentiero escursionistico alpino';

  @override
  String get difficultyUnknown => 'Difficoltà sconosciuta';

  @override
  String get difficultyUnverified => 'Non verificato';

  @override
  String get difficultyPartialTooltip =>
      'Alcuni tratti di questo percorso non hanno una classificazione ufficiale swisstopo.';

  @override
  String get difficultyUnknownTooltip =>
      'La difficoltà del sentiero non è classificata nei dati swisstopo.';

  @override
  String get alpineWarningBanner =>
      'Include un sentiero escursionistico alpino (T4–T6). Controlla le descrizioni ufficiali delle capanne, le condizioni alpine attuali e l\'attrezzatura richiesta prima di partire.';

  @override
  String get alpineWarningTitle => 'Sentiero alpino (T4–T6) selezionato';

  @override
  String get alpineWarningSacIntro =>
      'I sentieri svizzeri seguono la scala CAS:\n• Sentiero escursionistico (T1): segnavia gialli\n• Sentiero escursionistico di montagna (T2–T3): segnavia bianco-rosso-bianco\n• Sentiero escursionistico alpino (T4–T6): segnavia bianco-blu-bianco';

  @override
  String get alpineWarningSwisstopoNote =>
      'I dati swisstopo raggruppano T4 e T6 senza distinguerli. I percorsi alpini possono includere tratti esposti, senza sentiero, di arrampicata o su ghiacciaio che richiedono esperienza alpina e attrezzatura specifica.';

  @override
  String get alpineWarningAdvice =>
      'Prima di considerare qualsiasi percorso alpino, controlla sempre le descrizioni ufficiali delle capanne e le condizioni alpine attuali.';

  @override
  String get alpineWarningDontShowAgain => 'Non mostrare più questo avviso';

  @override
  String get cancel => 'Annulla';

  @override
  String get alpineWarningConfirm => 'Continua comunque';

  @override
  String get updateOptions => 'Aggiorna opzioni';

  @override
  String get reset => 'Reimposta';

  @override
  String get errorMinMaxLimits =>
      'I limiti minimi non devono superare i limiti massimi.';

  @override
  String get errorArrivalUnavailable => 'Avvicinamento non disponibile.';

  @override
  String errorNoPtExit(String hut) {
    return 'Nessun collegamento con i trasporti pubblici mappato per $hut. Scegli un\'altra capanna o continua l\'escursione.';
  }

  @override
  String get errorSelectStartingHut =>
      'Seleziona prima una capanna di partenza.';

  @override
  String get builderEmptyPrompt =>
      'Scegli una capanna di partenza per iniziare automaticamente dai trasporti pubblici ed esplorare le capanne raggiungibili giorno per giorno.';

  @override
  String get yourTrip => 'Il tuo tour';

  @override
  String get yourCompletedTrip => 'Il tuo tour completato';

  @override
  String get arrivalUnavailableNote =>
      'Avvicinamento non disponibile; i totali partono dalla prima capanna.';

  @override
  String totalSummary(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return 'Totale: $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get tripDetails => 'Dettagli del tour';

  @override
  String get tripCompletePrompt =>
      'Tour completato. Usa Annulla qui sotto per continuare a pianificare.';

  @override
  String nextHutFrom(String hut) {
    return 'Prossima capanna da $hut';
  }

  @override
  String get nextHutHint =>
      'Clicca su un percorso sulla mappa o seleziona una capanna qui sotto. I tracciati tratteggiati superano i tuoi limiti.';

  @override
  String noNextHutsWithDifficulty(String difficulty) {
    return 'Nessuna tappa successiva disponibile entro $difficulty. Torna indietro, modifica la difficoltà massima o termina con i trasporti pubblici.';
  }

  @override
  String get noNextHutsGeneric =>
      'Nessuna tappa successiva disponibile. Torna indietro o termina con i trasporti pubblici.';

  @override
  String get outsideLimits => 'Fuori limiti';

  @override
  String get addHike => 'Aggiungi tappa';

  @override
  String hoverDuration(String duration, String distance) {
    return 'Durata: $duration · $distance km';
  }

  @override
  String hoverElevation(String ascent, String descent) {
    return 'Dislivello: ↑ $ascent m  ↓ $descent m';
  }

  @override
  String get hoverClickToAdd => 'Clicca per aggiungere questa tappa';

  @override
  String get legLabelArrival => 'Arrivo';

  @override
  String get legLabelDeparture => 'Partenza';

  @override
  String legLabelHike(int number) {
    return 'Tappa $number';
  }

  @override
  String legDetailStats(
    String duration,
    String distance,
    String ascent,
    String descent,
  ) {
    return '$duration · $distance km · Salita $ascent m · Discesa $descent m';
  }

  @override
  String get accessLegDisclaimer =>
      'Tratto di accesso calcolato. I collegamenti tratteggiati al sentiero non sono verificati e sono esclusi dai totali.';

  @override
  String get undo => 'Annulla';

  @override
  String get finishViaPt => 'Termina con i TP';

  @override
  String get startNewTrip => 'Inizia un nuovo tour';

  @override
  String get searchRoutes => 'Cerca percorsi';

  @override
  String searchOptionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count opzioni',
      one: '1 opzione',
    );
    return '$_temp0';
  }

  @override
  String optionLabel(int number) {
    return 'Opzione $number';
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
      other: '$days giorni',
      one: '1 giorno',
    );
    return '$_temp0 · $duration · $distance km · ↑ $ascent m · ↓ $descent m';
  }

  @override
  String get downloadGpx => 'Scarica GPX';

  @override
  String get exportingGpx => 'Esportazione…';

  @override
  String get downloadPdf => 'Scarica PDF';

  @override
  String get buildingPdf => 'Creazione…';

  @override
  String downloadedFile(String filename) {
    return '$filename scaricato';
  }

  @override
  String gpxExportFailed(String error) {
    return 'Esportazione GPX non riuscita: $error';
  }

  @override
  String pdfExportFailed(String error) {
    return 'Esportazione PDF non riuscita: $error';
  }

  @override
  String ptStopTooltip(String name) {
    return 'Trasporti pubblici: $name';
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
    return '$start a $end';
  }

  @override
  String exportStageArrival(int day) {
    return 'Giorno $day · Arrivo';
  }

  @override
  String exportStageDeparture(int day) {
    return 'Giorno $day · Partenza';
  }

  @override
  String exportStageHike(int day, int hike) {
    return 'Giorno $day · Tappa $hike';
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
    return 'Durata: $duration ($fitness) | Distanza: $distance km | Salita: $ascent m | Discesa: $descent m | Difficoltà: $difficulty';
  }

  @override
  String get gpxAccessNote =>
      'Tratto di accesso TP calcolato; i brevi collegamenti tra fermata/capanna e sentiero sono esclusi.';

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
    return '$stages | Totale $duration ($fitness) | $distance km | Salita $ascent m | Discesa $descent m | Difficoltà max.: $difficulty';
  }

  @override
  String get gpxWaypointPtStop => 'Fermata dei trasporti pubblici';

  @override
  String get gpxWaypointHut => 'Capanna alpina';

  @override
  String stagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tappe',
      one: '1 tappa',
    );
    return '$_temp0';
  }

  @override
  String hutsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count capanne',
      one: '1 capanna',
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
    return '$stages · $huts · Passo: $fitness ($hint) · Generato il $date';
  }

  @override
  String get pdfStageOverviewTitle => 'Panoramica delle tappe';

  @override
  String get pdfUnverifiedFootnote =>
      '* Difficoltà swisstopo parziale o non classificata su alcuni tratti.';

  @override
  String get pdfKpiTotalTime => 'TEMPO TOTALE';

  @override
  String get pdfKpiDistance => 'DISTANZA';

  @override
  String get pdfKpiTotalAscent => 'SALITA TOTALE';

  @override
  String get pdfKpiTotalDescent => 'DISCESA TOTALE';

  @override
  String get pdfKpiMaxDifficulty => 'DIFFICOLTÀ MAX.';

  @override
  String pdfKpiSignpostDuration(String duration) {
    return 'Segnaletica: $duration';
  }

  @override
  String get pdfKpiCumulativeClimb => 'Salita cumulativa';

  @override
  String get pdfKpiCumulativeDrop => 'Discesa cumulativa';

  @override
  String get pdfAlpineWarningTitle => 'Avviso alpino (Sentiero alpino T4–T6)';

  @override
  String get pdfAlpineWarningBody =>
      'Include un sentiero escursionistico alpino (T4–T6). Controlla le descrizioni ufficiali delle capanne, le condizioni alpine attuali e l\'attrezzatura richiesta.';

  @override
  String get pdfTableStage => 'Tappa';

  @override
  String get pdfTableRoute => 'Percorso';

  @override
  String get pdfTableTime => 'Tempo';

  @override
  String get pdfTableDist => 'Dist.';

  @override
  String get pdfTableAscDesc => 'Sal. / Disc.';

  @override
  String get pdfTableDifficulty => 'Difficoltà';

  @override
  String get pdfTableTotal => 'Totale';

  @override
  String pdfRunningHeader(String title) {
    return 'Dettagli delle tappe · $title';
  }

  @override
  String pdfFooterText(String date) {
    return 'Guida ViaMontana · Generato il $date · Verifica sempre le condizioni locali e meteo';
  }

  @override
  String pdfPageOf(int page, int total) {
    return 'Pagina $page di $total';
  }

  @override
  String get pdfPtBadge => 'TP';

  @override
  String get pdfRolePtStop => 'Fermata TP';

  @override
  String get pdfRoleStartHut => 'Partenza';

  @override
  String get pdfRoleDestHut => 'Arrivo';

  @override
  String pdfDurationStd(String duration, String stdDuration) {
    return '$duration (Std.: $stdDuration)';
  }

  @override
  String get pdfAccessNote =>
      'Accesso: i collegamenti tratteggiati non sono verificati.';

  @override
  String get pdfAlpineLegNote =>
      'Sentiero alpino (T4–T6): verifica le condizioni.';

  @override
  String pdfLegMetrics(
    String duration,
    String distance,
    String ascent,
    String descent,
    String altStart,
    String altEnd,
  ) {
    return 'Tempo: $duration   |   Dist.: $distance km   |   Salita: +$ascent m   |   Discesa: -$descent m   |   Quota: $altStart -> $altEnd';
  }

  @override
  String get pdfEndpointsTitle => 'Estremi e coordinate (WGS84)';

  @override
  String get pdfElevationProfileTitle => 'Profilo altimetrico';

  @override
  String pdfElevationMinMax(String min, String max) {
    return 'Min. $min m / Max. $max m';
  }

  @override
  String pdfElevationStartEnd(String start, String end) {
    return 'Partenza: $start  ->  Arrivo: $end';
  }

  @override
  String pdfElevationTotals(String ascent, String descent) {
    return 'Salita totale: +$ascent m   Discesa: -$descent m';
  }

  @override
  String get pdfElevationOffline =>
      'Profilo swisstopo non disponibile offline.';

  @override
  String get pdfNotAvailable => 'n. d.';
}
