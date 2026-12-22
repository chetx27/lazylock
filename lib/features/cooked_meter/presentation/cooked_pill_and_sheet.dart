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
              borderColor: accent.withValues(alpha: 0.40),
              glowColor: accent,
              glowOpacity: 0.22,
              maxTiltRadians: 0.07,
              padding: const EdgeInsets.all(AppTokens.space20),
              child: Column(
                children: [
                  CookedGauge3d(
                    loadRatio: report.loadRatio,
                    accentColor: accent,
                    label: report.label,
                  ),
                  const SizedBox(height: AppTokens.space8),
                  Text(
                    report.message,
                    textAlign: TextAlign.center,
                    style: AppTypography.title(color: accent),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    report.explanation,
                    textAlign: TextAlign.center,
                    style: AppTypography.caption(color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppTokens.space12),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'WORK (W)',
                    value: DateFormatters.formatDurationMinutes(
                      report.workMinutes,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space8),
                Expanded(
                  child: _MetricTile(
                    label: 'RUNWAY (A)',
                    value: DateFormatters.formatDurationMinutes(
                      report.availableMinutes,
                    ),
                  ),
                ),
                const SizedBox(width: AppTokens.space8),
                Expanded(
                  child: _MetricTile(
                    label: 'RATIO',
                    value: '${report.loadRatio.toStringAsFixed(2)}x',
                    accent: accent,
                  ),
                ),
              ],
            ),
            if (report.reasons.isNotEmpty) ...[
              const SizedBox(height: AppTokens.space12),
              Wrap(
                spacing: AppTokens.space8,
                runSpacing: AppTokens.space8,
                children: [
                  for (final reason in report.reasons)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceCardActive,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusPill,
                        ),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        reason,
                        style: AppTypography.mono(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppTokens.space12),
            Container(
              padding: const EdgeInsets.all(AppTokens.space16),
              decoration: BoxDecoration(
                color: AppColors.surfaceCardActive,
                borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                border: Border.all(
                  color: timeTruth.isActive
                      ? AppColors.limeBorderActive
                      : AppColors.cardBorder,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TIME TRUTH CALIBRATION',
                    style: AppTypography.mono(
                      fontSize: 10.5,
                      color: timeTruth.isActive
                          ? AppColors.lime
                          : AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    timeTruth.isActive
                        ? 'Multiplier: ${timeTruth.multiplier.toStringAsFixed(1)}x across your last ${timeTruth.sampleCount} timed tasks (trimmed median, clamped 0.6x–2.5x).'
                        : 'Silent until ${TimeTruthEngine.activationThreshold} completed tasks have focus time logged (${timeTruth.sampleCount}/${TimeTruthEngine.activationThreshold} ready).',
                    style: AppTypography.caption(
                      color: timeTruth.isActive
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.accent,
  });

  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardActive,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: AppTypography.mono(
              fontSize: 9.5,
              color: AppColors.textTertiary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.mono(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: accent ?? AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
