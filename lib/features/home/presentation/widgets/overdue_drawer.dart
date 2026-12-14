import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';

class OverdueDrawer extends StatefulWidget {
  const OverdueDrawer({
    super.key,
    required this.items,
    required this.nowLocal,
    required this.onPushAllToTonight,
    required this.onDone,
    required this.onPushSingleToTonight,
  });

  final List<RankedTask> items;
  final DateTime nowLocal;
  final VoidCallback onPushAllToTonight;
  final ValueChanged<Task> onDone;
  final ValueChanged<Task> onPushSingleToTonight;

  @override
  State<OverdueDrawer> createState() => _OverdueDrawerState();
}

class _OverdueDrawerState extends State<OverdueDrawer> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(AppTokens.radiusCard),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(AppTokens.radiusCard),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppTokens.minTouchTarget + 4,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppTokens.space16,
                vertical: AppTokens.space12,
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.cooked,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppTokens.space12),
                  Expanded(
                    child: Text(
                      'Overdue (${widget.items.length})',
                      style: AppTypography.bodySemiBold(),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTokens.space16,
                0,
                AppTokens.space16,
                AppTokens.space16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Divider(color: AppColors.cardBorder, height: 1),
                  const SizedBox(height: AppTokens.space12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: widget.onPushAllToTonight,
                      icon: const Icon(
                        Icons.nights_stay_outlined,
                        size: 16,
                        color: AppColors.lime,
                      ),
                      label: Text(
                        'Push all to tonight',
                        style: AppTypography.label(color: AppColors.lime),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(
                          color: AppColors.limeBorderActive,
                        ),
                        backgroundColor: AppColors.limeSubtle,
                        minimumSize: const Size(0, AppTokens.minTouchTarget - 4),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTokens.space12),
                  for (final ranked in widget.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppTokens.space8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ranked.task.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.body(),
                                ),
                                Text(
                                  DateFormatters.formatCompactDue(
                                    ranked.task.dueAtUtc.toLocal(),
                                    widget.nowLocal,
                                  ),
                                  style: AppTypography.mono(
                                    fontSize: 11,
                                    color: AppColors.cooked,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Push to tonight',
                            onPressed: () =>
                                widget.onPushSingleToTonight(ranked.task),
                            icon: const Icon(
                              Icons.schedule_rounded,
                              size: 20,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Mark Done',
                            onPressed: () => widget.onDone(ranked.task),
                            icon: const Icon(
                              Icons.check_rounded,
                              size: 20,
                              color: AppColors.lime,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 220),
          ),
        ],
      ),
    );
  }
}
