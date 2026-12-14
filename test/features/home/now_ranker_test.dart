import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

Task _makeTask({
  required String id,
  required String title,
  required DateTime dueLocal,
  TaskKind kind = TaskKind.general,
  TaskStatus status = TaskStatus.active,
  DateTime? createdLocal,
}) {
  return Task(
    id: id,
    title: title,
    kind: kind,
    status: status,
    dueAtUtc: dueLocal.toUtc(),
    recurrenceRule: null,
    estimatedMinutes: 30,
    actualMinutes: 0,
    snoozeCount: 0,
    isSnoozeLocked: false,
    lastContextNote: null,
    lastContextUpdatedAtUtc: null,
    createdAtUtc: (createdLocal ?? dueLocal).toUtc(),
    completedAtUtc: null,
  );
}

void main() {
  group('NowRanker', () {
    test('returns empty buckets when no active tasks exist', () {
      final nowLocal = DateTime(2026, 12, 14, 14, 0);
      final completed = _makeTask(
        id: '1',
        title: 'Done task',
        dueLocal: nowLocal,
        status: TaskStatus.completed,
      );

      final buckets = NowRanker.rankAndBucket(
        activeTasks: [completed],
        nowUtc: nowLocal.toUtc(),
      );

      expect(buckets.isEmpty, isTrue);
      expect(buckets.nowTask, isNull);
    });

    test('ranks active focus session above overdue and streak-at-risk tasks', () {
      final nowLocal = DateTime(2026, 12, 14, 22, 0);
      final overdue = _makeTask(
        id: 'overdue',
        title: 'Overdue lab',
        dueLocal: nowLocal.subtract(const Duration(hours: 3)),
      );
      final focusTask = _makeTask(
        id: 'focus',
        title: 'Normal later task',
        dueLocal: nowLocal.add(const Duration(hours: 5)),
      );

      final buckets = NowRanker.rankAndBucket(
        activeTasks: [overdue, focusTask],
        nowUtc: nowLocal.toUtc(),
        activeFocusTaskId: 'focus',
      );

      expect(buckets.nowTask?.task.id, 'focus');
      expect(buckets.nowTask?.isActiveFocus, isTrue);
      expect(buckets.overdue.map((e) => e.task.id), ['overdue']);
    });

    test('prioritizes promoted task over overdue tasks unless focus is active', () {
      final nowLocal = DateTime(2026, 12, 14, 15, 0);
      final overdue = _makeTask(
        id: 'overdue',
        title: 'Overdue lab',
        dueLocal: nowLocal.subtract(const Duration(hours: 2)),
      );
      final promoted = _makeTask(
        id: 'promoted',
        title: 'Read notes',
        dueLocal: nowLocal.add(const Duration(hours: 4)),
      );

      final buckets = NowRanker.rankAndBucket(
        activeTasks: [overdue, promoted],
        nowUtc: nowLocal.toUtc(),
        promotedTaskId: 'promoted',
      );

      expect(buckets.nowTask?.task.id, 'promoted');
    });

    test('boosts GitHub streak-at-risk task within 4h of local midnight', () {
      final nowLocal = DateTime(2026, 12, 14, 21, 30); // 2.5h to local midnight
      final urgentNormal = _makeTask(
        id: 'normal',
        title: 'Due in 1h',
        dueLocal: nowLocal.add(const Duration(hours: 1)),
      );
      final gitTask = _makeTask(
        id: 'git',
        title: 'Push repo commit',
        dueLocal: nowLocal.add(const Duration(hours: 2)),
        kind: TaskKind.gitProject,
      );

      final atRiskBuckets = NowRanker.rankAndBucket(
        activeTasks: [urgentNormal, gitTask],
        nowUtc: nowLocal.toUtc(),
        githubCompletedToday: false,
      );
      expect(atRiskBuckets.nowTask?.task.id, 'git');
      expect(atRiskBuckets.nowTask?.isStreakAtRisk, isTrue);

      // Once GitHub streak is already verified today, urgentNormal wins.
      final safeBuckets = NowRanker.rankAndBucket(
        activeTasks: [urgentNormal, gitTask],
        nowUtc: nowLocal.toUtc(),
        githubCompletedToday: true,
      );
      expect(safeBuckets.nowTask?.task.id, 'normal');
    });

    test('boosts LeetCode streak-at-risk task within 4h of UTC midnight', () {
      final nowUtc = DateTime.utc(2026, 12, 14, 21, 30); // 2.5h to 00:00 UTC
      final lcTask = _makeTask(
        id: 'lc',
        title: 'Solve daily LC',
        dueLocal: nowUtc.add(const Duration(hours: 2)).toLocal(),
        kind: TaskKind.leetcode,
      );
      final normalTask = _makeTask(
        id: 'normal',
        title: 'Read slides',
        dueLocal: nowUtc.add(const Duration(minutes: 30)).toLocal(),
      );

      final buckets = NowRanker.rankAndBucket(
        activeTasks: [normalTask, lcTask],
        nowUtc: nowUtc,
        leetcodeCompletedToday: false,
      );

      expect(buckets.nowTask?.task.id, 'lc');
      expect(buckets.nowTask?.isStreakAtRisk, isTrue);
    });

