import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/streaks/data/github_client.dart';
import 'package:lazylock/features/streaks/data/leetcode_client.dart';
import 'package:lazylock/features/streaks/data/streak_check_result.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';

class StreakVerificationSummary {
  const StreakVerificationSummary({
    required this.leetcodeCompletedToday,
    required this.githubCompletedToday,
  });

  final bool leetcodeCompletedToday;
  final bool githubCompletedToday;
}

class StreakSyncOutcome {
  const StreakSyncOutcome({
    required this.isSyncing,
    this.autoCompletedMessages = const [],
  });

  const StreakSyncOutcome.idle()
      : isSyncing = false,
        autoCompletedMessages = const [];

  final bool isSyncing;
  final List<String> autoCompletedMessages;
}

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final leetCodeClientProvider = Provider<LeetCodeClient>((ref) {
  return LeetCodeClient(httpClient: ref.watch(httpClientProvider));
});

final gitHubClientProvider = Provider<GitHubClient>((ref) {
  return GitHubClient(httpClient: ref.watch(httpClientProvider));
});

final streakCachesStreamProvider =
    StreamProvider<Map<StreakProvider, StreakCache>>((ref) {
  return ref.watch(appDatabaseProvider).watchStreakCaches().map((rows) {
    return {for (final row in rows) row.provider: row};
  });
});

/// Computes today's verified streak flags while guarding against stale
/// cached flags from before UTC (LeetCode) or local (GitHub) midnight.
final streakVerificationStateProvider =
    Provider<StreakVerificationSummary>((ref) {
  final caches = ref.watch(streakCachesStreamProvider).valueOrNull ?? const {};
  final tickUtc = ref.watch(clockTickProvider).valueOrNull ??
      ref.read(clockServiceProvider).nowUtc();
  final nowLocal = tickUtc.toLocal();

  final lc = caches[StreakProvider.leetcode];
  final gh = caches[StreakProvider.github];

  final lcValid = lc != null &&
      lc.isCompletedToday &&
      StreakResetCalculator.isVerifiedWithinCurrentDay(
        provider: StreakProvider.leetcode,
        lastVerifiedAtUtc: lc.lastVerifiedAtUtc,
        nowUtc: tickUtc,
        nowLocal: nowLocal,
      );

  final ghValid = gh != null &&
      gh.isCompletedToday &&
      StreakResetCalculator.isVerifiedWithinCurrentDay(
        provider: StreakProvider.github,
        lastVerifiedAtUtc: gh.lastVerifiedAtUtc,
        nowUtc: tickUtc,
        nowLocal: nowLocal,
      );

  return StreakVerificationSummary(
    leetcodeCompletedToday: lcValid,
    githubCompletedToday: ghValid,
  );
});

final streakControllerProvider =
    NotifierProvider<StreakController, StreakSyncOutcome>(
  StreakController.new,
);

class StreakController extends Notifier<StreakSyncOutcome> {
  @override
  StreakSyncOutcome build() => const StreakSyncOutcome.idle();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  LeetCodeClient get _lcClient => ref.read(leetCodeClientProvider);
  GitHubClient get _ghClient => ref.read(gitHubClientProvider);

  /// Syncs LeetCode and GitHub streaks (throttled to max once every 10 mins
  /// unless [force] is true). Auto-completes matching tasks on verification.
  Future<List<String>> syncAll({bool force = false}) async {
    if (state.isSyncing) return const [];
    state = const StreakSyncOutcome(isSyncing: true);

    final messages = <String>[];
    try {
      final settings = await _db.getUserSettings();
      final nowLocal = ref.read(clockServiceProvider).nowLocal();
      final nowUtc = nowLocal.toUtc();

      final results = await Future.wait<String?>([
        _syncLeetCode(
          username: settings.leetcodeUsername,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
          force: force,
        ),
        _syncGitHub(
          username: settings.githubUsername,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
          force: force,
        ),
      ]);

      for (final msg in results) {
        if (msg != null) messages.add(msg);
      }

      if (messages.isNotEmpty) {
        ref
            .read(lockVisualStateProvider.notifier)
            .triggerPulse(LockVisualState.taskDoneBurst);
        unawaited(LazyHaptics.unlockCelebration());
      }

      await ref.read(tasksControllerProvider.notifier).syncReminders();
      return messages;
    } finally {
      state = StreakSyncOutcome(
        isSyncing: false,
        autoCompletedMessages: messages,
      );
    }
  }

  /// Syncs a single provider immediately from the Streak Inspector sheet.
  Future<String?> syncSingle(StreakProvider provider) async {
    final settings = await _db.getUserSettings();
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final nowUtc = nowLocal.toUtc();

    final msg = switch (provider) {
      StreakProvider.leetcode => await _syncLeetCode(
          username: settings.leetcodeUsername,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
          force: true,
        ),
      StreakProvider.github => await _syncGitHub(
          username: settings.githubUsername,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
          force: true,
        ),
    };

    if (msg != null) {
      ref
          .read(lockVisualStateProvider.notifier)
          .triggerPulse(LockVisualState.taskDoneBurst);
      unawaited(LazyHaptics.unlockCelebration());
    }
    await ref.read(tasksControllerProvider.notifier).syncReminders();
    return msg;
  }

  /// Zero-friction manual fallback when unofficial APIs rate-limit or lag.
  Future<String> markManualDone(StreakProvider provider) async {
    final settings = await _db.getUserSettings();
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final nowUtc = nowLocal.toUtc();
    final username = switch (provider) {
      StreakProvider.leetcode =>
        StreakResetCalculator.normalizeUsername(settings.leetcodeUsername) ??
            'manual',
      StreakProvider.github =>
        StreakResetCalculator.normalizeUsername(settings.githubUsername) ??
            'manual',
    };

    final existing = await _db.getStreakCache(provider);
    await _db.upsertStreakCache(
      StreakCacheTableCompanion(
        provider: Value(provider),
        username: Value(username),
        isCompletedToday: const Value(true),
        lastVerifiedAtUtc: Value(nowUtc),
        lastEtag: Value(existing?.lastEtag),
        lastError: const Value(null),
        lastSubmissionSummary: const Value('Marked done manually'),
      ),
    );

    await _autoCompleteTasks(provider, nowUtc, nowLocal);
    ref
        .read(lockVisualStateProvider.notifier)
        .triggerPulse(LockVisualState.taskDoneBurst);
    unawaited(LazyHaptics.taskDone());
    await ref.read(tasksControllerProvider.notifier).syncReminders();

