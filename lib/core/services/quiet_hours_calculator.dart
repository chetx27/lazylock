import 'package:lazylock/core/database/app_database.dart';

/// Result of evaluating a candidate reminder timestamp against Quiet Hours.
class QuietHoursAdjustment {
  const QuietHoursAdjustment({
    required this.fireAtLocal,
    required this.wasDeferred,
  });

  final DateTime fireAtLocal;
  final bool wasDeferred;
}

/// Pure Dart Quiet Hours engine with midnight wrap-around safety.
abstract final class QuietHoursCalculator {
  static const Duration defaultWakeGrace = Duration(minutes: 15);

  /// Returns true when [candidateLocal] falls strictly inside the sleep window.
  ///
  /// [sleepStartMinutes] and [sleepEndMinutes] are minutes from midnight [0..1439].
  /// Handles both wrap-around windows (e.g. 23:30 -> 07:30) and same-day
  /// windows (e.g. 01:00 -> 08:00). Equal start/end disables Quiet Hours.
  static bool isInsideQuietHours(
    DateTime candidateLocal, {
    required int sleepStartMinutes,
    required int sleepEndMinutes,
  }) {
    if (sleepStartMinutes == sleepEndMinutes) return false;

    final mins = candidateLocal.hour * 60 + candidateLocal.minute;
    if (sleepStartMinutes > sleepEndMinutes) {
      // Crosses midnight (e.g. 1410 = 23:30 to 450 = 07:30)
      return mins >= sleepStartMinutes || mins < sleepEndMinutes;
    } else {
      // Same calendar day (e.g. 60 = 01:00 to 480 = 08:00)
      return mins >= sleepStartMinutes && mins < sleepEndMinutes;
    }
  }

  /// Defers [candidateLocal] to `wakeTime + wakeGrace` if inside Quiet Hours.
  static QuietHoursAdjustment deferIfQuiet(
    DateTime candidateLocal, {
    required int sleepStartMinutes,
    required int sleepEndMinutes,
    Duration wakeGrace = defaultWakeGrace,
  }) {
    if (!isInsideQuietHours(
      candidateLocal,
      sleepStartMinutes: sleepStartMinutes,
      sleepEndMinutes: sleepEndMinutes,
    )) {
      return QuietHoursAdjustment(
        fireAtLocal: candidateLocal,
        wasDeferred: false,
      );
    }

    final wakeHour = sleepEndMinutes ~/ 60;
    final wakeMinute = sleepEndMinutes % 60;
    final mins = candidateLocal.hour * 60 + candidateLocal.minute;

    final bool wakeIsNextDay =
        sleepStartMinutes > sleepEndMinutes && mins >= sleepStartMinutes;

