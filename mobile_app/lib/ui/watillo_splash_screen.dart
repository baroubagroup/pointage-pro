import 'dart:ui' show PathMetric;
import 'package:flutter/material.dart';

/// Écran de démarrage animé « Sceau Impulsion Prestige » (Fusion #4 + #5) pour Watillo.
class WatilloSplashScreen extends StatefulWidget {
  final Widget? nextScreen;
  final Future<Widget> Function()? resolveNextScreen;
  final String subtitle;
  final Duration duration;

  const WatilloSplashScreen({
    super.key,
    this.nextScreen,
    this.resolveNextScreen,
    this.subtitle = 'POINTAGE CERTIFIÉ',
    this.duration = const Duration(milliseconds: 1750),
  }) : assert(nextScreen != null || resolveNextScreen != null);

  @override
  State<WatilloSplashScreen> createState() => _WatilloSplashScreenState();
}

class _WatilloSplashScreenState extends State<WatilloSplashScreen> with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _breathCtrl;
  bool _navigated = false;
  Widget? _resolvedDestination;
  bool _animFinished = false;
  bool _bootstrapFinished = false;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(vsync: this, duration: widget.duration)..forward();
    _breathCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );

    if (widget.resolveNextScreen != null) {
      widget.resolveNextScreen!().then((screen) {
        _resolvedDestination = screen;
        _bootstrapFinished = true;
        _tryProceed();
      }).catchError((_) {
        _resolvedDestination = widget.nextScreen;
        _bootstrapFinished = true;
        _tryProceed();
      });
    } else {
      _resolvedDestination = widget.nextScreen;
      _bootstrapFinished = true;
    }

    _introCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _breathCtrl.repeat(reverse: true);
        Future.delayed(const Duration(milliseconds: 160), () {
          if (mounted) {
            _animFinished = true;
            _tryProceed();
          }
        });
      }
    });
  }

  void _tryProceed() {
    if (!mounted || _navigated) return;
    if (_animFinished && _bootstrapFinished && _resolvedDestination != null) {
      _goNext();
    }
  }

  void _goNext() {
    final target = _resolvedDestination ?? widget.nextScreen;
    if (_navigated || !mounted || target == null) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 380),
        pageBuilder: (_, __, ___) => target,
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            child: child,
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _breathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _goNext,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(-0.45, -0.55),
              radius: 1.3,
              colors: [
                Color(0xFF3B82F6),
                Color(0xFF1D4ED8),
                Color(0xFF1E3A8A),
              ],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_introCtrl, _breathCtrl]),
                    builder: (context, _) {
                      final t = _introCtrl.value;
                      // 1. Sceau 3D (#5)
                      final entranceCurve = Curves.easeOutCubic.transform((t / 0.48).clamp(0.0, 1.0));
                      final tiltY = -0.38 * (1.0 - entranceCurve);
                      final scaleIntro = 0.82 + 0.18 * entranceCurve;
                      final breathScale = 1.0 + 0.025 * _breathCtrl.value;

                      // 2. Halo Impulsion (#4)
                      final ringT = ((t - 0.24) / 0.56).clamp(0.0, 1.0);
                      final ringScale = 0.88 + 0.68 * Curves.easeOut.transform(ringT);
                      final ringAlpha = (1.0 - ringT) * (ringT > 0 ? 0.65 : 0.0);

                      // 3. Reflet métallique oblique (#5)
                      final sheenT = ((t - 0.44) / 0.46).clamp(0.0, 1.0);

                      // 4. Wordmark & badge
                      final textT = Curves.easeOut.transform(((t - 0.45) / 0.34).clamp(0.0, 1.0));
                      final subT = Curves.easeOut.transform(((t - 0.58) / 0.30).clamp(0.0, 1.0));

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              if (ringAlpha > 0.01)
                                Transform.scale(
                                  scale: ringScale,
                                  child: Container(
                                    width: 112,
                                    height: 112,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(32),
                                      border: Border.all(
                                        color: const Color(0xFF10B981).withValues(alpha: ringAlpha),
                                        width: 2.2,
                                      ),
                                    ),
                                  ),
                                ),
                              Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, 0.0018)
                                  ..rotateY(tiltY)
                                  ..multiply(Matrix4.diagonal3Values(
                                    scaleIntro * breathScale,
                                    scaleIntro * breathScale,
                                    1.0,
                                  )),
                                child: Opacity(
                                  opacity: entranceCurve.clamp(0.0, 1.0),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(30),
                                    child: Container(
                                      width: 108,
                                      height: 108,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
                                        ),
                                        borderRadius: BorderRadius.circular(30),
                                        border: Border.all(
                                          color: Colors.white.withValues(alpha: 0.42),
                                          width: 1.8,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.28),
                                            blurRadius: 28,
                                            offset: const Offset(0, 14),
                                          ),
                                        ],
                                      ),
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          CustomPaint(
                                            size: const Size.square(72),
                                            painter: _AnimatedWatillo7PathsPainter(
                                              progress: t,
                                              color: Colors.white,
                                              accentColor: const Color(0xFF10B981),
                                            ),
                                          ),
                                          if (sheenT > 0.0 && sheenT < 1.0)
                                            Positioned.fill(
                                              child: FractionalTranslation(
                                                translation: Offset(-1.4 + 2.8 * sheenT, 0),
                                                child: Transform.rotate(
                                                  angle: 0.42,
                                                  child: Container(
                                                    width: 44,
                                                    decoration: BoxDecoration(
                                                      gradient: LinearGradient(
                                                        colors: [
                                                          Colors.white.withValues(alpha: 0.0),
                                                          Colors.white.withValues(alpha: 0.42),
                                                          Colors.white.withValues(alpha: 0.0),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Opacity(
                            opacity: textT,
                            child: Transform.translate(
                              offset: Offset(0, 8 * (1 - textT)),
                              child: Text(
                                'Watillo',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 29,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 3.5 * (1 - textT) - 0.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Opacity(
                            opacity: subT,
                            child: Transform.translate(
                              offset: Offset(0, 6 * (1 - subT)),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4.5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                ),
                                child: Text(
                                  widget.subtitle,
                                  style: const TextStyle(
                                    color: Color(0xFF6EE7B7),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Positioned(
                  bottom: 20,
                  left: 0,
                  right: 0,
                  child: Text(
                    'BAROUBA GROUP • WGS84',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnimatedWatillo7PathsPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color accentColor;

  _AnimatedWatillo7PathsPainter({
    required this.progress,
    required this.color,
    required this.accentColor,
  });

  void _drawPartial(Canvas canvas, Path path, Paint paint, double start, double end) {
    final segT = Curves.easeOutCubic.transform(((progress - start) / (end - start)).clamp(0.0, 1.0));
    if (segT <= 0.001) return;
    for (final PathMetric metric in path.computeMetrics()) {
      final extracted = metric.extractPath(0.0, metric.length * segT);
      canvas.drawPath(extracted, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 512.0;
    final sw = size.shortestSide * (26.0 / 512.0);

    final ridgePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final corePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw * 1.08
      ..strokeCap = StrokeCap.round;

    final p1 = Path()
      ..moveTo(130.5 * s, 165.8 * s)
      ..arcToPoint(Offset(381.5 * s, 165.8 * s), radius: Radius.elliptical(148 * s, 174 * s), clockwise: true);
    final p2 = Path()
      ..moveTo(400.8 * s, 221.8 * s)
      ..arcToPoint(Offset(338.8 * s, 402.2 * s), radius: Radius.elliptical(148 * s, 174 * s), clockwise: true);
    final p3 = Path()
      ..moveTo(191.3 * s, 364.8 * s)
      ..arcToPoint(Offset(218.4 * s, 134.0 * s), radius: Radius.elliptical(110 * s, 132 * s), clockwise: true);
    final p4 = Path()
      ..moveTo(271.3 * s, 127.3 * s)
      ..arcToPoint(Offset(342.7 * s, 339.3 * s), radius: Radius.elliptical(110 * s, 132 * s), clockwise: true);
    final p5 = Path()
      ..moveTo(187.5 * s, 230.2 * s)
      ..arcToPoint(Offset(322.8 * s, 291.7 * s), radius: Radius.elliptical(72 * s, 90 * s), clockwise: true);
    final p6 = Path()
      ..moveTo(248.5 * s, 347.5 * s)
      ..arcToPoint(Offset(186.1 * s, 279.8 * s), radius: Radius.elliptical(72 * s, 90 * s), clockwise: true);
    final p7 = Path()
      ..moveTo(261.0 * s, 228.0 * s)
      ..cubicTo(260.0 * s, 260.0 * s, 254.0 * s, 284.0 * s, 244.0 * s, 304.0 * s);

    // Ordre centrifuge (#4) : Noyau (7) -> boucles internes (5,6) -> arches médianes (3,4) -> voûtes externes (1,2)
    _drawPartial(canvas, p7, corePaint, 0.05, 0.30);
    _drawPartial(canvas, p5, ridgePaint, 0.14, 0.48);
    _drawPartial(canvas, p6, ridgePaint, 0.18, 0.52);
    _drawPartial(canvas, p3, ridgePaint, 0.28, 0.64);
    _drawPartial(canvas, p4, ridgePaint, 0.32, 0.68);
    _drawPartial(canvas, p1, ridgePaint, 0.42, 0.80);
    _drawPartial(canvas, p2, ridgePaint, 0.46, 0.85);
  }

  @override
  bool shouldRepaint(covariant _AnimatedWatillo7PathsPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
