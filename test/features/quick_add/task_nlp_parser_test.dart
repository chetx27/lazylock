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

    test('parses relative durations "in 2h" and "in 45m"', () {
      final now = DateTime(2026, 12, 14, 10, 15);
      final d1 = TaskNlpParser.parse('review PR in 2h', nowLocal: now);
      final d2 = TaskNlpParser.parse('lc daily in 45m', nowLocal: now);

      expect(d1.cleanTitle, 'review PR');
      expect(d1.kind, TaskKind.gitProject);
      expect(d1.dueAtLocal, DateTime(2026, 12, 14, 12, 15));

      expect(d2.cleanTitle, 'lc');
      expect(d2.kind, TaskKind.leetcode);
      expect(d2.recurrenceRule, 'daily');
      expect(d2.dueAtLocal, DateTime(2026, 12, 14, 11, 0));
    });

    test('rolls past explicit time today to tomorrow and sets rolledToTomorrow', () {
      final now = DateTime(2026, 12, 14, 14, 0); // 2:00 PM
      final draft = TaskNlpParser.parse('standup 9am', nowLocal: now);

      expect(draft.cleanTitle, 'standup');
      expect(draft.rolledToTomorrow, isTrue);
      expect(draft.dueAtLocal, DateTime(2026, 12, 15, 9, 0));
    });

    test('parses "midnight" as 23:59 and "noon" as 12:00', () {
      final now = DateTime(2026, 12, 14, 10, 0);
      final dMid = TaskNlpParser.parse('lab upload midnight', nowLocal: now);
      final dNoon = TaskNlpParser.parse('email prof noon', nowLocal: now);

      expect(dMid.cleanTitle, 'lab upload');
      expect(dMid.dueAtLocal, DateTime(2026, 12, 14, 23, 59));

      expect(dNoon.cleanTitle, 'email prof');
      expect(dNoon.dueAtLocal, DateTime(2026, 12, 14, 12, 0));
    });

    test('parses 24-hour time like 17:00', () {
      final now = DateTime(2026, 12, 14, 11, 0);
      final draft = TaskNlpParser.parse('compiler lab 17:00', nowLocal: now);

      expect(draft.cleanTitle, 'compiler lab');
      expect(draft.dueAtLocal, DateTime(2026, 12, 14, 17, 0));
    });

    test('rolls weekday forward when Friday 5pm is typed on Friday 6pm', () {
      // Dec 18, 2026 is a Friday.
      final friday6pm = DateTime(2026, 12, 18, 18, 0);
      final draft = TaskNlpParser.parse('DBMS record fri 5pm', nowLocal: friday6pm);

      expect(draft.cleanTitle, 'DBMS record');
      expect(draft.dueAtLocal, DateTime(2026, 12, 25, 17, 0));
    });

    test('keeps weekday on same day when target time has not passed yet', () {
      // Dec 18, 2026 is a Friday.
      final friday2pm = DateTime(2026, 12, 18, 14, 0);
      final draft = TaskNlpParser.parse('DBMS record fri 5pm', nowLocal: friday2pm);

      expect(draft.cleanTitle, 'DBMS record');
      expect(draft.dueAtLocal, DateTime(2026, 12, 18, 17, 0));
    });

    test('parses "next tue 10:30am" to upcoming Tuesday', () {
      // Dec 14, 2026 is a Monday.
      final monday = DateTime(2026, 12, 14, 9, 0);
      final draft = TaskNlpParser.parse(
        'DSA quiz next tue 10:30am',
        nowLocal: monday,
      );

      expect(draft.cleanTitle, 'DSA quiz');
      expect(draft.kind, TaskKind.leetcode);
      expect(draft.dueAtLocal, DateTime(2026, 12, 15, 10, 30));
    });

    test('parses recurrence rules: daily, weekdays, every mon', () {
      final monday = DateTime(2026, 12, 14, 10, 0);
      final dDaily = TaskNlpParser.parse('leetcode daily 9pm', nowLocal: monday);
      final dWeekdays = TaskNlpParser.parse('commit code weekdays 8pm', nowLocal: monday);
      final dEveryMon = TaskNlpParser.parse('weekly sync every mon 5pm', nowLocal: monday);

      expect(dDaily.recurrenceRule, 'daily');
      expect(dDaily.cleanTitle, 'leetcode');
      expect(dDaily.dueAtLocal, DateTime(2026, 12, 14, 21, 0));

      expect(dWeekdays.recurrenceRule, 'weekdays');
      expect(dWeekdays.kind, TaskKind.gitProject);
      expect(dWeekdays.cleanTitle, 'commit code');
      expect(dWeekdays.dueAtLocal, DateTime(2026, 12, 14, 20, 0));

      expect(dEveryMon.recurrenceRule, 'weekly:mon');
      expect(dEveryMon.cleanTitle, 'weekly sync');
      expect(dEveryMon.dueAtLocal, DateTime(2026, 12, 14, 17, 0));
    });

    test('extracts optional duration hints without breaking 12h clock times', () {
      final now = DateTime(2026, 12, 14, 12, 0);
      final d1 = TaskNlpParser.parse('graph DP 1.5h tonight', nowLocal: now);
      final d2 = TaskNlpParser.parse('read paper for 45 mins 5pm', nowLocal: now);
      final d3 = TaskNlpParser.parse('project refactor 2 hrs tmrw', nowLocal: now);

      expect(d1.estimatedMinutes, 90);
      expect(d1.hasExplicitDuration, isTrue);
      expect(d1.cleanTitle, 'graph DP');

      expect(d2.estimatedMinutes, 45);
      expect(d2.cleanTitle, 'read paper');
      expect(d2.dueAtLocal, DateTime(2026, 12, 14, 17, 0));

      expect(d3.estimatedMinutes, 120);
      expect(d3.kind, TaskKind.gitProject);
      expect(d3.cleanTitle, 'project refactor');
    });

    test('strips dangling prepositions cleanly', () {
      final now = DateTime(2026, 12, 14, 10, 0);
      final draft = TaskNlpParser.parse(
        'DBMS record by fri at 5pm',
        nowLocal: now,
      );

      expect(draft.cleanTitle, 'DBMS record');
      expect(draft.dueAtLocal, DateTime(2026, 12, 18, 17, 0));
    });

    test('returns null dueAtLocal and hasExplicitTime=false when no time found', () {
      final now = DateTime(2026, 12, 14, 10, 0);
      final draft = TaskNlpParser.parse('read OS chapter 4', nowLocal: now);

      expect(draft.cleanTitle, 'read OS chapter 4');
      expect(draft.hasExplicitTime, isFalse);
      expect(draft.dueAtLocal, isNull);
      expect(draft.kind, TaskKind.general);
      expect(draft.estimatedMinutes, 30);
    });
  });
}
