/// Pure-Dart geometry primitives shared by the question model, the seed
/// generator, and the visual renderer.
///
/// Kept free of Flutter imports so the standalone seed generator
/// (`tool/generate_visual_match_seed.dart`) can reuse the exact same rotation
/// and connectivity logic that the app relies on.
library;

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
