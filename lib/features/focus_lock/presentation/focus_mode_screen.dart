import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/features/focus_lock/application/focus_timer_controller.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';
import 'package:lazylock/features/focus_lock/presentation/where_was_i_sheet.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';

class FocusModeScreen extends ConsumerStatefulWidget {
  const FocusModeScreen({super.key, required this.task});

  final Task task;

  static Future<void> open(BuildContext context, Task task) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FocusModeScreen(task: task),
      ),
    );
  }

  @override
  ConsumerState<FocusModeScreen> createState() => _FocusModeScreenState();
}

class _FocusModeScreenState extends ConsumerState<FocusModeScreen> {
  late final Stream<Task?> _taskStream;

  @override
  void initState() {
    super.initState();
    _taskStream = ref.read(appDatabaseProvider).watchTaskById(widget.task.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref
              .read(focusTimerControllerProvider.notifier)
              .startOrResumeForTask(widget.task),
        );
      }
    });
  }

  bool _shouldPromptBreadcrumb(Task task) {
    return task.kind == TaskKind.gitProject ||
        task.kind == TaskKind.leetcode;
  }

  Future<void> _promptAndSaveBreadcrumb(Task task) async {
    final note = await WhereWasISheet.show(
      context,
      taskTitle: task.title,
      initialNote: task.lastContextNote,
    );
    if (note != null && mounted) {
      await ref
          .read(tasksControllerProvider.notifier)
          .saveContextBreadcrumb(task: task, note: note);
    }
  }

  Future<void> _pauseAndMaybeBreadcrumb(Task task) async {
    await ref.read(focusTimerControllerProvider.notifier).pauseManual();
    if (mounted && _shouldPromptBreadcrumb(task)) {
      await _promptAndSaveBreadcrumb(task);
    }
  }

  Future<void> _stopAndPop(Task task) async {
    await ref.read(focusTimerControllerProvider.notifier).stopSession();
    if (mounted && _shouldPromptBreadcrumb(task)) {
      await _promptAndSaveBreadcrumb(task);
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _completeAndPop(Task task) async {
    await ref
        .read(focusTimerControllerProvider.notifier)
        .completeTaskFromFocus(task);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  String _formatClock(int elapsedSeconds, bool unlockCompleted) {
    if (!unlockCompleted) {
      final remaining = (SnoozePolicy.unlockDurationSeconds - elapsedSeconds)
          .clamp(0, SnoozePolicy.unlockDurationSeconds);
      final mins = (remaining ~/ 60).toString().padLeft(2, '0');
      final secs = (remaining % 60).toString().padLeft(2, '0');
      return '$mins:$secs';
    }
    final mins = (elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (elapsedSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final timerState = ref.watch(focusTimerControllerProvider);
    final timerController = ref.read(focusTimerControllerProvider.notifier);

    return StreamBuilder<Task?>(
      stream: _taskStream,
      initialData: widget.task,
      builder: (context, snapshot) {
        final task = snapshot.data ?? widget.task;
        final elapsed = timerState.elapsedSeconds;
        final unlocked = timerState.unlockCompleted;
        final progress =
            (elapsed / SnoozePolicy.unlockDurationSeconds).clamp(0.0, 1.0);
        final lockVisual = unlocked
            ? LockVisualState.taskDoneBurst
            : LockVisualState.focusActive;

