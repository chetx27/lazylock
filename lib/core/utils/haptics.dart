import 'package:flutter/services.dart';

/// Intentional haptic choreography mapped to physical muscle memory.
abstract final class LazyHaptics {
  static Future<void> chipLockedIn() => HapticFeedback.selectionClick();

  static Future<void> taskCreated() => HapticFeedback.lightImpact();

  static Future<void> startFocus() => HapticFeedback.mediumImpact();

