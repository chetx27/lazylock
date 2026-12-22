import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';
import 'package:lazylock/app/theme/app_typography.dart';

/// Sculpted 3D OLED pressure gauge visualizing quantitative load ratio (W / A).
class CookedGauge3d extends StatelessWidget {
  const CookedGauge3d({
    super.key,
    required this.loadRatio,
    required this.accentColor,
    required this.label,
    this.size = 152,
  });

  final double loadRatio;
  final Color accentColor;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final normalized = (loadRatio / 1.25).clamp(0.0, 1.0);
    final percentText = '${(loadRatio * 100).round()}%';

