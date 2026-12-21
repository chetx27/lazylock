import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/tactile_3d_card.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/streak_cache_table.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/settings/application/settings_controller.dart';
import 'package:lazylock/features/streaks/application/streak_controller.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';
import 'package:lazylock/features/streaks/presentation/widgets/streak_inspector_sheet.dart';
import 'package:lazylock/features/streaks/presentation/widgets/streak_ring_3d.dart';

/// Side-by-side interactive 3D OLED streak cards for LeetCode & GitHub.
class StreakOrbitStrip extends ConsumerWidget {
  const StreakOrbitStrip({
    super.key,
    required this.onEditUsernames,
  });

  final VoidCallback onEditUsernames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsStreamProvider).valueOrNull;
    final caches = ref.watch(streakCachesStreamProvider).valueOrNull ?? const {};
    final verified = ref.watch(streakVerificationStateProvider);
    final syncState = ref.watch(streakControllerProvider);
    final nowUtc = ref.watch(clockTickProvider).valueOrNull ??
        ref.read(clockServiceProvider).nowUtc();
    final nowLocal = nowUtc.toLocal();

    return Row(
      children: [
        Expanded(
          child: _StreakOrbitCard(
            provider: StreakProvider.leetcode,
            label: 'LEETCODE',
            badgeCode: verified.leetcodeCompletedToday ? 'AC' : 'LC',
            username: settings?.leetcodeUsername,
            cache: caches[StreakProvider.leetcode],
            isVerifiedToday: verified.leetcodeCompletedToday,
            isSyncing: syncState.isSyncing,
            nowUtc: nowUtc,
            nowLocal: nowLocal,
            onTap: () => StreakInspectorSheet.show(
              context,
              provider: StreakProvider.leetcode,
              onEditUsernames: onEditUsernames,
            ),
          ),
        ),
        const SizedBox(width: AppTokens.space12),
        Expanded(
          child: _StreakOrbitCard(
            provider: StreakProvider.github,
            label: 'GITHUB',
            badgeCode: verified.githubCompletedToday ? '✓' : 'GH',
            username: settings?.githubUsername,
            cache: caches[StreakProvider.github],
            isVerifiedToday: verified.githubCompletedToday,
            isSyncing: syncState.isSyncing,
            nowUtc: nowUtc,
            nowLocal: nowLocal,
            onTap: () => StreakInspectorSheet.show(
              context,
              provider: StreakProvider.github,
              onEditUsernames: onEditUsernames,
            ),
          ),
        ),
      ],
    );
  }
}

class _StreakOrbitCard extends StatelessWidget {
  const _StreakOrbitCard({
    required this.provider,
    required this.label,
    required this.badgeCode,
    required this.username,
    required this.cache,
    required this.isVerifiedToday,
    required this.isSyncing,
    required this.nowUtc,
    required this.nowLocal,
    required this.onTap,
  });

  final StreakProvider provider;
  final String label;
  final String badgeCode;
  final String? username;
  final StreakCache? cache;
  final bool isVerifiedToday;
  final bool isSyncing;
  final DateTime nowUtc;
  final DateTime nowLocal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasUsername = StreakResetCalculator.normalizeUsername(username) != null;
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

    final Color accent;
    final String primaryStatus;
    final String footerText;

    if (isVerifiedToday) {
      accent = AppColors.lime;
      primaryStatus = 'Safe';
      footerText = StreakResetCalculator.formatCheckedAgo(
        lastVerifiedAtUtc: cache?.lastVerifiedAtUtc,
        nowUtc: nowUtc,
      );
    } else if (!hasUsername) {
      accent = AppColors.textTertiary;
      primaryStatus = 'Link user';
      footerText = StreakResetCalculator.formatResetLabel(
        provider: provider,
        nowUtc: nowUtc,
        nowLocal: nowLocal,
      );
    } else if (remaining <= const Duration(hours: 2)) {
      accent = AppColors.cooked;
      primaryStatus = StreakResetCalculator.formatCountdown(remaining);
      footerText = StreakResetCalculator.formatResetLabel(
        provider: provider,
        nowUtc: nowUtc,
        nowLocal: nowLocal,
      );
    } else if (remaining <= const Duration(hours: 4)) {
      accent = AppColors.sweating;
      primaryStatus = StreakResetCalculator.formatCountdown(remaining);
      footerText = StreakResetCalculator.formatResetLabel(
        provider: provider,
        nowUtc: nowUtc,
        nowLocal: nowLocal,
      );
    } else {
      accent = AppColors.textSecondary;
      primaryStatus = StreakResetCalculator.formatCountdown(remaining);
      footerText = StreakResetCalculator.formatCheckedAgo(
        lastVerifiedAtUtc: cache?.lastVerifiedAtUtc,
        nowUtc: nowUtc,
      );
    }

    final borderColor = isVerifiedToday
        ? AppColors.limeBorderActive
        : (remaining <= const Duration(hours: 2) && hasUsername
            ? AppColors.cooked.withValues(alpha: 0.45)
            : AppColors.cardBorder);

    return Tactile3dCard(
      onTap: onTap,
      borderRadius: AppTokens.radiusCard,
      borderColor: borderColor,
      glowColor: isVerifiedToday ? AppColors.lime : accent,
      glowOpacity: isVerifiedToday
          ? 0.22
          : (hasUsername && remaining <= const Duration(hours: 4) ? 0.14 : 0.0),
      maxTiltRadians: 0.095,
      padding: const EdgeInsets.all(AppTokens.space12 + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: AppTypography.label(
                  color: isVerifiedToday
                      ? AppColors.lime
                      : AppColors.textSecondary,
                ).copyWith(fontSize: 10.5, letterSpacing: 0.8),
              ),
              const Spacer(),
              if (isSyncing && hasUsername)
                const SizedBox(
                  width: 10,
                  height: 10,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: AppColors.lime,
                  ),
                )
              else
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cache?.lastError != null && !isVerifiedToday
                        ? AppColors.deepFried
                        : accent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.space12),
          Row(
            children: [
              StreakRing3d(
                progress: isVerifiedToday ? 1.0 : (1.0 - elapsedFraction),
                accentColor: isVerifiedToday ? AppColors.lime : accent,
                centerLabel: badgeCode,
                isVerified: isVerifiedToday,
                size: 46,
              ),
              const SizedBox(width: AppTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      primaryStatus,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.title(
                        color: isVerifiedToday
                            ? AppColors.lime
                            : AppColors.textPrimary,
                      ).copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cache?.lastError != null && !isVerifiedToday
                          ? 'Tap to fallback'
                          : (hasUsername ? '@$username' : 'Zero-auth'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(
                        color: cache?.lastError != null && !isVerifiedToday
                            ? AppColors.deepFried
                            : AppColors.textTertiary,
                      ).copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space12 - 2),
          Text(
            footerText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.mono(
              fontSize: 10.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
