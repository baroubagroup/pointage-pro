import 'package:flutter/material.dart';

/// Emblème officiel Watillo composé d'exactement 7 éléments géométriques (1 à 7).
/// Pour Watillo Gérant : fond Nuit Polaire (#0F172A), empreinte blanche, noyau central Or (#FBBF24).
class WatilloLogoMark extends StatelessWidget {
  final double size;
  final Color color;
  final Color accentColor;
  final double strokeWidthRatio;

  const WatilloLogoMark({
    super.key,
    this.size = 52,
    this.color = Colors.white,
    this.accentColor = const Color(0xFFFBBF24),
    this.strokeWidthRatio = 26.0 / 512.0,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _Watillo7PathsPainter(
        color: color,
        accentColor: accentColor,
        strokeWidthRatio: strokeWidthRatio,
      ),
    );
  }
}

class _Watillo7PathsPainter extends CustomPainter {
  final Color color;
  final Color accentColor;
  final double strokeWidthRatio;

  _Watillo7PathsPainter({
    required this.color,
    required this.accentColor,
    required this.strokeWidthRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 512.0;
    final sw = size.shortestSide * strokeWidthRatio;

    final ridgePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final corePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw * 1.06
      ..strokeCap = StrokeCap.round;

    // 1. Voûte supérieure externe
    final p1 = Path()
      ..moveTo(130.5 * s, 165.8 * s)
      ..arcToPoint(
        Offset(381.5 * s, 165.8 * s),
        radius: Radius.elliptical(148 * s, 174 * s),
        clockwise: true,
      );
    canvas.drawPath(p1, ridgePaint);

    // 2. Flanc latéral droit externe
    final p2 = Path()
      ..moveTo(400.8 * s, 221.8 * s)
      ..arcToPoint(
        Offset(338.8 * s, 402.2 * s),
        radius: Radius.elliptical(148 * s, 174 * s),
        clockwise: true,
      );
    canvas.drawPath(p2, ridgePaint);

    // 3. Arche gauche médiane
    final p3 = Path()
      ..moveTo(191.3 * s, 364.8 * s)
      ..arcToPoint(
        Offset(218.4 * s, 134.0 * s),
        radius: Radius.elliptical(110 * s, 132 * s),
        clockwise: true,
      );
    canvas.drawPath(p3, ridgePaint);

    // 4. Courbe droite médiane
    final p4 = Path()
      ..moveTo(271.3 * s, 127.3 * s)
      ..arcToPoint(
        Offset(342.7 * s, 339.3 * s),
        radius: Radius.elliptical(110 * s, 132 * s),
        clockwise: true,
      );
    canvas.drawPath(p4, ridgePaint);

    // 5. Boucle interne supérieure
    final p5 = Path()
      ..moveTo(187.5 * s, 230.2 * s)
      ..arcToPoint(
        Offset(322.8 * s, 291.7 * s),
        radius: Radius.elliptical(72 * s, 90 * s),
        clockwise: true,
      );
    canvas.drawPath(p5, ridgePaint);

    // 6. Courbe inférieure gauche
    final p6 = Path()
      ..moveTo(248.5 * s, 347.5 * s)
      ..arcToPoint(
        Offset(186.1 * s, 279.8 * s),
        radius: Radius.elliptical(72 * s, 90 * s),
        clockwise: true,
      );
    canvas.drawPath(p6, ridgePaint);

    // 7. Noyau central certifié Or
    final p7 = Path()
      ..moveTo(261.0 * s, 228.0 * s)
      ..cubicTo(260.0 * s, 260.0 * s, 254.0 * s, 284.0 * s, 244.0 * s, 304.0 * s);
    canvas.drawPath(p7, corePaint);
  }

  @override
  bool shouldRepaint(covariant _Watillo7PathsPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.strokeWidthRatio != strokeWidthRatio;
  }
}
