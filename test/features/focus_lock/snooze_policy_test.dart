import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';

Task _task({
  int snoozeCount = 0,
  bool isSnoozeLocked = false,
  DateTime? dueLocal,
}) {
  final due = dueLocal ?? DateTime(2026, 12, 16, 15, 0);
  return Task(
    id: 't1',
    title: 'DBMS lab record',
    kind: TaskKind.general,
    status: TaskStatus.active,
    dueAtUtc: due.toUtc(),
    recurrenceRule: null,
    estimatedMinutes: 30,
    actualMinutes: 0,
    snoozeCount: snoozeCount,
    isSnoozeLocked: isSnoozeLocked,
    lastContextNote: null,
    lastContextUpdatedAtUtc: null,
    createdAtUtc: due.subtract(const Duration(hours: 1)).toUtc(),
    completedAtUtc: null,
  );
}

void main() {
  group('SnoozePolicy FSM', () {
    test('transitions 0 -> 1 -> 2 -> 3 (locked) across successive snoozes', () {
      final now = DateTime(2026, 12, 16, 14, 0);
      var current = _task(dueLocal: DateTime(2026, 12, 16, 15, 0));

      // Snooze 1
      final d1 = SnoozePolicy.attemptSnooze(current, nowUtc: now.toUtc());
      expect(d1, isA<SnoozeAccepted>());
      final a1 = d1 as SnoozeAccepted;
      expect(a1.nextSnoozeCount, 1);
      expect(a1.isNowLocked, isFalse);

      // Snooze 2
      current = _task(
        snoozeCount: a1.nextSnoozeCount,
        isSnoozeLocked: a1.isNowLocked,
        dueLocal: a1.newDueAtUtc.toLocal(),
      );
      final d2 = SnoozePolicy.attemptSnooze(current, nowUtc: now.toUtc());
      expect(d2, isA<SnoozeAccepted>());
      final a2 = d2 as SnoozeAccepted;
      expect(a2.nextSnoozeCount, 2);
      expect(a2.isNowLocked, isFalse);

      // Snooze 3 -> locks!
      current = _task(
        snoozeCount: a2.nextSnoozeCount,
        isSnoozeLocked: a2.isNowLocked,
        dueLocal: a2.newDueAtUtc.toLocal(),
      );
      final d3 = SnoozePolicy.attemptSnooze(current, nowUtc: now.toUtc());
      expect(d3, isA<SnoozeAccepted>());
      final a3 = d3 as SnoozeAccepted;
      expect(a3.nextSnoozeCount, 3);
      expect(a3.isNowLocked, isTrue);
    });

    test('rejects snooze attempt once task is locked (3/3)', () {
      final now = DateTime(2026, 12, 16, 16, 0);
      final lockedTask = _task(snoozeCount: 3, isSnoozeLocked: true);

      final decision = SnoozePolicy.attemptSnooze(
        lockedTask,
        nowUtc: now.toUtc(),
      );

      expect(decision, isA<SnoozeRejectedLocked>());
      expect(SnoozePolicy.canSnooze(lockedTask), isFalse);
    });

    test('defers snooze past Quiet Hours to wakeTime + 15m', () {
      final now = DateTime(2026, 12, 16, 23, 15);
      final task = _task(dueLocal: now);

      final decision = SnoozePolicy.attemptSnooze(
        task,
        nowUtc: now.toUtc(),
        sleepStartMinutes: 1410, // 23:30
        sleepEndMinutes: 450, // 07:30
      );

      final accepted = decision as SnoozeAccepted;
      expect(accepted.wasDeferredToWake, isTrue);
      expect(accepted.newDueAtUtc.toLocal(), DateTime(2026, 12, 17, 7, 45));
    });

    test('distinguishes 119s (still locked) vs 120s (unlocked) focus gate', () {
      final at119 = SnoozePolicy.evaluateFocusUnlock(elapsedFocusSeconds: 119);
      expect(at119.unlocked, isFalse);
      expect(at119.remainingSeconds, 1);

      final at120 = SnoozePolicy.evaluateFocusUnlock(elapsedFocusSeconds: 120);
      expect(at120.unlocked, isTrue);
      expect(at120.remainingSeconds, 0);
    });

    test('allows rescheduleWithReason and delete even when snooze-locked', () {
      final now = DateTime(2026, 12, 16, 18, 0);
      final lockedTask = _task(snoozeCount: 3, isSnoozeLocked: true);
      final newDue = DateTime(2026, 12, 17, 9, 0);

      final decision = SnoozePolicy.rescheduleWithReason(
        lockedTask,
        rawReason: '  Exam clash  ',
        newDueLocal: newDue,
        nowLocal: now,
      );

      expect(decision.reason, 'Exam clash');
      expect(decision.newDueAtUtc, newDue.toUtc());
      expect(SnoozePolicy.canDeleteTask(lockedTask), isTrue);
    });
  });
}
