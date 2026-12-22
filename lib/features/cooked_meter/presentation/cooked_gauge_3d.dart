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

    return SizedBox(
      width: size,
      height: size * 0.86,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: normalized),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          return CustomPaint(
            painter: _CookedGauge3dPainter(
              progress: value,
              accentColor: accentColor,
            ),
            child: Align(
              alignment: const Alignment(0, 0.24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    percentText,
                    style: AppTypography.mono(
                      fontSize: size * 0.22,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: AppTypography.label(
                      color: AppColors.textSecondary,
                    ).copyWith(fontSize: 10, letterSpacing: 1.0),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CookedGauge3dPainter extends CustomPainter {
  _CookedGauge3dPainter({
    required this.progress,
    required this.accentColor,
  });

  final double progress;
  final Color accentColor;

  static const double _startAngle = 150 * math.pi / 180;
  static const double _totalSweep = 240 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.56);
    final stroke = size.width * 0.095;
    final radius = (size.width - stroke) / 2 - 4;
    final rect = Rect.fromCircle(center: center, radius: radius);

