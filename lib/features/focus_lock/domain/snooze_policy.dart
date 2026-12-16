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

