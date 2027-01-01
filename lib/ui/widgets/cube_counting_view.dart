import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Renders an upright isometric DAT-style cube stack using pure Flutter
/// [CustomPaint].
///
/// Coordinate convention (matching the Cube Counting generator/visibility logic):
/// - `x` in `[0, width - 1]`: extends **down-right** in screen space.
/// - `y` in `[0, depth - 1]`: extends **down-left** in screen space.
/// - `z` in `[0, heights[x][y] - 1]`: ground layer `z = 0`, extends **up**.
///
/// Cubes are drawn in exact topological painter's order (`x + y` ascending,
/// then `z` ascending) with internal shared faces omitted and crisp dark
/// seams around every visible face.
class CubeCountingFigureView extends StatelessWidget {
  final List<List<int>> heights;
  final double size;
  final Set<(int, int, int)>? highlightedCubes;

  const CubeCountingFigureView({
    super.key,
    required this.heights,
    this.size = 240,
    this.highlightedCubes,
  });

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: CubeCountingPainter(
          heights: heights,
          highlightedCubes: highlightedCubes,
          brightness: brightness,
        ),
      ),
    );
  }
}

class CubeCountingPainter extends CustomPainter {
  final List<List<int>> heights;
  final Set<(int, int, int)>? highlightedCubes;
  final Brightness brightness;

  const CubeCountingPainter({
    required this.heights,
    this.highlightedCubes,
    this.brightness = Brightness.light,
  });

  static const double _cos30 = 0.8660254037844386; // sqrt(3) / 2
  static const double _sin30 = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || heights.isEmpty) return;

    final cubes = <_Voxel>[];
    for (var x = 0; x < heights.length; x++) {
      final col = heights[x];
      for (var y = 0; y < col.length; y++) {
        final h = col[y];
        for (var z = 0; z < h; z++) {
          cubes.add(_Voxel(x, y, z));
        }
      }
    }
    if (cubes.isEmpty) return;

    // Exact topological painter's order for upright isometric stacks:
    // back-to-front by (x + y), then bottom-to-top by z.
    cubes.sort((a, b) {
      final depthCmp = (a.x + a.y).compareTo(b.x + b.y);
      if (depthCmp != 0) return depthCmp;
      final zCmp = a.z.compareTo(b.z);
      if (zCmp != 0) return zCmp;
      return a.x.compareTo(b.x);
    });

    // Collect only visible faces and compute exact bounding box of their
    // projected vertices so the figure stays centered without clipping.
    final visibleFaces = <_CubeFace>[];
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;

    void trackBounds(Offset p) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }

    for (final c in cubes) {
      final x = c.x;
      final y = c.y;
      final z = c.z;
      final highlighted =
          highlightedCubes != null && highlightedCubes!.contains((x, y, z));

      final showTop = z + 1 >= _heightAt(x, y);
      final showRightFront = z >= _heightAt(x + 1, y);
      final showLeftFront = z >= _heightAt(x, y + 1);

      if (!showTop && !showRightFront && !showLeftFront) continue;

      final xd = x.toDouble();
      final yd = y.toDouble();
      final zd = z.toDouble();

      if (showTop) {
        final corners = [
          _projectRaw(xd, yd, zd + 1),
          _projectRaw(xd + 1, yd, zd + 1),
          _projectRaw(xd + 1, yd + 1, zd + 1),
          _projectRaw(xd, yd + 1, zd + 1),
        ];
        for (final p in corners) {
          trackBounds(p);
        }
        visibleFaces.add(_CubeFace(corners, _FaceKind.top, highlighted));
      }

      if (showRightFront) {
        final corners = [
          _projectRaw(xd + 1, yd, zd),
          _projectRaw(xd + 1, yd + 1, zd),
          _projectRaw(xd + 1, yd + 1, zd + 1),
          _projectRaw(xd + 1, yd, zd + 1),
        ];
        for (final p in corners) {
          trackBounds(p);
        }
        visibleFaces
            .add(_CubeFace(corners, _FaceKind.rightFront, highlighted));
      }

      if (showLeftFront) {
        final corners = [
          _projectRaw(xd, yd + 1, zd),
          _projectRaw(xd + 1, yd + 1, zd),
          _projectRaw(xd + 1, yd + 1, zd + 1),
          _projectRaw(xd, yd + 1, zd + 1),
        ];
        for (final p in corners) {
          trackBounds(p);
        }
        visibleFaces.add(_CubeFace(corners, _FaceKind.leftFront, highlighted));
      }
    }

    if (visibleFaces.isEmpty) return;

    final rawWidth = maxX - minX;
    final rawHeight = maxY - minY;
    if (rawWidth <= 0 || rawHeight <= 0) return;

    // Leave a comfortable 12% margin on every side so strokes and sharp outer
    // corners never clip regardless of footprint or stack height.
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
        ? _CubePalette.dark
        : _CubePalette.light;
    final baseStrokeWidth = (size.shortestSide * 0.00625).clamp(1.25, 1.65);
    final highlightStrokeWidth = baseStrokeWidth + 0.7;

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    for (final face in visibleFaces) {
      final path = Path();
      final first = toCanvas(face.corners[0]);
      path.moveTo(first.dx, first.dy);
      for (var i = 1; i < face.corners.length; i++) {
        final p = toCanvas(face.corners[i]);
        path.lineTo(p.dx, p.dy);
      }
      path.close();

      fillPaint.color = palette.fillFor(face.kind, face.highlighted);
      canvas.drawPath(path, fillPaint);

      strokePaint
        ..color =
            face.highlighted ? palette.highlightStroke : palette.edgeStroke
        ..strokeWidth =
            face.highlighted ? highlightStrokeWidth : baseStrokeWidth;
      canvas.drawPath(path, strokePaint);
    }
  }

  int _heightAt(int x, int y) {
    if (x < 0 || x >= heights.length) return 0;
    final col = heights[x];
    if (y < 0 || y >= col.length) return 0;
    final h = col[y];
    return h > 0 ? h : 0;
  }

  static Offset _projectRaw(double x, double y, double z) =>
      Offset((x - y) * _cos30, (x + y) * _sin30 - z);

  @override
  bool shouldRepaint(covariant CubeCountingPainter oldDelegate) {
    if (oldDelegate.brightness != brightness) return true;
    if (!_heightsEqual(oldDelegate.heights, heights)) return true;
    return !_setsEqual(oldDelegate.highlightedCubes, highlightedCubes);
  }

  static bool _heightsEqual(List<List<int>> a, List<List<int>> b) {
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

  static bool _setsEqual(Set<(int, int, int)>? a, Set<(int, int, int)>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.length != b.length) return false;
    return a.containsAll(b);
  }
}

class _Voxel {
  final int x;
  final int y;
  final int z;
  const _Voxel(this.x, this.y, this.z);
}

enum _FaceKind { top, leftFront, rightFront }

class _CubeFace {
  final List<Offset> corners;
  final _FaceKind kind;
  final bool highlighted;
  const _CubeFace(this.corners, this.kind, this.highlighted);
}

class _CubePalette {
  final Color top;
  final Color leftFront;
  final Color rightFront;
  final Color edgeStroke;
  final Color highlightTop;
  final Color highlightLeftFront;
  final Color highlightRightFront;
  final Color highlightStroke;

  const _CubePalette({
    required this.top,
    required this.leftFront,
    required this.rightFront,
    required this.edgeStroke,
    required this.highlightTop,
    required this.highlightLeftFront,
    required this.highlightRightFront,
    required this.highlightStroke,
  });

  static const light = _CubePalette(
    top: Color(0xFFE4E9F2),
    leftFront: Color(0xFFC2CDDD),
    rightFront: Color(0xFF8E9EB5),
    edgeStroke: Color(0xFF1F2937),
    highlightTop: Color(0xFFFFD54F),
    highlightLeftFront: Color(0xFFFFB300),
    highlightRightFront: Color(0xFFE68A00),
    highlightStroke: Color(0xFF5D3300),
  );

  static const dark = _CubePalette(
    top: Color(0xFFDFE5EF),
    leftFront: Color(0xFFB0BCD0),
    rightFront: Color(0xFF7B88A0),
    edgeStroke: Color(0xFF0F172A),
    highlightTop: Color(0xFFFFCA28),
    highlightLeftFront: Color(0xFFFFA000),
    highlightRightFront: Color(0xFFD97706),
    highlightStroke: Color(0xFF3E2200),
  );

  Color fillFor(_FaceKind kind, bool highlighted) => switch ((kind, highlighted)) {
        (_FaceKind.top, false) => top,
        (_FaceKind.leftFront, false) => leftFront,
        (_FaceKind.rightFront, false) => rightFront,
        (_FaceKind.top, true) => highlightTop,
        (_FaceKind.leftFront, true) => highlightLeftFront,
        (_FaceKind.rightFront, true) => highlightRightFront,
      };
}
