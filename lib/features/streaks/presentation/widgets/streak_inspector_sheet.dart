import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/tactile_3d_card.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/settings/application/settings_controller.dart';
import 'package:lazylock/features/streaks/application/streak_controller.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';
import 'package:lazylock/features/streaks/presentation/widgets/streak_ring_3d.dart';

class StreakInspectorSheet extends ConsumerWidget {
  const StreakInspectorSheet({
    super.key,
    required this.provider,
    required this.onEditUsernames,
  });

  final StreakProvider provider;
  final VoidCallback onEditUsernames;

  static Future<void> show(
    BuildContext context, {
    required StreakProvider provider,
    required VoidCallback onEditUsernames,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (_) => StreakInspectorSheet(
        provider: provider,
        onEditUsernames: onEditUsernames,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsStreamProvider).valueOrNull;
    final caches = ref.watch(streakCachesStreamProvider).valueOrNull ?? const {};
    final verified = ref.watch(streakVerificationStateProvider);
    final syncState = ref.watch(streakControllerProvider);
    final nowUtc = ref.watch(clockTickProvider).valueOrNull ??
        ref.read(clockServiceProvider).nowUtc();
    final nowLocal = nowUtc.toLocal();

    final isLeetCode = provider == StreakProvider.leetcode;
    final cache = caches[provider];
    final isVerified = isLeetCode
        ? verified.leetcodeCompletedToday
        : verified.githubCompletedToday;
    final rawUser = isLeetCode
        ? settings?.leetcodeUsername
        : settings?.githubUsername;
    final username = StreakResetCalculator.normalizeUsername(rawUser);
    final remaining = StreakResetCalculator.timeUntilReset(
      provider: provider,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    );
    final elapsedFraction = StreakResetCalculator.elapsedDayFraction(
      provider: provider,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    );
    final resetLabel = StreakResetCalculator.formatResetLabel(
      provider: provider,
      nowUtc: nowUtc,
      nowLocal: nowLocal,
    );
    final checkedAgo = StreakResetCalculator.formatCheckedAgo(
      lastVerifiedAtUtc: cache?.lastVerifiedAtUtc,
      nowUtc: nowUtc,
    );

    final accent = isVerified
        ? AppColors.lime
        : (remaining <= const Duration(hours: 2)
            ? AppColors.cooked
            : AppColors.sweating);

    final headline = isVerified
        ? (isLeetCode ? CopyBank.leetcodeAutoDone : CopyBank.githubAutoDone)
        : (username == null
            ? 'Link your public ${isLeetCode ? "LeetCode" : "GitHub"} handle'
            : '${StreakResetCalculator.formatCountdown(remaining)} left to lock today');

    final caveat = isLeetCode
        ? 'Uses LeetCode public GraphQL (00:00 UTC reset). Unofficial endpoint — if rate-limited, mark done manually.'
        : 'Uses GitHub public events with ETag/304 caching (local midnight reset). Private-repo pushes or API delays (~5m) may not appear immediately.';

