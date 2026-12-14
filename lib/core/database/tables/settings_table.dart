import 'package:drift/drift.dart';

@DataClassName('UserSettings')
class UserSettingsTable extends Table {
  @override
  String get tableName => 'user_settings';

  IntColumn get id => integer().withDefault(const Constant(1))();
  IntColumn get sleepStartMinutesFromMidnight =>
      integer().withDefault(const Constant(1410))(); // 23:30
  IntColumn get sleepEndMinutesFromMidnight =>
      integer().withDefault(const Constant(450))(); // 07:30
  IntColumn get lastCallMinutesFromMidnight =>
      integer().withDefault(const Constant(1350))(); // 22:30
  IntColumn get nightCheckMinutesFromMidnight =>
      integer().withDefault(const Constant(1200))(); // 20:00
  BoolColumn get nightCheckEnabled =>
      boolean().withDefault(const Constant(true))();
  TextColumn get leetcodeUsername => text().nullable()();
  TextColumn get githubUsername => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
