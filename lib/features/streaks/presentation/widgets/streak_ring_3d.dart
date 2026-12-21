import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_typography.dart';

/// Sculpted 3D metallic/glass radial progress ring for streak urgency.
class StreakRing3d extends StatefulWidget {
  const StreakRing3d({
    super.key,
    required this.progress,
    required this.accentColor,
    required this.centerLabel,
    this.isVerified = false,
    this.size = 54,
  });

  /// Fraction [0.0..1.0] filled around the ring (1.0 when verified).
  final double progress;
  final Color accentColor;
  final String centerLabel;
  final bool isVerified;
  final double size;

  @override
  State<StreakRing3d> createState() => _StreakRing3dState();
}

class _StreakRing3dState extends State<StreakRing3d>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

