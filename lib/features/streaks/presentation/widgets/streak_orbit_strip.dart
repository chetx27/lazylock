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

