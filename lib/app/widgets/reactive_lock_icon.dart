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

