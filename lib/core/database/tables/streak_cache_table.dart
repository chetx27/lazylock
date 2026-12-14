import 'package:drift/drift.dart';

enum StreakProvider {
  leetcode,
  github,
}

@DataClassName('StreakCache')
class StreakCacheTable extends Table {
  @override
  String get tableName => 'streak_cache';

  TextColumn get provider => textEnum<StreakProvider>()();
  TextColumn get username => text()();
  BoolColumn get isCompletedToday =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastVerifiedAtUtc => dateTime()();
  TextColumn get lastEtag => text().nullable()();
  TextColumn get lastError => text().nullable()();
  TextColumn get lastSubmissionSummary => text().nullable()();

  @override
  Set<Column> get primaryKey => {provider};
}
