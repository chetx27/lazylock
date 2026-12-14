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

