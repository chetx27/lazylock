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

