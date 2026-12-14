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

