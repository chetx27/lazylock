import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:lazylock/core/database/tables/focus_sessions_table.dart';
import 'package:lazylock/core/database/tables/settings_table.dart';
import 'package:lazylock/core/database/tables/snooze_logs_table.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Tasks,
    FocusSessions,
    SnoozeLogs,
    StreakCacheTable,
    UserSettingsTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.open() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await into(userSettingsTable).insert(
            UserSettingsTableCompanion.insert(id: const Value(1)),
            mode: InsertMode.insertOrIgnore,
          );
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'lazylock_db');
  }

  /// Watches all currently active tasks ordered by due timestamp ascending.
  Stream<List<Task>> watchActiveTasks() {
    return (select(tasks)
          ..where((t) => t.status.equalsValue(TaskStatus.active))
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueAtUtc),
            (t) => OrderingTerm.asc(t.createdAtUtc),
          ]))
        .watch();
  }

  /// One-shot fetch of all currently active tasks (used by background isolates).
  Future<List<Task>> getActiveTasks() {
    return (select(tasks)
          ..where((t) => t.status.equalsValue(TaskStatus.active))
          ..orderBy([
            (t) => OrderingTerm.asc(t.dueAtUtc),
            (t) => OrderingTerm.asc(t.createdAtUtc),
          ]))
        .get();
  }

  /// Watches singleton user settings row (id = 1), seeding it if absent.
  Stream<UserSettings> watchUserSettings() async* {
    await ensureDefaultSettings();
    yield* (select(userSettingsTable)..where((s) => s.id.equals(1)))
        .watchSingle();
  }

  /// Fetches singleton user settings row (id = 1), seeding it if absent.
  Future<UserSettings> getUserSettings() async {
    await ensureDefaultSettings();
    return (select(userSettingsTable)..where((s) => s.id.equals(1)))
        .getSingle();
  }

  Future<void> ensureDefaultSettings() async {
    await into(userSettingsTable).insert(
      UserSettingsTableCompanion.insert(id: const Value(1)),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> updateUserSettings(UserSettingsTableCompanion patch) async {
    await ensureDefaultSettings();
    await (update(userSettingsTable)..where((s) => s.id.equals(1)))
        .write(patch);
  }

  /// Inserts a newly created active task.
  Future<void> insertTask(TasksCompanion companion) async {
    await into(tasks).insert(companion);
  }

  /// Fetches a single task by id.
  Future<Task?> getTaskById(String id) {
    return (select(tasks)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  /// Watches a single task reactively by id.
  Stream<Task?> watchTaskById(String id) {
    return (select(tasks)..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  /// Marks a task completed and stamps completion time.
  Future<void> markTaskCompleted(String id, DateTime completedAtUtc) async {
    await (update(tasks)..where((t) => t.id.equals(id))).write(
      TasksCompanion(
        status: const Value(TaskStatus.completed),
        completedAtUtc: Value(completedAtUtc.toUtc()),
      ),
    );
  }

  /// Soft-deletes a task so Undo can cleanly restore it.
  Future<void> softDeleteTask(String id) async {
    await (update(tasks)..where((t) => t.id.equals(id))).write(
      const TasksCompanion(
        status: Value(TaskStatus.deleted),
      ),
    );
  }

  /// Restores a previously completed or soft-deleted task back to active.
  Future<void> restoreTask(String id) async {
    await (update(tasks)..where((t) => t.id.equals(id))).write(
      const TasksCompanion(
        status: Value(TaskStatus.active),
        completedAtUtc: Value(null),
      ),
    );
  }

  /// Pushes a task's due time forward, updates snooze count, and logs it.
  Future<void> snoozeTask({
    required String logId,
    required String taskId,
    required DateTime previousDueAtUtc,
    required DateTime newDueAtUtc,
    required int nextSnoozeCount,
    required bool isLocked,
    required DateTime loggedAtUtc,
  }) async {
    await transaction(() async {
      await (update(tasks)..where((t) => t.id.equals(taskId))).write(
        TasksCompanion(
          dueAtUtc: Value(newDueAtUtc.toUtc()),
          snoozeCount: Value(nextSnoozeCount),
          isSnoozeLocked: Value(isLocked),
        ),
      );
      await into(snoozeLogs).insert(
        SnoozeLogsCompanion.insert(
          id: logId,
          taskId: taskId,
          actionType: SnoozeActionType.snooze,
          previousDueAtUtc: previousDueAtUtc.toUtc(),
          newDueAtUtc: newDueAtUtc.toUtc(),
          loggedAtUtc: loggedAtUtc.toUtc(),
        ),
      );
    });
  }

  /// Updates a task's due timestamp without modifying snooze count (e.g. triage/promote).
  Future<void> updateTaskDue(String taskId, DateTime newDueAtUtc) async {
    await (update(tasks)..where((t) => t.id.equals(taskId))).write(
      TasksCompanion(dueAtUtc: Value(newDueAtUtc.toUtc())),
    );
  }

  /// Pushes all supplied overdue tasks to tonight's target timestamp in a transaction.
  Future<void> pushTasksToTarget(
    List<String> taskIds,
    DateTime targetUtc,
  ) async {
    if (taskIds.isEmpty) return;
    await transaction(() async {
      await (update(tasks)..where((t) => t.id.isIn(taskIds))).write(
        TasksCompanion(dueAtUtc: Value(targetUtc.toUtc())),
      );
    });
  }

  /// Unlocks a snooze-locked task after completing the 120s focus gate.
  Future<void> unlockTaskAfterFocus(String taskId) async {
    await (update(tasks)..where((t) => t.id.equals(taskId))).write(
      const TasksCompanion(
        snoozeCount: Value(0),
        isSnoozeLocked: Value(false),
      ),
    );
  }

  /// Mandatory escape hatch: resets snooze lock, updates due time, and logs reason.
  Future<void> rescheduleTaskWithReason({
    required String logId,
    required String taskId,
    required String reason,
    required DateTime previousDueAtUtc,
    required DateTime newDueAtUtc,
    required DateTime loggedAtUtc,
  }) async {
    await transaction(() async {
      await (update(tasks)..where((t) => t.id.equals(taskId))).write(
        TasksCompanion(
          dueAtUtc: Value(newDueAtUtc.toUtc()),
          snoozeCount: const Value(0),
          isSnoozeLocked: const Value(false),
        ),
      );
      await into(snoozeLogs).insert(
        SnoozeLogsCompanion.insert(
          id: logId,
          taskId: taskId,
          actionType: SnoozeActionType.rescheduleWithReason,
          reason: Value(reason),
          previousDueAtUtc: previousDueAtUtc.toUtc(),
          newDueAtUtc: newDueAtUtc.toUtc(),
          loggedAtUtc: loggedAtUtc.toUtc(),
        ),
      );
    });
  }

  /// Updates the "Where Was I?" context breadcrumb for a task.
  Future<void> updateTaskContextNote({
    required String taskId,
    required String? note,
    required DateTime updatedAtUtc,
  }) async {
    final trimmed = note?.trim();
    await (update(tasks)..where((t) => t.id.equals(taskId))).write(
      TasksCompanion(
        lastContextNote:
            Value(trimmed != null && trimmed.isNotEmpty ? trimmed : null),
        lastContextUpdatedAtUtc: Value(updatedAtUtc.toUtc()),
      ),
    );
  }

  /// Persists a newly started FocusSession row.
  Future<void> startFocusSession({
    required String sessionId,
    required String taskId,
    required DateTime startedAtUtc,
    required bool wasUnlockSession,
  }) async {
    await into(focusSessions).insert(
      FocusSessionsCompanion.insert(
        id: sessionId,
        taskId: taskId,
        startedAtUtc: startedAtUtc.toUtc(),
        wasUnlockSession: Value(wasUnlockSession),
      ),
    );
  }

  /// Completes a FocusSession row and accumulates actualMinutes onto the task.
  Future<void> finishFocusSession({
    required String sessionId,
    required String taskId,
    required DateTime endedAtUtc,
    required int durationSeconds,
    required bool completedFullUnlock,
  }) async {
    await transaction(() async {
      await (update(focusSessions)..where((s) => s.id.equals(sessionId)))
          .write(
        FocusSessionsCompanion(
          endedAtUtc: Value(endedAtUtc.toUtc()),
          durationSeconds: Value(durationSeconds),
          completedFullUnlock: Value(completedFullUnlock),
        ),
      );

      final task = await getTaskById(taskId);
      if (task != null && durationSeconds >= 30) {
        final addedMinutes = (durationSeconds / 60).round().clamp(1, 720);
        await (update(tasks)..where((t) => t.id.equals(taskId))).write(
          TasksCompanion(
            actualMinutes: Value(task.actualMinutes + addedMinutes),
          ),
        );
      }
    });
  }

  /// Watches all cached streak provider states.
  Stream<List<StreakCache>> watchStreakCaches() {
    return select(streakCacheTable).watch();
  }

  /// Fetches cached state for a single streak provider.
  Future<StreakCache?> getStreakCache(StreakProvider provider) {
    return (select(streakCacheTable)
          ..where((s) => s.provider.equalsValue(provider)))
        .getSingleOrNull();
  }

  /// Inserts or replaces a streak cache entry.
  Future<void> upsertStreakCache(StreakCacheTableCompanion entry) async {
    await into(streakCacheTable).insertOnConflictUpdate(entry);
  }

  /// Deletes a cached streak row (e.g. when a username changes or clears).
  Future<void> clearStreakCache(StreakProvider provider) async {
    await (delete(streakCacheTable)
          ..where((s) => s.provider.equalsValue(provider)))
        .go();
  }

  /// Auto-completes active tasks matching [kind] that are due before end of today
  /// (including overdue) when a streak API confirms completion. Returns their titles.
  Future<List<String>> completeActiveTasksByKind({
    required TaskKind kind,
    required DateTime completedAtUtc,
    required DateTime endOfTodayUtc,
  }) async {
    final matching = await (select(tasks)
          ..where(
            (t) =>
                t.status.equalsValue(TaskStatus.active) &
                t.kind.equals(kind.name) &
                t.dueAtUtc.isSmallerOrEqualValue(endOfTodayUtc.toUtc()),
          ))
        .get();

    if (matching.isEmpty) return const [];

    await transaction(() async {
      await (update(tasks)
            ..where((t) => t.id.isIn(matching.map((e) => e.id).toList())))
          .write(
        TasksCompanion(
          status: const Value(TaskStatus.completed),
          completedAtUtc: Value(completedAtUtc.toUtc()),
        ),
      );
    });

    return matching.map((e) => e.title).toList();
  }

  /// Watches the most recent completed tasks with valid duration data for Time Truth.
  Stream<List<Task>> watchRecentCompletedTasksForTruth({int limit = 20}) {
    return (select(tasks)
          ..where(
            (t) =>
                t.status.equalsValue(TaskStatus.completed) &
                t.actualMinutes.isBiggerThanValue(0) &
                t.estimatedMinutes.isBiggerThanValue(0) &
                t.completedAtUtc.isNotNull(),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.completedAtUtc)])
          ..limit(limit))
        .watch();
  }

  /// Updates a task's estimated duration (e.g. accepting a Time Truth suggestion).
  Future<void> updateTaskEstimate(String taskId, int estimatedMinutes) async {
    final safeMinutes = estimatedMinutes.clamp(5, 720);
    await (update(tasks)..where((t) => t.id.equals(taskId))).write(
      TasksCompanion(estimatedMinutes: Value(safeMinutes)),
    );
  }
}
