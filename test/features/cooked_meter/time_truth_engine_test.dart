import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/features/cooked_meter/domain/time_truth_engine.dart';

TimeTruthSample _sample(int est, int actual, int dayOffset) => TimeTruthSample(
      estimatedMinutes: est,
      actualMinutes: actual,
      completedAtUtc: DateTime.utc(2026, 12, 1 + dayOffset, 12, 0),
    );

void main() {
  group('TimeTruthEngine', () {
    test('stays silent when fewer than 5 valid completed tasks exist', () {
      final profile0 = TimeTruthEngine.compute(const []);
      expect(profile0.isActive, isFalse);
      expect(profile0.multiplier, 1.0);
      expect(profile0.shouldShowSuggestion, isFalse);

      final profile4 = TimeTruthEngine.compute([
        _sample(30, 60, 1),
        _sample(30, 60, 2),
        _sample(30, 60, 3),
        _sample(30, 60, 4),
        _sample(30, 0, 5), // invalid (0 actual)
      ]);
      expect(profile4.isActive, isFalse);
      expect(profile4.sampleCount, 4);
      expect(profile4.calibrate(30), 30);
    });

