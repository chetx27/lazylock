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

