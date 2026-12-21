import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';

void main() {
  group('StreakResetCalculator', () {
    test('enforces strict 00:00:00 UTC boundary for LeetCode AC submissions', () {
      final nowUtc = DateTime.utc(2026, 12, 21, 10, 0);
      final yesterdayEndSec =
          DateTime.utc(2026, 12, 20, 23, 59, 59).millisecondsSinceEpoch ~/ 1000;
      final todayStartSec =
          DateTime.utc(2026, 12, 21, 0, 0, 0).millisecondsSinceEpoch ~/ 1000;
      final todayMidSec =
          DateTime.utc(2026, 12, 21, 9, 45, 0).millisecondsSinceEpoch ~/ 1000;

      expect(
        StreakResetCalculator.isLeetCodeSubmissionToday(
          unixSeconds: yesterdayEndSec,
          nowUtc: nowUtc,
        ),
        isFalse,
      );
      expect(
        StreakResetCalculator.isLeetCodeSubmissionToday(
          unixSeconds: todayStartSec,
          nowUtc: nowUtc,
        ),
        isTrue,
      );
      expect(
        StreakResetCalculator.isLeetCodeSubmissionToday(
          unixSeconds: todayMidSec,
          nowUtc: nowUtc,
        ),
        isTrue,
      );
    });

    test('matches GitHub PushEvent against local calendar midnight rollover', () {
      final nowLocal = DateTime(2026, 12, 21, 14, 0);
      final localStart = DateTime(2026, 12, 21, 0, 0, 0);
      final localPrevEnd = DateTime(2026, 12, 20, 23, 59, 59);

      expect(
        StreakResetCalculator.isGitHubEventToday(
          eventCreatedAtUtc: localPrevEnd.toUtc(),
          nowLocal: nowLocal,
        ),
        isFalse,
      );
      expect(
        StreakResetCalculator.isGitHubEventToday(
          eventCreatedAtUtc: localStart.toUtc(),
          nowLocal: nowLocal,
        ),
        isTrue,
      );
    });

    test('invalidates cached verification once midnight rolls over', () {
      final nowUtc = DateTime.utc(2026, 12, 21, 0, 5);
      final nowLocal = DateTime(2026, 12, 21, 0, 5);
      final yesterdayUtc = DateTime.utc(2026, 12, 20, 23, 59);
      final yesterdayLocal = DateTime(2026, 12, 20, 23, 59);

      expect(
        StreakResetCalculator.isVerifiedWithinCurrentDay(
          provider: StreakProvider.leetcode,
          lastVerifiedAtUtc: yesterdayUtc,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
        ),
        isFalse,
      );
      expect(
        StreakResetCalculator.isVerifiedWithinCurrentDay(
          provider: StreakProvider.github,
          lastVerifiedAtUtc: yesterdayLocal.toUtc(),
          nowUtc: nowLocal.toUtc(),
          nowLocal: nowLocal,
        ),
        isFalse,
      );
    });

    test('throttles foreground syncs to once every 10 minutes', () {
      final now = DateTime.utc(2026, 12, 21, 12, 0);
      expect(
        StreakResetCalculator.shouldSyncNow(
          lastVerifiedAtUtc: null,
          nowUtc: now,
        ),
        isTrue,
      );
      expect(
        StreakResetCalculator.shouldSyncNow(
          lastVerifiedAtUtc: now.subtract(const Duration(minutes: 9)),
          nowUtc: now,
        ),
        isFalse,
      );
      expect(
        StreakResetCalculator.shouldSyncNow(
          lastVerifiedAtUtc: now.subtract(const Duration(minutes: 10)),
          nowUtc: now,
        ),
        isTrue,
      );
    });

    test('formats checked-ago, countdowns, and normalized handles', () {
      final now = DateTime.utc(2026, 12, 21, 12, 0);
      expect(
        StreakResetCalculator.formatCheckedAgo(
          lastVerifiedAtUtc: now.subtract(const Duration(minutes: 4)),
          nowUtc: now,
        ),
        'Checked 4m ago',
      );
      expect(
        StreakResetCalculator.formatCountdown(const Duration(hours: 2, minutes: 14)),
        '2h 14m',
      );
      expect(StreakResetCalculator.normalizeUsername('  @chetx27 '), 'chetx27');
      expect(StreakResetCalculator.normalizeUsername('  @  '), isNull);
    });
  });
}
