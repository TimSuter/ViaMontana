import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_it.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('fr'),
    Locale('it'),
  ];

  /// Application title
  ///
  /// In en, this message translates to:
  /// **'ViaMontana'**
  String get appTitle;

  /// Subtitle shown in the app bar
  ///
  /// In en, this message translates to:
  /// **'Find your way through the Alps.'**
  String get appTagline;

  /// Tooltip for the info/about button
  ///
  /// In en, this message translates to:
  /// **'About ViaMontana'**
  String get aboutTooltip;

  /// Description in the About dialog
  ///
  /// In en, this message translates to:
  /// **'Hut-to-hut Alpine hiking planner built with Flutter Material Design 3 and powered by swisstopo trail data.'**
  String get aboutDescription;

  /// No description provided for @themeLightTooltip.
  ///
  /// In en, this message translates to:
  /// **'Light mode'**
  String get themeLightTooltip;

  /// No description provided for @themeDarkTooltip.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get themeDarkTooltip;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;

  /// No description provided for @mapSourceOsm.
  ///
  /// In en, this message translates to:
  /// **'OSM'**
  String get mapSourceOsm;

  /// No description provided for @mapSourceSwisstopo.
  ///
  /// In en, this message translates to:
  /// **'Swisstopo'**
  String get mapSourceSwisstopo;

  /// No description provided for @attributionOsm.
  ///
  /// In en, this message translates to:
  /// **'© OpenStreetMap contributors'**
  String get attributionOsm;

  /// No description provided for @attributionSwisstopo.
  ///
  /// In en, this message translates to:
  /// **'© swisstopo'**
  String get attributionSwisstopo;

  /// No description provided for @attributionOffline.
  ///
  /// In en, this message translates to:
  /// **'Vector route map (offline)'**
  String get attributionOffline;

  /// No description provided for @resetViewTooltip.
  ///
  /// In en, this message translates to:
  /// **'Reset view'**
  String get resetViewTooltip;

  /// No description provided for @loadingHuts.
  ///
  /// In en, this message translates to:
  /// **'Loading alpine huts…'**
  String get loadingHuts;

  /// No description provided for @failedToLoadHuts.
  ///
  /// In en, this message translates to:
  /// **'Failed to load huts'**
  String get failedToLoadHuts;

  /// No description provided for @failedToLoadRouteData.
  ///
  /// In en, this message translates to:
  /// **'Failed to load route data: {error}'**
  String failedToLoadRouteData(String error);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @modeBuildTrip.
  ///
  /// In en, this message translates to:
  /// **'Build a trip'**
  String get modeBuildTrip;

  /// No description provided for @modeFindItineraries.
  ///
  /// In en, this message translates to:
  /// **'Find itineraries'**
  String get modeFindItineraries;

  /// No description provided for @startingHutLabel.
  ///
  /// In en, this message translates to:
  /// **'Starting hut'**
  String get startingHutLabel;

  /// No description provided for @searchHutHint.
  ///
  /// In en, this message translates to:
  /// **'Search for a mountain hut'**
  String get searchHutHint;

  /// No description provided for @tapHutHint.
  ///
  /// In en, this message translates to:
  /// **'Or tap any hut symbol on the map.'**
  String get tapHutHint;

  /// No description provided for @minHoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Min hours'**
  String get minHoursLabel;

  /// No description provided for @maxHoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Max hours'**
  String get maxHoursLabel;

  /// No description provided for @minElevLabel.
  ///
  /// In en, this message translates to:
  /// **'Min elev (m)'**
  String get minElevLabel;

  /// No description provided for @maxElevLabel.
  ///
  /// In en, this message translates to:
  /// **'Max elev (m)'**
  String get maxElevLabel;

  /// No description provided for @daysLabel.
  ///
  /// In en, this message translates to:
  /// **'Hiking days (2–10)'**
  String get daysLabel;

  /// No description provided for @fitnessLevelLabel.
  ///
  /// In en, this message translates to:
  /// **'Fitness level'**
  String get fitnessLevelLabel;

  /// No description provided for @fitnessLeisurely.
  ///
  /// In en, this message translates to:
  /// **'Leisurely'**
  String get fitnessLeisurely;

  /// No description provided for @fitnessRelaxed.
  ///
  /// In en, this message translates to:
  /// **'Relaxed'**
  String get fitnessRelaxed;

  /// No description provided for @fitnessStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get fitnessStandard;

  /// No description provided for @fitnessFit.
  ///
  /// In en, this message translates to:
  /// **'Fit'**
  String get fitnessFit;

  /// No description provided for @fitnessFast.
  ///
  /// In en, this message translates to:
  /// **'Fast'**
  String get fitnessFast;

  /// No description provided for @fitnessHintLeisurely.
  ///
  /// In en, this message translates to:
  /// **'+30% time'**
  String get fitnessHintLeisurely;

  /// No description provided for @fitnessHintRelaxed.
  ///
  /// In en, this message translates to:
  /// **'+15% time'**
  String get fitnessHintRelaxed;

  /// No description provided for @fitnessHintStandard.
  ///
  /// In en, this message translates to:
  /// **'Swiss signpost pace'**
  String get fitnessHintStandard;

  /// No description provided for @fitnessHintFit.
  ///
  /// In en, this message translates to:
  /// **'−15% time'**
  String get fitnessHintFit;

  /// No description provided for @fitnessHintFast.
  ///
  /// In en, this message translates to:
  /// **'−25% time'**
  String get fitnessHintFast;

  /// No description provided for @maxTrailDifficultyLabel.
  ///
  /// In en, this message translates to:
  /// **'Max trail difficulty'**
  String get maxTrailDifficultyLabel;

  /// No description provided for @difficultyWanderweg.
  ///
  /// In en, this message translates to:
  /// **'Wanderweg'**
  String get difficultyWanderweg;

  /// No description provided for @difficultyBergwanderweg.
  ///
  /// In en, this message translates to:
  /// **'Bergwanderweg'**
  String get difficultyBergwanderweg;

  /// No description provided for @difficultyAlpinwanderweg.
  ///
  /// In en, this message translates to:
  /// **'Alpinwanderweg'**
  String get difficultyAlpinwanderweg;

  /// No description provided for @difficultyUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown difficulty'**
  String get difficultyUnknown;

  /// No description provided for @difficultyUnverified.
  ///
  /// In en, this message translates to:
  /// **'Unverified'**
  String get difficultyUnverified;

  /// No description provided for @difficultyPartialTooltip.
  ///
  /// In en, this message translates to:
  /// **'Some trail segments on this route lack official swisstopo classification.'**
  String get difficultyPartialTooltip;

  /// No description provided for @difficultyUnknownTooltip.
  ///
  /// In en, this message translates to:
  /// **'Trail difficulty is not classified in the swisstopo dataset.'**
  String get difficultyUnknownTooltip;

  /// No description provided for @alpineWarningBanner.
  ///
  /// In en, this message translates to:
  /// **'Includes Alpinwanderweg (T4–T6). Check the official hut route descriptions, current alpine conditions, and required gear before going.'**
  String get alpineWarningBanner;

  /// No description provided for @alpineWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Alpinwanderweg (T4–T6) selected'**
  String get alpineWarningTitle;

  /// No description provided for @alpineWarningSacIntro.
  ///
  /// In en, this message translates to:
  /// **'Swiss hiking trails follow the SAC scale:\n• Wanderweg (T1): yellow hiking trails\n• Bergwanderweg (T2–T3): red-white-red mountain trails\n• Alpinwanderweg (T4–T6): blue-white-blue alpine routes'**
  String get alpineWarningSacIntro;

  /// No description provided for @alpineWarningSwisstopoNote.
  ///
  /// In en, this message translates to:
  /// **'Swisstopo data groups T4 to T6 together and cannot distinguish T4 from T6. Alpinwanderweg routes may involve exposed, pathless, scrambling, or glaciated terrain requiring alpine experience and specialized gear.'**
  String get alpineWarningSwisstopoNote;

  /// No description provided for @alpineWarningAdvice.
  ///
  /// In en, this message translates to:
  /// **'Before considering any Alpinwanderweg route, always check the official route descriptions for the huts and current alpine conditions.'**
  String get alpineWarningAdvice;

  /// No description provided for @alpineWarningDontShowAgain.
  ///
  /// In en, this message translates to:
  /// **'Don\'t show this warning again'**
  String get alpineWarningDontShowAgain;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @alpineWarningConfirm.
  ///
  /// In en, this message translates to:
  /// **'Continue anyway'**
  String get alpineWarningConfirm;

  /// No description provided for @updateOptions.
  ///
  /// In en, this message translates to:
  /// **'Update options'**
  String get updateOptions;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @errorMinMaxLimits.
  ///
  /// In en, this message translates to:
  /// **'Minimum limits must not exceed maximum limits.'**
  String get errorMinMaxLimits;

  /// No description provided for @errorArrivalUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Arrival walk unavailable.'**
  String get errorArrivalUnavailable;

  /// No description provided for @errorNoPtExit.
  ///
  /// In en, this message translates to:
  /// **'No mapped public transport exit is available for {hut}. Choose another hut or continue hiking.'**
  String errorNoPtExit(String hut);

  /// No description provided for @errorSelectStartingHut.
  ///
  /// In en, this message translates to:
  /// **'Select a starting hut first.'**
  String get errorSelectStartingHut;

  /// No description provided for @builderEmptyPrompt.
  ///
  /// In en, this message translates to:
  /// **'Pick a starting hut to automatically start from public transport and explore reachable huts day by day.'**
  String get builderEmptyPrompt;

  /// No description provided for @yourTrip.
  ///
  /// In en, this message translates to:
  /// **'Your trip'**
  String get yourTrip;

  /// No description provided for @yourCompletedTrip.
  ///
  /// In en, this message translates to:
  /// **'Your completed trip'**
  String get yourCompletedTrip;

  /// No description provided for @arrivalUnavailableNote.
  ///
  /// In en, this message translates to:
  /// **'Arrival walk unavailable; totals start at the first hut.'**
  String get arrivalUnavailableNote;

  /// No description provided for @totalSummary.
  ///
  /// In en, this message translates to:
  /// **'Total: {duration} · {distance} km · ↑ {ascent} m · ↓ {descent} m'**
  String totalSummary(
    String duration,
    String distance,
    String ascent,
    String descent,
  );

  /// No description provided for @tripDetails.
  ///
  /// In en, this message translates to:
  /// **'Trip details'**
  String get tripDetails;

  /// No description provided for @tripCompletePrompt.
  ///
  /// In en, this message translates to:
  /// **'Trip complete. Use Undo below to continue planning.'**
  String get tripCompletePrompt;

  /// No description provided for @nextHutFrom.
  ///
  /// In en, this message translates to:
  /// **'Next hut from {hut}'**
  String nextHutFrom(String hut);

  /// No description provided for @nextHutHint.
  ///
  /// In en, this message translates to:
  /// **'Click a route on the map or select a hut below. Dashed routes are outside your limits.'**
  String get nextHutHint;

  /// No description provided for @noNextHutsWithDifficulty.
  ///
  /// In en, this message translates to:
  /// **'No next hikes available within {difficulty}. Undo, adjust max trail difficulty above, or finish via public transport.'**
  String noNextHutsWithDifficulty(String difficulty);

  /// No description provided for @noNextHutsGeneric.
  ///
  /// In en, this message translates to:
  /// **'No next hikes available. Undo or finish via public transport.'**
  String get noNextHutsGeneric;

  /// No description provided for @outsideLimits.
  ///
  /// In en, this message translates to:
  /// **'Outside limits'**
  String get outsideLimits;

  /// No description provided for @addHike.
  ///
  /// In en, this message translates to:
  /// **'Add hike'**
  String get addHike;

  /// No description provided for @hoverDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration: {duration} · {distance} km'**
  String hoverDuration(String duration, String distance);

  /// No description provided for @hoverElevation.
  ///
  /// In en, this message translates to:
  /// **'Elevation: ↑ {ascent} m  ↓ {descent} m'**
  String hoverElevation(String ascent, String descent);

  /// No description provided for @hoverClickToAdd.
  ///
  /// In en, this message translates to:
  /// **'Click to add this hike'**
  String get hoverClickToAdd;

  /// No description provided for @legLabelArrival.
  ///
  /// In en, this message translates to:
  /// **'Arrival'**
  String get legLabelArrival;

  /// No description provided for @legLabelDeparture.
  ///
  /// In en, this message translates to:
  /// **'Departure'**
  String get legLabelDeparture;

  /// No description provided for @legLabelHike.
  ///
  /// In en, this message translates to:
  /// **'Hike {number}'**
  String legLabelHike(int number);

  /// No description provided for @legDetailStats.
  ///
  /// In en, this message translates to:
  /// **'{duration} · {distance} km · Ascent {ascent} m · Descent {descent} m'**
  String legDetailStats(
    String duration,
    String distance,
    String ascent,
    String descent,
  );

  /// No description provided for @accessLegDisclaimer.
  ///
  /// In en, this message translates to:
  /// **'Computed access walk. Dashed connections to the trail are unverified and excluded from totals.'**
  String get accessLegDisclaimer;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @finishViaPt.
  ///
  /// In en, this message translates to:
  /// **'Finish via public transport'**
  String get finishViaPt;

  /// No description provided for @startNewTrip.
  ///
  /// In en, this message translates to:
  /// **'Start a new trip'**
  String get startNewTrip;

  /// No description provided for @searchRoutes.
  ///
  /// In en, this message translates to:
  /// **'Search routes'**
  String get searchRoutes;

  /// No description provided for @searchOptionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 option} other{{count} options}}'**
  String searchOptionsCount(int count);

  /// No description provided for @optionLabel.
  ///
  /// In en, this message translates to:
  /// **'Option {number}'**
  String optionLabel(int number);

  /// No description provided for @itinerarySummary.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day} other{{days} days}} · {duration} · {distance} km · ↑ {ascent} m · ↓ {descent} m'**
  String itinerarySummary(
    int days,
    String duration,
    String distance,
    String ascent,
    String descent,
  );

  /// No description provided for @downloadGpx.
  ///
  /// In en, this message translates to:
  /// **'Download GPX'**
  String get downloadGpx;

  /// No description provided for @exportingGpx.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get exportingGpx;

  /// No description provided for @downloadPdf.
  ///
  /// In en, this message translates to:
  /// **'Download PDF'**
  String get downloadPdf;

  /// No description provided for @buildingPdf.
  ///
  /// In en, this message translates to:
  /// **'Building…'**
  String get buildingPdf;

  /// No description provided for @downloadedFile.
  ///
  /// In en, this message translates to:
  /// **'Downloaded {filename}'**
  String downloadedFile(String filename);

  /// No description provided for @gpxExportFailed.
  ///
  /// In en, this message translates to:
  /// **'GPX export failed: {error}'**
  String gpxExportFailed(String error);

  /// No description provided for @pdfExportFailed.
  ///
  /// In en, this message translates to:
  /// **'PDF export failed: {error}'**
  String pdfExportFailed(String error);

  /// No description provided for @ptStopTooltip.
  ///
  /// In en, this message translates to:
  /// **'Public transport: {name}'**
  String ptStopTooltip(String name);

  /// No description provided for @durationHoursOnly.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String durationHoursOnly(int hours);

  /// No description provided for @durationMinutesOnly.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String durationMinutesOnly(int minutes);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @exportTitleJoin.
  ///
  /// In en, this message translates to:
  /// **'{start} to {end}'**
  String exportTitleJoin(String start, String end);

  /// No description provided for @exportStageArrival.
  ///
  /// In en, this message translates to:
  /// **'Day {day} · Arrival'**
  String exportStageArrival(int day);

  /// No description provided for @exportStageDeparture.
  ///
  /// In en, this message translates to:
  /// **'Day {day} · Departure'**
  String exportStageDeparture(int day);

  /// No description provided for @exportStageHike.
  ///
  /// In en, this message translates to:
  /// **'Day {day} · Hike {hike}'**
  String exportStageHike(int day, int hike);

  /// No description provided for @gpxLegDescription.
  ///
  /// In en, this message translates to:
  /// **'Duration: {duration} ({fitness}) | Distance: {distance} km | Ascent: {ascent} m | Descent: {descent} m | Difficulty: {difficulty}'**
  String gpxLegDescription(
    String duration,
    String fitness,
    String distance,
    String ascent,
    String descent,
    String difficulty,
  );

  /// No description provided for @gpxAccessNote.
  ///
  /// In en, this message translates to:
  /// **'Computed public transport access walk; short connector segments between stop/hut and trail are excluded.'**
  String get gpxAccessNote;

  /// No description provided for @gpxOverallDescription.
  ///
  /// In en, this message translates to:
  /// **'{stages} | Total {duration} ({fitness}) | {distance} km | Ascent {ascent} m | Descent {descent} m | Max difficulty: {difficulty}'**
  String gpxOverallDescription(
    String stages,
    String duration,
    String fitness,
    String distance,
    String ascent,
    String descent,
    String difficulty,
  );

  /// No description provided for @gpxWaypointPtStop.
  ///
  /// In en, this message translates to:
  /// **'Public Transport Stop'**
  String get gpxWaypointPtStop;

  /// No description provided for @gpxWaypointHut.
  ///
  /// In en, this message translates to:
  /// **'Mountain Hut'**
  String get gpxWaypointHut;

  /// No description provided for @stagesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 stage} other{{count} stages}}'**
  String stagesCount(int count);

  /// No description provided for @hutsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hut} other{{count} huts}}'**
  String hutsCount(int count);

  /// No description provided for @pdfHeaderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{stages} · {huts} · Pace: {fitness} ({hint}) · Generated {date}'**
  String pdfHeaderSubtitle(
    String stages,
    String huts,
    String fitness,
    String hint,
    String date,
  );

  /// No description provided for @pdfStageOverviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Stage-by-Stage Overview'**
  String get pdfStageOverviewTitle;

  /// No description provided for @pdfUnverifiedFootnote.
  ///
  /// In en, this message translates to:
  /// **'* Partial or unclassified swisstopo difficulty on some trail segments.'**
  String get pdfUnverifiedFootnote;

  /// No description provided for @pdfKpiTotalTime.
  ///
  /// In en, this message translates to:
  /// **'TOTAL TIME'**
  String get pdfKpiTotalTime;

  /// No description provided for @pdfKpiDistance.
  ///
  /// In en, this message translates to:
  /// **'DISTANCE'**
  String get pdfKpiDistance;

  /// No description provided for @pdfKpiTotalAscent.
  ///
  /// In en, this message translates to:
  /// **'TOTAL ASCENT'**
  String get pdfKpiTotalAscent;

  /// No description provided for @pdfKpiTotalDescent.
  ///
  /// In en, this message translates to:
  /// **'TOTAL DESCENT'**
  String get pdfKpiTotalDescent;

  /// No description provided for @pdfKpiMaxDifficulty.
  ///
  /// In en, this message translates to:
  /// **'MAX DIFFICULTY'**
  String get pdfKpiMaxDifficulty;

  /// No description provided for @pdfKpiSignpostDuration.
  ///
  /// In en, this message translates to:
  /// **'Signpost: {duration}'**
  String pdfKpiSignpostDuration(String duration);

  /// No description provided for @pdfKpiCumulativeClimb.
  ///
  /// In en, this message translates to:
  /// **'Cumulative climb'**
  String get pdfKpiCumulativeClimb;

  /// No description provided for @pdfKpiCumulativeDrop.
  ///
  /// In en, this message translates to:
  /// **'Cumulative drop'**
  String get pdfKpiCumulativeDrop;

  /// No description provided for @pdfAlpineWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Alpine Trail Warning (Alpinwanderweg T4–T6)'**
  String get pdfAlpineWarningTitle;

  /// No description provided for @pdfAlpineWarningBody.
  ///
  /// In en, this message translates to:
  /// **'Includes Alpinwanderweg (T4–T6). Check official hut route descriptions, current alpine conditions, and required gear before going.'**
  String get pdfAlpineWarningBody;

  /// No description provided for @pdfTableStage.
  ///
  /// In en, this message translates to:
  /// **'Stage'**
  String get pdfTableStage;

  /// No description provided for @pdfTableRoute.
  ///
  /// In en, this message translates to:
  /// **'Route'**
  String get pdfTableRoute;

  /// No description provided for @pdfTableTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get pdfTableTime;

  /// No description provided for @pdfTableDist.
  ///
  /// In en, this message translates to:
  /// **'Dist'**
  String get pdfTableDist;

  /// No description provided for @pdfTableAscDesc.
  ///
  /// In en, this message translates to:
  /// **'Asc / Desc'**
  String get pdfTableAscDesc;

  /// No description provided for @pdfTableDifficulty.
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get pdfTableDifficulty;

  /// No description provided for @pdfTableTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get pdfTableTotal;

  /// No description provided for @pdfRunningHeader.
  ///
  /// In en, this message translates to:
  /// **'Stage Details · {title}'**
  String pdfRunningHeader(String title);

  /// No description provided for @pdfFooterText.
  ///
  /// In en, this message translates to:
  /// **'ViaMontana Trip Guide · Generated {date} · Always verify trail & weather conditions locally'**
  String pdfFooterText(String date);

  /// No description provided for @pdfPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String pdfPageOf(int page, int total);

  /// No description provided for @pdfPtBadge.
  ///
  /// In en, this message translates to:
  /// **'PT'**
  String get pdfPtBadge;

  /// No description provided for @pdfRolePtStop.
  ///
  /// In en, this message translates to:
  /// **'PT Stop'**
  String get pdfRolePtStop;

  /// No description provided for @pdfRoleStartHut.
  ///
  /// In en, this message translates to:
  /// **'Start Hut'**
  String get pdfRoleStartHut;

  /// No description provided for @pdfRoleDestHut.
  ///
  /// In en, this message translates to:
  /// **'Dest Hut'**
  String get pdfRoleDestHut;

  /// No description provided for @pdfDurationStd.
  ///
  /// In en, this message translates to:
  /// **'{duration} (Std: {stdDuration})'**
  String pdfDurationStd(String duration, String stdDuration);

  /// No description provided for @pdfAccessNote.
  ///
  /// In en, this message translates to:
  /// **'Access walk: dashed stop/hut connectors are unverified.'**
  String get pdfAccessNote;

  /// No description provided for @pdfAlpineLegNote.
  ///
  /// In en, this message translates to:
  /// **'Alpinwanderweg (T4–T6): check official alpine conditions.'**
  String get pdfAlpineLegNote;

  /// No description provided for @pdfLegMetrics.
  ///
  /// In en, this message translates to:
  /// **'Time: {duration}   |   Dist: {distance} km   |   Ascent: +{ascent} m   |   Descent: -{descent} m   |   Alt: {altStart} -> {altEnd}'**
  String pdfLegMetrics(
    String duration,
    String distance,
    String ascent,
    String descent,
    String altStart,
    String altEnd,
  );

  /// No description provided for @pdfEndpointsTitle.
  ///
  /// In en, this message translates to:
  /// **'Endpoints & Coordinates (WGS84)'**
  String get pdfEndpointsTitle;

  /// No description provided for @pdfElevationProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Elevation Profile'**
  String get pdfElevationProfileTitle;

  /// No description provided for @pdfElevationMinMax.
  ///
  /// In en, this message translates to:
  /// **'Min {min} m / Max {max} m'**
  String pdfElevationMinMax(String min, String max);

  /// No description provided for @pdfElevationStartEnd.
  ///
  /// In en, this message translates to:
  /// **'Start: {start}  ->  End: {end}'**
  String pdfElevationStartEnd(String start, String end);

  /// No description provided for @pdfElevationTotals.
  ///
  /// In en, this message translates to:
  /// **'Total Ascent: +{ascent} m   Descent: -{descent} m'**
  String pdfElevationTotals(String ascent, String descent);

  /// No description provided for @pdfElevationOffline.
  ///
  /// In en, this message translates to:
  /// **'Swisstopo profile unavailable offline.'**
  String get pdfElevationOffline;

  /// No description provided for @pdfNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'n/a'**
  String get pdfNotAvailable;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en', 'fr', 'it'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
    case 'it':
      return AppLocalizationsIt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
