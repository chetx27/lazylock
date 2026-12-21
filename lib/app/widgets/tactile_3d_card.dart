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

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    )..addListener(() {
        final t = Curves.easeOutCubic.transform(_resetController.value);
        setState(() {
          _tilt = Offset.lerp(_resetStart, Offset.zero, t) ?? Offset.zero;
        });
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _updateTilt(Offset localPosition, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    _resetController.stop();
    final nx = ((localPosition.dx / size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final ny = ((localPosition.dy / size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    setState(() {
      _tilt = Offset(nx, ny);
    });
  }

  void _springBack() {
    _resetStart = _tilt;
    setState(() => _pressed = false);
    _resetController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);
    final rotX = -_tilt.dy * widget.maxTiltRadians;
    final rotY = _tilt.dx * widget.maxTiltRadians;
    final scale = _pressed ? 0.988 : 1.0;

    final matrix = Matrix4.identity()
      ..setEntry(3, 2, widget.perspective)
      ..rotateX(rotX)
      ..rotateY(rotY)
      ..scale(scale, scale, 1.0);

    final shadowOffset = Offset(-_tilt.dx * 10.0, 12.0 - _tilt.dy * 6.0);
    final sheenAlignment = Alignment(_tilt.dx * 0.9, _tilt.dy * 0.9);
    final glow = widget.glowColor;
    final isInteracting = _tilt.distance > 0.02 || _pressed;

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(
            constraints.maxWidth.isFinite ? constraints.maxWidth : 280,
            constraints.maxHeight.isFinite ? constraints.maxHeight : 160,
          );

