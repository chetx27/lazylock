import 'package:drift/drift.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';

class FocusSessions extends Table {
  TextColumn get id => text()();
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get startedAtUtc => dateTime()();
  DateTimeColumn get endedAtUtc => dateTime().nullable()();
  IntColumn get durationSeconds => integer().withDefault(const Constant(0))();
  BoolColumn get wasUnlockSession =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get completedFullUnlock =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
