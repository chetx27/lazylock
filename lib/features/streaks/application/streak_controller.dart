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

