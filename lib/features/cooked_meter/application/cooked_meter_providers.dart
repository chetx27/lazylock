import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/features/cooked_meter/domain/cooked_calculator.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/settings/application/settings_controller.dart';
import 'package:lazylock/features/streaks/application/streak_controller.dart';

final recentCompletedForTruthProvider = StreamProvider<List<Task>>((ref) {
  return ref
      .watch(appDatabaseProvider)
      .watchRecentCompletedTasksForTruth(limit: 20);
});

final timeTruthProfileProvider = Provider<TimeTruthProfile>((ref) {
  final completed =
      ref.watch(recentCompletedForTruthProvider).valueOrNull ?? const [];
  final samples = completed
      .where((t) => t.completedAtUtc != null)
      .map(
        (t) => TimeTruthSample(
          estimatedMinutes: t.estimatedMinutes,
          actualMinutes: t.actualMinutes,
          completedAtUtc: t.completedAtUtc!,
        ),
      )
      .toList();
  return TimeTruthEngine.compute(samples);
});

final cookedReportProvider = Provider<CookedReport>((ref) {
  final activeTasks = ref.watch(activeTasksStreamProvider).valueOrNull ?? const [];
  final settings = ref.watch(userSettingsStreamProvider).valueOrNull ??
      const UserSettings(
        id: 1,
        sleepStartMinutesFromMidnight: 1410,
        sleepEndMinutesFromMidnight: 450,
        lastCallMinutesFromMidnight: 1350,
        nightCheckMinutesFromMidnight: 1200,
        nightCheckEnabled: true,
      );
  final tickUtc = ref.watch(clockTickProvider).valueOrNull ??
      ref.read(clockServiceProvider).nowUtc();
  final timeTruth = ref.watch(timeTruthProfileProvider);
  final streaks = ref.watch(streakVerificationStateProvider);

  return CookedCalculator.evaluate(
    activeTasks: activeTasks,
    settings: settings,
    nowLocal: tickUtc.toLocal(),
    timeTruth: timeTruth,
    leetcodeCompletedToday: streaks.leetcodeCompletedToday,
    githubCompletedToday: streaks.githubCompletedToday,
    trackLeetcode: settings.leetcodeUsername != null,
    trackGithub: settings.githubUsername != null,
  );
});
