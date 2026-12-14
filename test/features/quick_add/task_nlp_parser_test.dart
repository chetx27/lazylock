import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';

void main() {
  group('TaskNlpParser', () {
    test('parses "tonight" before 9 PM as today 21:00', () {
      final now = DateTime(2026, 12, 14, 15, 20);
      final draft = TaskNlpParser.parse('leetcode tonight', nowLocal: now);

      expect(draft.cleanTitle, 'leetcode');
      expect(draft.kind, TaskKind.leetcode);
      expect(draft.hasExplicitTime, isTrue);
      expect(draft.dueAtLocal, DateTime(2026, 12, 14, 21, 0));
    });

    test('parses late-night "tonight" at 21:30 as now + 1h (22:30)', () {
      final now = DateTime(2026, 12, 14, 21, 30);
      final draft = TaskNlpParser.parse('push git repo tonight', nowLocal: now);

      expect(draft.cleanTitle, 'push git repo');
      expect(draft.kind, TaskKind.gitProject);
      expect(draft.dueAtLocal, DateTime(2026, 12, 14, 22, 30));
    });

    test('caps late-night "tonight" at 23:30 when now is 22:50', () {
      final now = DateTime(2026, 12, 14, 22, 50);
      final draft = TaskNlpParser.parse('dbms tonight', nowLocal: now);

      expect(draft.cleanTitle, 'dbms');
      expect(draft.dueAtLocal, DateTime(2026, 12, 14, 23, 30));
    });

    test('keeps very late "tonight" at 23:45 in the future (now + 30m)', () {
      final now = DateTime(2026, 12, 14, 23, 45);
      final draft = TaskNlpParser.parse('submit lab tonight', nowLocal: now);

      expect(draft.cleanTitle, 'submit lab');
      expect(draft.dueAtLocal, DateTime(2026, 12, 15, 0, 15));
    });

    test('parses "tomorrow" and "tmrw" with default 9:00 AM and explicit time', () {
      final now = DateTime(2026, 12, 14, 14, 0);
      final d1 = TaskNlpParser.parse('OS assignment tmrw', nowLocal: now);
      final d2 = TaskNlpParser.parse('OS assignment tomorrow 6:30pm', nowLocal: now);

      expect(d1.cleanTitle, 'OS assignment');
      expect(d1.dueAtLocal, DateTime(2026, 12, 15, 9, 0));

      expect(d2.cleanTitle, 'OS assignment');
      expect(d2.dueAtLocal, DateTime(2026, 12, 15, 18, 30));
    });

