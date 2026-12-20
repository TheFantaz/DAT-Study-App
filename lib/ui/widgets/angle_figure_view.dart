import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Renders a single angle wedge the way official DAT PAT Angle Ranking figures
/// are drawn: two thin plain rays meeting at a sharp vertex (no arc, no fill,
/// no color coding — the test-taker must judge the bare opening).
///
/// Supports arbitrary whole-figure [rotation] around the post-rotation
/// bounding-box center (preventing optical drift) and independent [ray1Scale] /
/// [ray2Scale] multipliers so angles can vary in leg length like the real DAT.
class AngleWedgeView extends StatelessWidget {
  /// Opening angle in degrees (`10 <= [measure] < 180`).
  final double measure;

  /// Whole-figure clockwise rotation in degrees (in canvas y-down coords),
  /// centered on the rotated bounding-box midpoint so the figure stays centered.
  final double rotation;

  /// Length multiplier for the first ray relative to the max ray length `(0, 1]`.
  final double ray1Scale;

  /// Length multiplier for the second ray relative to the max ray length `(0, 1]`.
  final double ray2Scale;

  final double size;

  const AngleWedgeView({
    super.key,
    required this.measure,
    this.rotation = 0,
    this.ray1Scale = 1.0,
    this.ray2Scale = 1.0,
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
          ray1Scale: ray1Scale,
          ray2Scale: ray2Scale,
          color: color,
        ),
      ),
    );
  }
}

class AngleWedgePainter extends CustomPainter {
  final double measure;
  final double rotation;
  final double ray1Scale;
  final double ray2Scale;
  final Color color;

  const AngleWedgePainter({
    required this.measure,
    required this.color,
    this.rotation = 0,
    this.ray1Scale = 1.0,
    this.ray2Scale = 1.0,
  })  : assert(measure > 0 && measure < 180),
        assert(ray1Scale > 0 && ray1Scale <= 1.0),
        assert(ray2Scale > 0 && ray2Scale <= 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // Max ray length leaves generous clearance for rotated wedges up to 179°
    // as well as sharp miter vertices on acute angles down to 10°.
    final maxLen = size.shortestSide * 0.40;
    final theta = measure * math.pi / 180.0;
    final len1 = maxLen * ray1Scale;
    final len2 = maxLen * ray2Scale;

    // Build canonical wedge relative to vertex (0, 0). In Flutter's y-down
    // coordinate space, (0, -1) is visually up so ray 2 sits [measure] degrees
    // CCW above ray 1.
    final p0 = Offset.zero;
    final p1 = Offset(len1, 0);
    final p2 = Offset(len2 * math.cos(theta), -len2 * math.sin(theta));

    // Rotate first, then center using the post-rotation bounding box midpoint
    // so figures stay optically centered regardless of angle or orientation.
    final rot = rotation * math.pi / 180.0;
    final c = math.cos(rot);
    final s = math.sin(rot);
    Offset rotPt(Offset p) =>
        Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);

    final r0 = rotPt(p0);
    final r1 = rotPt(p1);
    final r2 = rotPt(p2);

    final minX = math.min(r0.dx, math.min(r1.dx, r2.dx));
    final maxX = math.max(r0.dx, math.max(r1.dx, r2.dx));
    final minY = math.min(r0.dy, math.min(r1.dy, r2.dy));
    final maxY = math.max(r0.dy, math.max(r1.dy, r2.dy));
    final shift = Offset(
      size.width / 2 - (minX + maxX) / 2,
      size.height / 2 - (minY + maxY) / 2,
    );

    final v0 = r0 + shift;
    final t1 = r1 + shift;
    final t2 = r2 + shift;

    // Draw both rays as ONE path through the vertex with a crisp miter join
    // and butt caps: avoids asymmetric overlap bulges and preserves the sharp
    // corner and exact ray lengths of official DAT figures.
    final path = Path()
      ..moveTo(t1.dx, t1.dy)
      ..lineTo(v0.dx, v0.dy)
      ..lineTo(t2.dx, t2.dy);

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = _rayWidth(size)
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter
        // Keep sharp miter corners down to ~9.6° instead of beveling at 28.96°
        // (Flutter's default miter limit of 4.0).
        ..strokeMiterLimit = 12.0,
    );
  }

  /// Thin, crisp strokes proportional to figure size so acute vertices stay
  /// sharp without merging into a thick blob.
  double _rayWidth(Size size) =>
      (size.shortestSide * 0.011).clamp(1.0, 1.8).toDouble();

  @override
  bool shouldRepaint(covariant AngleWedgePainter oldDelegate) =>
      oldDelegate.measure != measure ||
      oldDelegate.rotation != rotation ||
      oldDelegate.ray1Scale != ray1Scale ||
      oldDelegate.ray2Scale != ray2Scale ||
      oldDelegate.color != color;
}
