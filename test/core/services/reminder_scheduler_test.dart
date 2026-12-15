import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/services/reminder_scheduler.dart';

UserSettings _settings({
  int sleepStart = 1410, // 23:30
  int sleepEnd = 450, // 07:30
  int lastCall = 1350, // 22:30
  int nightCheck = 1200, // 20:00
  bool nightCheckEnabled = true,
}) {
  return UserSettings(
    id: 1,
    sleepStartMinutesFromMidnight: sleepStart,
    sleepEndMinutesFromMidnight: sleepEnd,
    lastCallMinutesFromMidnight: lastCall,
    nightCheckMinutesFromMidnight: nightCheck,
    nightCheckEnabled: nightCheckEnabled,
    leetcodeUsername: null,
    githubUsername: null,
  );
}

Task _task({
  required String id,
  required String title,
  required DateTime dueLocal,
  TaskKind kind = TaskKind.general,
  TaskStatus status = TaskStatus.active,
  int snoozeCount = 0,
  bool isSnoozeLocked = false,
}) {
  return Task(
    id: id,
    title: title,
    kind: kind,
    status: status,
    dueAtUtc: dueLocal.toUtc(),
    recurrenceRule: null,
    estimatedMinutes: 30,
    actualMinutes: 0,
    snoozeCount: snoozeCount,
    isSnoozeLocked: isSnoozeLocked,
    lastContextNote: null,
    lastContextUpdatedAtUtc: null,
    createdAtUtc: dueLocal.subtract(const Duration(hours: 1)).toUtc(),
    completedAtUtc: null,
  );
}

void main() {
  group('ReminderScheduler', () {
    test('produces empty plan and skips Night Check when 0 active tasks exist', () {
      final now = DateTime(2026, 12, 15, 13, 0);
      final done = _task(
        id: 'done-1',
        title: 'Already done',
        dueLocal: now.add(const Duration(hours: 2)),
        status: TaskStatus.completed,
      );

      final plan = ReminderScheduler.buildPlan(
        activeTasks: [done],
        settings: _settings(),
        nowLocal: now,
      );

      expect(plan.reminders, isEmpty);
      expect(plan.droppedLastCallAsSuperseded, isFalse);
    });

    test('schedules 3-stage ladder (T-0, T+30m, Last Call) plus 8 PM Night Check', () {
      final now = DateTime(2026, 12, 15, 13, 0);
      final due = DateTime(2026, 12, 15, 16, 0);
      final task = _task(id: 't1', title: 'DBMS record', dueLocal: due);

      final plan = ReminderScheduler.buildPlan(
        activeTasks: [task],
        settings: _settings(),
        nowLocal: now,
      );

      expect(plan.reminders.length, 4);
      expect(plan.reminders[0].kind, ReminderKind.due);
      expect(plan.reminders[0].fireAtLocal, DateTime(2026, 12, 15, 16, 0));
      expect(plan.reminders[0].allowSnoozeAction, isTrue);

      expect(plan.reminders[1].kind, ReminderKind.followUpNudge);
      expect(plan.reminders[1].fireAtLocal, DateTime(2026, 12, 15, 16, 30));

      expect(plan.reminders[2].kind, ReminderKind.nightCheckDigest);
      expect(plan.reminders[2].fireAtLocal, DateTime(2026, 12, 15, 20, 0));

      expect(plan.reminders[3].kind, ReminderKind.lastCall);
      expect(plan.reminders[3].fireAtLocal, DateTime(2026, 12, 15, 22, 30));
    });

    test('defers quiet-hours T-0 to 07:45 and deduplicates colliding T+30m nudge', () {
      final now = DateTime(2026, 12, 15, 22, 45);
      final quietDue = DateTime(2026, 12, 15, 23, 45);
      final task = _task(id: 't-late', title: 'Late push', dueLocal: quietDue);

      final plan = ReminderScheduler.buildPlan(
        activeTasks: [task],
        settings: _settings(),
        nowLocal: now,
      );

      final taskReminders = plan.reminders.where((r) => r.taskId == 't-late').toList();
      expect(taskReminders.length, 1);
      expect(taskReminders.first.kind, ReminderKind.due);
      expect(taskReminders.first.wasDeferredFromQuietHours, isTrue);
      expect(taskReminders.first.fireAtLocal, DateTime(2026, 12, 16, 7, 45));
    });

    test('drops Last Call when Sleep Start precedes Last Call time', () {
      final now = DateTime(2026, 12, 15, 15, 0);
      final task = _task(
        id: 't-early',
        title: 'OS notes',
        dueLocal: DateTime(2026, 12, 15, 18, 0),
      );

      final plan = ReminderScheduler.buildPlan(
        activeTasks: [task],
        settings: _settings(
          sleepStart: 1320, // 22:00
          lastCall: 1350, // 22:30 (inside sleep!)
        ),
        nowLocal: now,
      );

      expect(plan.droppedLastCallAsSuperseded, isTrue);
      expect(
        plan.reminders.where((r) => r.kind == ReminderKind.lastCall),
        isEmpty,
      );
    });

    test('disables Snooze 30m and enables Unlock prompt when task is locked (3/3)', () {
      final now = DateTime(2026, 12, 15, 14, 0);
      final lockedTask = _task(
        id: 'locked-1',
        title: 'LeetCode Hard',
        dueLocal: DateTime(2026, 12, 15, 15, 0),
        snoozeCount: 3,
        isSnoozeLocked: true,
      );

      final plan = ReminderScheduler.buildPlan(
        activeTasks: [lockedTask],
        settings: _settings(nightCheckEnabled: false),
        nowLocal: now,
      );

      final dueReminder =
          plan.reminders.firstWhere((r) => r.kind == ReminderKind.due);
      expect(dueReminder.allowSnoozeAction, isFalse);
      expect(dueReminder.isLockedUnlockPrompt, isTrue);
    });

    test('flags uncompleted LeetCode and GitHub streaks inside Night Check digest', () {
      final now = DateTime(2026, 12, 15, 18, 0);
      final tasks = [
        _task(
          id: 'lc',
          title: 'LeetCode daily',
          dueLocal: DateTime(2026, 12, 15, 21, 0),
          kind: TaskKind.leetcode,
        ),
        _task(
          id: 'git',
          title: 'Git push',
          dueLocal: DateTime(2026, 12, 15, 21, 30),
          kind: TaskKind.gitProject,
        ),
      ];

      final plan = ReminderScheduler.buildPlan(
        activeTasks: tasks,
        settings: _settings(),
        nowLocal: now,
        leetcodeCompletedToday: false,
        githubCompletedToday: true,
      );

      final digest = plan.reminders
          .firstWhere((r) => r.kind == ReminderKind.nightCheckDigest);
      expect(digest.body, contains('LeetCode daily (streak at risk!)'));
      expect(digest.body, isNot(contains('Git push (streak at risk!)')));
    });

    test('generates deterministic FNV-1a notification IDs across invocations', () {
      final idA = ReminderScheduler.stableId('task-abc:due');
      final idB = ReminderScheduler.stableId('task-abc:due');
      final idOther = ReminderScheduler.stableId('task-abc:nudge');

      expect(idA, idB);
      expect(idA, isNot(idOther));
      expect(idA, greaterThanOrEqualTo(100));
      expect(idA, lessThan(900000));
    });
  });
}
