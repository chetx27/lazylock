import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/tactile_3d_card.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/cooked_meter/application/cooked_meter_providers.dart';
import 'package:lazylock/features/cooked_meter/domain/cooked_calculator.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';
import 'package:lazylock/features/cooked_meter/presentation/cooked_gauge_3d.dart';

Color cookedAccentColor(CookedLevel level) => switch (level) {
      CookedLevel.chill => AppColors.chill,
      CookedLevel.sweating => AppColors.sweating,
      CookedLevel.cooked => AppColors.cooked,
      CookedLevel.deepFried => AppColors.deepFried,
    };

Color cookedSubtleBg(CookedLevel level) => switch (level) {
      CookedLevel.chill => AppColors.limeSubtle,
      CookedLevel.sweating => AppColors.sweatingSubtle,
      CookedLevel.cooked => AppColors.cookedSubtle,
      CookedLevel.deepFried => AppColors.deepFriedSubtle,
    };

/// Live, tappable Cooked Meter pill rendered in the Home top bar.
class CookedMeterPill extends StatelessWidget {
  const CookedMeterPill({
    super.key,
    required this.report,
    required this.onTap,
  });

  final CookedReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = cookedAccentColor(report.level);
    final bg = cookedSubtleBg(report.level);

    return Material(
      color: bg,
      shape: StadiumBorder(
        side: BorderSide(color: accent.withValues(alpha: 0.45)),
      ),
      child: InkWell(
        onTap: () {
          unawaited(LazyHaptics.chipLockedIn());
          onTap();
        },
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.65),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Text(
                report.label,
                style: AppTypography.mono(
                  fontSize: 11,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Explainability bottom sheet showing exact W / A math, reasons, and Time Truth.
class CookedExplainSheet extends ConsumerWidget {
  const CookedExplainSheet({super.key});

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
      builder: (_) => const CookedExplainSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(cookedReportProvider);
    final timeTruth = ref.watch(timeTruthProfileProvider);
    final accent = cookedAccentColor(report.level);

