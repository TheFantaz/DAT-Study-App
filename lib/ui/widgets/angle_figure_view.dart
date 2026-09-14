import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Renders a single angle wedge the way DAT Angle Ranking figures are drawn:
/// two thin plain rays from a common vertex, nothing else (no arc, no fill,
/// no color coding — the test-taker must judge the bare opening). Every wedge
/// uses the same vertex position and ray length (relative to [size]) so the
/// four angles are directly comparable, and each wedge can be rotated about
/// its own center (see [rotation]) so the set does not share one obvious
/// orientation.
class AngleWedgeView extends StatelessWidget {
  /// Opening angle in degrees (10 < [measure] < 180).
  final double measure;

  /// Whole-figure rotation in degrees, applied around the center of the angle
  /// (the midpoint of its bounding box), so the figure stays in place.
  final double rotation;

  final double size;

  const AngleWedgeView({
    super.key,
    required this.measure,
    this.rotation = 0,
    this.size = 120,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: AngleWedgePainter(
          measure: measure,
          rotation: rotation,
          color: color,
        ),
      ),
    );
  }
}

class AngleWedgePainter extends CustomPainter {
  final double measure;
  final double rotation;
  final Color color;

  AngleWedgePainter({
    required this.measure,
    required this.color,
    this.rotation = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Canonical wedge, identical for every angle: the figure center (bbox
    // center of vertex + both ray tips) maps to the canvas center, so a
    // rotated wedge stays in exactly the same place. The 0.42 ray length
    // keeps every point within ~0.42 * size of the canvas center, so any
    // rotation still fits inside the canvas.
    final len = size.shortestSide * 0.42;
    final theta = measure * math.pi / 180.0;
    final v0 = Offset(size.width * 0.5, size.height * 0.8);
    final t1 = v0 + Offset(len, 0);
    final t2 =
        v0 + Offset(len * math.cos(theta), -len * math.sin(theta));

    final minX = [v0.dx, t1.dx, t2.dx].reduce(math.min);
    final maxX = [v0.dx, t1.dx, t2.dx].reduce(math.max);
    final minY = [v0.dy, t1.dy, t2.dy].reduce(math.min);
    final maxY = [v0.dy, t1.dy, t2.dy].reduce(math.max);
    final center = Offset((minX + maxX) / 2, (minY + maxY) / 2);

    final rot = rotation * math.pi / 180.0;
    final c = math.cos(rot);
    final s = math.sin(rot);
    final pivot = Offset(size.width / 2, size.height / 2);
    Offset map(Offset p) {
      final dx = p.dx - center.dx;
      final dy = p.dy - center.dy;
      return pivot + Offset(dx * c - dy * s, dx * s + dy * c);
    }

    // Draw both rays as ONE path through the vertex with a round join: two
    // separate strokes with square caps would each overshoot the vertex in
    // their own direction, overlapping into an asymmetric bulge instead of a
    // clean connection.
    final path = Path()
      ..moveTo(map(t1).dx, map(t1).dy)
      ..lineTo(map(v0).dx, map(v0).dy)
      ..lineTo(map(t2).dx, map(t2).dy);

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = _rayWidth(size)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Thin strokes, scaled with the figure, so small differences stay readable.
  double _rayWidth(Size size) =>
      (size.shortestSide * 0.022).clamp(1.0, 2.5).toDouble();

  @override
  bool shouldRepaint(covariant AngleWedgePainter oldDelegate) =>
      oldDelegate.measure != measure ||
      oldDelegate.rotation != rotation ||
      oldDelegate.color != color;
}
