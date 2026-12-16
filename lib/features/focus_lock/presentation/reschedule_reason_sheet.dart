import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/utils/date_formatters.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';

class RescheduleReasonSheet extends ConsumerStatefulWidget {
  const RescheduleReasonSheet({super.key, required this.task});

  final Task task;

  static Future<bool> show(BuildContext context, Task task) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.radiusSheet),
        ),
      ),
      builder: (_) => RescheduleReasonSheet(task: task),
    );
    return result ?? false;
  }

  @override
  ConsumerState<RescheduleReasonSheet> createState() =>
      _RescheduleReasonSheetState();
}

class _RescheduleReasonSheetState
    extends ConsumerState<RescheduleReasonSheet> {
  final TextEditingController _customController = TextEditingController();
  String? _selectedChip;
  late DateTime _selectedDueLocal;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    _selectedDueLocal = TaskNlpParser.computeTonightTarget(nowLocal);
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  String get _effectiveReason {
    final custom = _customController.text.trim();
    if (custom.isNotEmpty) return custom;
    return _selectedChip ?? '';
  }

  Future<void> _pickCustomDateTime() async {
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDueLocal,
      firstDate: DateTime(nowLocal.year, nowLocal.month, nowLocal.day),
      lastDate: nowLocal.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.lime,
              onPrimary: AppColors.onLime,
              surface: AppColors.surfaceCardActive,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_selectedDueLocal),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppColors.lime,
              onPrimary: AppColors.onLime,
              surface: AppColors.surfaceCardActive,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      _selectedDueLocal = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (_isSaving || _effectiveReason.isEmpty) return;
    setState(() => _isSaving = true);
    await ref.read(tasksControllerProvider.notifier).rescheduleWithReason(
          task: widget.task,
          reason: _effectiveReason,
          newDueLocal: _selectedDueLocal,
        );
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final tonight = TaskNlpParser.computeTonightTarget(nowLocal);
    final tomorrow = TaskNlpParser.computeTomorrowTarget(nowLocal);
    final canSubmit = _effectiveReason.isNotEmpty && !_isSaving;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppTokens.space20,
          AppTokens.space12,
          AppTokens.space20,
          bottomInset + AppTokens.space20,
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
            const SizedBox(height: AppTokens.space16),
            Text('Reschedule with a reason', style: AppTypography.headline()),
            const SizedBox(height: 4),
            Text(
              'Zero guilt — name what blocked it, unlock snoozes, and pick a real time.',
              style: AppTypography.caption(),
            ),
            const SizedBox(height: AppTokens.space16),
            Wrap(
              spacing: AppTokens.space8,
              runSpacing: AppTokens.space8,
              children: [
                for (final reason in SnoozePolicy.presetReasons)
                  ChoiceChip(
                    selected: _selectedChip == reason,
                    onSelected: (_) {
                      unawaited(LazyHaptics.chipLockedIn());
                      setState(() => _selectedChip = reason);
                    },
                    selectedColor: AppColors.limeSubtle,
                    backgroundColor: AppColors.surfaceCardActive,
                    side: BorderSide(
                      color: _selectedChip == reason
                          ? AppColors.limeBorderActive
                          : AppColors.cardBorder,
                    ),
                    shape: const StadiumBorder(),
                    label: Text(
                      reason,
                      style: AppTypography.caption(
                        color: _selectedChip == reason
                            ? AppColors.lime
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppTokens.space12),
            TextField(
              controller: _customController,
              style: AppTypography.body(),
              cursorColor: AppColors.lime,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Or add a 1-line note...',
                hintStyle: AppTypography.body(color: AppColors.textTertiary),
                filled: true,
                fillColor: AppColors.surfaceCardActive,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  borderSide: const BorderSide(color: AppColors.limeBorderActive),
                ),
              ),
            ),
            const SizedBox(height: AppTokens.space16),
            Text(
              'Move to:',
              style: AppTypography.label(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppTokens.space8),
            Wrap(
              spacing: AppTokens.space8,
              runSpacing: AppTokens.space8,
              children: [
                _TargetPill(
                  label: 'Tonight',
                  selected: _selectedDueLocal == tonight,
                  onTap: () {
                    unawaited(LazyHaptics.chipLockedIn());
                    setState(() => _selectedDueLocal = tonight);
                  },
                ),
                _TargetPill(
                  label: 'Tomorrow 9 AM',
                  selected: _selectedDueLocal == tomorrow,
                  onTap: () {
                    unawaited(LazyHaptics.chipLockedIn());
                    setState(() => _selectedDueLocal = tomorrow);
                  },
                ),
                _TargetPill(
                  label: 'Pick time',
                  selected:
                      _selectedDueLocal != tonight &&
                      _selectedDueLocal != tomorrow,
                  onTap: _pickCustomDateTime,
                ),
              ],
            ),
            const SizedBox(height: AppTokens.space12),
            Text(
              'New time: ${DateFormatters.formatDayAndTime(_selectedDueLocal, nowLocal)}',
              style: AppTypography.mono(fontSize: 12, color: AppColors.lime),
            ),
            const SizedBox(height: AppTokens.space20),
            FilledButton(
              onPressed: canSubmit ? _submit : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.lime,
                foregroundColor: AppColors.onLime,
                disabledBackgroundColor: AppColors.surfaceCardActive,
                disabledForegroundColor: AppColors.textTertiary,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
              child: Text(
                'Unlock & Reschedule',
                style: AppTypography.bodySemiBold(
                  color: canSubmit ? AppColors.onLime : AppColors.textTertiary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetPill extends StatelessWidget {
  const _TargetPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.limeSubtle : AppColors.surfaceCardActive,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.limeBorderActive : AppColors.cardBorder,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          constraints: const BoxConstraints(
            minHeight: AppTokens.minTouchTarget - 4,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: AppTypography.caption(
              color: selected ? AppColors.lime : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
