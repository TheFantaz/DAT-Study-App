/// Pure-Dart geometry primitives shared by the question model, the seed
/// generator, and the visual renderer.
///
/// Kept free of Flutter imports so the standalone seed generator
/// (`tool/generate_visual_match_seed.dart`) can reuse the exact same rotation
/// and connectivity logic that the app relies on.
library;

import 'dart:math' as math;

/// A unit cube position on the integer grid.
class Cube {
  final int x;
  final int y;
  final int z;

  const Cube(this.x, this.y, this.z);

  factory Cube.fromJson(List<dynamic> json) => Cube(
        (json[0] as num).toInt(),
        (json[1] as num).toInt(),
        (json[2] as num).toInt(),
      );

  List<int> toJson() => [x, y, z];

  Cube operator +(Cube other) => Cube(x + other.x, y + other.y, z + other.z);

  Cube operator -(Cube other) => Cube(x - other.x, y - other.y, z - other.z);

  @override
  bool operator ==(Object other) =>
      other is Cube && other.x == x && other.y == y && other.z == z;

  @override
  int get hashCode => Object.hash(x, y, z);

  @override
  String toString() => '[$x,$y,$z]';
}

/// Display rotation (degrees) applied by the renderer.
///
/// Convention: applied as `R = Rz * Ry * Rx` (X rotation first, then Y, then Z).
class Rotation {
  final double x;
  final double y;
  final double z;

  const Rotation({required this.x, required this.y, required this.z});

  factory Rotation.fromJson(Map<String, dynamic> json) => Rotation(
        x: (json['x'] as num?)?.toDouble() ?? 0,
        y: (json['y'] as num?)?.toDouble() ?? 0,
        z: (json['z'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'z': z};
}

/// Applies a 3x3 integer matrix to a cube coordinate (treated as a column
/// vector).
Cube applyMatrix(Cube c, List<List<int>> m) => Cube(
      m[0][0] * c.x + m[0][1] * c.y + m[0][2] * c.z,
      m[1][0] * c.x + m[1][1] * c.y + m[1][2] * c.z,
      m[2][0] * c.x + m[2][1] * c.y + m[2][2] * c.z,
    );

/// Rotates every cube in [cubes] by the matrix [m].
List<Cube> rotateCubes(List<Cube> cubes, List<List<int>> m) =>
    [for (final c in cubes) applyMatrix(c, m)];

/// The 24 orientation-preserving lattice rotations of the cube (the octahedral
/// group), expressed as 3x3 signed-permutation matrices with determinant +1.
List<List<List<int>>> allLatticeRotations() {
  final rotations = <List<List<int>>>[];
  for (final perm in _permutations([0, 1, 2])) {
    for (final signs in _signVectors()) {
      final m = List.generate(3, (_) => List<int>.filled(3, 0));
      for (var i = 0; i < 3; i++) {
        m[i][perm[i]] = signs[i];
      }
      if (_det3(m) == 1) rotations.add(m);
    }
  }
  return rotations;
}

bool isIdentity(List<List<int>> m) =>
    m[0][0] == 1 && m[1][1] == 1 && m[2][2] == 1 && _countNonZero(m) == 3;

int _countNonZero(List<List<int>> m) {
  var n = 0;
  for (final row in m) {
    for (final v in row) {
      if (v != 0) n++;
    }
  }
  return n;
}

List<List<int>> _permutations(List<int> items) {
  if (items.length <= 1) return [List.of(items)];
  final result = <List<int>>[];
  for (var i = 0; i < items.length; i++) {
    final rest = List.of(items)..removeAt(i);
    for (final p in _permutations(rest)) {
      result.add([items[i], ...p]);
    }
  }
  return result;
}

List<List<int>> _signVectors() {
  final result = <List<int>>[];
  for (var mask = 0; mask < 8; mask++) {
    result.add([
      (mask & 1) == 0 ? 1 : -1,
      (mask & 2) == 0 ? 1 : -1,
      (mask & 4) == 0 ? 1 : -1,
    ]);
  }
  return result;
}

int _det3(List<List<int>> m) =>
    m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) -
    m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
    m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);

/// Six face-adjacent neighbours of [c].
List<Cube> faceNeighbors(Cube c) => [
      Cube(c.x + 1, c.y, c.z),
      Cube(c.x - 1, c.y, c.z),
      Cube(c.x, c.y + 1, c.z),
      Cube(c.x, c.y - 1, c.z),
      Cube(c.x, c.y, c.z + 1),
      Cube(c.x, c.y, c.z - 1),
    ];

/// Number of face-adjacent neighbours of [c] within [set].
int faceDegree(Cube c, Set<Cube> set) =>
    faceNeighbors(c).where(set.contains).length;

/// Whether every cube in [cubes] is reachable from every other via shared
/// faces (i.e. the shape is a single connected polycube).
bool isFaceConnected(List<Cube> cubes) {
  if (cubes.isEmpty) return false;
  final set = cubes.toSet();
  final visited = <Cube>{};
  final stack = <Cube>[cubes.first];
  while (stack.isNotEmpty) {
    final c = stack.removeLast();
    if (!visited.add(c)) continue;
    for (final n in faceNeighbors(c)) {
      if (set.contains(n) && !visited.contains(n)) stack.add(n);
    }
  }
  return visited.length == set.length;
}

/// Set equality for two cube lists (order-insensitive, exact coordinates).
bool sameCubeSet(List<Cube> a, List<Cube> b) {
  if (a.length != b.length) return false;
  final set = a.toSet();
  return b.every(set.contains);
}

/// Translates [cubes] so its minimum corner is at the origin and returns a
/// deterministically ordered copy. Used so shapes are compared independent of
/// where they happen to sit on the lattice (the renderer centers figures, so
/// translation is not perceptible to the user).
List<Cube> canonicalize(List<Cube> cubes) {
  if (cubes.isEmpty) return const [];
  var minX = cubes.first.x;
  var minY = cubes.first.y;
  var minZ = cubes.first.z;
  for (final c in cubes) {
    if (c.x < minX) minX = c.x;
    if (c.y < minY) minY = c.y;
    if (c.z < minZ) minZ = c.z;
  }
  final result = [
    for (final c in cubes) Cube(c.x - minX, c.y - minY, c.z - minZ),
  ];
  result.sort((a, b) {
    if (a.x != b.x) return a.x.compareTo(b.x);
    if (a.y != b.y) return a.y.compareTo(b.y);
    return a.z.compareTo(b.z);
  });
  return result;
}

/// Whether [a] and [b] are the same shape up to translation.
bool sameShape(List<Cube> a, List<Cube> b) {
  if (a.length != b.length) return false;
  final ca = canonicalize(a);
  final cb = canonicalize(b);
  for (var i = 0; i < ca.length; i++) {
    if (ca[i] != cb[i]) return false;
  }
  return true;
}

/// Whether [b] is congruent to [a] under one of the 24 lattice rotations
/// (ignoring translation).
bool isLatticeRotationOf(List<Cube> a, List<Cube> b) =>
    allLatticeRotations().any((m) => sameShape(rotateCubes(a, m), b));

// --- Display-space projection (shared with the visual renderer) -------------
//
// These primitives mirror `CubeFigureView` exactly: the display rotation is
// applied as R = Rz * Ry * Rx (X first), the camera looks along +z, faces
// whose rotated normal has z <= 0 are back-face culled, and surviving faces
// are drawn back-to-front (painter's algorithm). Keeping the math here, and
// having the renderer consume it, guarantees the occlusion analysis below
// always describes what the user actually sees.

/// A double-precision 3D vector in display space (before orthographic
/// projection onto the xy-plane).
class Vec3 {
  final double x;
  final double y;
  final double z;
  const Vec3(this.x, this.y, this.z);
}

/// A face of a unit cube, positioned in display space, with its outward
/// unit normal.
class CubeFace {
  final List<Vec3> vertices;
  final Vec3 normal;
  const CubeFace(this.vertices, this.normal);
}

/// The 8 corners of the unit cube at [c], centered on its integer cell
/// (half-unit extent), in display space.
List<Vec3> cubeCorners(Cube c) {
  final x = c.x.toDouble();
  final y = c.y.toDouble();
  final z = c.z.toDouble();
  return [
    Vec3(x - 0.5, y - 0.5, z - 0.5),
    Vec3(x + 0.5, y - 0.5, z - 0.5),
    Vec3(x + 0.5, y + 0.5, z - 0.5),
    Vec3(x - 0.5, y + 0.5, z - 0.5),
    Vec3(x - 0.5, y - 0.5, z + 0.5),
    Vec3(x + 0.5, y - 0.5, z + 0.5),
    Vec3(x + 0.5, y + 0.5, z + 0.5),
    Vec3(x - 0.5, y + 0.5, z + 0.5),
  ];
}

/// The six axis-aligned faces of the unit cube at [c], with outward normals.
/// Order: bottom, top, back, front, left, right (matches the renderer palette).
List<CubeFace> cubeFaces(Cube c) {
  final v = cubeCorners(c);
  return [
    CubeFace([v[0], v[1], v[2], v[3]], const Vec3(0, 0, -1)),
    CubeFace([v[4], v[5], v[6], v[7]], const Vec3(0, 0, 1)),
    CubeFace([v[0], v[1], v[5], v[4]], const Vec3(0, -1, 0)),
    CubeFace([v[3], v[2], v[6], v[7]], const Vec3(0, 1, 0)),
    CubeFace([v[0], v[3], v[7], v[4]], const Vec3(-1, 0, 0)),
    CubeFace([v[1], v[2], v[6], v[5]], const Vec3(1, 0, 0)),
  ];
}

/// Applies the display rotation `R = Rz * Ry * Rx` (X first) to [v], matching
/// the renderer's convention.
Vec3 rotateDisplay(Vec3 v, Rotation r) {
  final rx = r.x * math.pi / 180.0;
  final ry = r.y * math.pi / 180.0;
  final rz = r.z * math.pi / 180.0;
  var p = v;
  p = _rotX(p, rx);
  p = _rotY(p, ry);
  p = _rotZ(p, rz);
  return p;
}

Vec3 _rotX(Vec3 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return Vec3(v.x, c * v.y - s * v.z, s * v.y + c * v.z);
}

Vec3 _rotY(Vec3 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return Vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

Vec3 _rotZ(Vec3 v, double a) {
  final c = math.cos(a);
  final s = math.sin(a);
  return Vec3(c * v.x - s * v.y, s * v.x + c * v.y, v.z);
}

/// Which cubes of [cubes] are completely invisible in the rendered image under
/// [rotation] (the same image `CubeFigureView` would draw).
///
/// A cube is reported hidden only when none of its camera-facing faces has a
/// visible point: every sampled point of every surviving face lies inside the
/// projected quad of some face drawn later (strictly greater depth). Because a
/// fully covered face covers *all* of its points, this verdict is exact in the
/// safe direction — a cube reported visible always has at least one truly
/// visible point — while a cube visible only as a thin sliver may occasionally
/// be reported hidden (the generator then simply picks another rotation).
List<Cube> hiddenCubes(List<Cube> cubes, Rotation rotation) {
  if (cubes.isEmpty) return const [];
  final faces = <_FaceAtDepth>[];
  for (final cube in cubes) {
    for (final face in cubeFaces(cube)) {
      final normal = rotateDisplay(face.normal, rotation);
      if (normal.z <= 0) continue; // back face, same cull as the renderer
      final points = [for (final v in face.vertices) rotateDisplay(v, rotation)];
      var depth = 0.0;
      for (final p in points) {
        depth += p.z;
      }
      faces.add(_FaceAtDepth(cube, points, depth / points.length));
    }
  }
  faces.sort((a, b) => a.depth.compareTo(b.depth));

  final hidden = <Cube>[];
  for (final cube in cubes) {
    if (_fullyOccluded(cube, faces)) hidden.add(cube);
  }
  return hidden;
}

class _FaceAtDepth {
  final Cube cube;
  final List<Vec3> points;
  final double depth;
  const _FaceAtDepth(this.cube, this.points, this.depth);
}

bool _fullyOccluded(Cube cube, List<_FaceAtDepth> faces) {
  for (var i = 0; i < faces.length; i++) {
    final f = faces[i];
    if (f.cube != cube) continue;
    for (final sample in _quadSamples(f.points)) {
      var covered = false;
      for (var j = i + 1; j < faces.length; j++) {
        final later = faces[j];
        if (later.depth <= f.depth) continue; // drawn no later, never covers
        if (_pointInQuad(sample, later.points)) {
          covered = true;
          break;
        }
      }
      if (!covered) return false;
    }
  }
  return true;
}

/// 9x9 interior sample grid of a quad, via bilinear interpolation.
Iterable<Vec3> _quadSamples(List<Vec3> q) sync* {
  const n = 9;
  for (var i = 0; i < n; i++) {
    final u = (i + 0.5) / n;
    final a = _lerp(q[0], q[1], u);
    final b = _lerp(q[3], q[2], u);
    for (var j = 0; j < n; j++) {
      yield _lerp(a, b, (j + 0.5) / n);
    }
  }
}

Vec3 _lerp(Vec3 a, Vec3 b, double t) => Vec3(
      a.x + (b.x - a.x) * t,
      a.y + (b.y - a.y) * t,
      a.z + (b.z - a.z) * t,
    );

/// Point-in-convex-quad test on the orthographic xy projection.
bool _pointInQuad(Vec3 p, List<Vec3> q) {
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final a = q[i];
    final b = q[(i + 1) % 4];
    final cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
    if (cross.abs() < 1e-9) continue; // on an edge: treat as inside
    final s = cross > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (s != sign) {
      return false;
    }
  }
  return true;
}
