import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/snooze_logs_table.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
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

  test('unlockTaskAfterFocus, rescheduleWithReason, contextNote, and focusSession persist cleanly', () async {
    final now = DateTime.utc(2026, 12, 16, 15, 0);
    await db.insertTask(
      TasksCompanion.insert(
        id: 't3',
        title: 'Push GitHub PR',
        kind: const Value(TaskKind.gitProject),
        dueAtUtc: now,
        snoozeCount: const Value(3),
        isSnoozeLocked: const Value(true),
        createdAtUtc: now,
      ),
    );

    await db.startFocusSession(
      sessionId: 'fs1',
      taskId: 't3',
      startedAtUtc: now,
      wasUnlockSession: true,
    );
    await db.finishFocusSession(
      sessionId: 'fs1',
      taskId: 't3',
      endedAtUtc: now.add(const Duration(seconds: 125)),
      durationSeconds: 125,
      completedFullUnlock: true,
    );
    await db.unlockTaskAfterFocus('t3');
    await db.updateTaskContextNote(
      taskId: 't3',
      note: 'Fixing DP base case on line 42',
      updatedAtUtc: now.add(const Duration(minutes: 3)),
    );

    var task = (await db.getTaskById('t3'))!;
    expect(task.snoozeCount, 0);
    expect(task.isSnoozeLocked, isFalse);
    expect(task.actualMinutes, 2);
    expect(task.lastContextNote, 'Fixing DP base case on line 42');

    final newDue = now.add(const Duration(hours: 6));
    await db.rescheduleTaskWithReason(
      logId: 'log2',
      taskId: 't3',
      reason: 'Exam clash',
      previousDueAtUtc: task.dueAtUtc,
      newDueAtUtc: newDue,
      loggedAtUtc: now.add(const Duration(minutes: 4)),
    );

    task = (await db.getTaskById('t3'))!;
    expect(task.dueAtUtc.toUtc(), newDue);
    final logs = await db.select(db.snoozeLogs).get();
    expect(logs.single.actionType, SnoozeActionType.rescheduleWithReason);
    expect(logs.single.reason, 'Exam clash');
  });

  test('streak cache upsert and completeActiveTasksByKind work cleanly', () async {
    final now = DateTime.utc(2026, 12, 21, 10, 0);
    await db.insertTask(
      TasksCompanion.insert(
        id: 'lc-today',
        title: 'LeetCode daily',
        kind: const Value(TaskKind.leetcode),
        dueAtUtc: now.add(const Duration(hours: 2)),
        createdAtUtc: now,
      ),
    );
    await db.upsertStreakCache(
      StreakCacheTableCompanion(
        provider: const Value(StreakProvider.leetcode),
        username: const Value('chetx27'),
        isCompletedToday: const Value(true),
        lastVerifiedAtUtc: Value(now),
        lastSubmissionSummary: const Value('AC: Two Sum'),
      ),
    );

    final cache = await db.getStreakCache(StreakProvider.leetcode);
    expect(cache, isNotNull);
    expect(cache!.isCompletedToday, isTrue);

    final completed = await db.completeActiveTasksByKind(
      kind: TaskKind.leetcode,
      completedAtUtc: now,
      endOfTodayUtc: now.add(const Duration(hours: 10)),
    );
    expect(completed, ['LeetCode daily']);
    expect(await db.getActiveTasks(), isEmpty);

    await db.clearStreakCache(StreakProvider.leetcode);
    expect(await db.getStreakCache(StreakProvider.leetcode), isNull);
  });

  test('watchRecentCompletedTasksForTruth and updateTaskEstimate work cleanly', () async {
    final now = DateTime.utc(2026, 12, 22, 10, 0);
    await db.insertTask(
      TasksCompanion.insert(
        id: 'tt-1',
        title: 'Write compiler lab',
        dueAtUtc: now,
        estimatedMinutes: const Value(30),
        actualMinutes: const Value(50),
        status: const Value(TaskStatus.completed),
        completedAtUtc: Value(now),
        createdAtUtc: now,
      ),
    );

    final samples = await db.watchRecentCompletedTasksForTruth().first;
    expect(samples.length, 1);
    expect(samples.first.actualMinutes, 50);

    await db.updateTaskEstimate('tt-1', 48);
    final updated = await db.getTaskById('tt-1');
    expect(updated?.estimatedMinutes, 48);
  });
}
