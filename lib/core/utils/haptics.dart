import 'package:flutter/services.dart';

/// Intentional haptic choreography mapped to physical muscle memory.
abstract final class LazyHaptics {
  static Future<void> chipLockedIn() => HapticFeedback.selectionClick();

  static Future<void> taskCreated() => HapticFeedback.lightImpact();

  static Future<void> startFocus() => HapticFeedback.mediumImpact();

  static Future<void> taskDone() async {
    await HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    await HapticFeedback.heavyImpact();
  }

  static Future<void> lockedResistance() => HapticFeedback.vibrate();

  static Future<void> unlockCelebration() async {
    await HapticFeedback.lightImpact();
    await Future<void>.delayed(const Duration(milliseconds: 70));
    await HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 70));
    await HapticFeedback.heavyImpact();
  }
}
