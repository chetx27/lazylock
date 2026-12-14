import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

class LaterTodayList extends StatelessWidget {
  const LaterTodayList({
    super.key,
    required this.header,
    required this.items,
    required this.nowLocal,
    required this.onPromote,
    required this.onDone,
    required this.onDelete,
  });

  final String header;
  final List<RankedTask> items;
  final DateTime nowLocal;
  final ValueChanged<Task> onPromote;
  final ValueChanged<Task> onDone;
  final ValueChanged<Task> onDelete;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Text(
                header.toUpperCase(),
                style: AppTypography.label(color: AppColors.textSecondary),
              ),
              const SizedBox(width: AppTokens.space8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                ),
                child: Text(
                  '${items.length}',
                  style: AppTypography.mono(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.space12),
        for (var i = 0; i < items.length; i++) ...[
          _CompactTaskRow(
            task: items[i].task,
            nowLocal: nowLocal,
            onTap: () => _showTaskActions(context, items[i].task),
          ),
          if (i < items.length - 1) const SizedBox(height: AppTokens.space8),
        ],
      ],
    );
  }

