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

