import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';

/// Visual behavioral states for the reactive LazyLock mascot.
enum LockVisualState {
  chillIdle,
  focusActive,
  snoozeTremor,
  snoozeLocked,
  taskDoneBurst,
}

/// Bespoke CustomPainter reactive padlock icon that mirrors user momentum.
class ReactiveLockIcon extends StatefulWidget {
  const ReactiveLockIcon({
    super.key,
    required this.state,
    this.size = 32,
    this.focusProgress = 0.0,
  });

  final LockVisualState state;
  final double size;
  final double focusProgress;

  @override
  State<ReactiveLockIcon> createState() => _ReactiveLockIconState();
}

class _ReactiveLockIconState extends State<ReactiveLockIcon>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _reactionController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    _reactionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
  }

  @override
  void didUpdateWidget(covariant ReactiveLockIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state != oldWidget.state) {
      if (widget.state == LockVisualState.taskDoneBurst ||
          widget.state == LockVisualState.snoozeTremor ||
          widget.state == LockVisualState.snoozeLocked) {
        _reactionController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _reactionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulseController, _reactionController]),
        builder: (context, _) {
          final tremorDx = widget.state == LockVisualState.snoozeTremor
              ? math.sin(_reactionController.value * math.pi * 6) *
                  3.0 *
                  (1.0 - _reactionController.value)
              : 0.0;

          return Transform.translate(
            offset: Offset(tremorDx, 0),
            child: CustomPaint(
              painter: _ReactiveLockPainter(
                state: widget.state,
                pulse: _pulseController.value,
                reaction: _reactionController.value,
                focusProgress: widget.focusProgress,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReactiveLockPainter extends CustomPainter {
  _ReactiveLockPainter({
    required this.state,
    required this.pulse,
    required this.reaction,
    required this.focusProgress,
  });

  final LockVisualState state;
  final double pulse;
  final double reaction;
  final double focusProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final accentColor = switch (state) {
      LockVisualState.chillIdle => AppColors.lime,
      LockVisualState.focusActive => AppColors.lime,
      LockVisualState.snoozeTremor => AppColors.sweating,
      LockVisualState.snoozeLocked =>
        Color.lerp(AppColors.sweating, AppColors.deepFried, 0.45)!,
      LockVisualState.taskDoneBurst => AppColors.lime,
    };

    // Soft ambient glow behind the lock body.
    final glowAlpha = switch (state) {
      LockVisualState.chillIdle => 0.14 + pulse * 0.14,
      LockVisualState.focusActive => 0.25,
      LockVisualState.snoozeTremor => 0.22,
      LockVisualState.snoozeLocked => 0.20 + pulse * 0.20,
      LockVisualState.taskDoneBurst => 0.35 * (1.0 - reaction),
    };

    final glowPaint = Paint()
      ..color = accentColor.withValues(alpha: glowAlpha.clamp(0.0, 1.0))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.width * 0.18);
    canvas.drawCircle(center, size.width * 0.34, glowPaint);

    // Focus progress ring if active.
    if (state == LockVisualState.focusActive) {
      final trackPaint = Paint()
        ..color = AppColors.cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.075;
      canvas.drawCircle(center, size.width * 0.45, trackPaint);

      final arcPaint = Paint()
        ..color = AppColors.lime
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = size.width * 0.085;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: size.width * 0.45),
        -math.pi / 2,
        2 * math.pi * focusProgress.clamp(0.0, 1.0),
        false,
        arcPaint,
      );
    }

    // Lock body dimensions.
    final bodyWidth = size.width * 0.56;
    final bodyHeight = size.height * 0.42;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + size.height * 0.11),
        width: bodyWidth,
        height: bodyHeight,
      ),
      Radius.circular(size.width * 0.12),
    );

    // Shackle lift depending on state.
    final double shackleLift;
    if (state == LockVisualState.chillIdle) {
      shackleLift = size.height * (0.06 + pulse * 0.025);
    } else if (state == LockVisualState.taskDoneBurst) {
      final elastic = Curves.elasticOut.transform(reaction.clamp(0.0, 1.0));
      shackleLift = size.height * (0.04 + elastic * 0.10);
    } else if (state == LockVisualState.snoozeLocked) {
      final slam = Curves.easeOutBack.transform(reaction.clamp(0.0, 1.0));
      shackleLift = size.height * 0.05 * (1.0 - slam);
    } else {
      shackleLift = 0.0;
    }

    final shackleRadius = bodyWidth * 0.30;
    final shackleCenterY = bodyRect.top - shackleLift;
    final shacklePath = Path()
      ..moveTo(center.dx - shackleRadius, bodyRect.top + size.height * 0.03)
      ..lineTo(center.dx - shackleRadius, shackleCenterY)
      ..arcToPoint(
        Offset(center.dx + shackleRadius, shackleCenterY),
        radius: Radius.circular(shackleRadius),
        clockwise: true,
      );

    if (state == LockVisualState.focusActive ||
        state == LockVisualState.snoozeLocked ||
        state == LockVisualState.snoozeTremor) {
      shacklePath.lineTo(
        center.dx + shackleRadius,
        bodyRect.top + size.height * 0.03,
      );
    } else {
      // Slightly open right leg in chill/done states.
      shacklePath.lineTo(
        center.dx + shackleRadius,
        shackleCenterY + size.height * 0.04,
      );
    }

    final shacklePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.09
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(shacklePath, shacklePaint);

    // Body fill + crisp outline.
    final bodyFill = Paint()
      ..color = AppColors.surfaceCardActive
      ..style = PaintingStyle.fill;
    final bodyStroke = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.065;

    canvas.drawRRect(bodyRect, bodyFill);
    canvas.drawRRect(bodyRect, bodyStroke);

    // Keyhole indicator.
    final keyholePaint = Paint()
      ..color = state == LockVisualState.snoozeLocked
          ? accentColor.withValues(alpha: 0.65 + pulse * 0.35)
          : accentColor;
    final keyholeCenter = Offset(center.dx, bodyRect.center.dy - size.height * 0.02);
    canvas.drawCircle(keyholeCenter, size.width * 0.055, keyholePaint);
    canvas.drawLine(
      keyholeCenter,
      Offset(keyholeCenter.dx, keyholeCenter.dy + size.height * 0.085),
      Paint()
        ..color = keyholePaint.color
        ..strokeWidth = size.width * 0.048
        ..strokeCap = StrokeCap.round,
    );

    // Micro lime particle burst on taskDoneBurst.
    if (state == LockVisualState.taskDoneBurst && reaction > 0.0 && reaction < 1.0) {
      final particlePaint = Paint()
        ..color = AppColors.lime.withValues(alpha: (1.0 - reaction).clamp(0.0, 1.0));
      const count = 6;
      for (var i = 0; i < count; i++) {
        final angle = (2 * math.pi / count) * i - math.pi / 6;
        final distance = size.width * (0.28 + reaction * 0.24);
        final pos = Offset(
          center.dx + math.cos(angle) * distance,
          center.dy + math.sin(angle) * distance,
        );
        canvas.drawCircle(
          pos,
          size.width * 0.04 * (1.0 - reaction * 0.6),
          particlePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ReactiveLockPainter oldDelegate) {
    return oldDelegate.state != state ||
        oldDelegate.pulse != pulse ||
        oldDelegate.reaction != reaction ||
        oldDelegate.focusProgress != focusProgress;
  }
}
