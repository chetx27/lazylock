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

