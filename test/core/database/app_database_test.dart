import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('inserts, completes, and restores tasks cleanly', () async {
    final now = DateTime.utc(2026, 12, 14, 15, 0);
    await db.insertTask(
      TasksCompanion.insert(
        id: 't1',
        title: 'DBMS record',
        dueAtUtc: now.add(const Duration(hours: 2)),
        createdAtUtc: now,
      ),
    );

    var active = await db.watchActiveTasks().first;
    expect(active.length, 1);
    expect(active.first.title, 'DBMS record');

    await db.markTaskCompleted('t1', now.add(const Duration(minutes: 10)));
    active = await db.watchActiveTasks().first;
    expect(active, isEmpty);

    await db.restoreTask('t1');
    active = await db.watchActiveTasks().first;
    expect(active.length, 1);
    expect(active.first.completedAtUtc, isNull);
  });

  test('snoozeTask updates dueAtUtc, increments snoozeCount, and logs row', () async {
    final now = DateTime.utc(2026, 12, 14, 15, 0);
    final initialDue = now.add(const Duration(hours: 1));
    await db.insertTask(
      TasksCompanion.insert(
        id: 't2',
        title: 'LeetCode DP',
        kind: const Value(TaskKind.leetcode),
        dueAtUtc: initialDue,
        createdAtUtc: now,
      ),
    );

    final nextDue = initialDue.add(const Duration(minutes: 30));
    await db.snoozeTask(
      logId: 'log1',
      taskId: 't2',
      previousDueAtUtc: initialDue,
      newDueAtUtc: nextDue,
      nextSnoozeCount: 1,
      isLocked: false,
      loggedAtUtc: now,
    );

    final task = await db.getTaskById('t2');
    expect(task, isNotNull);
    expect(task!.snoozeCount, 1);
    expect(task.dueAtUtc.toUtc(), nextDue);

    final logs = await db.select(db.snoozeLogs).get();
    expect(logs.length, 1);
    expect(logs.first.taskId, 't2');
  });
}
