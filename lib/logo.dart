import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// The in-app Wattly mark: a W inside a usage ring on a transparent background.
class WattlyLogo extends StatelessWidget {
  const WattlyLogo({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Wattly logo',
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _LogoPainter(Palette.of(context).accentText)),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.color);

  final Color color;
  static const _center = Offset(128, 132);
  static const _radius = 84.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 256);

    // Ring: a faint full track with a 75% progress arc starting at 12 o'clock.
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(
      _center,
      _radius,
      stroke..color = color.withValues(alpha: 0.28),
    );
    canvas.drawArc(
      Rect.fromCircle(center: _center, radius: _radius),
      -math.pi / 2,
      math.pi * 1.5,
      false,
      stroke..color = color,
    );

    canvas.drawPath(
      Path()
        ..moveTo(88, 112)
        ..lineTo(110, 164)
        ..lineTo(128, 130)
        ..lineTo(146, 164)
        ..lineTo(168, 112),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => oldDelegate.color != color;
}
