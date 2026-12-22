import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/features/cooked_meter/domain/cooked_calculator.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';

UserSettings _settings({
  int sleepStart = 1410, // 23:30
  int sleepEnd = 450, // 07:30
}) {
  return UserSettings(
    id: 1,
    sleepStartMinutesFromMidnight: sleepStart,
    sleepEndMinutesFromMidnight: sleepEnd,
    lastCallMinutesFromMidnight: 1350,
    nightCheckMinutesFromMidnight: 1200,
    nightCheckEnabled: true,
    leetcodeUsername: 'coder',
    githubUsername: 'coder',
  );
}

Task _task({
  required String id,
  required DateTime dueLocal,
  int estMinutes = 30,
  TaskKind kind = TaskKind.general,
}) {
  return Task(
    id: id,
    title: 'Task $id',
    kind: kind,
    status: TaskStatus.active,
    dueAtUtc: dueLocal.toUtc(),
    recurrenceRule: null,
    estimatedMinutes: estMinutes,
    actualMinutes: 0,
    snoozeCount: 0,
    isSnoozeLocked: false,
    lastContextNote: null,
    lastContextUpdatedAtUtc: null,
    createdAtUtc: dueLocal.subtract(const Duration(hours: 1)).toUtc(),
    completedAtUtc: null,
  );
}

void main() {
  group('CookedCalculator', () {
    test('returns CHILL when load ratio < 0.35 and 0 overdue', () {
      final now = DateTime(2026, 12, 22, 13, 30); // 10h (600m) until 23:30 sleep
      final report = CookedCalculator.evaluate(
        activeTasks: [_task(id: '1', dueLocal: now.add(const Duration(hours: 2)), estMinutes: 60)],
        settings: _settings(),
        nowLocal: now,
        timeTruth: const TimeTruthProfile.inactive(),
      );

      expect(report.level, CookedLevel.chill);
      expect(report.label, 'CHILL');
      expect(report.loadRatio, closeTo(0.10, 0.01));
    });

    test('returns SWEATING when load ratio is 0.35..0.69 or 1-2 tasks are overdue', () {
      final now = DateTime(2026, 12, 22, 19, 30); // 4h (240m) to sleep
      final overdueTiny = CookedCalculator.evaluate(
        activeTasks: [_task(id: '1', dueLocal: now.subtract(const Duration(minutes: 30)), estMinutes: 15)],
        settings: _settings(),
        nowLocal: now,
        timeTruth: const TimeTruthProfile.inactive(),
      );
      expect(overdueTiny.level, CookedLevel.sweating);

      final midLoad = CookedCalculator.evaluate(
        activeTasks: [_task(id: '2', dueLocal: now.add(const Duration(hours: 1)), estMinutes: 120)],
        settings: _settings(),
        nowLocal: now,
        timeTruth: const TimeTruthProfile.inactive(),
      );
      expect(midLoad.level, CookedLevel.sweating);
      expect(midLoad.loadRatio, closeTo(0.50, 0.01));
    });

    test('returns COOKED when load ratio >= 0.70 or unverified streak < 2h away', () {
      final now = DateTime(2026, 12, 22, 19, 30); // 240m to sleep
      final highLoad = CookedCalculator.evaluate(
        activeTasks: [_task(id: '1', dueLocal: now.add(const Duration(hours: 1)), estMinutes: 190)],
        settings: _settings(),
        nowLocal: now,
        timeTruth: const TimeTruthProfile.inactive(),
      );
      expect(highLoad.level, CookedLevel.cooked);

      // GitHub streak < 2h away forces COOKED even with light load.
      final lateLocal = DateTime(2026, 12, 22, 22, 15); // 1h 45m to local midnight
      final streakRisk = CookedCalculator.evaluate(
        activeTasks: [
          _task(
            id: 'git',
            dueLocal: lateLocal.add(const Duration(minutes: 30)),
            estMinutes: 15,
            kind: TaskKind.gitProject,
          ),
        ],
        settings: _settings(),
        nowLocal: lateLocal,
        timeTruth: const TimeTruthProfile.inactive(),
        githubCompletedToday: false,
      );
      expect(streakRisk.level, CookedLevel.cooked);
      expect(streakRisk.streakPenalty, CookedCalculator.streakPenaltyValue);
      expect(streakRisk.explanation, contains('GitHub streak unverified'));
    });

    test('returns DEEP FRIED when estimated work exceeds available waking time', () {
      final now = DateTime(2026, 12, 22, 21, 30); // 2h (120m) to sleep
      final report = CookedCalculator.evaluate(
        activeTasks: [_task(id: '1', dueLocal: now.add(const Duration(hours: 1)), estMinutes: 150)],
        settings: _settings(),
        nowLocal: now,
        timeTruth: const TimeTruthProfile.inactive(),
      );

      expect(report.level, CookedLevel.deepFried);
      expect(report.label, 'DEEP FRIED');
      expect(report.loadRatio, greaterThanOrEqualTo(1.0));
    });

    test('subtracts sleep hours cleanly and enforces 15m available floor', () {
      final waking = CookedCalculator.computeWakingMinutes(
        fromLocal: DateTime(2026, 12, 22, 22, 30),
        toLocal: DateTime(2026, 12, 23, 8, 30),
        sleepStartMinutes: 1410, // 23:30
        sleepEndMinutes: 450, // 07:30
      );
      // 22:30-23:30 (60m) + 07:30-08:30 (60m) = 120m waking
      expect(waking, 120);

      final almostSleep = DateTime(2026, 12, 22, 23, 25); // only 5m to sleep
      final report = CookedCalculator.evaluate(
        activeTasks: [_task(id: '1', dueLocal: almostSleep, estMinutes: 30)],
        settings: _settings(),
        nowLocal: almostSleep,
        timeTruth: const TimeTruthProfile.inactive(),
      );
      expect(report.availableMinutes, 15); // floor prevents divide-by-zero
      expect(report.level, CookedLevel.deepFried);
    });

    test('feeds calibrated Time Truth minutes directly into LoadRatio', () {
      final now = DateTime(2026, 12, 22, 19, 30); // 240m to sleep
      final truth = const TimeTruthProfile(
        isActive: true,
        sampleCount: 8,
        multiplier: 2.0,
        shouldShowSuggestion: true,
      );

      final report = CookedCalculator.evaluate(
        activeTasks: [_task(id: '1', dueLocal: now.add(const Duration(hours: 1)), estMinutes: 90)],
        settings: _settings(),
        nowLocal: now,
        timeTruth: truth,
      );

      expect(report.rawWorkMinutes, 90);
      expect(report.workMinutes, 180); // 90 * 2.0x
      expect(report.level, CookedLevel.cooked);
      expect(report.timeTruthApplied, isTrue);
    });
  });
}
