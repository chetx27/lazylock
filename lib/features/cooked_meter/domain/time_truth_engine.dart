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

  /// Returns calibrated minutes (or unchanged if inactive).
  int calibrate(int guessedMinutes) {
    if (!isActive || guessedMinutes <= 0) return guessedMinutes;
    return (guessedMinutes * multiplier).round().clamp(5, 720);
  }

  /// Playful, non-judgmental calibration suggestion copy.
  String suggestionCopy(int guessedMinutes) {
    final calibrated = calibrate(guessedMinutes);
    return 'You guessed ${guessedMinutes}m — your real average is ~${calibrated}m (${multiplier.toStringAsFixed(1)}x). Use ${calibrated}m?';
  }
}

/// Computes a robust, outlier-resistant trimmed median calibration multiplier
/// across the last 20 completed tasks once at least 5 valid samples exist.
abstract final class TimeTruthEngine {
  static const int activationThreshold = 5;
  static const int maxWindowSize = 20;
  static const double minMultiplier = 0.6;
  static const double maxMultiplier = 2.5;
  static const double suggestionDeadband = 0.15;

  static TimeTruthProfile compute(List<TimeTruthSample> rawSamples) {
    final valid = rawSamples
        .where((s) => s.estimatedMinutes > 0 && s.actualMinutes > 0)
        .toList()
      ..sort((a, b) => b.completedAtUtc.compareTo(a.completedAtUtc));

    if (valid.length < activationThreshold) {
      return TimeTruthProfile.inactive(sampleCount: valid.length);
    }

    final window = valid.take(maxWindowSize).toList();
    final ratios = window
        .map((s) => s.actualMinutes / s.estimatedMinutes)
        .toList()
      ..sort();

