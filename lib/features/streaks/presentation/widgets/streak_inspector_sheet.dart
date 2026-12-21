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

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.space20,
          AppTokens.space12,
          AppTokens.space20,
          AppTokens.space24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space20),
            Tactile3dCard(
              borderRadius: AppTokens.radiusHero - 4,
              borderColor:
                  isVerified ? AppColors.limeBorderActive : AppColors.cardBorder,
              glowColor: accent,
              glowOpacity: isVerified ? 0.25 : 0.14,
              maxTiltRadians: 0.075,
              padding: const EdgeInsets.all(AppTokens.space20),
              child: Row(
                children: [
                  StreakRing3d(
                    progress: isVerified ? 1.0 : (1.0 - elapsedFraction),
                    accentColor: accent,
                    centerLabel: isVerified
                        ? (isLeetCode ? 'AC' : '✓')
                        : (isLeetCode ? 'LC' : 'GH'),
                    isVerified: isVerified,
                    size: 72,
                  ),
                  const SizedBox(width: AppTokens.space16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isLeetCode ? 'LEETCODE · UTC' : 'GITHUB · LOCAL',
                          style: AppTypography.mono(
                            fontSize: 11,
                            color: accent,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          headline,
                          style: AppTypography.title(),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '$checkedAgo · $resetLabel',
                          style: AppTypography.mono(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (cache?.lastSubmissionSummary != null &&
                cache!.lastSubmissionSummary!.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCardActive,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Text(
                  cache.lastSubmissionSummary!,
                  style: AppTypography.caption(color: AppColors.textPrimary),
                ),
              ),
            ],
            if (cache?.lastError != null && !isVerified) ...[
              const SizedBox(height: AppTokens.space12),
              Container(
                padding: const EdgeInsets.all(AppTokens.space12),
                decoration: BoxDecoration(
                  color: AppColors.deepFriedSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.deepFried.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  cache!.lastError!,
                  style: AppTypography.caption(color: AppColors.deepFried),
                ),
              ),
            ],
            const SizedBox(height: AppTokens.space16),
            if (!isVerified)
              FilledButton(
                onPressed: () async {
                  final msg = await ref
                      .read(streakControllerProvider.notifier)
                      .markManualDone(provider);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text(msg)));
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.lime,
                  foregroundColor: AppColors.onLime,
                  minimumSize: const Size.fromHeight(52),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  'Mark Done Manually',
                  style: AppTypography.bodySemiBold(color: AppColors.onLime),
                ),
              ),
            const SizedBox(height: AppTokens.space8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: (username == null || syncState.isSyncing)
                        ? null
                        : () async {
                            final msg = await ref
                                .read(streakControllerProvider.notifier)
                                .syncSingle(provider);
                            if (context.mounted && msg != null) {
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(SnackBar(content: Text(msg)));
                            }
                          },
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.cardBorder),
                      backgroundColor: AppColors.surfaceCardActive,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      syncState.isSyncing ? 'Syncing...' : 'Sync now',
                      style: AppTypography.label(color: AppColors.textPrimary),
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space12),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onEditUsernames();
                    },
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.cardBorder),
                      backgroundColor: AppColors.surfaceCardActive,
                      minimumSize: const Size.fromHeight(48),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      username == null ? 'Add username' : 'Edit username',
                      style: AppTypography.label(color: AppColors.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space16),
            Text(
              caveat,
              style: AppTypography.caption(color: AppColors.textTertiary)
                  .copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
