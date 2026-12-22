import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_theme.dart';
import 'package:lazylock/app/theme/app_typography.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/services/notification_service.dart';
import 'package:lazylock/core/utils/copy_bank.dart';
import 'package:lazylock/features/cooked_meter/application/cooked_meter_providers.dart';
import 'package:lazylock/features/cooked_meter/domain/cooked_calculator.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';
import 'package:lazylock/features/cooked_meter/presentation/cooked_pill_and_sheet.dart';
import 'package:lazylock/features/focus_lock/application/focus_timer_controller.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';
import 'package:lazylock/features/focus_lock/presentation/focus_mode_screen.dart';
import 'package:lazylock/features/focus_lock/presentation/reschedule_reason_sheet.dart';
import 'package:lazylock/features/focus_lock/presentation/where_was_i_sheet.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';
import 'package:lazylock/features/home/presentation/widgets/exact_alarm_banner.dart';
import 'package:lazylock/features/home/presentation/widgets/later_today_list.dart';
import 'package:lazylock/features/home/presentation/widgets/notification_permission_sheet.dart';
import 'package:lazylock/features/home/presentation/widgets/now_hero_card.dart';
import 'package:lazylock/features/home/presentation/widgets/overdue_drawer.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';
import 'package:lazylock/features/quick_add/presentation/quick_add_sheet.dart';
import 'package:lazylock/features/settings/presentation/settings_sheet.dart';
import 'package:lazylock/features/streaks/application/streak_controller.dart';
import 'package:lazylock/features/streaks/presentation/widgets/streak_orbit_strip.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  StreamSubscription<NotificationActionEvent>? _notifSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final bridge = ref.read(systemEventsBridgeProvider);
    bridge.setTimezoneChangeHandler(() async {
      if (!mounted) return;
      ref.invalidate(clockTickProvider);
      await ref.read(tasksControllerProvider.notifier).syncReminders();
    });

    _notifSub =
        ref.read(notificationServiceProvider).actionStream.listen((event) async {
      if (event.actionId == NotificationService.actionUnlock ||
          event.actionId == null) {
        final taskId = event.payload?.taskId;
        if (taskId == null || !mounted) return;
        final task = await ref.read(appDatabaseProvider).getTaskById(taskId);
        if (task != null && mounted) {
          await FocusModeScreen.open(context, task);
        }
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(tasksControllerProvider.notifier).syncReminders());
        unawaited(_syncStreaksAndToast(force: false));
      }
    });
  }

  Future<void> _syncStreaksAndToast({required bool force}) async {
    final msgs = await ref
        .read(streakControllerProvider.notifier)
        .syncAll(force: force);
    if (!mounted || msgs.isEmpty) return;
    _showToast(context, msgs.join(' · '));
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    ref.read(systemEventsBridgeProvider).setTimezoneChangeHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(
        ref.read(focusTimerControllerProvider.notifier).onAppBackgrounded(),
      );
    } else if (state == AppLifecycleState.resumed) {
      ref.invalidate(permissionStatusProvider);
      ref.invalidate(clockTickProvider);
      unawaited(ref.read(focusTimerControllerProvider.notifier).onAppResumed());
      unawaited(ref.read(tasksControllerProvider.notifier).syncReminders());
      unawaited(_syncStreaksAndToast(force: false));
    }
  }

  Future<void> _openQuickAdd() async {
    final shouldPrompt = await QuickAddSheet.show(context);
    if (!mounted) return;
    if (shouldPrompt) {
      await NotificationPermissionSheet.show(context);
    }
  }

  Future<void> _editBreadcrumb(Task task) async {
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

  @override
  Widget build(BuildContext context) {
    final bucketsAsync = ref.watch(homeBucketsProvider);
    final transientLockState = ref.watch(lockVisualStateProvider);
    final focusState = ref.watch(focusTimerControllerProvider);
    final cookedReport = ref.watch(cookedReportProvider);
    final timeTruth = ref.watch(timeTruthProfileProvider);
    final permissionSnapshot = ref.watch(permissionStatusProvider).valueOrNull;
    final nowLocal = ref.watch(clockServiceProvider).nowLocal();
    final ambientAccent = cookedAccentColor(cookedReport.level);

    final effectiveLockState = focusState.hasActiveSession
        ? LockVisualState.focusActive
        : transientLockState;
    final focusProgress = focusState.hasActiveSession
        ? (focusState.elapsedSeconds / SnoozePolicy.unlockDurationSeconds)
            .clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Stack(
        children: [
          // Subtle dynamic ambient OLED glow reflecting live Cooked state
          Positioned(
            top: -120,
            left: -40,
            right: -40,
            height: 360,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.35),
                    radius: 0.95,
                    colors: [
                      ambientAccent.withValues(alpha: 0.11),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Stack(
              children: [
                RefreshIndicator(
                  color: AppColors.lime,
                  backgroundColor: AppColors.surfaceCardActive,
                  onRefresh: () async {
                    ref.invalidate(clockTickProvider);
                    ref.invalidate(permissionStatusProvider);
                    await _syncStreaksAndToast(force: true);
                    await ref
                        .read(tasksControllerProvider.notifier)
                        .syncReminders();
                  },
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppTokens.space20,
                            AppTokens.space12,
                            AppTokens.space20,
                            AppTokens.space16,
                          ),
                          child: _TopBar(
                            lockState: effectiveLockState,
                            focusProgress: focusProgress,
                            cookedReport: cookedReport,
                            onOpenCookedSheet: () =>
                                CookedExplainSheet.show(context),
                            onOpenSettings: () => SettingsSheet.show(context),
                          ),
                        ),
                      ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space20,
                        0,
                        AppTokens.space20,
                        AppTokens.space16,
                      ),
                      child: StreakOrbitStrip(
                        onEditUsernames: () => SettingsSheet.show(context),
                      ),
                    ),
                  ),
                  if (permissionSnapshot?.shouldShowExactAlarmBanner ?? false)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppTokens.space20,
                          0,
                          AppTokens.space20,
                          AppTokens.space16,
                        ),
                        child: ExactAlarmBanner(
                          onEnable: () async {
                            await ref
                                .read(permissionServiceProvider)
                                .requestExactAlarmsPermission();
                            ref.invalidate(permissionStatusProvider);
                            await ref
                                .read(tasksControllerProvider.notifier)
                                .syncReminders();
                          },
                          onDismiss: () async {
                            await ref
                                .read(permissionServiceProvider)
                                .dismissExactAlarmBanner();
                            ref.invalidate(permissionStatusProvider);
                          },
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTokens.space20,
                    ),
                    sliver: bucketsAsync.when(
                      loading: () => const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColors.lime,
                          ),
                        ),
                      ),
                      error: (err, _) => SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'Local storage hiccup: $err',
                            style: AppTypography.body(
                              color: AppColors.deepFried,
                            ),
                          ),
                        ),
                      ),
                      data: (buckets) => _buildBody(
                        context: context,
                        buckets: buckets,
                        nowLocal: nowLocal,
                        lockState: effectiveLockState,
                        timeTruth: timeTruth,
                        activeElapsedSeconds: focusState.hasActiveSession
                            ? focusState.elapsedSeconds
                            : null,
                      ),
                    ),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 112),
                  ),
                ],
              ),
            ),
            // Persistent Bottom Quick-Add Capsule
            Positioned(
              left: AppTokens.space20,
              right: AppTokens.space20,
              bottom: AppTokens.space16,
              child: _BottomQuickAddBar(
                onTap: _openQuickAdd,
              ),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required HomeTaskBuckets buckets,
    required DateTime nowLocal,
    required LockVisualState lockState,
    required TimeTruthProfile timeTruth,
    required int? activeElapsedSeconds,
  }) {
    if (buckets.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _EmptyHomeView(
          lockState: lockState,
          onQuickAdd: _openQuickAdd,
        ),
      );
    }

    final controller = ref.read(tasksControllerProvider.notifier);

    return SliverList(
      delegate: SliverChildListDelegate([
        if (buckets.nowTask != null) ...[
          NowHeroCard(
            rankedTask: buckets.nowTask!,
            nowLocal: nowLocal,
            timeTruth: timeTruth,
            onAcceptCalibratedEstimate: (mins) =>
                controller.acceptCalibratedEstimate(
              buckets.nowTask!.task,
              mins,
            ),
            activeElapsedSeconds: buckets.nowTask!.isActiveFocus
                ? activeElapsedSeconds
                : null,
            onStart: () => FocusModeScreen.open(
              context,
              buckets.nowTask!.task,
            ),
            onDone: () => _completeWithUndo(
              context,
              buckets.nowTask!.task,
            ),
            onSnooze: () => _snoozeWithToast(
              context,
              buckets.nowTask!.task,
            ),
            onLockedSnoozeTap: () async {
              await controller.snoozeTask(buckets.nowTask!.task);
              if (!context.mounted) return;
              _showToast(context, CopyBank.snoozeLocked);
            },
            onRescheduleWithReason: () => RescheduleReasonSheet.show(
              context,
              buckets.nowTask!.task,
            ),
            onDelete: () => _deleteWithUndo(
              context,
              buckets.nowTask!.task,
            ),
            onEditBreadcrumb: () => _editBreadcrumb(buckets.nowTask!.task),
          ),
          const SizedBox(height: AppTokens.space24),
        ],
        if (buckets.laterToday.isNotEmpty) ...[
          LaterTodayList(
            header: 'Later Today',
            items: buckets.laterToday,
            nowLocal: nowLocal,
            onPromote: controller.promoteToNow,
            onDone: (t) => _completeWithUndo(context, t),
            onDelete: (t) => _deleteWithUndo(context, t),
          ),
          const SizedBox(height: AppTokens.space24),
        ],
        if (buckets.upcoming.isNotEmpty) ...[
          LaterTodayList(
            header: 'Upcoming',
            items: buckets.upcoming,
            nowLocal: nowLocal,
            onPromote: controller.promoteToNow,
            onDone: (t) => _completeWithUndo(context, t),
            onDelete: (t) => _deleteWithUndo(context, t),
          ),
          const SizedBox(height: AppTokens.space24),
        ],
        if (buckets.overdue.isNotEmpty)
          OverdueDrawer(
            items: buckets.overdue,
            nowLocal: nowLocal,
            onPushAllToTonight: () => controller.pushAllOverdueToTonight(
              buckets.overdue.map((e) => e.task).toList(),
            ),
            onDone: (t) => _completeWithUndo(context, t),
            onPushSingleToTonight: (t) => controller.rescheduleTask(
              t,
              TaskNlpParser.computeTonightTarget(nowLocal),
            ),
          ),
      ]),
    );
  }

  Future<void> _completeWithUndo(
    BuildContext context,
    Task task,
  ) async {
    final controller = ref.read(tasksControllerProvider.notifier);
    await controller.completeTask(task);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text('Done: ${task.title}'),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: () => controller.restoreTask(task.id),
          ),
        ),
      );
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    Task task,
  ) async {
    final controller = ref.read(tasksControllerProvider.notifier);
    await controller.deleteTask(task);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text('Deleted: ${task.title}'),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: () => controller.restoreTask(task.id),
          ),
        ),
      );
  }

  Future<void> _snoozeWithToast(
    BuildContext context,
    Task task,
  ) async {
    final decision =
        await ref.read(tasksControllerProvider.notifier).snoozeTask(task);
    if (!context.mounted) return;
    switch (decision) {
      case SnoozeAccepted(:final nextSnoozeCount):
        _showToast(context, CopyBank.snoozeToast(nextSnoozeCount));
      case SnoozeRejectedLocked():
        _showToast(context, CopyBank.snoozeLocked);
    }
  }

  void _showToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(message),
        ),
      );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.lockState,
    required this.focusProgress,
    required this.cookedReport,
    required this.onOpenCookedSheet,
    required this.onOpenSettings,
  });

  final LockVisualState lockState;
  final double focusProgress;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ReactiveLockIcon(
          state: lockState,
          size: 30,
          focusProgress: focusProgress,
        ),
        const SizedBox(width: AppTokens.space12),
        Text(
          'LAZYLOCK',
          style: AppTypography.title().copyWith(letterSpacing: 1.0),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.limeSubtle,
            borderRadius: BorderRadius.circular(AppTokens.radiusPill),
            border: Border.all(color: AppColors.limeBorderActive),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: AppColors.lime,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'CHILL',
                style: AppTypography.mono(
                  fontSize: 11,
                  color: AppColors.lime,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppTokens.space8),
        IconButton(
          tooltip: 'Reminder Guardrails',
          onPressed: onOpenSettings,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surfaceCard,
            side: const BorderSide(color: AppColors.cardBorder),
            minimumSize: const Size(42, 42),
          ),
          icon: const Icon(
            Icons.tune_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _EmptyHomeView extends StatelessWidget {
  const _EmptyHomeView({
    required this.lockState,
    required this.onQuickAdd,
  });

  final LockVisualState lockState;
  final VoidCallback onQuickAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppTokens.space32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ReactiveLockIcon(state: lockState, size: 64),
            const SizedBox(height: AppTokens.space20),
            Text(
              CopyBank.emptyHomeHeaders.first,
              textAlign: TextAlign.center,
              style: AppTypography.headline(),
            ),
            const SizedBox(height: AppTokens.space8),
            Text(
              CopyBank.emptyHomeHeaders.last,
              textAlign: TextAlign.center,
              style: AppTypography.caption(),
            ),
            const SizedBox(height: AppTokens.space24),
            OutlinedButton(
              onPressed: onQuickAdd,
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.limeBorderActive),
                backgroundColor: AppColors.limeSubtle,
                minimumSize: const Size(160, AppTokens.minTouchTarget),
                shape: const StadiumBorder(),
              ),
              child: Text(
                '+ Drop a task',
                style: AppTypography.bodySemiBold(color: AppColors.lime),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomQuickAddBar extends StatelessWidget {
  const _BottomQuickAddBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceCardActive,
      shape: const StadiumBorder(
        side: BorderSide(color: AppColors.limeBorderActive, width: 1.2),
      ),
      elevation: 8,
      shadowColor: AppColors.lime.withValues(alpha: 0.14),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: AppTokens.space20),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: AppColors.lime,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add_rounded,
                  size: 18,
                  color: AppColors.onLime,
                ),
              ),
              const SizedBox(width: AppTokens.space12),
              Text(
                'Drop a task...',
                style: AppTypography.body(color: AppColors.textSecondary),
              ),
              const Spacer(),
              Text(
                '< 5s',
                style: AppTypography.mono(
                  fontSize: 11,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
