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

    test('activates at 5 valid samples and computes calibrated suggestion copy', () {
      final profile = TimeTruthEngine.compute([
        _sample(30, 48, 1), // 1.6x
        _sample(30, 45, 2), // 1.5x
        _sample(30, 48, 3), // 1.6x
        _sample(30, 51, 4), // 1.7x
        _sample(30, 48, 5), // 1.6x
      ]);

      expect(profile.isActive, isTrue);
      expect(profile.multiplier, closeTo(1.6, 0.01));
      expect(profile.shouldShowSuggestion, isTrue);
      expect(profile.calibrate(30), 48);
      expect(
        profile.suggestionCopy(30),
        'You guessed 30m — your real average is ~48m (1.6x). Use 48m?',
      );
    });

    test('trimmed median resists massive outliers (e.g. forgotten timer)', () {
      final samples = <TimeTruthSample>[
        _sample(30, 30, 1), // 1.0
        _sample(30, 45, 2), // 1.5
        _sample(30, 45, 3), // 1.5
        _sample(30, 45, 4), // 1.5
        _sample(30, 48, 5), // 1.6
        _sample(30, 48, 6), // 1.6
        _sample(30, 48, 7), // 1.6
        _sample(30, 51, 8), // 1.7
        _sample(30, 300, 9), // 10.0x outlier!
        _sample(30, 3, 10), // 0.1x outlier!
      ];

      final profile = TimeTruthEngine.compute(samples);
      expect(profile.isActive, isTrue);
      expect(profile.multiplier, closeTo(1.55, 0.06));
    });

    test('clamps extreme ratios strictly inside [0.6, 2.5]', () {
      final tooFast = TimeTruthEngine.compute([
        for (var i = 0; i < 6; i++) _sample(60, 10, i), // 0.16x
      ]);
      expect(tooFast.multiplier, 0.6);

      final tooSlow = TimeTruthEngine.compute([
        for (var i = 0; i < 6; i++) _sample(20, 100, i), // 5.0x
      ]);
      expect(tooSlow.multiplier, 2.5);
    });

    test('suppresses suggestion chip when multiplier is within 0.15 of 1.0', () {
      final accurate = TimeTruthEngine.compute([
        for (var i = 0; i < 5; i++) _sample(30, 33, i), // 1.1x
      ]);
      expect(accurate.isActive, isTrue);
      expect(accurate.shouldShowSuggestion, isFalse);
    });
  });
}
