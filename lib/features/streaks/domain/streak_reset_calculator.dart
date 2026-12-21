import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/utils/date_formatters.dart';

/// Deterministic reset boundary & freshness calculator for LeetCode (strict UTC)
/// and GitHub (local calendar day, matching the contribution graph).
abstract final class StreakResetCalculator {
  static const Duration defaultSyncThrottle = Duration(minutes: 10);

  /// Start of the current UTC day (`00:00:00 UTC`).
  static DateTime startOfLeetCodeDayUtc(DateTime nowUtc) {
    final u = nowUtc.toUtc();
    return DateTime.utc(u.year, u.month, u.day);
  }

  /// Next LeetCode daily reset (`00:00:00 UTC` of the following UTC date).
  static DateTime nextLeetCodeResetUtc(DateTime nowUtc) {
    final u = nowUtc.toUtc();
    return DateTime.utc(u.year, u.month, u.day + 1);
  }

  /// Returns true if a Unix-second AC submission timestamp counts for today (UTC).
  static bool isLeetCodeSubmissionToday({
    required int unixSeconds,
    required DateTime nowUtc,
  }) {
    final startSec =
        startOfLeetCodeDayUtc(nowUtc).millisecondsSinceEpoch ~/ 1000;
    final endSec = nextLeetCodeResetUtc(nowUtc).millisecondsSinceEpoch ~/ 1000;
    return unixSeconds >= startSec && unixSeconds < endSec;
  }

