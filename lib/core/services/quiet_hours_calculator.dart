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

