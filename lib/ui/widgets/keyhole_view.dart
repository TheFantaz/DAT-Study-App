import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Renders an upright isometric DAT-style **Keyhole** 3D solid machined block
/// using pure Flutter [CustomPaint].
///
/// Coordinate convention (matching [CubeCountingFigureView] and [KeyholePayload]):
/// - `x` in `[0, sizeX - 1]`: extends **down-right** in screen space.
/// - `y` in `[0, sizeY - 1]`: extends **down-left** in screen space.
/// - `z` in `[0, sizeZ - 1]`: extends **straight UP** in screen space.
///
/// Unlike Cube Counting (which outlines every individual unit cube), a Keyhole
/// object renders as a smooth, solid machined piece: internal coplanar seam
/// edges shared between adjacent faces of the same normal are omitted so only
/// true silhouette, boundary, and crease edges are drawn.
///
/// When [highlightAxis] is non-null (`'x'`, `'y'`, or `'z'`, intended for
/// Review mode only), faces normal to that axis are tinted warm amber and a
/// directional viewing arrow is drawn pointing toward those faces.
class KeyholeObjectView extends StatelessWidget {
  final int sizeX;
  final int sizeY;
  final int sizeZ;
  final List<List<int>> voxels;
  final double size;

  /// `null` in quiz/blind mode; `'x' | 'y' | 'z'` in Review reveal.
  final String? highlightAxis;

  const KeyholeObjectView({
    super.key,
    required this.sizeX,
    required this.sizeY,
    required this.sizeZ,
    required this.voxels,
    this.size = 220,
    this.highlightAxis,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: KeyholeObjectPainter(
          sizeX: sizeX,
          sizeY: sizeY,
          sizeZ: sizeZ,
          voxels: voxels,
          highlightAxis: highlightAxis,
          brightness: brightness,
        ),
      ),
    );
  }
}

class KeyholeObjectPainter extends CustomPainter {
  final int sizeX;
  final int sizeY;
  final int sizeZ;
  final List<List<int>> voxels;
  final String? highlightAxis;
  final Brightness brightness;

  const KeyholeObjectPainter({
    required this.sizeX,
    required this.sizeY,
    required this.sizeZ,
    required this.voxels,
    this.highlightAxis,
    this.brightness = Brightness.light,
  });

  static const double _cos30 = 0.8660254037844386; // sqrt(3) / 2
  static const double _sin30 = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || voxels.isEmpty) return;

    // Deduplicate voxels into an occupied set for O(1) neighbor checks.
    final occupied = <(int, int, int)>{};
    for (final v in voxels) {
      if (v.length < 3) continue;
      occupied.add((v[0], v[1], v[2]));
    }
    if (occupied.isEmpty) return;

    final sorted = occupied.toList()
      ..sort((a, b) {
        // Exact topological painter's order for orthographic isometric
        // projection along (1, 1, 1): x+y asc, z asc, x asc tie-breaker.
        final depthCmp = (a.$1 + a.$2).compareTo(b.$1 + b.$2);
        if (depthCmp != 0) return depthCmp;
        final zCmp = a.$3.compareTo(b.$3);
        if (zCmp != 0) return zCmp;
        return a.$1.compareTo(b.$1);
      });

    final axis = _normalizedAxis(highlightAxis);
    final highlightKind = switch (axis) {
      'z' => _FaceKind.top,
      'x' => _FaceKind.rightFront,
      'y' => _FaceKind.leftFront,
      _ => null,
    };

    bool hasTop(int x, int y, int z) =>
        occupied.contains((x, y, z)) && !occupied.contains((x, y, z + 1));
    bool hasRightFront(int x, int y, int z) =>
        occupied.contains((x, y, z)) && !occupied.contains((x + 1, y, z));
    bool hasLeftFront(int x, int y, int z) =>
        occupied.contains((x, y, z)) && !occupied.contains((x, y + 1, z));

    final visibleFaces = <_SolidFace>[];
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;

    var hlSumX = 0.0;
    var hlSumY = 0.0;
    var hlCount = 0;

    void trackBounds(Offset p) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }

    for (final v in sorted) {
      final x = v.$1;
      final y = v.$2;
      final z = v.$3;
      final xd = x.toDouble();
      final yd = y.toDouble();
      final zd = z.toDouble();

      final showTop = !occupied.contains((x, y, z + 1));
      final showRightFront = !occupied.contains((x + 1, y, z));
      final showLeftFront = !occupied.contains((x, y + 1, z));

      if (!showTop && !showRightFront && !showLeftFront) continue;

      if (showTop) {
        final corners = [
          _projectRaw(xd, yd, zd + 1), // 0: (-x, -y)
          _projectRaw(xd + 1, yd, zd + 1), // 1: (+x, -y)
          _projectRaw(xd + 1, yd + 1, zd + 1), // 2: (+x, +y)
          _projectRaw(xd, yd + 1, zd + 1), // 3: (-x, +y)
        ];
        final edges = <int>[];
        if (!hasTop(x, y - 1, z)) edges.add(0); // 0 -> 1 (-y)
        if (!hasTop(x + 1, y, z)) edges.add(1); // 1 -> 2 (+x)
        if (!hasTop(x, y + 1, z)) edges.add(2); // 2 -> 3 (+y)
        if (!hasTop(x - 1, y, z)) edges.add(3); // 3 -> 0 (-x)

        for (final p in corners) {
          trackBounds(p);
        }
        final highlighted = highlightKind == _FaceKind.top;
        if (highlighted) {
          for (final p in corners) {
            hlSumX += p.dx;
            hlSumY += p.dy;
          }
          hlCount += 4;
        }
        visibleFaces.add(_SolidFace(corners, _FaceKind.top, edges, highlighted));
      }

      if (showRightFront) {
        final corners = [
          _projectRaw(xd + 1, yd, zd), // 0: (-y, -z)
          _projectRaw(xd + 1, yd + 1, zd), // 1: (+y, -z)
          _projectRaw(xd + 1, yd + 1, zd + 1), // 2: (+y, +z)
          _projectRaw(xd + 1, yd, zd + 1), // 3: (-y, +z)
        ];
        final edges = <int>[];
        if (!hasRightFront(x, y, z - 1)) edges.add(0); // 0 -> 1 (-z)
        if (!hasRightFront(x, y + 1, z)) edges.add(1); // 1 -> 2 (+y)
        if (!hasRightFront(x, y, z + 1)) edges.add(2); // 2 -> 3 (+z)
        if (!hasRightFront(x, y - 1, z)) edges.add(3); // 3 -> 0 (-y)

        for (final p in corners) {
          trackBounds(p);
        }
        final highlighted = highlightKind == _FaceKind.rightFront;
        if (highlighted) {
          for (final p in corners) {
            hlSumX += p.dx;
            hlSumY += p.dy;
          }
          hlCount += 4;
        }
        visibleFaces.add(
          _SolidFace(corners, _FaceKind.rightFront, edges, highlighted),
        );
      }

      if (showLeftFront) {
        final corners = [
          _projectRaw(xd, yd + 1, zd), // 0: (-x, -z)
          _projectRaw(xd + 1, yd + 1, zd), // 1: (+x, -z)
          _projectRaw(xd + 1, yd + 1, zd + 1), // 2: (+x, +z)
          _projectRaw(xd, yd + 1, zd + 1), // 3: (-x, +z)
        ];
        final edges = <int>[];
        if (!hasLeftFront(x, y, z - 1)) edges.add(0); // 0 -> 1 (-z)
        if (!hasLeftFront(x + 1, y, z)) edges.add(1); // 1 -> 2 (+x)
        if (!hasLeftFront(x, y, z + 1)) edges.add(2); // 2 -> 3 (+z)
        if (!hasLeftFront(x - 1, y, z)) edges.add(3); // 3 -> 0 (-x)

        for (final p in corners) {
          trackBounds(p);
        }
        final highlighted = highlightKind == _FaceKind.leftFront;
        if (highlighted) {
          for (final p in corners) {
            hlSumX += p.dx;
            hlSumY += p.dy;
          }
          hlCount += 4;
        }
        visibleFaces.add(
          _SolidFace(corners, _FaceKind.leftFront, edges, highlighted),
        );
      }
    }

    if (visibleFaces.isEmpty) return;

    // If Review mode highlights an axis, include the directional viewing arrow
    // endpoints in the fitted bounds so neither the figure nor the arrow clips.
    Offset? arrowTailRaw;
    Offset? arrowTipRaw;
    if (highlightKind != null && hlCount > 0) {
      final outward = switch (highlightKind) {
        _FaceKind.top => const Offset(0, -1),
        _FaceKind.rightFront => const Offset(_cos30, _sin30),
        _FaceKind.leftFront => const Offset(-_cos30, _sin30),
      };
      final hlCenter = Offset(hlSumX / hlCount, hlSumY / hlCount);
      var maxProj = 0.0;
      for (final face in visibleFaces) {
        for (final p in face.corners) {
          final dx = p.dx - hlCenter.dx;
          final dy = p.dy - hlCenter.dy;
          final proj = dx * outward.dx + dy * outward.dy;
          if (proj > maxProj) maxProj = proj;
        }
      }
      final span = math.max(maxX - minX, maxY - minY);
      final gap = math.max(0.22, span * 0.07);
      final arrowLen = math.max(0.75, span * 0.24);
      arrowTipRaw = hlCenter + outward * (maxProj + gap);
      arrowTailRaw = arrowTipRaw + outward * arrowLen;

      // Account for arrowhead wings in the fitted bounds.
      final perp = Offset(-outward.dy, outward.dx);
      final headPad = arrowLen * 0.28;
      trackBounds(arrowTailRaw);
      trackBounds(arrowTipRaw);
      trackBounds(arrowTipRaw + outward * (headPad * 0.5) + perp * headPad);
      trackBounds(arrowTipRaw + outward * (headPad * 0.5) - perp * headPad);
    }

    final rawWidth = maxX - minX;
    final rawHeight = maxY - minY;
    if (rawWidth <= 0 || rawHeight <= 0) return;

    // Leave a comfortable 12% margin on every side so strokes and sharp outer
    // corners never clip regardless of object aspect ratio.
    final marginX = size.width * 0.12;
    final marginY = size.height * 0.12;
    final availW = math.max(1.0, size.width - 2 * marginX);
    final availH = math.max(1.0, size.height - 2 * marginY);
    final scale = math.min(availW / rawWidth, availH / rawHeight);
    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final midX = (minX + maxX) / 2;
    final midY = (minY + maxY) / 2;

    Offset toCanvas(Offset raw) => Offset(
          centerX + (raw.dx - midX) * scale,
          centerY + (raw.dy - midY) * scale,
        );

    final palette = brightness == Brightness.dark
        ? _KeyholePalette.dark
        : _KeyholePalette.light;
    final objectMaxDim = math.max(sizeX, math.max(sizeY, sizeZ));
    final nominalStroke = (size.shortestSide * 0.00625).clamp(1.1, 1.55);
    final densityFactor = objectMaxDim >= 6
        ? 0.80
        : objectMaxDim == 5
            ? 0.88
            : 1.0;
    final baseStrokeWidth = (nominalStroke * densityFactor).clamp(1.05, 1.5);
    final highlightStrokeWidth =
        baseStrokeWidth + (objectMaxDim >= 5 ? 0.4 : 0.55);

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final seamSealPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.min(0.75, baseStrokeWidth * 0.55)
      ..strokeJoin = StrokeJoin.round;
    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final face in visibleFaces) {
      final c0 = toCanvas(face.corners[0]);
      final c1 = toCanvas(face.corners[1]);
      final c2 = toCanvas(face.corners[2]);
      final c3 = toCanvas(face.corners[3]);
      final pts = [c0, c1, c2, c3];

      final path = Path()
        ..moveTo(c0.dx, c0.dy)
        ..lineTo(c1.dx, c1.dy)
        ..lineTo(c2.dx, c2.dy)
        ..lineTo(c3.dx, c3.dy)
        ..close();

      final faceColor = palette.fillFor(face.kind, face.highlighted);
      fillPaint.color = faceColor;
      canvas.drawPath(path, fillPaint);

      // Seal sub-pixel anti-aliasing gaps between adjacent coplanar quads so
      // flat surfaces appear completely smooth and monolithic.
      seamSealPaint.color = faceColor;
      canvas.drawPath(path, seamSealPaint);

      if (face.edges.isNotEmpty) {
        edgePaint
          ..color =
              face.highlighted ? palette.highlightStroke : palette.edgeStroke
          ..strokeWidth =
              face.highlighted ? highlightStrokeWidth : baseStrokeWidth;
        for (final edgeIdx in face.edges) {
          final a = pts[edgeIdx];
          final b = pts[(edgeIdx + 1) & 3];
          canvas.drawLine(a, b, edgePaint);
        }
      }
    }

    if (arrowTailRaw != null && arrowTipRaw != null) {
      _drawDirectionalArrow(
        canvas: canvas,
        tail: toCanvas(arrowTailRaw),
        tip: toCanvas(arrowTipRaw),
        shortestSide: size.shortestSide,
        color: palette.arrowColor,
        outlineColor: palette.arrowOutline,
      );
    }
  }

  static void _drawDirectionalArrow({
    required Canvas canvas,
    required Offset tail,
    required Offset tip,
    required double shortestSide,
    required Color color,
    required Color outlineColor,
  }) {
    final delta = tip - tail;
    final length = delta.distance;
    if (length < 2.0) return;

    final dir = delta / length;
    final perp = Offset(-dir.dy, dir.dx);
    final headLen = math.min(
      length * 0.48,
      (shortestSide * 0.055).clamp(8.5, 13.0),
    );
    final headHalfW = headLen * 0.56;
    final shaftEnd = tip - dir * (headLen * 0.72);
    final shaftWidth = (shortestSide * 0.016).clamp(2.4, 3.8);

    // Subtle dark backing stroke keeps the amber arrow crisp on light & dark surfaces.
    final shaftOutline = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = shaftWidth + 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(tail, shaftEnd, shaftOutline);

    final shaftPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = shaftWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(tail, shaftEnd, shaftPaint);

    final baseCenter = tip - dir * headLen;
    final headPath = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        baseCenter.dx + perp.dx * headHalfW,
        baseCenter.dy + perp.dy * headHalfW,
      )
      ..lineTo(
        baseCenter.dx - perp.dx * headHalfW,
        baseCenter.dy - perp.dy * headHalfW,
      )
      ..close();

    canvas.drawPath(
      headPath,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      headPath,
      Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static String? _normalizedAxis(String? axis) {
    if (axis == null) return null;
    final lower = axis.toLowerCase();
    if (lower == 'x' || lower == 'y' || lower == 'z') return lower;
    return null;
  }

  static Offset _projectRaw(double x, double y, double z) =>
      Offset((x - y) * _cos30, (x + y) * _sin30 - z);

  @override
  bool shouldRepaint(covariant KeyholeObjectPainter oldDelegate) {
    if (oldDelegate.brightness != brightness) return true;
    if (oldDelegate.sizeX != sizeX ||
        oldDelegate.sizeY != sizeY ||
        oldDelegate.sizeZ != sizeZ) {
      return true;
    }
    if (oldDelegate.highlightAxis != highlightAxis) return true;
    return !_nestedIntsEqual(oldDelegate.voxels, voxels);
  }
}

/// Renders a single 2D binary aperture silhouette for a **Keyhole** answer
/// choice at exact uniform proportional scale determined by [maxDim].
///
/// Sharing [maxDim] across all five choices guarantees learners compare true
/// aperture proportions rather than normalized thumbnails.
class KeyholeChoiceView extends StatelessWidget {
  final List<List<int>> silhouette;

  /// Shared maximum dimension across ALL choices in the question.
  final int maxDim;

  /// Proportional scale multiplier for this choice (`1.0` = true scale;
  /// e.g. `0.72` renders a deliberately undersized scale-trap distractor).
  final double choiceScale;
  final double size;

  const KeyholeChoiceView({
    super.key,
    required this.silhouette,
    required this.maxDim,
    this.choiceScale = 1.0,
    this.size = 76,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: KeyholeChoicePainter(
          silhouette: silhouette,
          maxDim: maxDim,
          choiceScale: choiceScale,
          brightness: brightness,
        ),
      ),
    );
  }
}

class KeyholeChoicePainter extends CustomPainter {
  final List<List<int>> silhouette;
  final int maxDim;
  final double choiceScale;
  final Brightness brightness;

  const KeyholeChoicePainter({
    required this.silhouette,
    required this.maxDim,
    this.choiceScale = 1.0,
    this.brightness = Brightness.light,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || silhouette.isEmpty || maxDim <= 0 || choiceScale <= 0) {
      return;
    }

    final rows = silhouette.length;
    var cols = 0;
    for (final row in silhouette) {
      if (row.length > cols) cols = row.length;
    }
    if (cols == 0) return;

    final dim = math.max(
      maxDim.toDouble(),
      math.max(rows * choiceScale, cols * choiceScale),
    );
    final margin = size.shortestSide * 0.10;
    final availW = math.max(1.0, size.width - 2 * margin);
    final availH = math.max(1.0, size.height - 2 * margin);
    final baseCellSize = math.min(availW, availH) / dim;
    final cellSize = baseCellSize * choiceScale;
    if (cellSize <= 0) return;

    final totalW = cols * cellSize;
    final totalH = rows * cellSize;
    final originX = (size.width - totalW) / 2;
    final originY = (size.height - totalH) / 2;

    final fillColor = brightness == Brightness.dark
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF1F2937);
    final perimeterColor = brightness == Brightness.dark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);

    // Build a single mathematically seamless silhouette path in exact integer
    // grid coordinates (so shared edges match bit-for-bit during union) and
    // merge consecutive horizontal runs before PathOperation.union.
    Path? merged;
    for (var r = 0; r < rows; r++) {
      final row = silhouette[r];
      var c = 0;
      while (c < row.length) {
        if (row[c] == 0) {
          c++;
          continue;
        }
        final start = c;
        while (c < row.length && row[c] != 0) {
          c++;
        }
        final runPath = Path()
          ..addRect(
            Rect.fromLTRB(
              start.toDouble(),
              r.toDouble(),
              c.toDouble(),
              (r + 1).toDouble(),
            ),
          );
        merged = merged == null
            ? runPath
            : Path.combine(PathOperation.union, merged, runPath);
      }
    }
    if (merged == null) return;

    final matrix = Matrix4.translationValues(originX, originY, 0.0)
      ..scaleByDouble(cellSize, cellSize, 1.0, 1.0);
    final silhouettePath = merged.transform(matrix.storage);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final perimeterPaint = Paint()
      ..color = perimeterColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.shortestSide * 0.011).clamp(0.75, 1.1)
      ..strokeJoin = StrokeJoin.miter;

    canvas.drawPath(silhouettePath, fillPaint);
    canvas.drawPath(silhouettePath, perimeterPaint);
  }

  @override
  bool shouldRepaint(covariant KeyholeChoicePainter oldDelegate) {
    if (oldDelegate.brightness != brightness) return true;
    if (oldDelegate.maxDim != maxDim) return true;
    if (oldDelegate.choiceScale != choiceScale) return true;
    return !_nestedIntsEqual(oldDelegate.silhouette, silhouette);
  }
}

enum _FaceKind { top, leftFront, rightFront }

class _SolidFace {
  final List<Offset> corners;
  final _FaceKind kind;
  final List<int> edges;
  final bool highlighted;

  const _SolidFace(this.corners, this.kind, this.edges, this.highlighted);
}

class _KeyholePalette {
  final Color top;
  final Color leftFront;
  final Color rightFront;
  final Color edgeStroke;
  final Color highlightTop;
  final Color highlightLeftFront;
  final Color highlightRightFront;
  final Color highlightStroke;
  final Color arrowColor;
  final Color arrowOutline;

  const _KeyholePalette({
    required this.top,
    required this.leftFront,
    required this.rightFront,
    required this.edgeStroke,
    required this.highlightTop,
    required this.highlightLeftFront,
    required this.highlightRightFront,
    required this.highlightStroke,
    required this.arrowColor,
    required this.arrowOutline,
  });

  static const light = _KeyholePalette(
    top: Color(0xFFE4E9F2),
    leftFront: Color(0xFFC2CDDD),
    rightFront: Color(0xFF8E9EB5),
    edgeStroke: Color(0xFF1F2937),
    highlightTop: Color(0xFFFFD54F),
    highlightLeftFront: Color(0xFFFFB300),
    highlightRightFront: Color(0xFFE68A00),
    highlightStroke: Color(0xFF5D3300),
    arrowColor: Color(0xFFD97706),
    arrowOutline: Color(0xFF5D3300),
  );

  static const dark = _KeyholePalette(
    top: Color(0xFFDFE5EF),
    leftFront: Color(0xFFB0BCD0),
    rightFront: Color(0xFF7B88A0),
    edgeStroke: Color(0xFF0F172A),
    highlightTop: Color(0xFFFFCA28),
    highlightLeftFront: Color(0xFFFFA000),
    highlightRightFront: Color(0xFFD97706),
    highlightStroke: Color(0xFF3E2200),
    arrowColor: Color(0xFFFFB300),
    arrowOutline: Color(0xFF3E2200),
  );

  Color fillFor(_FaceKind kind, bool highlighted) =>
      switch ((kind, highlighted)) {
        (_FaceKind.top, false) => top,
        (_FaceKind.leftFront, false) => leftFront,
        (_FaceKind.rightFront, false) => rightFront,
        (_FaceKind.top, true) => highlightTop,
        (_FaceKind.leftFront, true) => highlightLeftFront,
        (_FaceKind.rightFront, true) => highlightRightFront,
      };
}

bool _nestedIntsEqual(List<List<int>> a, List<List<int>> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final rowA = a[i];
    final rowB = b[i];
    if (rowA.length != rowB.length) return false;
    for (var j = 0; j < rowA.length; j++) {
      if (rowA[j] != rowB[j]) return false;
    }
  }
  return true;
}
