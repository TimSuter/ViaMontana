import '../models/models.dart';
import 'app_localizations.dart';

extension AppLocalizationsX on AppLocalizations {
  String difficultyLabel(String category) => switch (category) {
        'Wanderweg' => difficultyWanderweg,
        'Bergwanderweg' => difficultyBergwanderweg,
        'Alpinwanderweg' => difficultyAlpinwanderweg,
        _ => difficultyUnknown,
      };

  String difficultySacScale(String category) => switch (category) {
        'Wanderweg' => 'T1',
        'Bergwanderweg' => 'T2–T3',
        'Alpinwanderweg' => 'T4–T6',
        _ => '',
      };

  String difficultyLabelWithSac(String category) {
    final name = difficultyLabel(category);
    final sac = difficultySacScale(category);
    return sac.isEmpty ? name : '$name ($sac)';
  }

  String hikingDifficultyLabel(HikingDifficulty difficulty) =>
      difficultyLabel(difficulty.apiValue);

  String hikingDifficultyLabelWithSac(HikingDifficulty difficulty) =>
      '${hikingDifficultyLabel(difficulty)} (${difficulty.sacScale})';

  String fitnessLabel(FitnessLevel level) => switch (level) {
        FitnessLevel.leisurely => fitnessLeisurely,
        FitnessLevel.relaxed => fitnessRelaxed,
        FitnessLevel.standard => fitnessStandard,
        FitnessLevel.fit => fitnessFit,
        FitnessLevel.fast => fitnessFast,
      };

  String fitnessPaceHint(FitnessLevel level) => switch (level) {
        FitnessLevel.leisurely => fitnessHintLeisurely,
        FitnessLevel.relaxed => fitnessHintRelaxed,
        FitnessLevel.standard => fitnessHintStandard,
        FitnessLevel.fit => fitnessHintFit,
        FitnessLevel.fast => fitnessHintFast,
      };

  String formatDurationLocalized(double hours) {
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return durationMinutesOnly(m);
    if (m == 0) return durationHoursOnly(h);
    return durationHoursMinutes(h, m);
  }

  String stageLabel({
    required int dayIndex,
    required String kind,
    required int hikeIndex,
  }) =>
      switch (kind) {
        'arrival' => exportStageArrival(dayIndex),
        'departure' => exportStageDeparture(dayIndex),
        _ => exportStageHike(dayIndex, hikeIndex),
      };

  String accessLegRoleLabel({
    required bool isPtStop,
    required bool isStart,
  }) {
    if (isPtStop) return pdfRolePtStop;
    return isStart ? pdfRoleStartHut : pdfRoleDestHut;
  }
}
