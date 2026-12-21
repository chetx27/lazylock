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

    return provider == StreakProvider.leetcode
        ? CopyBank.leetcodeAutoDone
        : CopyBank.githubAutoDone;
  }

  /// Saves public usernames only (zero passwords/tokens/OAuth), clears stale
  /// cache if a handle changed, and runs a forced sync.
  Future<List<String>> saveUsernames({
    String? leetcodeUsername,
    String? githubUsername,
  }) async {
    final current = await _db.getUserSettings();
    final normLc = StreakResetCalculator.normalizeUsername(leetcodeUsername);
    final normGh = StreakResetCalculator.normalizeUsername(githubUsername);

    await _db.updateUserSettings(
      UserSettingsTableCompanion(
        leetcodeUsername: Value(normLc),
        githubUsername: Value(normGh),
      ),
    );

    if (normLc != current.leetcodeUsername) {
      await _db.clearStreakCache(StreakProvider.leetcode);
    }
    if (normGh != current.githubUsername) {
      await _db.clearStreakCache(StreakProvider.github);
    }

    unawaited(LazyHaptics.chipLockedIn());
    return syncAll(force: true);
  }

  Future<String?> _syncLeetCode({
    required String? username,
    required DateTime nowUtc,
    required DateTime nowLocal,
    required bool force,
  }) async {
    final normalized = StreakResetCalculator.normalizeUsername(username);
    if (normalized == null) return null;

    final existing = await _db.getStreakCache(StreakProvider.leetcode);
    if (!force &&
        existing != null &&
        existing.username == normalized &&
        !StreakResetCalculator.shouldSyncNow(
          lastVerifiedAtUtc: existing.lastVerifiedAtUtc,
          nowUtc: nowUtc,
        )) {
      return null;
    }

    final result = await _lcClient.checkTodayAc(
      username: normalized,
      nowUtc: nowUtc,
    );

    switch (result) {
      case StreakCheckSuccess():
        final alreadyVerifiedToday = existing != null &&
            existing.isCompletedToday &&
            StreakResetCalculator.isVerifiedWithinCurrentDay(
              provider: StreakProvider.leetcode,
              lastVerifiedAtUtc: existing.lastVerifiedAtUtc,
              nowUtc: nowUtc,
              nowLocal: nowLocal,
            );
        await _db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.leetcode),
            username: Value(normalized),
            isCompletedToday: Value(result.isCompletedToday),
            lastVerifiedAtUtc: Value(nowUtc),
            lastEtag: const Value(null),
            lastError: const Value(null),
            lastSubmissionSummary: Value(result.summary),
          ),
        );
        if (result.isCompletedToday) {
          final completedTitles = await _autoCompleteTasks(
            StreakProvider.leetcode,
            nowUtc,
            nowLocal,
          );
          if (!alreadyVerifiedToday || completedTitles.isNotEmpty) {
            return CopyBank.leetcodeAutoDone;
          }
        }
        return null;
      case StreakCheckNotModified():
        return null;
      case StreakCheckRateLimited(:final message):
      case StreakCheckError(:final message):
        await _db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.leetcode),
            username: Value(normalized),
            isCompletedToday: Value(existing?.isCompletedToday ?? false),
            lastVerifiedAtUtc: Value(existing?.lastVerifiedAtUtc ?? nowUtc),
            lastEtag: Value(existing?.lastEtag),
            lastError: Value(message),
            lastSubmissionSummary: Value(existing?.lastSubmissionSummary),
          ),
        );
        return null;
    }
  }

  Future<String?> _syncGitHub({
    required String? username,
    required DateTime nowUtc,
    required DateTime nowLocal,
    required bool force,
  }) async {
    final normalized = StreakResetCalculator.normalizeUsername(username);
    if (normalized == null) return null;

    final existing = await _db.getStreakCache(StreakProvider.github);
    final sameDayCache = existing != null &&
        StreakResetCalculator.isVerifiedWithinCurrentDay(
          provider: StreakProvider.github,
          lastVerifiedAtUtc: existing.lastVerifiedAtUtc,
          nowUtc: nowUtc,
          nowLocal: nowLocal,
        );

    if (!force &&
        existing != null &&
        existing.username == normalized &&
        !StreakResetCalculator.shouldSyncNow(
          lastVerifiedAtUtc: existing.lastVerifiedAtUtc,
          nowUtc: nowUtc,
        )) {
      return null;
    }

    // Only send If-None-Match when cached entry is from the current local day.
    final result = await _ghClient.checkTodayPush(
      username: normalized,
      nowLocal: nowLocal,
      previousEtag: sameDayCache && existing.username == normalized
          ? existing.lastEtag
          : null,
    );

    switch (result) {
      case StreakCheckNotModified(:final etag):
        await _db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.github),
            username: Value(normalized),
            isCompletedToday: Value(existing?.isCompletedToday ?? false),
            lastVerifiedAtUtc: Value(nowUtc),
            lastEtag: Value(etag ?? existing?.lastEtag),
            lastError: const Value(null),
            lastSubmissionSummary: Value(existing?.lastSubmissionSummary),
          ),
        );
        return null;
      case StreakCheckSuccess():
        final alreadyVerifiedToday =
            sameDayCache && (existing.isCompletedToday);
        await _db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.github),
            username: Value(normalized),
            isCompletedToday: Value(result.isCompletedToday),
            lastVerifiedAtUtc: Value(nowUtc),
            lastEtag: Value(result.etag),
            lastError: const Value(null),
            lastSubmissionSummary: Value(result.summary),
          ),
        );
        if (result.isCompletedToday) {
          final completedTitles = await _autoCompleteTasks(
            StreakProvider.github,
            nowUtc,
            nowLocal,
          );
          if (!alreadyVerifiedToday || completedTitles.isNotEmpty) {
            return CopyBank.githubAutoDone;
          }
        }
        return null;
      case StreakCheckRateLimited(:final message):
      case StreakCheckError(:final message):
        await _db.upsertStreakCache(
          StreakCacheTableCompanion(
            provider: const Value(StreakProvider.github),
            username: Value(normalized),
            isCompletedToday: Value(existing?.isCompletedToday ?? false),
            lastVerifiedAtUtc: Value(existing?.lastVerifiedAtUtc ?? nowUtc),
            lastEtag: Value(existing?.lastEtag),
            lastError: Value(message),
            lastSubmissionSummary: Value(existing?.lastSubmissionSummary),
          ),
        );
        return null;
    }
  }

  Future<List<String>> _autoCompleteTasks(
    StreakProvider provider,
    DateTime nowUtc,
    DateTime nowLocal,
  ) {
    final endOfTodayUtc =
        DateTime(nowLocal.year, nowLocal.month, nowLocal.day, 23, 59, 59)
            .toUtc();
    final kind = provider == StreakProvider.leetcode
        ? TaskKind.leetcode
        : TaskKind.gitProject;

    return _db.completeActiveTasksByKind(
      kind: kind,
      completedAtUtc: nowUtc,
      endOfTodayUtc: endOfTodayUtc,
    );
  }
}
