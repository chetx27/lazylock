import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/database/tables/tasks_table.dart';
import 'package:lazylock/core/services/clock_service.dart';
import 'package:lazylock/core/services/notification_service.dart';
import 'package:lazylock/core/services/permission_service.dart';
import 'package:lazylock/core/services/reminder_scheduler.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/focus_lock/application/focus_timer_controller.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';
import 'package:lazylock/features/home/domain/now_ranker.dart';
import 'package:lazylock/features/quick_add/domain/task_nlp_parser.dart';
import 'package:lazylock/features/streaks/application/streak_controller.dart';
import 'package:uuid/uuid.dart';

final clockServiceProvider = Provider<ClockService>(
  (ref) => const SystemClockService(),
);

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService.instance,
);

final permissionServiceProvider = Provider<PermissionService>(
  (ref) => PermissionService(
    plugin: ref.watch(notificationServiceProvider).plugin,
  ),
);

final permissionStatusProvider = FutureProvider<PermissionStatusSnapshot>((ref) {
  return ref.watch(permissionServiceProvider).checkStatus();
});

final activeTasksStreamProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(appDatabaseProvider).watchActiveTasks();
});

final clockTickProvider = StreamProvider<DateTime>((ref) {
  final clock = ref.watch(clockServiceProvider);
  return Stream<DateTime>.periodic(
    const Duration(seconds: 30),
    (_) => clock.nowUtc(),
  );
});

final promotedTaskIdProvider = StateProvider<String?>((ref) => null);

final homeBucketsProvider = Provider<AsyncValue<HomeTaskBuckets>>((ref) {
  final tasksAsync = ref.watch(activeTasksStreamProvider);
  final tickUtc =
      ref.watch(clockTickProvider).valueOrNull ??
      ref.read(clockServiceProvider).nowUtc();
  final promotedId = ref.watch(promotedTaskIdProvider);
  final activeFocusTaskId = ref.watch(
    focusTimerControllerProvider.select((s) => s.taskId),
  );
  final streaks = ref.watch(streakVerificationStateProvider);

  return tasksAsync.whenData(
    (tasks) => NowRanker.rankAndBucket(
      activeTasks: tasks,
      nowUtc: tickUtc,
      activeFocusTaskId: activeFocusTaskId,
      promotedTaskId: promotedId,
      leetcodeCompletedToday: streaks.leetcodeCompletedToday,
      githubCompletedToday: streaks.githubCompletedToday,
    ),
  );
});

final lockVisualStateProvider =
    NotifierProvider<LockVisualStateNotifier, LockVisualState>(
  LockVisualStateNotifier.new,
);

class LockVisualStateNotifier extends Notifier<LockVisualState> {
  Timer? _resetTimer;

  @override
  LockVisualState build() {
    ref.onDispose(() => _resetTimer?.cancel());
    return LockVisualState.chillIdle;
  }

  void triggerPulse(LockVisualState transientState) {
    _resetTimer?.cancel();
    state = transientState;
    _resetTimer = Timer(const Duration(milliseconds: 750), () {
      state = LockVisualState.chillIdle;
    });
  }
}

final tasksControllerProvider =
    NotifierProvider<TasksController, void>(TasksController.new);

class TasksController extends Notifier<void> {
  static const Uuid _uuid = Uuid();

  @override
  void build() {
    final sub = ref
        .read(notificationServiceProvider)
        .actionStream
        .listen(_handleForegroundNotificationAction);
    ref.onDispose(sub.cancel);
  }

  AppDatabase get _db => ref.read(appDatabaseProvider);
  ClockService get _clock => ref.read(clockServiceProvider);
  NotificationService get _notifications => ref.read(notificationServiceProvider);
  PermissionService get _permissions => ref.read(permissionServiceProvider);

  Future<void> _handleForegroundNotificationAction(
    NotificationActionEvent event,
  ) async {
    final taskId = event.payload?.taskId;
    if (taskId == null) return;

    final task = await _db.getTaskById(taskId);
    if (task == null) return;

    if (event.actionId == NotificationService.actionMarkDone) {
      await completeTask(task);
    } else if (event.actionId == NotificationService.actionSnooze30m) {
      await snoozeTask(task);
    }
  }

  /// Creates a task from a parsed NLP draft and returns whether the app should
  /// show the calm notification permission sheet.
  Future<bool> createTaskFromDraft(
    ParsedTaskDraft draft, {
    DateTime? overrideDueLocal,
  }) async {
    final nowLocal = _clock.nowLocal();
    final nowUtc = nowLocal.toUtc();
    final dueLocal =
        overrideDueLocal ??
        draft.dueAtLocal ??
        TaskNlpParser.computeTonightTarget(nowLocal);
    final id = _uuid.v4();

    await _db.insertTask(
      TasksCompanion.insert(
        id: id,
        title: draft.cleanTitle,
        kind: Value(draft.kind),
        status: const Value(TaskStatus.active),
        dueAtUtc: dueLocal.toUtc(),
        recurrenceRule: Value(draft.recurrenceRule),
        estimatedMinutes: Value(draft.estimatedMinutes),
        createdAtUtc: nowUtc,
      ),
    );

    unawaited(LazyHaptics.taskCreated());
    await syncReminders();
    return _permissions.shouldPromptAfterFirstTask();
  }

  Future<void> completeTask(Task task) async {
    final nowUtc = _clock.nowUtc();
    if (ref.read(promotedTaskIdProvider) == task.id) {
      ref.read(promotedTaskIdProvider.notifier).state = null;
    }
    await _db.markTaskCompleted(task.id, nowUtc);
    ref
        .read(lockVisualStateProvider.notifier)
        .triggerPulse(LockVisualState.taskDoneBurst);
    unawaited(LazyHaptics.taskDone());
    await syncReminders();
  }

  Future<void> deleteTask(Task task) async {
    if (ref.read(promotedTaskIdProvider) == task.id) {
      ref.read(promotedTaskIdProvider.notifier).state = null;
    }
    await _db.softDeleteTask(task.id);
    await syncReminders();
  }

  Future<void> restoreTask(String taskId) async {
    await _db.restoreTask(taskId);
    await syncReminders();
  }

  /// Evaluates SnoozePolicy FSM. Returns [SnoozeDecision] so UI can render
  /// either the push toast or locked resistance feedback.
  Future<SnoozeDecision> snoozeTask(
    Task task, {
    Duration offset = const Duration(minutes: 30),
  }) async {
    final nowUtc = _clock.nowUtc();
    final settings = await _db.getUserSettings();

    final decision = SnoozePolicy.attemptSnooze(
      task,
      nowUtc: nowUtc,
      offset: offset,
      sleepStartMinutes: settings.sleepStartMinutesFromMidnight,
      sleepEndMinutes: settings.sleepEndMinutesFromMidnight,
    );

    switch (decision) {
      case SnoozeRejectedLocked():
        ref
            .read(lockVisualStateProvider.notifier)
            .triggerPulse(LockVisualState.snoozeLocked);
        unawaited(LazyHaptics.lockedResistance());
        return decision;
      case SnoozeAccepted():
        await _db.snoozeTask(
          logId: _uuid.v4(),
          taskId: task.id,
          previousDueAtUtc: decision.previousDueAtUtc,
          newDueAtUtc: decision.newDueAtUtc,
          nextSnoozeCount: decision.nextSnoozeCount,
          isLocked: decision.isNowLocked,
          loggedAtUtc: nowUtc,
        );
        ref.read(lockVisualStateProvider.notifier).triggerPulse(
              decision.isNowLocked
                  ? LockVisualState.snoozeLocked
                  : LockVisualState.snoozeTremor,
            );
        if (decision.isNowLocked) {
          unawaited(LazyHaptics.lockedResistance());
        } else {
          unawaited(LazyHaptics.chipLockedIn());
        }
        await syncReminders();
        return decision;
    }
  }

  /// Mandatory escape hatch #1: Reschedule with a reason (unlocks task).
  Future<void> rescheduleWithReason({
    required Task task,
    required String reason,
    required DateTime newDueLocal,
  }) async {
    final nowLocal = _clock.nowLocal();
    final decision = SnoozePolicy.rescheduleWithReason(
      task,
      rawReason: reason,
      newDueLocal: newDueLocal,
      nowLocal: nowLocal,
    );

    await _db.rescheduleTaskWithReason(
      logId: _uuid.v4(),
      taskId: task.id,
      reason: decision.reason,
      previousDueAtUtc: decision.previousDueAtUtc,
      newDueAtUtc: decision.newDueAtUtc,
      loggedAtUtc: nowLocal.toUtc(),
    );
    unawaited(LazyHaptics.chipLockedIn());
    await syncReminders();
  }

  /// Saves a "Where Was I?" breadcrumb note on the task.
  Future<void> saveContextBreadcrumb({
    required Task task,
    required String? note,
  }) async {
    await _db.updateTaskContextNote(
      taskId: task.id,
      note: note,
      updatedAtUtc: _clock.nowUtc(),
    );
    unawaited(LazyHaptics.chipLockedIn());
  }

  void promoteToNow(Task task) {
    ref.read(promotedTaskIdProvider.notifier).state = task.id;
    unawaited(LazyHaptics.chipLockedIn());
  }

  /// Applies a Time Truth calibrated estimate onto a task.
  Future<void> acceptCalibratedEstimate(
    Task task,
    int calibratedMinutes,
  ) async {
    await _db.updateTaskEstimate(task.id, calibratedMinutes);
    unawaited(LazyHaptics.chipLockedIn());
    await syncReminders();
  }

  Future<void> rescheduleTask(Task task, DateTime newDueLocal) async {
    await _db.updateTaskDue(task.id, newDueLocal.toUtc());
    unawaited(LazyHaptics.chipLockedIn());
    await syncReminders();
  }

  Future<void> pushAllOverdueToTonight(List<Task> overdueTasks) async {
    if (overdueTasks.isEmpty) return;
    final tonightUtc =
        TaskNlpParser.computeTonightTarget(_clock.nowLocal()).toUtc();
    await _db.pushTasksToTarget(
      overdueTasks.map((t) => t.id).toList(),
      tonightUtc,
    );
    unawaited(LazyHaptics.chipLockedIn());
    await syncReminders();
  }

  Future<void> syncReminders() async {
    try {
      final activeTasks = await _db.getActiveTasks();
      final settings = await _db.getUserSettings();
      final streaks = ref.read(streakVerificationStateProvider);
      final plan = ReminderScheduler.buildPlan(
        activeTasks: activeTasks,
        settings: settings,
        nowLocal: _clock.nowLocal(),
        leetcodeCompletedToday: streaks.leetcodeCompletedToday,
        githubCompletedToday: streaks.githubCompletedToday,
      );
      await _notifications.syncPlan(plan);
    } catch (_) {
      // Never block local task persistence if OS notification scheduling fails.
    }
  }

  Future<void> sendTestReminderIn5Seconds() async {
    final activeTasks = await _db.getActiveTasks();
    final sample = activeTasks.isNotEmpty ? activeTasks.first : null;
    await _notifications.scheduleTestReminderIn5Seconds(sample);
  }
}
