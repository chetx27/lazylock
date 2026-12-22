import 'dart:math' as math;

import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';

enum CookedLevel {
  chill,
  sweating,
  cooked,
  deepFried,
}

class CookedReport {
  const CookedReport({
    required this.level,
    required this.label,
    required this.message,
    required this.explanation,
    required this.workMinutes,
    required this.rawWorkMinutes,
    required this.availableMinutes,
    required this.baseLoadRatio,
    required this.streakPenalty,
    required this.loadRatio,
    required this.overdueCount,
    required this.relevantTaskCount,
    required this.sleepStartLabel,
    required this.reasons,
    required this.timeTruthApplied,
    required this.timeTruthMultiplier,
  });

  final CookedLevel level;
  final String label;
  final String message;
  final String explanation;
  final int workMinutes;
  final int rawWorkMinutes;
  final int availableMinutes;
  final double baseLoadRatio;
  final double streakPenalty;
  final double loadRatio;
  final int overdueCount;
  final int relevantTaskCount;
  final String sleepStartLabel;
  final List<String> reasons;
  final bool timeTruthApplied;
  final double timeTruthMultiplier;
}

/// Quantitative Load Engine replacing vague vibes with transparent math:
///   W = sum of calibrated estimatedMinutes due before sleep (or within 24h), incl. overdue
///   A = available waking minutes remaining (strictly subtracting Sleep Hours; floor 15m)
///   LoadRatio = W / A (+ 0.20 if a streak is uncompleted with < 3h to reset)
abstract final class CookedCalculator {
  static const int minAvailableMinutesFloor = 15;
  static const double streakPenaltyValue = 0.20;

  static CookedReport evaluate({
    required List<Task> activeTasks,
    required UserSettings settings,
    required DateTime nowLocal,
    required TimeTruthProfile timeTruth,
    bool leetcodeCompletedToday = false,
    bool githubCompletedToday = false,
    bool trackLeetcode = true,
    bool trackGithub = true,
  }) {
    final nowUtc = nowLocal.toUtc();
    final onlyActive =
        activeTasks.where((t) => t.status == TaskStatus.active).toList();

    final sleepStartLabel = QuietHoursCalculator.formatMinutesFromMidnight(
      settings.sleepStartMinutesFromMidnight,
    );

    final horizon24h = nowLocal.add(const Duration(hours: 24));
    final nextSleepStart = _nextSleepBoundaryLocal(
      nowLocal,
      sleepStartMinutes: settings.sleepStartMinutesFromMidnight,
      sleepEndMinutes: settings.sleepEndMinutesFromMidnight,
    );

    final relevantTasks = <Task>[];
    var overdueCount = 0;
    for (final task in onlyActive) {
      final dueLocal = task.dueAtUtc.toLocal();
      if (dueLocal.isBefore(nowLocal)) {
        overdueCount++;
        relevantTasks.add(task);
      } else if (!dueLocal.isAfter(nextSleepStart) ||
          !dueLocal.isAfter(horizon24h)) {
        relevantTasks.add(task);
      }
    }

    var rawWorkMinutes = 0;
    var calibratedWorkMinutes = 0;
    for (final task in relevantTasks) {
      rawWorkMinutes += task.estimatedMinutes;
      calibratedWorkMinutes += timeTruth.isActive
          ? timeTruth.calibrate(task.estimatedMinutes)
          : task.estimatedMinutes;
    }

    // Determine waking runway horizon: tightest cluster up to next sleep boundary
    // (or latest task inside 24h when all remaining work is tomorrow).
    final hasWorkBeforeSleep = relevantTasks.any(
      (t) => !t.dueAtUtc.toLocal().isAfter(nextSleepStart),
    );
    final DateTime runwayEnd;
    if (hasWorkBeforeSleep || relevantTasks.isEmpty) {
      runwayEnd = nextSleepStart;
    } else {
      final latestDue = relevantTasks
          .map((t) => t.dueAtUtc.toLocal())
          .reduce((a, b) => a.isAfter(b) ? a : b);
      runwayEnd = latestDue.isBefore(horizon24h) ? latestDue : horizon24h;
    }

    final wakingMinutes = computeWakingMinutes(
      fromLocal: nowLocal,
      toLocal: runwayEnd,
      sleepStartMinutes: settings.sleepStartMinutesFromMidnight,
      sleepEndMinutes: settings.sleepEndMinutesFromMidnight,
    );
    final availableMinutes = math.max(wakingMinutes, minAvailableMinutesFloor);

    // Check uncompleted streak urgency (< 3h penalty, < 2h Cooked floor).
    final hasLcTask = onlyActive.any((t) => t.kind == TaskKind.leetcode);
    final hasGhTask = onlyActive.any((t) => t.kind == TaskKind.gitProject);

    final lcRemaining = StreakResetCalculator.timeUntilReset(
      provider: StreakProvider.leetcode,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    );
    final ghRemaining = StreakResetCalculator.timeUntilReset(
      provider: StreakProvider.github,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    );

    final lcUnverifiedUrgent = (trackLeetcode || hasLcTask) &&
        !leetcodeCompletedToday &&
        hasLcTask &&
        lcRemaining < const Duration(hours: 3);
    final ghUnverifiedUrgent = (trackGithub || hasGhTask) &&
        !githubCompletedToday &&
        hasGhTask &&
        ghRemaining < const Duration(hours: 3);

    final lcCritical =
        lcUnverifiedUrgent && lcRemaining < const Duration(hours: 2);
    final ghCritical =
        ghUnverifiedUrgent && ghRemaining < const Duration(hours: 2);

    final streakPenalty = (lcUnverifiedUrgent || ghUnverifiedUrgent)
        ? streakPenaltyValue
        : 0.0;
    final baseRatio = calibratedWorkMinutes / availableMinutes;
    final totalRatio = baseRatio + streakPenalty;

    final CookedLevel level;
    if (totalRatio >= 1.0) {
      level = CookedLevel.deepFried;
    } else if (totalRatio >= 0.70 || lcCritical || ghCritical) {
      level = CookedLevel.cooked;
    } else if (totalRatio >= 0.35 || overdueCount >= 1) {
      level = CookedLevel.sweating;
    } else {
      level = CookedLevel.chill;
    }

    final (label, message) = switch (level) {
      CookedLevel.chill => ('CHILL', CopyBank.cookedChill),
      CookedLevel.sweating => ('SWEATING', CopyBank.cookedSweating),
      CookedLevel.cooked => ('COOKED', CopyBank.cookedCooked),
      CookedLevel.deepFried => ('DEEP FRIED', CopyBank.cookedDeepFried),
    };

    final reasons = <String>[
      if (overdueCount > 0)
        '$overdueCount overdue task${overdueCount == 1 ? '' : 's'}',
      if (lcUnverifiedUrgent) 'LeetCode streak unverified',
      if (ghUnverifiedUrgent) 'GitHub streak unverified',
      if (timeTruth.isActive && timeTruth.shouldShowSuggestion)
        'Calibrated by ${timeTruth.multiplier.toStringAsFixed(1)}x Time Truth',
    ];

    final workStr = DateFormatters.formatDurationMinutes(calibratedWorkMinutes);
    final availStr = DateFormatters.formatDurationMinutes(availableMinutes);
    final streakSuffix = (lcUnverifiedUrgent && ghUnverifiedUrgent)
        ? ' + LeetCode & GitHub streaks unverified.'
        : (lcUnverifiedUrgent
            ? ' + LeetCode streak unverified.'
            : (ghUnverifiedUrgent ? ' + GitHub streak unverified.' : '.'));
    final explanation =
        '$workStr of work left vs $availStr before sleep ($sleepStartLabel)$streakSuffix';

    return CookedReport(
      level: level,
      label: label,
      message: message,
      explanation: explanation,
      workMinutes: calibratedWorkMinutes,
      rawWorkMinutes: rawWorkMinutes,
      availableMinutes: availableMinutes,
      baseLoadRatio: baseRatio,
      streakPenalty: streakPenalty,
      loadRatio: totalRatio,
      overdueCount: overdueCount,
      relevantTaskCount: relevantTasks.length,
      sleepStartLabel: sleepStartLabel,
      reasons: reasons,
      timeTruthApplied: timeTruth.isActive,
      timeTruthMultiplier: timeTruth.multiplier,
    );
  }

  /// Counts waking minutes in `[fromLocal, toLocal)` strictly excluding Sleep Hours.
  static int computeWakingMinutes({
    required DateTime fromLocal,
    required DateTime toLocal,
    required int sleepStartMinutes,
    required int sleepEndMinutes,
  }) {
    final totalMins = toLocal.difference(fromLocal).inMinutes;
    if (totalMins <= 0) return 0;
    if (sleepStartMinutes == sleepEndMinutes) return totalMins;

    // Step minute-by-minute (<= 1440 iterations, sub-millisecond on device).
    final capped = math.min(totalMins, 2880);
    var waking = 0;
    for (var i = 0; i < capped; i++) {
      final sample = fromLocal.add(Duration(minutes: i));
      if (!QuietHoursCalculator.isInsideQuietHours(
        sample,
        sleepStartMinutes: sleepStartMinutes,
        sleepEndMinutes: sleepEndMinutes,
      )) {
        waking++;
      }
    }
    return waking;
  }

  static DateTime _nextSleepBoundaryLocal(
    DateTime nowLocal, {
    required int sleepStartMinutes,
    required int sleepEndMinutes,
  }) {
    if (sleepStartMinutes == sleepEndMinutes) {
      return nowLocal.add(const Duration(hours: 12));
    }

    final sleepHour = sleepStartMinutes ~/ 60;
    final sleepMin = sleepStartMinutes % 60;
    final todaySleep = DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
      sleepHour,
      sleepMin,
    );

    if (todaySleep.isAfter(nowLocal)) {
      return todaySleep;
    }
    return todaySleep.add(const Duration(days: 1));
  }
}
