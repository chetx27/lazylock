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

        return Scaffold(
          backgroundColor: AppColors.canvas,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.space24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back to Home',
                        onPressed: () => Navigator.of(context).pop(),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceCard,
                          side: const BorderSide(color: AppColors.cardBorder),
                          minimumSize: const Size(44, 44),
                        ),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: AppTokens.space12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceCard,
                            borderRadius: BorderRadius.circular(
                              AppTokens.radiusPill,
                            ),
                            border: Border.all(
                              color: timerState.isRunning
                                  ? AppColors.limeBorderActive
                                  : AppColors.cardBorder,
                            ),
                          ),
                          child: Text(
                            timerState.isRunning
                                ? CopyBank.focusRunning
                                : 'Paused',
                            textAlign: TextAlign.center,
                            style: AppTypography.label(
                              color: timerState.isRunning
                                  ? AppColors.lime
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space12),
                      IconButton(
                        tooltip: 'Drop Breadcrumb',
                        onPressed: () => _promptAndSaveBreadcrumb(task),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.surfaceCard,
                          side: const BorderSide(color: AppColors.cardBorder),
                          minimumSize: const Size(44, 44),
                        ),
                        icon: const Icon(
                          Icons.subdirectory_arrow_right_rounded,
                          color: AppColors.lime,
                        ),
                      ),
                    ],
                  ),
                  if (timerState.isPausedByAppSwitch) ...[
                    const SizedBox(height: AppTokens.space16),
                    Container(
                      padding: const EdgeInsets.all(AppTokens.space16),
                      decoration: BoxDecoration(
                        color: AppColors.sweatingSubtle,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusCard,
                        ),
                        border: Border.all(
                          color: AppColors.sweating.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.pause_circle_outline_rounded,
                            color: AppColors.sweating,
                          ),
                          const SizedBox(width: AppTokens.space12),
                          Expanded(
                            child: Text(
                              'Timer paused while you left. Ready to lock back in?',
                              style: AppTypography.caption(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: timerController.resumeSession,
                            child: Text(
                              'Resume',
                              style: AppTypography.label(color: AppColors.lime),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(),
                  Center(
                    child: ReactiveLockIcon(
                      state: lockVisual,
                      size: 132,
                      focusProgress: progress,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space24),
                  Text(
                    _formatClock(elapsed, unlocked),
                    textAlign: TextAlign.center,
                    style: AppTypography.mono(
                      fontSize: 56,
                      fontWeight: FontWeight.w700,
                      color: unlocked ? AppColors.lime : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space8),
                  Text(
                    unlocked
                        ? 'Momentum hit. Keep going or Done?'
                        : (timerState.wasUnlockSession
                            ? '2-minute unlock gate · screen off stays running'
                            : 'Lock in for 2m to build momentum'),
                    textAlign: TextAlign.center,
                    style: AppTypography.caption(
                      color: unlocked
                          ? AppColors.lime
                          : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space24),
                  Text(
                    task.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.headline(),
                  ),
                  if (task.lastContextNote != null &&
                      task.lastContextNote!.isNotEmpty) ...[
                    const SizedBox(height: AppTokens.space12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.space16,
                        vertical: AppTokens.space12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceCardActive,
                        borderRadius: BorderRadius.circular(
                          AppTokens.radiusCard,
                        ),
                        border: Border.all(color: AppColors.limeBorderActive),
                      ),
                      child: Text(
                        '↳ Last time: ${task.lastContextNote}',
                        textAlign: TextAlign.center,
                        style: AppTypography.caption(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  FilledButton(
                    onPressed: () => _completeAndPop(task),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.lime,
                      foregroundColor: AppColors.onLime,
                      minimumSize: const Size.fromHeight(56),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'DONE',
                      style: AppTypography.bodySemiBold(color: AppColors.onLime),
                    ),
                  ),
                  const SizedBox(height: AppTokens.space12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: timerState.isRunning
                              ? () => _pauseAndMaybeBreadcrumb(task)
                              : timerController.resumeSession,
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.cardBorder),
                            backgroundColor: AppColors.surfaceCard,
                            minimumSize: const Size.fromHeight(50),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            timerState.isRunning ? 'PAUSE' : 'RESUME',
                            style: AppTypography.label(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space12),
                      Expanded(
                        child: TextButton(
                          onPressed: () => _stopAndPop(task),
                          style: TextButton.styleFrom(
                            backgroundColor: AppColors.surfaceCard,
                            minimumSize: const Size.fromHeight(50),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            'STOP',
                            style: AppTypography.label(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
