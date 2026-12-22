import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/tactile_3d_card.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

class NowHeroCard extends StatelessWidget {
  const NowHeroCard({
    super.key,
    required this.rankedTask,
    required this.nowLocal,
    required this.onStart,
    required this.onDone,
    required this.onSnooze,
    required this.onLockedSnoozeTap,
    required this.onRescheduleWithReason,
    required this.onDelete,
    required this.onEditBreadcrumb,
    this.activeElapsedSeconds,
    this.timeTruth,
    this.onAcceptCalibratedEstimate,
  });

  final RankedTask rankedTask;
  final DateTime nowLocal;
  final VoidCallback onStart;
  final VoidCallback onDone;
  final VoidCallback onSnooze;
  final VoidCallback onLockedSnoozeTap;
  final VoidCallback onRescheduleWithReason;
  final VoidCallback onDelete;
  final VoidCallback onEditBreadcrumb;
  final int? activeElapsedSeconds;
  final TimeTruthProfile? timeTruth;
  final ValueChanged<int>? onAcceptCalibratedEstimate;

  String _formatMiniTimer(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final task = rankedTask.task;
    final dueLocal = task.dueAtUtc.toLocal();
    final isOverdue = rankedTask.isOverdue;
    final isLocked = SnoozePolicy.isLocked(task);
    final isFocusActive = rankedTask.isActiveFocus;

    final dueLabel = DateFormatters.formatCompactDue(dueLocal, nowLocal);
    final estLabel =
        '~${DateFormatters.formatDurationMinutes(task.estimatedMinutes)}';

    final duePillColor =
        isOverdue ? AppColors.cookedSubtle : AppColors.surfaceCardActive;
    final dueTextColor =
        isOverdue ? AppColors.cooked : AppColors.textPrimary;
    final dueBorderColor = isOverdue
        ? AppColors.cooked.withValues(alpha: 0.4)
        : AppColors.cardBorder;

    return Tactile3dCard(
      borderRadius: AppTokens.radiusHero,
      borderColor: isFocusActive
          ? AppColors.limeBorderActive
          : (isOverdue
              ? AppColors.cooked.withValues(alpha: 0.35)
              : AppColors.cardBorder),
      borderWidth: 1.2,
      glowColor: isFocusActive
          ? AppColors.lime
          : (isOverdue ? AppColors.cooked : AppColors.textPrimary),
      glowOpacity: isFocusActive ? 0.24 : (isOverdue ? 0.14 : 0.0),
      maxTiltRadians: 0.055,
      padding: const EdgeInsets.all(AppTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top status badges + overflow menu
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppTokens.space8,
                  runSpacing: AppTokens.space8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lime,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusPill,
                        ),
                      ),
                      child: Text(
                        isFocusActive ? 'LOCKED IN' : 'NOW',
                        style: AppTypography.label(color: AppColors.onLime),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: duePillColor,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusPill,
                        ),
                        border: Border.all(color: dueBorderColor),
                      ),
                      child: Text(
                        dueLabel,
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: dueTextColor,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceCard,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusPill,
                        ),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        estLabel,
                        style: AppTypography.mono(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (task.kind != TaskKind.general)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.limeSubtle,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusPill,
                          ),
                        ),
                        child: Text(
                          task.kind == TaskKind.leetcode ? 'LC' : 'GIT',
                          style: AppTypography.mono(
                            fontSize: 11,
                            color: AppColors.lime,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Task options',
                color: AppColors.surfaceCardActive,
                icon: const Icon(
                  Icons.more_horiz_rounded,
                  color: AppColors.textSecondary,
                ),
                onSelected: (value) {
                  if (value == 'reschedule') onRescheduleWithReason();
                  if (value == 'breadcrumb') onEditBreadcrumb();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'reschedule',
                    child: Text(
                      'Reschedule with a reason',
                      style: AppTypography.body(),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'breadcrumb',
                    child: Text(
                      'Drop "Where Was I?" breadcrumb',
                      style: AppTypography.body(),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Delete task',
                      style: AppTypography.body(color: AppColors.deepFried),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space16),
          // Hero task title
          Text(
            task.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.displayHero(),
          ),
          // "Where Was I?" Resume Context strip
          if (task.lastContextNote != null &&
              task.lastContextNote!.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space12),
            InkWell(
              onTap: onEditBreadcrumb,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.limeBorderActive),
                ),
                child: Text(
                  '↳ Last time: ${task.lastContextNote}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption(color: AppColors.textPrimary),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space16),
          // Snooze pips + optional recurrence indicator
          Row(
            children: [
              _SnoozePips(
                snoozeCount: task.snoozeCount,
                isLocked: isLocked,
              ),
              if (task.recurrenceRule != null) ...[
                const SizedBox(width: AppTokens.space12),
                Text(
                  '↻ ${task.recurrenceRule}',
                  style: AppTypography.caption(color: AppColors.textTertiary),
                ),
              ],
            ],
          ),
          // Time Truth 1-tap estimate calibration chip
          if (timeTruth != null &&
              timeTruth!.shouldShowSuggestion &&
              onAcceptCalibratedEstimate != null &&
              timeTruth!.calibrate(task.estimatedMinutes) !=
                  task.estimatedMinutes) ...[
            const SizedBox(height: AppTokens.space12),
            InkWell(
              onTap: () => onAcceptCalibratedEstimate!(
                timeTruth!.calibrate(task.estimatedMinutes),
              ),
              borderRadius: BorderRadius.circular(AppTokens.radiusPill),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.limeSubtle,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                  border: Border.all(color: AppColors.limeBorderActive),
                ),
                child: Text(
                  'Real avg ~${timeTruth!.calibrate(task.estimatedMinutes)}m (${timeTruth!.multiplier.toStringAsFixed(1)}x) · Use ${timeTruth!.calibrate(task.estimatedMinutes)}m?',
                  style: AppTypography.mono(
                    fontSize: 11,
                    color: AppColors.lime,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space24),
          // Primary action bar
          Row(
            children: [
              Expanded(
                flex: 5,
                child: FilledButton(
                  onPressed: onStart,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.lime,
                    foregroundColor: AppColors.onLime,
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    isFocusActive && activeElapsedSeconds != null
                        ? 'FOCUS ${_formatMiniTimer(activeElapsedSeconds!)}'
                        : 'START',
                    style: AppTypography.bodySemiBold(color: AppColors.onLime),
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space8),
              Expanded(
                flex: 4,
                child: OutlinedButton(
                  onPressed: onDone,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.cardBorder),
                    backgroundColor: AppColors.surfaceCard,
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    'DONE',
                    style: AppTypography.bodySemiBold(),
                  ),
                ),
              ),
              const SizedBox(width: AppTokens.space8),
              Expanded(
                flex: 4,
                child: isLocked
                    ? TextButton(
                        onPressed: onLockedSnoozeTap,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.sweating,
                          backgroundColor: AppColors.sweatingSubtle,
                          side: BorderSide(
                            color: AppColors.sweating.withValues(alpha: 0.45),
                          ),
                          minimumSize: const Size.fromHeight(52),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          '🔒 2:00',
                          style: AppTypography.mono(
                            fontSize: 11,
                            color: AppColors.sweating,
                          ),
                        ),
                      )
                    : TextButton(
                        onPressed: onSnooze,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          backgroundColor: AppColors.surfaceCard,
                          minimumSize: const Size.fromHeight(52),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          'SNOOZE',
                          style: AppTypography.label(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
              ),
            ],
          ),
          // Mandatory Escape Hatches when Snooze is Locked (Zero Trap Guarantee)
          if (isLocked) ...[
            const SizedBox(height: AppTokens.space12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: onRescheduleWithReason,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 36),
                  ),
                  child: Text(
                    'Reschedule with a reason',
                    style: AppTypography.caption(color: AppColors.textSecondary),
                  ),
                ),
                TextButton(
                  onPressed: onDelete,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 36),
                  ),
                  child: Text(
                    'Delete',
                    style: AppTypography.caption(color: AppColors.textTertiary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SnoozePips extends StatelessWidget {
  const _SnoozePips({
    required this.snoozeCount,
    required this.isLocked,
  });

  final int snoozeCount;
  final bool isLocked;

  @override
  Widget build(BuildContext context) {
    final filledCount = snoozeCount.clamp(0, 3);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++) ...[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < filledCount
                  ? (isLocked
                      ? AppColors.deepFried
                      : (filledCount >= 2
                          ? AppColors.sweating
                          : AppColors.textPrimary))
                  : Colors.transparent,
              border: Border.all(
                color: i < filledCount
                    ? (isLocked
                        ? AppColors.deepFried
                        : (filledCount >= 2
                            ? AppColors.sweating
                            : AppColors.textPrimary))
                    : AppColors.textTertiary,
                width: 1.4,
              ),
            ),
          ),
          if (i < 2) const SizedBox(width: 5),
        ],
        const SizedBox(width: 8),
        Text(
          isLocked
              ? 'Locked (3/3) · 2m focus to unlock'
              : (snoozeCount == 0 ? 'Fresh' : 'Snoozed $snoozeCount/3'),
          style: AppTypography.caption(
            color: isLocked ? AppColors.sweating : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
