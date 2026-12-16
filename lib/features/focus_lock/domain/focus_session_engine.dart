/// Pure monotonic focus timer state & lifecycle transition math.
///
/// Design rules:
/// - Turning the phone screen off / locking the device keeps the monotonic timer
///   running (students code on laptops while their phone rests beside them).
/// - Switching to another app while the screen stays interactive grants a
///   5-second grace window; returning after >5s pauses the timer fairly,
///   crediting up to the 5s grace elapsed before pause.
class FocusTimerState {
  const FocusTimerState({
    required this.taskId,
    required this.sessionId,
    required this.isRunning,
    required this.isPausedByAppSwitch,
    required this.wasUnlockSession,
    required this.unlockCompleted,
    required this.accumulatedSeconds,
    required this.activeSegmentStartedAtEpochMs,
    required this.leftAppAtEpochMs,
    required this.elapsedSeconds,
  });

  const FocusTimerState.idle()
      : taskId = null,
        sessionId = null,
        isRunning = false,
        isPausedByAppSwitch = false,
        wasUnlockSession = false,
        unlockCompleted = false,
        accumulatedSeconds = 0,
        activeSegmentStartedAtEpochMs = null,
        leftAppAtEpochMs = null,
        elapsedSeconds = 0;

  final String? taskId;
  final String? sessionId;
  final bool isRunning;
  final bool isPausedByAppSwitch;
  final bool wasUnlockSession;
  final bool unlockCompleted;
  final int accumulatedSeconds;
  final int? activeSegmentStartedAtEpochMs;
  final int? leftAppAtEpochMs;
  final int elapsedSeconds;

  bool get hasActiveSession => taskId != null && sessionId != null;

  FocusTimerState copyWith({
    String? taskId,
    String? sessionId,
    bool? isRunning,
    bool? isPausedByAppSwitch,
    bool? wasUnlockSession,
    bool? unlockCompleted,
    int? accumulatedSeconds,
    int? activeSegmentStartedAtEpochMs,
    bool clearSegmentStart = false,
    int? leftAppAtEpochMs,
    bool clearLeftApp = false,
    int? elapsedSeconds,
  }) {
    return FocusTimerState(
      taskId: taskId ?? this.taskId,
      sessionId: sessionId ?? this.sessionId,
      isRunning: isRunning ?? this.isRunning,
      isPausedByAppSwitch: isPausedByAppSwitch ?? this.isPausedByAppSwitch,
      wasUnlockSession: wasUnlockSession ?? this.wasUnlockSession,
      unlockCompleted: unlockCompleted ?? this.unlockCompleted,
      accumulatedSeconds: accumulatedSeconds ?? this.accumulatedSeconds,
      activeSegmentStartedAtEpochMs: clearSegmentStart
          ? null
          : (activeSegmentStartedAtEpochMs ??
              this.activeSegmentStartedAtEpochMs),
      leftAppAtEpochMs:
          clearLeftApp ? null : (leftAppAtEpochMs ?? this.leftAppAtEpochMs),
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
    );
  }
}

abstract final class FocusSessionEngine {
  static const int appSwitchGraceSeconds = 5;
  static const int appSwitchGraceMs = appSwitchGraceSeconds * 1000;

  static int computeElapsedSeconds(FocusTimerState state, int nowEpochMs) {
    if (!state.hasActiveSession) return 0;
    if (!state.isRunning || state.activeSegmentStartedAtEpochMs == null) {
      return state.accumulatedSeconds;
    }
    final deltaMs = nowEpochMs - state.activeSegmentStartedAtEpochMs!;
    final deltaSeconds = deltaMs > 0 ? deltaMs ~/ 1000 : 0;
    return state.accumulatedSeconds + deltaSeconds;
  }

  static FocusTimerState start({
    required String taskId,
    required String sessionId,
    required bool wasUnlockSession,
    required int nowEpochMs,
  }) {
    return FocusTimerState(
      taskId: taskId,
      sessionId: sessionId,
      isRunning: true,
      isPausedByAppSwitch: false,
      wasUnlockSession: wasUnlockSession,
      unlockCompleted: false,
      accumulatedSeconds: 0,
      activeSegmentStartedAtEpochMs: nowEpochMs,
      leftAppAtEpochMs: null,
      elapsedSeconds: 0,
    );
  }

  static FocusTimerState pauseManual(FocusTimerState state, int nowEpochMs) {
    if (!state.hasActiveSession || !state.isRunning) return state;
    final total = computeElapsedSeconds(state, nowEpochMs);
    return state.copyWith(
      isRunning: false,
      isPausedByAppSwitch: false,
      accumulatedSeconds: total,
      clearSegmentStart: true,
      clearLeftApp: true,
      elapsedSeconds: total,
    );
  }

  static FocusTimerState resume(FocusTimerState state, int nowEpochMs) {
    if (!state.hasActiveSession || state.isRunning) return state;
    return state.copyWith(
      isRunning: true,
      isPausedByAppSwitch: false,
      activeSegmentStartedAtEpochMs: nowEpochMs,
      clearLeftApp: true,
      elapsedSeconds: state.accumulatedSeconds,
    );
  }

  /// Called when Flutter moves to background while screen remains interactive.
  static FocusTimerState markLeftApp(FocusTimerState state, int nowEpochMs) {
    if (!state.hasActiveSession || !state.isRunning) return state;
    if (state.leftAppAtEpochMs != null) return state;
    return state.copyWith(leftAppAtEpochMs: nowEpochMs);
  }

  /// Called when user returns to LazyLock. Enforces the 5-second grace window.
  static FocusTimerState handleAppResumed(
    FocusTimerState state,
    int nowEpochMs,
  ) {
    if (!state.hasActiveSession) return state;
    final leftAt = state.leftAppAtEpochMs;
    if (leftAt == null) {
      final elapsed = computeElapsedSeconds(state, nowEpochMs);
      return state.copyWith(elapsedSeconds: elapsed);
    }

    final awayMs = nowEpochMs - leftAt;
    if (awayMs <= appSwitchGraceMs) {
      final elapsed = computeElapsedSeconds(state, nowEpochMs);
      return state.copyWith(
        clearLeftApp: true,
        elapsedSeconds: elapsed,
      );
    }

    // Exceeded 5-second grace window -> pause fairly at leftAt + 5s.
    final fairStopEpochMs = leftAt + appSwitchGraceMs;
    final total = computeElapsedSeconds(state, fairStopEpochMs);
    return state.copyWith(
      isRunning: false,
      isPausedByAppSwitch: true,
      accumulatedSeconds: total,
      clearSegmentStart: true,
      clearLeftApp: true,
      elapsedSeconds: total,
    );
  }
}
