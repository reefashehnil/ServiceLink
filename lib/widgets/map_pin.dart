import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Teardrop pin, 52 x 66. The tip is at the bottom centre.
/// Pass [label] for a price pin, or leave it null for a plain location pin.
class MapPin extends StatelessWidget {
  static const double width = 52;
  static const double height = 66;

  final String? label;
  final bool selected;

  const MapPin({super.key, this.label, this.selected = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _MapPinPainter(selected: selected, hasLabel: label != null),
            ),
          ),
          if (label != null)
            Positioned(
              top: 17,
              left: 9,
              right: 9,
              height: 18,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label!,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MapPinPainter extends CustomPainter {
  final bool selected;
  final bool hasLabel;
  const _MapPinPainter({required this.selected, required this.hasLabel});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, 26);
    const r = 23.0;
    final tip = size.height - 2;

    final path = Path()
      ..moveTo(c.dx, tip)
      ..cubicTo(c.dx - 6, tip - 10, c.dx - r, c.dy + 15, c.dx - r, c.dy)
      ..arcTo(Rect.fromCircle(center: c, radius: r), math.pi, math.pi, false)
      ..cubicTo(c.dx + r, c.dy + 15, c.dx + 6, tip - 10, c.dx, tip)
      ..close();

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.5), selected ? 8 : 4, true);

    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          colors: selected
              ? const [AppColors.secondary, AppColors.primary]
              : const [AppColors.primary, AppColors.primaryDark],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    if (hasLabel) {
      canvas.drawCircle(
        c,
        18,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 2.2 : 1.6
          ..color = Colors.white.withValues(alpha: selected ? 1 : 0.85),
      );
    } else {
      canvas.drawCircle(c, 8, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPinPainter old) =>
      old.selected != selected || old.hasLabel != hasLabel;
}

/// Makes a pin drop in with a bounce when it first appears.
class PinDropIn extends StatefulWidget {
  final Widget child;
  final int delayMs;
  const PinDropIn({super.key, required this.child, this.delayMs = 0});

  @override
  State<PinDropIn> createState() => _PinDropInState();
}

class _PinDropInState extends State<PinDropIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.bounceOut.transform(_c.value);
        return Opacity(
          opacity: Curves.easeOut.transform((_c.value * 2).clamp(0.0, 1.0)),
          child: Transform.translate(offset: Offset(0, -70 * (1 - t)), child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Blue "you are here" dot with expanding ripples.
class UserDot extends StatelessWidget {
  final Animation<double> animation;
  const UserDot({super.key, required this.animation});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) => CustomPaint(painter: _DotPainter(animation.value)),
      ),
    );
  }
}

class _DotPainter extends CustomPainter {
  final double t;
  _DotPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const blue = Color(0xFF3B82F6);
    for (int k = 0; k < 2; k++) {
      final p = (t + k * 0.5) % 1.0;
      canvas.drawCircle(
        c,
        10 + (size.width / 2 - 12) * Curves.easeOut.transform(p),
        Paint()..color = blue.withValues(alpha: (1 - p) * 0.28),
      );
    }
    canvas.drawCircle(c, 13, Paint()..color = Colors.white);
    canvas.drawCircle(c, 9, Paint()..color = blue);
  }

  @override
  bool shouldRepaint(covariant _DotPainter old) => old.t != t;
}

/// Price pin with a name + category tag above it.
/// The tag fades out when [showTag] is false (zoomed out) unless selected.
class MapPinWithLabel extends StatelessWidget {
  static const double width = 150;
  static const double height = 128;

  final String price;
  final String name;
  final String category;
  final bool selected;
  final bool showTag;

  const MapPinWithLabel({
    super.key,
    required this.price,
    required this.name,
    required this.category,
    this.selected = false,
    this.showTag = true,
  });

  @override
  Widget build(BuildContext context) {
    final tagVisible = showTag || selected;
    return SizedBox(
      width: width,
      height: height,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedOpacity(
              opacity: tagVisible ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 140),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(colors: [AppColors.primary, AppColors.secondary])
                      : null,
                  color: selected ? null : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: selected ? null : Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: selected ? Colors.white70 : AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              height: selected ? 20 : 3,
            ),
            AnimatedScale(
              scale: selected ? 1.28 : 1.0,
              alignment: Alignment.bottomCenter,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: MapPin(label: price, selected: selected),
            ),
          ],
        ),
      ),
    );
  }
}
