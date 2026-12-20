import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/ui/widgets/angle_figure_view.dart';

/// Renders [painter] off-screen and returns its raw RGBA pixels.
Future<Uint8List> _renderPixels(AngleWedgePainter painter, int size) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  painter.paint(canvas, Size(size.toDouble(), size.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  try {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return data.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

/// Computes the exact rendered vertex and ray endpoints matching
/// [AngleWedgePainter] so we can verify the rasterized pixels hit the right
/// directions and lengths.
({Offset v0, Offset t1, Offset t2}) _expectedPoints({
  required int size,
  required double measure,
  required double rotation,
  double ray1Scale = 1.0,
  double ray2Scale = 1.0,
}) {
  final maxLen = size * 0.40;
  final theta = measure * math.pi / 180.0;
  final p0 = Offset.zero;
  final p1 = Offset(maxLen * ray1Scale, 0);
  final p2 = Offset(
    maxLen * ray2Scale * math.cos(theta),
    -maxLen * ray2Scale * math.sin(theta),
  );
  final rot = rotation * math.pi / 180.0;
  final c = math.cos(rot);
  final s = math.sin(rot);
  Offset rotPt(Offset p) => Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  final r0 = rotPt(p0);
  final r1 = rotPt(p1);
  final r2 = rotPt(p2);
  final minX = math.min(r0.dx, math.min(r1.dx, r2.dx));
  final maxX = math.max(r0.dx, math.max(r1.dx, r2.dx));
  final minY = math.min(r0.dy, math.min(r1.dy, r2.dy));
  final maxY = math.max(r0.dy, math.max(r1.dy, r2.dy));
  final shift = Offset(
    size / 2 - (minX + maxX) / 2,
    size / 2 - (minY + maxY) / 2,
  );
  return (v0: r0 + shift, t1: r1 + shift, t2: r2 + shift);
}

int _sampleAlpha(Uint8List bytes, int size, double x, double y) {
  final xi = x.round();
  final yi = y.round();
  if (xi < 0 || yi < 0 || xi >= size || yi >= size) return 0;
  return bytes[(yi * size + xi) * 4 + 3];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rotated wedges stay inside the canvas for every measure and rotation',
      () async {
    const border = 4;
    for (final size in [120, 160]) {
      for (final measure in [10.0, 28.0, 45.0, 90.0, 135.0, 155.0, 179.0]) {
        for (final rotation in [0.0, 5.0, 37.0, 90.0, 133.0, 179.0, 233.0, 359.0]) {
          final bytes = await _renderPixels(
            AngleWedgePainter(
              measure: measure,
              rotation: rotation,
              ray1Scale: 1.0,
              ray2Scale: 0.72,
              color: Colors.black,
            ),
            size,
          );

          var ink = 0;
          var borderInk = 0;
          for (var y = 0; y < size; y++) {
            for (var x = 0; x < size; x++) {
              final alpha = bytes[(y * size + x) * 4 + 3];
              if (alpha <= 40) continue;
              ink++;
              final nearEdge = x < border ||
                  y < border ||
                  x >= size - border ||
                  y >= size - border;
              if (nearEdge) borderInk++;
            }
          }
          expect(ink, greaterThan(40),
              reason: 'size $size measure $measure° rot $rotation° rendered no figure');
          expect(borderInk, 0,
              reason: 'size $size measure $measure° rot $rotation° clips the edge');
        }
      }
    }
  });

  test('rendered pixels match exact stated angle measure and ray lengths',
      () async {
    const size = 200;
    final cases = [
      (measure: 18.0, rotation: 0.0, r1: 1.0, r2: 1.0),
      (measure: 28.0, rotation: 42.0, r1: 0.65, r2: 1.0),
      (measure: 45.0, rotation: 135.0, r1: 0.90, r2: 0.60),
      (measure: 90.0, rotation: 23.0, r1: 1.0, r2: 0.75),
      (measure: 135.0, rotation: 217.0, r1: 0.60, r2: 0.95),
      (measure: 162.0, rotation: 310.0, r1: 0.85, r2: 0.65),
    ];

    for (final c in cases) {
      final bytes = await _renderPixels(
        AngleWedgePainter(
          measure: c.measure,
          rotation: c.rotation,
          ray1Scale: c.r1,
          ray2Scale: c.r2,
          color: Colors.black,
        ),
        size,
      );
      final pts = _expectedPoints(
        size: size,
        measure: c.measure,
        rotation: c.rotation,
        ray1Scale: c.r1,
        ray2Scale: c.r2,
      );

      // Verify both drawn rays carry dark ink along their entire length and
      // stop cleanly just past their butt-capped endpoints.
      for (final (tip, label) in [(pts.t1, 'ray1'), (pts.t2, 'ray2')]) {
        final dx = tip.dx - pts.v0.dx;
        final dy = tip.dy - pts.v0.dy;
        final rayLen = math.sqrt(dx * dx + dy * dy);
        final ux = dx / rayLen;
        final uy = dy / rayLen;

        for (final frac in [0.25, 0.5, 0.75, 0.95]) {
          final px = pts.v0.dx + ux * rayLen * frac;
          final py = pts.v0.dy + uy * rayLen * frac;
          // Check a 3x3 neighborhood to allow subpixel anti-aliasing.
          var maxA = 0;
          for (var oy = -1; oy <= 1; oy++) {
            for (var ox = -1; ox <= 1; ox++) {
              maxA = math.max(maxA, _sampleAlpha(bytes, size, px + ox, py + oy));
            }
          }
          expect(maxA, greaterThan(100),
              reason: '$label missing ink at frac=$frac for $c');
        }

        // Beyond butt cap endpoint by 3px should be completely empty.
        final beyondAlpha = _sampleAlpha(
          bytes,
          size,
          tip.dx + ux * 3.0,
          tip.dy + uy * 3.0,
        );
        expect(beyondAlpha, 0,
            reason: '$label extends past butt-capped endpoint for $c');
      }

      // Measure actual rendered angle directly from rasterized pixel centers
      // (x + 0.5, y + 0.5) inside an annulus around the vertex (strictly
      // inside the shorter ray). Weight each pixel by its alpha so we get
      // true subpixel ray directions without sampling quantization.
      final rMax = size * 0.40 * math.min(c.r1, c.r2) * 0.85;
      final rMin = math.max(18.0, rMax * 0.45);
      final hits = <({double deg, int alpha})>[];
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final a = bytes[(y * size + x) * 4 + 3];
          if (a <= 20) continue;
          final dx = (x + 0.5) - pts.v0.dx;
          final dy = (y + 0.5) - pts.v0.dy;
          final dist = math.sqrt(dx * dx + dy * dy);
          if (dist < rMin || dist > rMax) continue;
          var deg = math.atan2(dy, dx) * 180.0 / math.pi;
          if (deg < 0) deg += 360.0;
          hits.add((deg: deg, alpha: a));
        }
      }
      hits.sort((a, b) => a.deg.compareTo(b.deg));

      // Cluster contiguous angles (handling 0/360 wrap-around).
      final clusters = <List<({double deg, int alpha})>>[];
      for (final h in hits) {
        if (clusters.isEmpty || (h.deg - clusters.last.last.deg) > 6.0) {
          clusters.add([h]);
        } else {
          clusters.last.add(h);
        }
      }
      if (clusters.length >= 2 &&
          (360.0 - clusters.last.last.deg + clusters.first.first.deg) <= 6.0) {
        clusters.first.addAll(
            clusters.last.map((h) => (deg: h.deg - 360.0, alpha: h.alpha)));
        clusters.removeLast();
      }
      expect(clusters.length, 2,
          reason:
              'expected 2 rendered rays in annulus for $c, got ${clusters.length}');

      double weightedMean(List<({double deg, int alpha})> cl) {
        final num = cl.fold<double>(0, (s, h) => s + h.deg * h.alpha);
        final den = cl.fold<double>(0, (s, h) => s + h.alpha);
        return num / den;
      }

      final a1 = weightedMean(clusters[0]);
      final a2 = weightedMean(clusters[1]);
      var diff = (a2 - a1).abs() % 360.0;
      if (diff > 180.0) diff = 360.0 - diff;

      expect(diff, closeTo(c.measure, 0.5),
          reason: 'rendered angle $diff° != expected ${c.measure}° for $c');
    }
  });
}
