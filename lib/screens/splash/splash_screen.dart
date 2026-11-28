import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../widgets/app_widgets.dart';
import '../customer/customer_home_screen.dart';

/// Animated splash: the logo is built live — the map pin pops in, then the
/// navy and cyan chain links slide together and CLICK into each other with a
/// spark burst. After that the service icons orbit out, the title types in
/// letter by letter with a shimmer sweep, and a progress bar fills.
/// Tap anywhere to skip.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  // One-shot intro timeline (0..1) and a continuous loop for ambient motion
  late final AnimationController _intro =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 3800));
  late final AnimationController _loop =
  AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();

  bool _navigated = false;

  static const String _title = 'ServiceLink';

  static const List<IconData> _outerIcons = [
    Icons.bolt_rounded,
    Icons.plumbing_rounded,
    Icons.cleaning_services_rounded,
    Icons.ac_unit_rounded,
  ];
  static const List<IconData> _innerIcons = [
    Icons.school_rounded,
    Icons.car_repair_rounded,
    Icons.format_paint_rounded,
    Icons.computer_rounded,
  ];
  static const List<String> _status = [
    'Finding trusted experts...',
    'Connecting you nearby...',
    'Almost ready...',
  ];

  @override
  void initState() {
    super.initState();
    _intro.forward().whenComplete(() async {
      await Future.delayed(const Duration(milliseconds: 450));
      _goNext();
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  void _goNext() {
    if (!mounted || _navigated) return;
    _navigated = true;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 800),
        pageBuilder: (_, __, ___) => const CustomerHomeScreen(),
        transitionsBuilder: (_, anim, __, child) {
          final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.06, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  /// Maps the intro timeline into a 0..1 value for the window [a, b].
  double _iv(double a, double b, [Curve c = Curves.easeOut]) =>
      c.transform(((_intro.value - a) / (b - a)).clamp(0.0, 1.0));

  Widget _orbitIcon(IconData icon, double size, double alpha) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white.withValues(alpha: alpha), size: size * 0.52),
    );
  }

  List<Widget> _orbit({
    required List<IconData> icons,
    required double radius,
    required double iconSize,
    required double rotation,
    required double appear,
    required double fade,
  }) {
    final n = icons.length;
    return List.generate(n, (i) {
      final angle = rotation + (2 * math.pi * i / n);
      final dx = math.cos(angle) * radius * appear;
      final dy = math.sin(angle) * radius * appear;
      // gentle "breathing" so icons feel alive
      final pulse = 1.0 + 0.08 * math.sin(rotation * 3 + i);
      return Transform.translate(
        offset: Offset(dx, dy),
        child: Transform.scale(
          scale: pulse,
          child: Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: _orbitIcon(icons[i], iconSize, 1),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryDark,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _goNext,
        child: AnimatedBuilder(
          animation: Listenable.merge([_intro, _loop]),
          builder: (context, _) {
            final t = _loop.value; // 0..1 ambient
            final tau = t * 2 * math.pi;

            // 1) pin pops in  2) links slide together  3) CLICK + sparks
            // 4) service icons orbit out  5) title, tagline, progress
            final logoScale = _iv(0.0, 0.22, Curves.elasticOut);
            final logoFade = _iv(0.0, 0.08);
            final connect = _iv(0.20, 0.52, Curves.easeInCubic); // 0 = apart, 1 = linked
            final burst = _iv(0.52, 0.86, Curves.linear); // spark ring after the click
            final bump = 0.09 * math.sin(math.pi * _iv(0.52, 0.66, Curves.linear));
            final flash = math.sin(math.pi * burst);
            final orbitGrow = _iv(0.50, 0.88, Curves.easeOutBack);
            final orbitFade = _iv(0.50, 0.70);
            final bar = _iv(0.05, 1.0, Curves.easeInOut);
            final tagFade = _iv(0.84, 0.97);
            final statusIdx = (bar * 3).floor().clamp(0, 2);

            return AnnotatedRegion<SystemUiOverlayStyle>(
                value: const SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: Brightness.light,
                  systemNavigationBarColor: Color(0xFF2E97BA),
                  systemNavigationBarIconBrightness: Brightness.light,
                ),
                child: Container(
                  width: double.infinity,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(-1 + 0.5 * math.sin(tau), -1),
                      end: Alignment(1, 1 + 0.4 * math.cos(tau)),
                      colors: const [Color(0xFF0B3A52), AppColors.primary, Color(0xFF2E97BA)],
                    ),
                  ),
                  child: Stack(
                    children: [
                      const Positioned.fill(child: FloatingBlobs()),
                      Positioned.fill(child: SafeArea(
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final stage = math
                                .min(math.min(c.maxWidth * 0.92, c.maxHeight * 0.44), 320.0)
                                .clamp(240.0, 320.0);

                            return Column(
                              children: [
                                const Spacer(flex: 3),

                                // ---------- Animated stage ----------
                                SizedBox(
                                  width: stage,
                                  height: stage,
                                  child: Stack(
                                    alignment: Alignment.center,
                                    clipBehavior: Clip.none,
                                    children: [
                                      // pulse rings + orbit guides
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _RingPainter(t: t, appear: orbitFade),
                                        ),
                                      ),
                                      // outer orbit (clockwise)
                                      ..._orbit(
                                        icons: _outerIcons,
                                        radius: stage * 0.40,
                                        iconSize: 42,
                                        rotation: tau,
                                        appear: orbitGrow,
                                        fade: orbitFade,
                                      ),
                                      // inner orbit (counter-clockwise)
                                      ..._orbit(
                                        icons: _innerIcons,
                                        radius: stage * 0.30,
                                        iconSize: 34,
                                        rotation: -tau * 1.5 + 0.8,
                                        appear: orbitGrow,
                                        fade: orbitFade,
                                      ),
                                      // glow behind logo
                                      Opacity(
                                        opacity: logoFade,
                                        child: Container(
                                          width: 150 * (1 + 0.08 * math.sin(tau * 2) + 0.35 * flash),
                                          height: 150 * (1 + 0.08 * math.sin(tau * 2) + 0.35 * flash),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: RadialGradient(
                                              colors: [
                                                Colors.white.withValues(alpha: 0.38),
                                                Colors.white.withValues(alpha: 0.0),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      // logo: pin pops in, links connect, then it floats
                                      Transform.translate(
                                        offset: Offset(0, 4 * math.sin(tau * 2)),
                                        child: Transform.scale(
                                          scale: logoScale * (1 + bump),
                                          child: Opacity(
                                            opacity: logoFade,
                                            child: _LinkLogo(
                                              height: 104,
                                              connect: connect,
                                              burst: burst,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 22),

                                // ---------- Title: letter by letter + shimmer ----------
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: ShaderMask(
                                    blendMode: BlendMode.srcIn,
                                    shaderCallback: (rect) {
                                      final p = (t * 2) % 1.0;
                                      return LinearGradient(
                                        begin: Alignment(-2.5 + 5 * p, 0),
                                        end: Alignment(-1.0 + 5 * p, 0),
                                        colors: const [Colors.white, Color(0xFFA2FF86), Colors.white],
                                      ).createShader(rect);
                                    },
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: List.generate(_title.length, (i) {
                                        final start = 0.58 + i * 0.024;
                                        final v = _iv(start, start + 0.17, Curves.easeOutBack);
                                        return Opacity(
                                          opacity: v.clamp(0.0, 1.0),
                                          child: Transform.translate(
                                            offset: Offset(0, 26 * (1 - v)),
                                            child: Text(
                                              _title[i],
                                              style: const TextStyle(
                                                fontSize: 38,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                                letterSpacing: 1.2,
                                              ),
                                            ),
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ),

                                const SizedBox(height: 8),

                                // ---------- Tagline ----------
                                Opacity(
                                  opacity: tagFade,
                                  child: Transform.translate(
                                    offset: Offset(0, 10 * (1 - tagFade)),
                                    child: Text(
                                      'Your trusted local service partner',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.85),
                                        fontSize: 14,
                                        letterSpacing: 0.4 + 2.5 * (1 - tagFade),
                                      ),
                                    ),
                                  ),
                                ),

                                const Spacer(flex: 3),

                                // ---------- Progress ----------
                                Opacity(
                                  opacity: _iv(0.05, 0.2),
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 190,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.18),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: FractionallySizedBox(
                                            widthFactor: bar,
                                            child: Container(
                                              decoration: BoxDecoration(
                                                gradient: const LinearGradient(
                                                  colors: [AppColors.accent, AppColors.secondary],
                                                ),
                                                borderRadius: BorderRadius.circular(6),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: AppColors.accent.withValues(alpha: 0.5),
                                                    blurRadius: 10,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 350),
                                        transitionBuilder: (child, anim) => FadeTransition(
                                          opacity: anim,
                                          child: SlideTransition(
                                            position: Tween<Offset>(
                                              begin: const Offset(0, 0.4),
                                              end: Offset.zero,
                                            ).animate(anim),
                                            child: child,
                                          ),
                                        ),
                                        child: Text(
                                          _status[statusIdx],
                                          key: ValueKey(statusIdx),
                                          style: TextStyle(
                                            color: Colors.white.withValues(alpha: 0.7),
                                            fontSize: 12,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 28),
                              ],
                            );
                          },
                        ),
                      )),
                    ],
                  ),
                ));
          },
        ),
      ),
    );
  }
}

/// Expanding pulse rings + faint orbit guide circles.
class _RingPainter extends CustomPainter {
  final double t;
  final double appear;
  _RingPainter({required this.t, required this.appear});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final maxR = size.width / 2;

    // static orbit guides
    final guide = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.12 * appear);
    canvas.drawCircle(c, size.width * 0.40, guide);
    canvas.drawCircle(c, size.width * 0.30, guide);

    // 3 staggered pulse rings
    for (int k = 0; k < 3; k++) {
      final p = (t * 2 + k / 3) % 1.0;
      final eased = Curves.easeOut.transform(p);
      final radius = 48 + (maxR - 48) * eased;
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - p) + 0.4
        ..color = Colors.white.withValues(alpha: (1 - p) * 0.30 * appear);
      canvas.drawCircle(c, radius, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.t != t || old.appear != appear;
}


/// The ServiceLink logo drawn live from vector shapes, so the two chain links
/// can slide together. [connect]: 0 = links far apart, 1 = linked (final logo).
/// [burst]: 0..1 spark ring that plays right after the links click.
class _LinkLogo extends StatelessWidget {
  final double height;
  final double connect;
  final double burst;

  const _LinkLogo({required this.height, required this.connect, required this.burst});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: height * _LinkLogoPainter.boxW / _LinkLogoPainter.boxH,
      height: height,
      child: CustomPaint(
        painter: _LinkLogoPainter(connect: connect, burst: burst),
      ),
    );
  }
}

class _LinkLogoPainter extends CustomPainter {
  final double connect;
  final double burst;

  _LinkLogoPainter({required this.connect, required this.burst});

  // Geometry measured from the 1024px logo: the pin's bounding box...
  static const double boxW = 519;
  static const double boxH = 686;
  static const double _ox = 252; // box origin in logo units
  static const double _oy = 168;

  static const Color _navy = Color(0xFF1F4E79);
  static const Color _cyan = Color(0xFF2FA4C8);

  // ...the pin outline: round top + curved sides meeting at the tip
  static Path _pinPath() {
    return Path()
      ..moveTo(511.5, 854.5)
      ..cubicTo(418.43, 763.45, 251.5, 561.37, 251.5, 427.5)
      ..arcToPoint(const Offset(771.5, 427.5), radius: const Radius.circular(260), clockwise: true)
      ..cubicTo(771.5, 561.37, 604.57, 763.45, 511.5, 854.5)
      ..close();
  }

  // ...and each link: a rounded capsule outline, 274 x 164 with a 38 stroke
  void _drawLink(Canvas canvas, Offset center, Color color, Offset shift, double tilt) {
    canvas.save();
    canvas.translate(center.dx + shift.dx, center.dy + shift.dy);
    canvas.rotate(-math.pi / 4 + tilt);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 236.4, height: 126),
      const Radius.circular(63),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 38
        ..color = color
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.height / boxH);
    canvas.translate(-_ox, -_oy);

    final pin = _pinPath();

    // soft shadow + white pin
    canvas.drawPath(
      pin.shift(const Offset(0, 16)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24),
    );
    canvas.drawPath(pin, Paint()..color = Colors.white);

    // links slide in along their own axis, tilted, and straighten as they meet.
    // Clipped to the pin so they appear to slide out from its edges.
    canvas.save();
    canvas.clipPath(pin);
    final gap = 1 - connect;
    final d = 230.0 * gap;
    final tilt = 0.30 * gap;
    const k = 0.7071; // cos 45 deg: the links travel along the 45 deg diagonal
    _drawLink(canvas, const Offset(452, 469), _navy, Offset(-d * k, d * k), tilt);
    _drawLink(canvas, const Offset(571, 350), _cyan, Offset(d * k, -d * k), -tilt);
    canvas.restore();

    // CLICK: expanding rings + sparks from where the links meet
    if (burst > 0 && burst < 1) {
      const c = Offset(511.5, 409.5);
      final e = Curves.easeOut.transform(burst);
      final fade = 1 - burst;

      canvas.drawCircle(
        c,
        60 + 330 * e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16 * fade + 2
          ..color = Colors.white.withValues(alpha: 0.85 * fade),
      );
      canvas.drawCircle(
        c,
        40 + 230 * e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10 * fade + 1
          ..color = const Color(0xFFA2FF86).withValues(alpha: 0.7 * fade),
      );

      const rays = 10;
      for (int i = 0; i < rays; i++) {
        final a = 2 * math.pi * i / rays + 0.3;
        final dir = Offset(math.cos(a), math.sin(a));
        final r0 = 120 + 230 * e;
        final r1 = r0 + 70 * fade;
        canvas.drawLine(
          c + dir * r0,
          c + dir * r1,
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 14 * fade + 3
            ..color = (i.isEven ? Colors.white : const Color(0xFFA2FF86)).withValues(alpha: fade),
        );
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LinkLogoPainter old) =>
      old.connect != connect || old.burst != burst;
}