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

