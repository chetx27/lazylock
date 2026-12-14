import 'package:flutter/material.dart';

/// OLED dark-neutral palette with single Electric Lime accent discipline.
abstract final class AppColors {
  static const Color canvas = Color(0xFF09090B);
  static const Color surfaceCard = Color(0xFF131317);
  static const Color surfaceCardActive = Color(0xFF18181D);
  static const Color cardBorder = Color(0xFF27272F);

  static const Color lime = Color(0xFFCCFF00);
  static const Color limeBorderActive = Color(0x59CCFF00); // 35% opacity
  static const Color limeSubtle = Color(0x1ACCFF00); // 10% opacity
  static const Color onLime = Color(0xFF09090B);

  static const Color textPrimary = Color(0xFFF4F4F6);
  static const Color textSecondary = Color(0xFF8E8E98);
  static const Color textTertiary = Color(0xFF52525B);

  // Semantic Cooked Meter & State Accents
  static const Color chill = Color(0xFFCCFF00);
  static const Color sweating = Color(0xFFFFB800);
  static const Color cooked = Color(0xFFFF5C00);
  static const Color deepFried = Color(0xFFFF2E4C);

  static const Color sweatingSubtle = Color(0x1FFFB800);
  static const Color cookedSubtle = Color(0x1FFF5C00);
  static const Color deepFriedSubtle = Color(0x1FFF2E4C);
}
