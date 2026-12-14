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

  void _showTaskActions(BuildContext context, Task task) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.space20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title(),
                ),
                const SizedBox(height: AppTokens.space16),
                _SheetActionTile(
                  icon: Icons.bolt_rounded,
                  label: 'Do this NOW',
                  accent: AppColors.lime,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onPromote(task);
                  },
                ),
                _SheetActionTile(
                  icon: Icons.check_circle_outline_rounded,
                  label: 'Mark Done',
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onDone(task);
                  },
                ),
                _SheetActionTile(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete task',
                  accent: AppColors.deepFried,
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    onDelete(task);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CompactTaskRow extends StatelessWidget {
  const _CompactTaskRow({
    required this.task,
    required this.nowLocal,
    required this.onTap,
  });

  final Task task;
  final DateTime nowLocal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dueLocal = task.dueAtUtc.toLocal();
    final timeStr = DateFormatters.isSameCalendarDay(dueLocal, nowLocal)
        ? DateFormatters.formatTime12h(dueLocal)
        : DateFormatters.formatDayAndTime(dueLocal, nowLocal);

    return Material(
      color: AppColors.surfaceCard,
      borderRadius: BorderRadius.circular(AppTokens.radiusCard),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppTokens.minTouchTarget + 8,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.space16,
            vertical: AppTokens.space12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body(),
                ),
              ),
              const SizedBox(width: AppTokens.space12),
              Text(
                timeStr,
                style: AppTypography.mono(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetActionTile extends StatelessWidget {
  const _SheetActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? AppColors.textPrimary;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: AppTokens.minTouchTarget,
      leading: Icon(icon, color: color),
      title: Text(label, style: AppTypography.bodySemiBold(color: color)),
      onTap: onTap,
    );
  }
}
