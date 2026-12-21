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

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, _) {
          return CustomPaint(
            painter: _StreakRing3dPainter(
              progress: widget.progress.clamp(0.0, 1.0),
              accentColor: widget.accentColor,
              isVerified: widget.isVerified,
              pulse: _pulseController.value,
            ),
            child: Center(
              child: Text(
                widget.centerLabel,
                style: AppTypography.mono(
                  fontSize: widget.size * 0.21,
                  fontWeight: FontWeight.w700,
                  color: widget.isVerified
                      ? AppColors.lime
                      : AppColors.textPrimary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StreakRing3dPainter extends CustomPainter {
  _StreakRing3dPainter({
    required this.progress,
    required this.accentColor,
    required this.isVerified,
    required this.pulse,
  });

  final double progress;
  final Color accentColor;
  final bool isVerified;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final stroke = size.width * 0.11;
    final radius = (size.width - stroke) / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Subtle ambient colored halo
    final haloPaint = Paint()
      ..color = accentColor.withValues(
        alpha: isVerified ? (0.18 + pulse * 0.14) : (0.10 + pulse * 0.08),
      )
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.16);
    canvas.drawCircle(center, radius * 0.82, haloPaint);

    // Recessed brushed carbon inner disc with micro top highlight
    final discGradient = RadialGradient(
      center: const Alignment(-0.35, -0.45),
      radius: 1.0,
      colors: [
        AppColors.surfaceElevatedTop,
        AppColors.surfaceCard,
        AppColors.surfaceElevatedBottom,
      ],
    ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius - stroke * 0.35, Paint()..shader = discGradient);

    // Outer recessed track ring
    final trackPaint = Paint()
      ..color = AppColors.streakTrack
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(center, radius, trackPaint);

    // Inner specular shadow lip
    final lipPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, radius - stroke / 2, lipPaint);

    // Active sweep arc
    final sweepAngle = 2 * math.pi * (isVerified ? 1.0 : progress);
    if (sweepAngle > 0.02) {
      final arcPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke;
      canvas.drawArc(rect, -math.pi / 2, sweepAngle, false, arcPaint);

      // Thin white specular rim along active arc for 3D glass depth
      final highlightPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke * 0.28;
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweepAngle,
        false,
        highlightPaint,
      );

      // Glowing tip bead when countdown is active
      if (!isVerified) {
        final endAngle = -math.pi / 2 + sweepAngle;
        final tip = Offset(
          center.dx + math.cos(endAngle) * radius,
          center.dy + math.sin(endAngle) * radius,
        );
        canvas.drawCircle(
          tip,
          stroke * 0.42,
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StreakRing3dPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.isVerified != isVerified ||
        oldDelegate.pulse != pulse;
  }
}
