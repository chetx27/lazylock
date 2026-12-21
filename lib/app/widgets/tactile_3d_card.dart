import 'package:flutter/material.dart';
import 'package:lazylock/app/theme/app_colors.dart';

/// Hardware-accelerated interactive 3D OLED card with perspective tilt,
/// directional contact shadow, anodized metallic bevel, and dynamic
/// specular catchlight tracking touch gestures.
class Tactile3dCard extends StatefulWidget {
  const Tactile3dCard({
    super.key,
    required this.child,
    this.borderRadius = 24.0,
    this.padding = EdgeInsets.zero,
    this.borderColor = AppColors.cardBorder,
    this.borderWidth = 1.15,
    this.glowColor,
    this.glowOpacity = 0.0,
    this.maxTiltRadians = 0.085,
    this.perspective = 0.0012,
    this.onTap,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final double borderWidth;
  final Color? glowColor;
  final double glowOpacity;
  final double maxTiltRadians;
  final double perspective;
  final VoidCallback? onTap;

  @override
  State<Tactile3dCard> createState() => _Tactile3dCardState();
}

class _Tactile3dCardState extends State<Tactile3dCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _resetController;
  Offset _tilt = Offset.zero; // normalized [-1..1]
  Offset _resetStart = Offset.zero;
  bool _pressed = false;

