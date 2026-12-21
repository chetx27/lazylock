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

  /// Start of today in the user's local timezone (`00:00:00 local`).
  static DateTime startOfGitHubDayLocal(DateTime nowLocal) {
    return DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
  }

  /// Next GitHub local midnight reset (`00:00:00` tomorrow local).
  static DateTime nextGitHubResetLocal(DateTime nowLocal) {
    return DateTime(nowLocal.year, nowLocal.month, nowLocal.day + 1);
  }

  /// Returns true if a GitHub event `created_at` UTC timestamp falls on
  /// today's date in the user's local timezone.
  static bool isGitHubEventToday({
    required DateTime eventCreatedAtUtc,
    required DateTime nowLocal,
  }) {
    final eventLocal = eventCreatedAtUtc.toLocal();
    return DateFormatters.isSameCalendarDay(eventLocal, nowLocal);
  }

  /// Returns true if a cached verification timestamp still belongs to the
  /// active streak day (preventing stale "verified" flags across midnight).
  static bool isVerifiedWithinCurrentDay({
    required StreakProvider provider,
    required DateTime? lastVerifiedAtUtc,
    required DateTime nowUtc,
    required DateTime nowLocal,
  }) {
    if (lastVerifiedAtUtc == null) return false;
    final verifiedUtc = lastVerifiedAtUtc.toUtc();

    return switch (provider) {
      StreakProvider.leetcode =>
        !verifiedUtc.isBefore(startOfLeetCodeDayUtc(nowUtc)) &&
            verifiedUtc.isBefore(nextLeetCodeResetUtc(nowUtc)),
      StreakProvider.github =>
        DateFormatters.isSameCalendarDay(verifiedUtc.toLocal(), nowLocal),
    };
  }

  /// Time remaining until the next daily reset for [provider].
  static Duration timeUntilReset({
    required StreakProvider provider,
    required DateTime nowUtc,
    required DateTime nowLocal,
  }) {
    final raw = switch (provider) {
      StreakProvider.leetcode => nextLeetCodeResetUtc(nowUtc).difference(nowUtc.toUtc()),
      StreakProvider.github => nextGitHubResetLocal(nowLocal).difference(nowLocal),
    };
    return raw.isNegative ? Duration.zero : raw;
  }

  /// Fraction [0.0..1.0] of the current streak day already elapsed.
  static double elapsedDayFraction({
    required StreakProvider provider,
    required DateTime nowUtc,
    required DateTime nowLocal,
  }) {
    const totalSeconds = 86400.0;
    final remaining = timeUntilReset(
      provider: provider,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    ).inSeconds.toDouble();
    final elapsed = (totalSeconds - remaining).clamp(0.0, totalSeconds);
    return elapsed / totalSeconds;
  }

  /// Formats reset timestamp in the user's local clock (e.g. `"Resets at 5:30 AM"`).
  static String formatResetLabel({
    required StreakProvider provider,
    required DateTime nowUtc,
    required DateTime nowLocal,
  }) {
    final resetLocal = switch (provider) {
      StreakProvider.leetcode => nextLeetCodeResetUtc(nowUtc).toLocal(),
      StreakProvider.github => nextGitHubResetLocal(nowLocal),
    };
    return 'Resets at ${DateFormatters.formatTime12h(resetLocal)}';
  }

  /// Compact countdown label for the 3D streak ring (e.g. `"2h 14m"`, `"42m"`).
  static String formatCountdown(Duration remaining) {
    if (remaining.inSeconds < 60) return '<1m';
    if (remaining.inMinutes < 60) return '${remaining.inMinutes}m';
    final hours = remaining.inHours;
    final mins = remaining.inMinutes % 60;
    return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
  }

  /// Formats cache recency (e.g. `"Checked 4m ago"`).
  static String formatCheckedAgo({
    required DateTime? lastVerifiedAtUtc,
    required DateTime nowUtc,
  }) {
    if (lastVerifiedAtUtc == null) return 'Not checked yet';
    final diff = nowUtc.toUtc().difference(lastVerifiedAtUtc.toUtc());
    if (diff.inSeconds < 60) return 'Checked just now';
    if (diff.inMinutes < 60) return 'Checked ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Checked ${diff.inHours}h ago';
    return 'Checked ${diff.inDays}d ago';
  }

  /// Throttles automatic foreground syncs to max once per [minInterval].
  static bool shouldSyncNow({
    required DateTime? lastVerifiedAtUtc,
    required DateTime nowUtc,
    Duration minInterval = defaultSyncThrottle,
  }) {
    if (lastVerifiedAtUtc == null) return true;
    final elapsed = nowUtc.toUtc().difference(lastVerifiedAtUtc.toUtc());
    return elapsed.isNegative || elapsed >= minInterval;
  }

  /// Strips leading `@` and whitespace from user-entered public handles.
  static String? normalizeUsername(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.trim().replaceFirst(RegExp(r'^@+'), '').trim();
    return cleaned.isEmpty ? null : cleaned;
  }
}
