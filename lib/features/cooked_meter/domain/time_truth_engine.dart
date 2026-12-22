/// Personal estimate calibration profile computed from completed tasks.
class TimeTruthSample {
  const TimeTruthSample({
    required this.estimatedMinutes,
    required this.actualMinutes,
    required this.completedAtUtc,
  });

  final int estimatedMinutes;
  final int actualMinutes;
  final DateTime completedAtUtc;
}

class TimeTruthProfile {
  const TimeTruthProfile({
    required this.isActive,
    required this.sampleCount,
    required this.multiplier,
    required this.shouldShowSuggestion,
  });

  const TimeTruthProfile.inactive({this.sampleCount = 0})
      : isActive = false,
        multiplier = 1.0,
        shouldShowSuggestion = false;

  final bool isActive;
  final int sampleCount;
  final double multiplier;
  final bool shouldShowSuggestion;

