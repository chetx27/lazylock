/// Approved Gen Z microcopy bank — sharp, self-aware, never preachy.
abstract final class CopyBank {
  static const List<String> emptyHomeHeaders = [
    'Actually caught up. Rare W.',
    'Nothing pending. Go touch grass.',
  ];

  static const String quickAddPlaceholder = 'leetcode tonight, dbms fri 5pm...';

  static String snoozeToast(int nextSnoozeCount) {
    if (nextSnoozeCount <= 1) {
      return "Pushed. Don't forget it exists.";
    }
    if (nextSnoozeCount == 2) {
      return 'Last free pass.';
    }
    return 'Snooze privileges revoked. 2 mins of work to unlock.';
  }

  static const String snoozeLocked =
      'Snooze privileges revoked. 2 mins of work to unlock.';
  static const String focusRunning = 'Locked in. Phone down.';
  static const String whereWasIPrompt = 'Drop a breadcrumb for future you.';
  static const String leetcodeAutoDone = 'AC spotted. Streak safe.';
  static const String githubAutoDone = 'Green square secured.';

  static const String cookedChill = 'Chill — plenty of runway.';
  static const String cookedSweating =
      "Sweating — clock's ticking, start one.";
  static const String cookedCooked =
      'Cooked — more work than chill time left.';
  static const String cookedDeepFried =
      'Deep fried — cut scope or pull an all-nighter.';
  static const String nightCheck =
      "3 things still open before midnight. Don't fold now.";
}
