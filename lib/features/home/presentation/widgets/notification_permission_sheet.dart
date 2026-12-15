import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';

class NotificationPermissionSheet extends ConsumerWidget {
  const NotificationPermissionSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (_) => const NotificationPermissionSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.space24,
          AppTokens.space16,
          AppTokens.space24,
          AppTokens.space24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const ReactiveLockIcon(
              state: LockVisualState.chillIdle,
              size: 44,
            ),
            const SizedBox(height: AppTokens.space16),
            Text(
              "Don't let it slip.",
              style: AppTypography.displayHero(),
            ),
            const SizedBox(height: AppTokens.space8),
            Text(
              'LazyLock brings tasks back at the exact moment you need them — never spammy, never while you sleep.',
              style: AppTypography.body(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppTokens.space20),
            const _BenefitRow(
              icon: Icons.bolt_rounded,
              title: '3-stage smart ladder',
              subtitle: 'Due alert, +30m nudge, and 10:30 PM Last Call.',
            ),
            const SizedBox(height: AppTokens.space12),
            const _BenefitRow(
              icon: Icons.bedtime_outlined,
              title: 'Sleep-hours protected',
              subtitle: 'Zero pings during 11:30 PM – 7:30 AM.',
            ),
            const SizedBox(height: AppTokens.space12),
            const _BenefitRow(
              icon: Icons.check_circle_outline_rounded,
              title: 'Act straight from the shade',
              subtitle: 'Mark Done or Snooze 30m without opening the app.',
            ),
            const SizedBox(height: AppTokens.space24),
            FilledButton(
              onPressed: () async {
                unawaited(LazyHaptics.chipLockedIn());
                final permService = ref.read(permissionServiceProvider);
                await permService.requestNotificationsPermission();
                ref.invalidate(permissionStatusProvider);
                await ref
                    .read(tasksControllerProvider.notifier)
                    .syncReminders();
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.lime,
                foregroundColor: AppColors.onLime,
                minimumSize: const Size.fromHeight(54),
                shape: const StadiumBorder(),
              ),
              child: Text(
                'Enable Smart Reminders',
                style: AppTypography.bodySemiBold(color: AppColors.onLime),
              ),
            ),
            const SizedBox(height: AppTokens.space8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () async {
                  await ref
                      .read(permissionServiceProvider)
                      .markNotificationPromptShown();
                  ref.invalidate(permissionStatusProvider);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppTokens.minTouchTarget),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  'Not now',
                  style: AppTypography.body(color: AppColors.textSecondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.limeSubtle,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: AppColors.lime),
        ),
        const SizedBox(width: AppTokens.space12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTypography.bodySemiBold()),
              const SizedBox(height: 2),
              Text(subtitle, style: AppTypography.caption()),
            ],
          ),
        ),
      ],
    );
  }
}
