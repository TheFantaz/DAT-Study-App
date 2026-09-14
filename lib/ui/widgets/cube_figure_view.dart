import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/geometry.dart';

/// Renders a cube figure (a set of unit cubes) at a given display [rotation]
/// using an orthographic projection, with three shaded faces per cube for
/// depth cues. Dependency-free: implemented with [CustomPainter] + Path.
///
/// The same widget renders both the prompt figure and each answer choice, so
/// prompt/choice visuals stay consistent.
class CubeFigureView extends StatelessWidget {
  final List<Cube> cubes;
  final Rotation rotation;
  final double size;

  const CubeFigureView({
    super.key,
    required this.cubes,
    required this.rotation,
    this.size = 160,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: CubeFigurePainter(cubes: cubes, rotation: rotation),
      ),
    );
  }
}

class CubeFigurePainter extends CustomPainter {
  final List<Cube> cubes;
  final Rotation rotation;

  CubeFigurePainter({required this.cubes, required this.rotation});

  @override
  void paint(Canvas canvas, Size size) {
    if (cubes.isEmpty) return;

    // Transform every cube corner once, to derive a stable bounding box.
    final allPoints = <Vec3>[];
    final faces = <_Face>[];
    for (final cube in cubes) {
      for (final c in cubeCorners(cube)) {
        allPoints.add(rotateDisplay(c, rotation));
      }
      for (final f in cubeFaces(cube)) {
        faces.add(_Face(f.vertices, f.normal, _fillFor(f.normal), _strokeColor));
      }
    }

    if (allPoints.isEmpty) return;

    var minX = allPoints.first.x, maxX = allPoints.first.x;
    var minY = allPoints.first.y, maxY = allPoints.first.y;
    for (final p in allPoints) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minY = math.min(minY, p.y);
      maxY = math.max(maxY, p.y);
    }

    final width = (maxX - minX).abs();
    final height = (maxY - minY).abs();
    final extent = math.max(width, height);
    if (extent == 0) return;

    final margin = size.shortestSide * 0.08;
    final scale = (size.shortestSide - 2 * margin) / extent;
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    Offset project(Vec3 p) => Offset(
          centerX + (p.x - (minX + maxX) / 2) * scale,
          centerY + (p.y - (minY + maxY) / 2) * scale,
        );

    // Build visible faces (normal facing the +z camera), sorted back-to-front
    // by average depth.
    final visible = <_VisibleFace>[];
    for (final face in faces) {
      final normal = rotateDisplay(face.normal, rotation);
      if (normal.z <= 0) continue;
      final pts = [for (final v in face.vertices) rotateDisplay(v, rotation)];
      var depth = 0.0;
      for (final p in pts) {
        depth += p.z;
      }
      depth /= pts.length;
      visible.add(_VisibleFace(pts, depth, face.fill, face.stroke));
    }
    visible.sort((a, b) => a.depth.compareTo(b.depth));

    final strokeWidth = math.max(0.75, math.min(2.0, scale * 0.045));
    for (final f in visible) {
      final path = Path();
      for (var i = 0; i < f.points.length; i++) {
        final o = project(f.points[i]);
        if (i == 0) {
          path.moveTo(o.dx, o.dy);
        } else {
          path.lineTo(o.dx, o.dy);
        }
      }
      path.close();
      canvas.drawPath(
        path,
        Paint()
          ..color = f.fill
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = f.stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CubeFigurePainter oldDelegate) =>
      oldDelegate.cubes != cubes || oldDelegate.rotation != rotation;
}

// --- Renderer-only pieces ---------------------------------------------------
//
// The 3D math (corners, faces, rotation) lives in `models/geometry.dart` so
// the occlusion analysis used by the seed generator describes exactly what
// this renderer draws; only colors stay here.

class _Face {
  final List<Vec3> vertices;
  final Vec3 normal;
  final Color fill;
  final Color stroke;
  const _Face(this.vertices, this.normal, this.fill, this.stroke);
}

class _VisibleFace {
  final List<Vec3> points;
  final double depth;
  final Color fill;
  final Color stroke;
  const _VisibleFace(this.points, this.depth, this.fill, this.stroke);
}

/// Fill color for a face by its local (unrotated) normal direction: top
/// brightest, side darkest.
Color _fillFor(Vec3 normal) {
  if (normal.z < 0) return _bottomFill;
  if (normal.z > 0) return _topFill;
  if (normal.y < 0) return _backFill;
  if (normal.y > 0) return _frontFill;
  if (normal.x < 0) return _leftFill;
  return _rightFill;
}

// Face palette by local normal direction.
const Color _topFill = Color(0xFFC5CAE9);
const Color _frontFill = Color(0xFF9FA8DA);
const Color _rightFill = Color(0xFF7986CB);
const Color _bottomFill = Color(0xFF5C6BC0);
const Color _backFill = Color(0xFF8C9AD8);
const Color _leftFill = Color(0xFF6E7BC0);
const Color _strokeColor = Color(0xFF303F9F);
