import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lazylock/app/theme/app_colors.dart';

/// Typography scale built on Space Grotesk, Inter, and tabular JetBrains Mono.
abstract final class AppTypography {
  static TextStyle displayHero({Color color = AppColors.textPrimary}) =>
      GoogleFonts.spaceGrotesk(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        height: 1.12,
        letterSpacing: -0.84, // -0.03em
        color: color,
      );

