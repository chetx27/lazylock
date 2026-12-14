import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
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

