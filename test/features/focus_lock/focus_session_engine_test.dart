import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/features/focus_lock/domain/focus_session_engine.dart';

void main() {
  group('FocusSessionEngine', () {
    test('tracks monotonic elapsed seconds across manual pause and resume', () {
      var state = FocusSessionEngine.start(
        taskId: 't1',
        sessionId: 's1',
        wasUnlockSession: true,
        nowEpochMs: 1000000,
      );

      expect(FocusSessionEngine.computeElapsedSeconds(state, 1010000), 10);

      state = FocusSessionEngine.pauseManual(state, 1010000);
      expect(state.isRunning, isFalse);
      expect(state.accumulatedSeconds, 10);

      // Time passes while paused — must not count.
      expect(FocusSessionEngine.computeElapsedSeconds(state, 1050000), 10);

      state = FocusSessionEngine.resume(state, 1050000);
      expect(state.isRunning, isTrue);
      expect(FocusSessionEngine.computeElapsedSeconds(state, 1065000), 25);
    });

    test('keeps timer running while screen is off (no markLeftApp)', () {
      var state = FocusSessionEngine.start(
        taskId: 't1',
        sessionId: 's1',
        wasUnlockSession: true,
        nowEpochMs: 1000000,
      );

      // Student locked phone for 125 seconds while working on laptop.
      state = FocusSessionEngine.handleAppResumed(state, 1125000);
      expect(state.isRunning, isTrue);
      expect(state.isPausedByAppSwitch, isFalse);
      expect(state.elapsedSeconds, 125);
    });

    test('continues smoothly when switching back within 5-second grace window', () {
      var state = FocusSessionEngine.start(
        taskId: 't1',
        sessionId: 's1',
        wasUnlockSession: false,
        nowEpochMs: 1000000,
      );

      state = FocusSessionEngine.markLeftApp(state, 1020000);
      state = FocusSessionEngine.handleAppResumed(state, 1024000); // 4s away

      expect(state.isRunning, isTrue);
      expect(state.isPausedByAppSwitch, isFalse);
      expect(state.leftAppAtEpochMs, isNull);
      expect(state.elapsedSeconds, 24);
    });

    test('pauses fairly after exceeding 5-second grace window on app switch', () {
      var state = FocusSessionEngine.start(
        taskId: 't1',
        sessionId: 's1',
        wasUnlockSession: true,
        nowEpochMs: 1000000,
      );

      // Left app at +20s, came back at +45s (25s away > 5s grace).
      state = FocusSessionEngine.markLeftApp(state, 1020000);
      state = FocusSessionEngine.handleAppResumed(state, 1045000);

      expect(state.isRunning, isFalse);
      expect(state.isPausedByAppSwitch, isTrue);
      // Fairly credits the 20s before leaving + 5s grace = 25s, not 45s.
      expect(state.elapsedSeconds, 25);
      expect(state.accumulatedSeconds, 25);
    });
  });
}
