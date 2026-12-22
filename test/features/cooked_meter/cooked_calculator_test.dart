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

