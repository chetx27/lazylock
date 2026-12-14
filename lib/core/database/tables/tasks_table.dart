import 'package:drift/drift.dart';

/// Invisible auto-detected task category used for streak & context workflows.
enum TaskKind {
  general,
  leetcode,
  gitProject,
}

/// Lifecycle state of a task in Drift.
enum TaskStatus {
  active,
  completed,
  deleted,
}

@TableIndex(name: 'idx_tasks_status_due', columns: {#status, #dueAtUtc})
class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get kind => text()
      .withDefault(Constant(TaskKind.general.name))
      .map(const EnumNameConverter(TaskKind.values))();
  TextColumn get status => text()
      .withDefault(Constant(TaskStatus.active.name))
      .map(const EnumNameConverter(TaskStatus.values))();
  DateTimeColumn get dueAtUtc => dateTime()();
  TextColumn get recurrenceRule => text().nullable()();
  IntColumn get estimatedMinutes => integer().withDefault(const Constant(30))();
  IntColumn get actualMinutes => integer().withDefault(const Constant(0))();
  IntColumn get snoozeCount => integer().withDefault(const Constant(0))();
  BoolColumn get isSnoozeLocked =>
      boolean().withDefault(const Constant(false))();
  TextColumn get lastContextNote => text().nullable()();
  DateTimeColumn get lastContextUpdatedAtUtc => dateTime().nullable()();
  DateTimeColumn get createdAtUtc => dateTime()();
  DateTimeColumn get completedAtUtc => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
