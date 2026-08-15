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
    final allPoints = <_Vec3>[];
    final faces = <_Face>[];
    for (final cube in cubes) {
      final corners = _cubeCorners(cube);
      for (final c in corners) {
        allPoints.add(_rotate(c, rotation));
      }
      faces.addAll(_cubeFaces(cube));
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

    Offset project(_Vec3 p) => Offset(
          centerX + (p.x - (minX + maxX) / 2) * scale,
          centerY + (p.y - (minY + maxY) / 2) * scale,
        );

    // Build visible faces (normal facing the +z camera), sorted back-to-front
    // by average depth.
    final visible = <_VisibleFace>[];
    for (final face in faces) {
      final normal = _rotate(face.normal, rotation);
      if (normal.z <= 0) continue;
      final pts = [for (final v in face.vertices) _rotate(v, rotation)];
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

// --- 3D primitives -------------------------------------------------------

class _Vec3 {
  final double x;
  final double y;
  final double z;
  const _Vec3(this.x, this.y, this.z);
}

class _Face {
  final List<_Vec3> vertices;
  final _Vec3 normal;
  final Color fill;
  final Color stroke;
  const _Face(this.vertices, this.normal, this.fill, this.stroke);
}

class _VisibleFace {
  final List<_Vec3> points;
  final double depth;
  final Color fill;
  final Color stroke;
  const _VisibleFace(this.points, this.depth, this.fill, this.stroke);
}

// Face palette by local normal direction: top brightest, side darkest.
const Color _topFill = Color(0xFFC5CAE9);
const Color _frontFill = Color(0xFF9FA8DA);
const Color _rightFill = Color(0xFF7986CB);
const Color _bottomFill = Color(0xFF5C6BC0);
const Color _backFill = Color(0xFF8C9AD8);
const Color _leftFill = Color(0xFF6E7BC0);
const Color _strokeColor = Color(0xFF303F9F);

const double _half = 0.5;

List<_Vec3> _cubeCorners(Cube cube) {
  final x = cube.x.toDouble();
  final y = cube.y.toDouble();
  final z = cube.z.toDouble();
  return [
    _Vec3(x - _half, y - _half, z - _half),
    _Vec3(x + _half, y - _half, z - _half),
    _Vec3(x + _half, y + _half, z - _half),
    _Vec3(x - _half, y + _half, z - _half),
    _Vec3(x - _half, y - _half, z + _half),
    _Vec3(x + _half, y - _half, z + _half),
    _Vec3(x + _half, y + _half, z + _half),
    _Vec3(x - _half, y + _half, z + _half),
  ];
}

List<_Face> _cubeFaces(Cube cube) {
  final c = _cubeCorners(cube);
  // Corner indices per face (winding arbitrary for convex quads).
  return [
    _Face([c[0], c[1], c[2], c[3]], const _Vec3(0, 0, -1), _bottomFill,
        _strokeColor),
    _Face([c[4], c[5], c[6], c[7]], const _Vec3(0, 0, 1), _topFill, _strokeColor),
    _Face([c[0], c[1], c[5], c[4]], const _Vec3(0, -1, 0), _backFill,
        _strokeColor),
    _Face([c[3], c[2], c[6], c[7]], const _Vec3(0, 1, 0), _frontFill,
        _strokeColor),
    _Face([c[0], c[3], c[7], c[4]], const _Vec3(-1, 0, 0), _leftFill,
        _strokeColor),
    _Face([c[1], c[2], c[6], c[5]], const _Vec3(1, 0, 0), _rightFill,
        _strokeColor),
  ];
}

/// Applies the display rotation `R = Rz * Ry * Rx` to [v].
_Vec3 _rotate(_Vec3 v, Rotation r) {
  final rx = r.x * math.pi / 180.0;
  final ry = r.y * math.pi / 180.0;
  final rz = r.z * math.pi / 180.0;

  var p = v;
  p = _rotX(p, rx);
  p = _rotY(p, ry);
  p = _rotZ(p, rz);
  return p;
}

_Vec3 _rotX(_Vec3 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return _Vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z);
}

_Vec3 _rotY(_Vec3 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return _Vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

_Vec3 _rotZ(_Vec3 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return _Vec3(c * v.x - s * v.y, s * v.x + c * v.y, v.z);
}
