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

