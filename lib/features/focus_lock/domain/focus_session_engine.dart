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

