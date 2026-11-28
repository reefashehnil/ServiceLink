import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Common brand widgets for ServiceLink: AppLogo and FloatingBlobs.

class AppLogo extends StatelessWidget {
  final double size;
  final bool circled;

  const AppLogo({
    super.key,
    this.size = 84,
    this.circled = false,
  });

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/images/logo.png',
      width: circled ? size * 0.72 : size,
      height: circled ? size * 0.72 : size,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Icon(
          Icons.link_rounded,
          size: size * 0.5,
          color: const Color(0xFF1B6B93),
        );
      },
    );

    if (!circled) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(child: image),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Center(child: image),
    );
  }
}

/// Slowly drifting translucent organic blobs for background atmosphere.
class FloatingBlobs extends StatefulWidget {
  final Color color;

  const FloatingBlobs({
    super.key,
    this.color = Colors.white,
  });

  @override
  State<FloatingBlobs> createState() => _FloatingBlobsState();
}

class _FloatingBlobsState extends State<FloatingBlobs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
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
            painter: _BlobsPainter(_c.value, widget.color),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _BlobsPainter extends CustomPainter {
  final double t;
  final Color color;

  _BlobsPainter(this.t, this.color);

  // x, y (relative 0..1), radius, phase offset
  static const List<List<double>> _blobs = [
    [0.15, 0.20, 48, 0.0],
    [0.85, 0.15, 64, 0.3],
    [0.20, 0.75, 56, 0.6],
    [0.80, 0.85, 72, 0.8],
    [0.50, 0.50, 36, 0.4],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    for (final b in _blobs) {
      final angle = 2 * math.pi * (t + b[3]);
      final dx = math.sin(angle) * 16;
      final dy = math.cos(angle) * 14;
      final paint = Paint()
        ..color = color.withValues(alpha: 0.08)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(
        Offset(size.width * b[0] + dx, size.height * b[1] + dy),
        b[2],
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BlobsPainter old) =>
      old.t != t || old.color != color;
}
