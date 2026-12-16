import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lazylock/app/widgets/reactive_lock_icon.dart';
import 'package:lazylock/core/database/app_database.dart';
import 'package:lazylock/core/services/system_events_bridge.dart';
import 'package:lazylock/core/utils/haptics.dart';
import 'package:lazylock/features/focus_lock/domain/focus_session_engine.dart';
import 'package:lazylock/features/focus_lock/domain/snooze_policy.dart';
import 'package:lazylock/features/home/application/tasks_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

final systemEventsBridgeProvider = Provider<SystemEventsBridge>(
  (ref) => MethodChannelSystemEventsBridge(),
);

final focusTimerControllerProvider =
    NotifierProvider<FocusTimerController, FocusTimerState>(
  FocusTimerController.new,
);

class FocusTimerController extends Notifier<FocusTimerState> {
  static const String _checkpointKey = 'lazylock_active_focus_checkpoint_v1';
  static const Uuid _uuid = Uuid();

  Timer? _ticker;

  @override
  FocusTimerState build() {
    ref.onDispose(() => _ticker?.cancel());
    unawaited(_restoreCheckpointIfAny());
    return const FocusTimerState.idle();
  }

  AppDatabase get _db => ref.read(appDatabaseProvider);
  int get _nowEpochMs =>
      ref.read(clockServiceProvider).nowUtc().millisecondsSinceEpoch;
  DateTime get _nowUtc => ref.read(clockServiceProvider).nowUtc();

  Future<void> startOrResumeForTask(Task task) async {
    if (state.hasActiveSession && state.taskId == task.id) {
      if (!state.isRunning) {
        await resumeSession();
      }
      return;
    }

    if (state.hasActiveSession && state.taskId != task.id) {
      await stopSession();
    }

    final sessionId = _uuid.v4();
    final wasUnlock = SnoozePolicy.isLocked(task);
    final nowMs = _nowEpochMs;

    await _db.startFocusSession(
      sessionId: sessionId,
      taskId: task.id,
      startedAtUtc: _nowUtc,
      wasUnlockSession: wasUnlock,
    );

    state = FocusSessionEngine.start(
      taskId: task.id,
      sessionId: sessionId,
      wasUnlockSession: wasUnlock,
      nowEpochMs: nowMs,
    );

    _startTicker();
    unawaited(LazyHaptics.startFocus());
    await _persistCheckpoint();
  }

  Future<void> pauseManual() async {
    if (!state.hasActiveSession || !state.isRunning) return;
    _ticker?.cancel();
    state = FocusSessionEngine.pauseManual(state, _nowEpochMs);
    await _persistCheckpoint();
  }

  Future<void> resumeSession() async {
    if (!state.hasActiveSession || state.isRunning) return;
    state = FocusSessionEngine.resume(state, _nowEpochMs);
    _startTicker();
    unawaited(LazyHaptics.startFocus());
    await _persistCheckpoint();
  }

  /// Called by WidgetsBindingObserver when the app goes to background.
  /// Screen-off / locked phone keeps the timer running; switching to another
  /// app starts the 5-second grace timer.
  Future<void> onAppBackgrounded() async {
    if (!state.hasActiveSession || !state.isRunning) return;
    final interactive =
        await ref.read(systemEventsBridgeProvider).isScreenInteractive();
    if (!interactive) {
      // Student turned off / locked screen to focus on laptop — keep running.
      await _persistCheckpoint();
      return;
    }

    state = FocusSessionEngine.markLeftApp(state, _nowEpochMs);
    await _persistCheckpoint();
  }

  /// Called by WidgetsBindingObserver when the user returns to LazyLock.
  Future<void> onAppResumed() async {
    if (!state.hasActiveSession) return;
    final updated = FocusSessionEngine.handleAppResumed(state, _nowEpochMs);
    state = updated;
    if (!updated.isRunning) {
      _ticker?.cancel();
    } else {
      _startTicker();
      await _checkAndApplyUnlock(updated.elapsedSeconds);
    }
    await _persistCheckpoint();
  }

  /// Ends the active focus session, writes FocusSession + actualMinutes,
  /// and returns elapsed seconds so the UI can trigger "Where Was I?".
  Future<int> stopSession() async {
    if (!state.hasActiveSession) return 0;
    _ticker?.cancel();

    final finalSeconds = FocusSessionEngine.computeElapsedSeconds(
      state,
      _nowEpochMs,
    );
    final eval = SnoozePolicy.evaluateFocusUnlock(
      elapsedFocusSeconds: finalSeconds,
    );

    final sessionId = state.sessionId!;
    final taskId = state.taskId!;
    final completedUnlock =
        state.unlockCompleted || (state.wasUnlockSession && eval.unlocked);

    await _db.finishFocusSession(
      sessionId: sessionId,
      taskId: taskId,
      endedAtUtc: _nowUtc,
      durationSeconds: finalSeconds,
      completedFullUnlock: completedUnlock,
    );

    if (eval.unlocked) {
      await _db.unlockTaskAfterFocus(taskId);
      await ref.read(tasksControllerProvider.notifier).syncReminders();
    }

    state = const FocusTimerState.idle();
    await _clearCheckpoint();
    return finalSeconds;
  }

  /// Completes both the focus session AND marks the underlying task Done.
  Future<void> completeTaskFromFocus(Task task) async {
    await stopSession();
    await ref.read(tasksControllerProvider.notifier).completeTask(task);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_onTick());
    });
  }

  Future<void> _onTick() async {
    if (!state.hasActiveSession || !state.isRunning) return;
    final elapsed = FocusSessionEngine.computeElapsedSeconds(
      state,
      _nowEpochMs,
    );
    state = state.copyWith(elapsedSeconds: elapsed);
    await _checkAndApplyUnlock(elapsed);
  }

  Future<void> _checkAndApplyUnlock(int elapsedSeconds) async {
    if (state.unlockCompleted) return;
    final eval = SnoozePolicy.evaluateFocusUnlock(
      elapsedFocusSeconds: elapsedSeconds,
    );
    if (!eval.unlocked) return;

    state = state.copyWith(unlockCompleted: true);
    await _persistCheckpoint();

    final taskId = state.taskId;
    if (taskId != null) {
      await _db.unlockTaskAfterFocus(taskId);
      await ref.read(tasksControllerProvider.notifier).syncReminders();
    }

    ref
        .read(lockVisualStateProvider.notifier)
        .triggerPulse(LockVisualState.taskDoneBurst);
    unawaited(LazyHaptics.unlockCelebration());
  }

  Future<void> _persistCheckpoint() async {
    if (!state.hasActiveSession) {
      await _clearCheckpoint();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _checkpointKey,
      jsonEncode({
        'taskId': state.taskId,
        'sessionId': state.sessionId,
        'isRunning': state.isRunning,
        'isPausedByAppSwitch': state.isPausedByAppSwitch,
        'wasUnlockSession': state.wasUnlockSession,
        'unlockCompleted': state.unlockCompleted,
        'accumulatedSeconds': state.accumulatedSeconds,
        'activeSegmentStartedAtEpochMs': state.activeSegmentStartedAtEpochMs,
        'leftAppAtEpochMs': state.leftAppAtEpochMs,
      }),
    );
  }

  Future<void> _clearCheckpoint() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_checkpointKey);
  }

  Future<void> _restoreCheckpointIfAny() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_checkpointKey);
    if (raw == null || raw.isEmpty) return;

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final taskId = map['taskId'] as String?;
      final sessionId = map['sessionId'] as String?;
      if (taskId == null || sessionId == null) return;

      final task = await _db.getTaskById(taskId);
      if (task == null) {
        await _clearCheckpoint();
        return;
      }

      var restored = FocusTimerState(
        taskId: taskId,
        sessionId: sessionId,
        isRunning: map['isRunning'] as bool? ?? false,
        isPausedByAppSwitch: map['isPausedByAppSwitch'] as bool? ?? false,
        wasUnlockSession: map['wasUnlockSession'] as bool? ?? false,
        unlockCompleted: map['unlockCompleted'] as bool? ?? false,
        accumulatedSeconds: map['accumulatedSeconds'] as int? ?? 0,
        activeSegmentStartedAtEpochMs:
            map['activeSegmentStartedAtEpochMs'] as int?,
        leftAppAtEpochMs: map['leftAppAtEpochMs'] as int?,
        elapsedSeconds: 0,
      );

      restored = FocusSessionEngine.handleAppResumed(restored, _nowEpochMs);
      state = restored;

      if (restored.isRunning) {
        _startTicker();
        await _checkAndApplyUnlock(restored.elapsedSeconds);
      }
    } catch (_) {
      await _clearCheckpoint();
    }
  }
}
