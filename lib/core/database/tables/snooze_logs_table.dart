import 'package:drift/drift.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';

enum SnoozeActionType {
  snooze,
  rescheduleWithReason,
}

class SnoozeLogs extends Table {
  TextColumn get id => text()();
  TextColumn get taskId =>
      text().references(Tasks, #id, onDelete: KeyAction.cascade)();
  TextColumn get actionType => textEnum<SnoozeActionType>()();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get previousDueAtUtc => dateTime()();
  DateTimeColumn get newDueAtUtc => dateTime()();
  DateTimeColumn get loggedAtUtc => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
