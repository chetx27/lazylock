import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

class NowHeroCard extends StatelessWidget {
  const NowHeroCard({
    super.key,
    required this.rankedTask,
    required this.nowLocal,
    required this.onStart,
    required this.onDone,
    required this.onSnooze,
  });

  final RankedTask rankedTask;
  final DateTime nowLocal;
  final VoidCallback onStart;
  final VoidCallback onDone;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final task = rankedTask.task;
    final dueLocal = task.dueAtUtc.toLocal();
    final isOverdue = rankedTask.isOverdue;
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

