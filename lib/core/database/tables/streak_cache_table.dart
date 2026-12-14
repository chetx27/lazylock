import 'package:drift/drift.dart';

enum StreakProvider {
  leetcode,
  github,
}

@DataClassName('StreakCache')
class StreakCacheTable extends Table {
  @override
  String get tableName => 'streak_cache';

