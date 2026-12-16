import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';

/// Outcome of attempting to snooze a task under the 3-strike lock policy.
sealed class SnoozeDecision {
  const SnoozeDecision();
}

class SnoozeAccepted extends SnoozeDecision {
  const SnoozeAccepted({
    required this.previousDueAtUtc,
    required this.newDueAtUtc,
    required this.nextSnoozeCount,
    required this.isNowLocked,
    required this.wasDeferredToWake,
  });

  final DateTime previousDueAtUtc;
  final DateTime newDueAtUtc;
  final int nextSnoozeCount;
  final bool isNowLocked;
  final bool wasDeferredToWake;
}

class SnoozeRejectedLocked extends SnoozeDecision {
  const SnoozeRejectedLocked({
    required this.taskId,
    required this.snoozeCount,
  });

  final String taskId;
  final int snoozeCount;
}

/// Outcome of completing or stopping a focus session relative to the 2-min unlock gate.
class FocusUnlockEvaluation {
  const FocusUnlockEvaluation({
    required this.unlocked,
    required this.elapsedSeconds,
    required this.remainingSeconds,
  });

  final bool unlocked;
  final int elapsedSeconds;
  final int remainingSeconds;
}

/// Outcome of using the mandatory "Reschedule with a reason" escape hatch.
class RescheduleWithReasonDecision {
  const RescheduleWithReasonDecision({
    required this.reason,
    required this.previousDueAtUtc,
    required this.newDueAtUtc,
  });

  final String reason;
  final DateTime previousDueAtUtc;
  final DateTime newDueAtUtc;
}

/// Explicit finite state machine governing LazyLock's 3-snooze lock & escape hatches.
abstract final class SnoozePolicy {
  static const int maxFreeSnoozes = 3;
  static const int unlockDurationSeconds = 120;

  static const List<String> presetReasons = [
    'Exam clash',
    'Underestimated time',
    'Blocked / waiting',
    'Low energy',
  ];

  static bool isLocked(Task task) {
    return task.isSnoozeLocked || task.snoozeCount >= maxFreeSnoozes;
  }

  static bool canSnooze(Task task) => !isLocked(task);

  /// Evaluates a snooze attempt. Rejects if already locked (`snoozeCount >= 3`),
  /// otherwise pushes due time forward (respecting Quiet Hours) and locks on #3.
  static SnoozeDecision attemptSnooze(
    Task task, {
    required DateTime nowUtc,
    Duration offset = const Duration(minutes: 30),
    int sleepStartMinutes = 1410,
    int sleepEndMinutes = 450,
  }) {
    if (isLocked(task)) {
      return SnoozeRejectedLocked(
        taskId: task.id,
        snoozeCount: task.snoozeCount,
      );
    }

    final baseUtc = task.dueAtUtc.toUtc().isAfter(nowUtc)
        ? task.dueAtUtc.toUtc()
        : nowUtc;
    final rawNextLocal = baseUtc.add(offset).toLocal();
    final adjustment = QuietHoursCalculator.deferIfQuiet(
      rawNextLocal,
      sleepStartMinutes: sleepStartMinutes,
      sleepEndMinutes: sleepEndMinutes,
    );

    final nextCount = task.snoozeCount + 1;
    final nowLocked = nextCount >= maxFreeSnoozes;

    return SnoozeAccepted(
      previousDueAtUtc: task.dueAtUtc.toUtc(),
      newDueAtUtc: adjustment.fireAtLocal.toUtc(),
      nextSnoozeCount: nextCount,
      isNowLocked: nowLocked,
      wasDeferredToWake: adjustment.wasDeferred,
    );
  }

  /// Evaluates whether [elapsedFocusSeconds] satisfies the 120-second unlock gate.
  static FocusUnlockEvaluation evaluateFocusUnlock({
    required int elapsedFocusSeconds,
  }) {
    final safeElapsed = elapsedFocusSeconds < 0 ? 0 : elapsedFocusSeconds;
    final unlocked = safeElapsed >= unlockDurationSeconds;
    final remaining = unlocked ? 0 : (unlockDurationSeconds - safeElapsed);

    return FocusUnlockEvaluation(
      unlocked: unlocked,
      elapsedSeconds: safeElapsed,
      remainingSeconds: remaining,
    );
  }

  /// Mandatory escape hatch #1: always allowed even when snooze-locked.
  /// Resets the lock and logs the reason.
  static RescheduleWithReasonDecision rescheduleWithReason(
    Task task, {
    required String rawReason,
    required DateTime newDueLocal,
    required DateTime nowLocal,
  }) {
    final trimmed = rawReason.trim();
    final safeReason = trimmed.isEmpty ? 'Rescheduled' : trimmed;
    final clampedDueLocal = newDueLocal.isAfter(nowLocal)
        ? newDueLocal
        : nowLocal.add(const Duration(minutes: 15));

    return RescheduleWithReasonDecision(
      reason: safeReason,
      previousDueAtUtc: task.dueAtUtc.toUtc(),
      newDueAtUtc: clampedDueLocal.toUtc(),
    );
  }

  /// Mandatory escape hatch #2: deleting a task is never blocked.
  static bool canDeleteTask(Task task) => true;
}
