import 'package:flutter_test/flutter_test.dart';
import 'package:lazylock/core/services/quiet_hours_calculator.dart';

void main() {
  group('QuietHoursCalculator (23:30 - 07:30 default wrap-around)', () {
    const sleepStart = 1410; // 23:30
    const sleepEnd = 450; // 07:30

    test('defers 11:45 PM to next day 7:45 AM', () {
      final candidate = DateTime(2026, 12, 15, 23, 45);
      final result = QuietHoursCalculator.deferIfQuiet(
        candidate,
        sleepStartMinutes: sleepStart,
        sleepEndMinutes: sleepEnd,
      );

      expect(result.wasDeferred, isTrue);
      expect(result.fireAtLocal, DateTime(2026, 12, 16, 7, 45));
    });

    test('defers 2:00 AM to same day 7:45 AM', () {
      final candidate = DateTime(2026, 12, 16, 2, 0);
      final result = QuietHoursCalculator.deferIfQuiet(
        candidate,
        sleepStartMinutes: sleepStart,
        sleepEndMinutes: sleepEnd,
      );

      expect(result.wasDeferred, isTrue);
      expect(result.fireAtLocal, DateTime(2026, 12, 16, 7, 45));
    });

    test('treats exact sleepStart (23:30) as quiet and exact sleepEnd (07:30) as awake', () {
      final atStart = DateTime(2026, 12, 15, 23, 30);
      final justBeforeWake = DateTime(2026, 12, 16, 7, 29);
      final atWake = DateTime(2026, 12, 16, 7, 30);

      final startAdj = QuietHoursCalculator.deferIfQuiet(
        atStart,
        sleepStartMinutes: sleepStart,
        sleepEndMinutes: sleepEnd,
      );
      expect(startAdj.wasDeferred, isTrue);
      expect(startAdj.fireAtLocal, DateTime(2026, 12, 16, 7, 45));

      final beforeWakeAdj = QuietHoursCalculator.deferIfQuiet(
        justBeforeWake,
        sleepStartMinutes: sleepStart,
        sleepEndMinutes: sleepEnd,
      );
      expect(beforeWakeAdj.wasDeferred, isTrue);
      expect(beforeWakeAdj.fireAtLocal, DateTime(2026, 12, 16, 7, 45));

      final wakeAdj = QuietHoursCalculator.deferIfQuiet(
        atWake,
        sleepStartMinutes: sleepStart,
        sleepEndMinutes: sleepEnd,
      );
      expect(wakeAdj.wasDeferred, isFalse);
      expect(wakeAdj.fireAtLocal, atWake);
    });

    test('leaves normal daytime timestamps completely untouched', () {
      final daytime = DateTime(2026, 12, 15, 14, 15);
      final result = QuietHoursCalculator.deferIfQuiet(
        daytime,
        sleepStartMinutes: sleepStart,
        sleepEndMinutes: sleepEnd,
      );

      expect(result.wasDeferred, isFalse);
      expect(result.fireAtLocal, daytime);
    });

    test('handles same-day sleep window (01:00 - 08:00) cleanly', () {
      final atTwoThirty = DateTime(2026, 12, 16, 2, 30);
      final result = QuietHoursCalculator.deferIfQuiet(
        atTwoThirty,
        sleepStartMinutes: 60,
        sleepEndMinutes: 480,
      );

      expect(result.wasDeferred, isTrue);
      expect(result.fireAtLocal, DateTime(2026, 12, 16, 8, 15));
    });

    test('disables Quiet Hours when start equals end', () {
      final late = DateTime(2026, 12, 16, 3, 0);
      final result = QuietHoursCalculator.deferIfQuiet(
        late,
        sleepStartMinutes: 0,
        sleepEndMinutes: 0,
      );

      expect(result.wasDeferred, isFalse);
      expect(result.fireAtLocal, late);
    });

    test('formats minutes from midnight in 12h clock', () {
      expect(QuietHoursCalculator.formatMinutesFromMidnight(1410), '11:30 PM');
      expect(QuietHoursCalculator.formatMinutesFromMidnight(450), '7:30 AM');
      expect(QuietHoursCalculator.formatMinutesFromMidnight(0), '12:00 AM');
      expect(QuietHoursCalculator.formatMinutesFromMidnight(720), '12:00 PM');
    });
  });
}
