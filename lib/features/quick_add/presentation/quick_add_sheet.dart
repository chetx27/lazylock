import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';

class QuickAddSheet extends ConsumerStatefulWidget {
  const QuickAddSheet({super.key});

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
      builder: (_) => const QuickAddSheet(),
    );
  }

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  final TextEditingController _controller = TextEditingController();
  late ParsedTaskDraft _draft;
  String? _lastTimeChipLabel;
  bool _needsTimeHighlight = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _draft = TaskNlpParser.parse(
      '',
      nowLocal: ref.read(clockServiceProvider).nowLocal(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final parsed = TaskNlpParser.parse(value, nowLocal: nowLocal);

    if (parsed.timeChipLabel != null &&
        parsed.timeChipLabel != _lastTimeChipLabel) {
      unawaited(LazyHaptics.chipLockedIn());
    }
    _lastTimeChipLabel = parsed.timeChipLabel;

    setState(() {
      _draft = parsed;
      if (parsed.hasExplicitTime) {
        _needsTimeHighlight = false;
      }
    });
  }

  Future<void> _save({DateTime? overrideDueLocal}) async {
    if (_isSaving) return;
    if (_draft.cleanTitle.trim().isEmpty) return;

    if (!_draft.hasExplicitTime && overrideDueLocal == null) {
      unawaited(LazyHaptics.lockedResistance());
      setState(() => _needsTimeHighlight = true);
      return;
    }

    setState(() => _isSaving = true);
    await ref
        .read(tasksControllerProvider.notifier)
        .createTaskFromDraft(_draft, overrideDueLocal: overrideDueLocal);

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickCustomTime() async {
    final nowLocal = ref.read(clockServiceProvider).nowLocal();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: nowLocal,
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
      initialTime: TimeOfDay.fromDateTime(
        nowLocal.add(const Duration(hours: 1)),
      ),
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

    var combined = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    if (!combined.isAfter(nowLocal)) {
      combined = nowLocal.add(const Duration(minutes: 15));
    }
    await _save(overrideDueLocal: combined);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final hasText = _draft.cleanTitle.isNotEmpty;
    final nowLocal = ref.read(clockServiceProvider).nowLocal();

