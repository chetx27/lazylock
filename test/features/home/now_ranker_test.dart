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

