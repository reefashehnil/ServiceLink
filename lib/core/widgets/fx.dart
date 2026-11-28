import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Visual helpers only. No app logic lives in this file.

class AppGradients {
  // Top edge equals AppColors.primary so it blends with the AppBar.
  static const LinearGradient headerVertical = LinearGradient(
    colors: [Color(0xFF1B6B93), Color(0xFF2C8BB8), Color(0xFF3FA9C9)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient banner = LinearGradient(
    colors: [Color(0xFF1B6B93), Color(0xFF2C8BB8), Color(0xFF4FC0D0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient button = LinearGradient(
    colors: [Color(0xFF1B6B93), Color(0xFF2C8BB8)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

/// Fades and slides its child in once, optionally after a delay.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final Duration duration;
  final Offset offset; // start offset as a fraction of the child's size

  const FadeSlideIn({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.duration = const Duration(milliseconds: 450),
    this.offset = const Offset(0, 0.08),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _fade =
      CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final Animation<Offset> _slide = Tween<Offset>(
    begin: widget.offset,
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic));
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.delayMs <= 0) {
      _c.forward();
    } else {
      _timer = Timer(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}

/// Shrinks slightly while a finger is pressed on it. It only listens to the
/// pointer, so the child's own tap handlers keep working unchanged.
class PressScale extends StatefulWidget {
  final Widget child;
  final double scale;

  const PressScale({super.key, required this.child, this.scale = 0.96});

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Gently pulses its child. Used for loading skeletons.
class Pulse extends StatefulWidget {
  final Widget child;
  const Pulse({super.key, required this.child});

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  late final Animation<double> _opacity = Tween<double>(begin: 0.45, end: 1.0)
      .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}

/// A grey rounded placeholder box.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Slowly drifting translucent circles. Place it with Positioned.fill inside a
/// clipped Stack. It ignores touches and repaints in its own layer.
class FloatingBubbles extends StatefulWidget {
  final Color color;
  const FloatingBubbles({super.key, this.color = Colors.white});

  @override
  State<FloatingBubbles> createState() => _FloatingBubblesState();
}

class _FloatingBubblesState extends State<FloatingBubbles>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: _BubblesPainter(_c.value, widget.color),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _BubblesPainter extends CustomPainter {
  final double t;
  final Color color;

  _BubblesPainter(this.t, this.color);

  // x, y (fractions of size), radius, phase
  static const List<List<double>> _bubbles = [
    [0.12, 0.30, 26, 0.00],
    [0.80, 0.22, 38, 0.25],
    [0.55, 0.78, 20, 0.50],
    [0.92, 0.80, 30, 0.75],
    [0.30, 0.85, 14, 0.15],
    [0.65, 0.12, 12, 0.60],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    for (final b in _bubbles) {
      final angle = 2 * math.pi * (t + b[3]);
      final dx = math.sin(angle) * 12;
      final dy = math.cos(angle) * 9;
      final paint = Paint()..color = color.withValues(alpha: 0.10);
      canvas.drawCircle(
        Offset(size.width * b[0] + dx, size.height * b[1] + dy),
        b[2],
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BubblesPainter old) =>
      old.t != t || old.color != color;
}
