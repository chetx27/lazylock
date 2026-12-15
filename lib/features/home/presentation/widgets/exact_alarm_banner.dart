import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';

class ExactAlarmBanner extends StatelessWidget {
  const ExactAlarmBanner({
    super.key,
    required this.onEnable,
    required this.onDismiss,
  });

  final VoidCallback onEnable;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.space16,
        AppTokens.space12,
        AppTokens.space8,
        AppTokens.space12,
      ),
      decoration: BoxDecoration(
        color: AppColors.sweatingSubtle,
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
        border: Border.all(
          color: AppColors.sweating.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.schedule_outlined,
            size: 18,
            color: AppColors.sweating,
          ),
          const SizedBox(width: AppTokens.space12),
          Expanded(
            child: GestureDetector(
              onTap: onEnable,
              child: Text(
                'Alarms may fire a few mins late — tap to allow exact timing.',
                style: AppTypography.caption(color: AppColors.textPrimary),
              ),
            ),
          ),
          TextButton(
            onPressed: onEnable,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(
              'Fix',
              style: AppTypography.label(color: AppColors.sweating),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            onPressed: onDismiss,
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
