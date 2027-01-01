import 'dart:collection';
import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../models/question.dart';

export '../../models/question.dart'
    show paintedSidesAt, countPaintedSides, cubesWithPaintedSides;

const double _sqrt3 = 1.7320508075688772;
const double _cos30 = _sqrt3 / 2.0;

/// Checks whether a heightmap stack has unambiguous top-face visibility AND no
/// ambiguous empty holes in upright isometric projection looking from
/// `(+1, +1, +1)` toward `(0, 0, 0)`:
/// - `sx(x, y, z) = (x - y) * cos30`
/// - `sy(x, y, z) = (x + y) * 0.5 - z`
///
/// Enforces:
/// 1. Non-empty, non-negative heightmap whose occupied cells (`heights[x][y] > 0`)
///    form a single 4-connected orthogonal component.
/// 2. For every occupied column `(x, y)` of height `h > 0`:
///    - Exact camera-ray occlusion check: no integer `t >= 1` within bounds has
///      `heights[x + t][y + t] >= h + t`.
///    - 2D screen-space occlusion check against ALL closer cubes
///      (`x' + y' > x + y`, or same `x' + y'` and `z' > h - 1`): center and at
///      least one clean interior half of the top diamond (left or right
///      sub-diamond) remain uncovered.
/// 3. For every empty cell `(x, y)` inside `[0, width-1] × [0, depth-1]`
///    (`heights[x][y] == 0`): see [hasNoAmbiguousHoles].
bool hasUnambiguousTopVisibility(List<List<int>> heights) {
  if (heights.isEmpty) return false;

  final width = heights.length;
  var maxDepth = 0;
  var occupiedCount = 0;
  (int, int)? start;

  for (var x = 0; x < width; x++) {
    final col = heights[x];
    if (col.length > maxDepth) maxDepth = col.length;
    for (var y = 0; y < col.length; y++) {
      final h = col[y];
      if (h < 0) return false;
      if (h > 0) {
        occupiedCount++;
        start ??= (x, y);
      }
    }
  }
  if (occupiedCount == 0 || start == null) return false;

  // 1. Verify single 4-connected orthogonal footprint.
  final visited = <int>{};
  final queue = Queue<(int, int)>()..add(start);
  visited.add(start.$1 * maxDepth + start.$2);

  while (queue.isNotEmpty) {
    final (cx, cy) = queue.removeFirst();
    const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];
    for (final (dx, dy) in dirs) {
      final nx = cx + dx;
      final ny = cy + dy;
      if (nx < 0 || nx >= width || ny < 0 || ny >= heights[nx].length) {
        continue;
      }
      if (heights[nx][ny] <= 0) continue;
      final key = nx * maxDepth + ny;
      if (visited.add(key)) {
        queue.add((nx, ny));
      }
    }
  }
  if (visited.length != occupiedCount) return false;

  // 2. Verify every occupied column's top face is unambiguously visible.
  for (var x = 0; x < width; x++) {
    for (var y = 0; y < heights[x].length; y++) {
      final h = heights[x][y];
      if (h <= 0) continue;
      if (!_isColumnTopVisible(heights, x, y, h, maxDepth)) return false;
    }
  }

  // 3. Verify no empty cell (h == 0) forms a blind or ambiguous hole.
  return hasNoAmbiguousHoles(heights);
}

/// Checks that no empty cell (`heights[x][y] == 0`) inside the heightmap
/// creates an ambiguous blind pocket/hole from the `(+1, +1, +1)` camera:
/// - **Front-enclosed pocket check**: rejects if both front neighbors
///   `(x + 1, y)` and `(x, y + 1)` are occupied (`>= 1`), hiding the `z = 0`
///   floor from the viewer.
/// - **Hypothetical `h = 0 -> 1` visibility check**: rejects if placing a cube
///   at `(x, y, 0)` would have its top face `(x, y, 1)` occluded along the
///   camera ray or in 2D screen space by closer cubes (making `h = 0` and
///   `h = 1` visually indistinguishable).
bool hasNoAmbiguousHoles(List<List<int>> heights) {
  if (heights.isEmpty) return false;
  final width = heights.length;
  var maxDepth = 0;
  for (var x = 0; x < width; x++) {
    final col = heights[x];
    if (col.length > maxDepth) maxDepth = col.length;
    for (var y = 0; y < col.length; y++) {
      if (col[y] < 0) return false;
    }
  }

  int heightAt(int x, int y) {
    if (x < 0 || x >= width || y < 0 || y >= heights[x].length) return 0;
    return heights[x][y];
  }

  for (var x = 0; x < width; x++) {
    for (var y = 0; y < heights[x].length; y++) {
      if (heights[x][y] != 0) continue;

      // Front-enclosed pocket: viewer cannot see the z = 0 floor behind both
      // front neighbors.
      if (heightAt(x + 1, y) >= 1 && heightAt(x, y + 1) >= 1) {
        return false;
      }

      // Hypothetical h = 0 -> 1 top-face visibility check.
      if (!_isColumnTopVisible(heights, x, y, 1, maxDepth)) {
        return false;
      }
    }
  }

  return true;
}

/// Checks whether a column `(x, y)` with effective height [effectiveHeight]
/// (`>= 1`) has an unobstructed top face at `z = effectiveHeight` against all
/// closer occupied cubes in [heights].
bool _isColumnTopVisible(
  List<List<int>> heights,
  int x,
  int y,
  int effectiveHeight,
  int maxDepth,
) {
  final width = heights.length;
  int heightAt(int cx, int cy) {
    if (cx < 0 || cx >= width || cy < 0 || cy >= heights[cx].length) return 0;
    return heights[cx][cy];
  }

  // Exact camera ray occlusion check along (+1, +1, +1).
  for (var t = 1; x + t < width && y + t < maxDepth; t++) {
    if (heightAt(x + t, y + t) >= effectiveHeight + t) return false;
  }

  // Check interior sample points of column (x, y)'s top face at
  // z = effectiveHeight.
  final topZ = effectiveHeight.toDouble();
  final center = _project(x + 0.5, y + 0.5, topZ);
  // Left and right sub-diamond interior samples (each stays clearly inside
  // its respective half so a single adjacent +1 wall never falsely fails,
  // while paired or multi-cube occlusion catches both halves).
  final leftSamples = [
    _project(x + 0.25, y + 0.65, topZ),
    _project(x + 0.35, y + 0.75, topZ),
  ];
  final rightSamples = [
    _project(x + 0.65, y + 0.25, topZ),
    _project(x + 0.75, y + 0.35, topZ),
  ];

  final topCubeZ = effectiveHeight - 1;
  var centerCovered = false;
  final leftCovered = [false, false];
  final rightCovered = [false, false];

  for (var cx = 0; cx < width; cx++) {
    for (var cy = 0; cy < heights[cx].length; cy++) {
      final ch = heights[cx][cy];
      if (ch <= 0) continue;
      if (cx == x && cy == y) continue;

      final diagDiff = (cx + cy) - (x + y);
      if (diagDiff < 0) continue;

      final minZ = diagDiff == 0 ? topCubeZ + 1 : 0;
      for (var cz = minZ; cz < ch; cz++) {
        if (!centerCovered &&
            _pointStrictlyInsideCubeHex(center.$1, center.$2, cx, cy, cz)) {
          centerCovered = true;
        }
        for (var i = 0; i < leftSamples.length; i++) {
          if (!leftCovered[i] &&
              _pointStrictlyInsideCubeHex(
                leftSamples[i].$1,
                leftSamples[i].$2,
                cx,
                cy,
                cz,
              )) {
            leftCovered[i] = true;
          }
        }
        for (var i = 0; i < rightSamples.length; i++) {
          if (!rightCovered[i] &&
              _pointStrictlyInsideCubeHex(
                rightSamples[i].$1,
                rightSamples[i].$2,
                cx,
                cy,
                cz,
              )) {
            rightCovered[i] = true;
          }
        }
      }
    }
  }

  if (centerCovered) return false;
  final leftClean = !leftCovered[0] && !leftCovered[1];
  final rightClean = !rightCovered[0] && !rightCovered[1];
  return leftClean || rightClean;
}

(double, double) _project(double x, double y, double z) =>
    ((x - y) * _cos30, (x + y) * 0.5 - z);

/// Exact interior test against the projected 2D hexagon of unit cube
/// `(cx, cy, cz)` covering `[cx, cx+1] × [cy, cy+1] × [cz, cz+1]`.
bool _pointStrictlyInsideCubeHex(
  double px,
  double py,
  int cx,
  int cy,
  int cz,
) {
  const eps = 1e-6;
  final hx = (cx - cy) * _cos30;
  final hy = (cx + cy) * 0.5 - cz;
  final du = px - hx;
  final dv = py - hy;
  if (du.abs() >= _cos30 - eps) return false;
  final slanted = du / _sqrt3;
  if ((dv - slanted).abs() >= 1.0 - eps) return false;
  if ((dv + slanted).abs() >= 1.0 - eps) return false;
  return true;
}

/// Procedurally generates authentic DAT PAT Cube Counting (`cube_counting`)
/// figures and consecutive multi-part question batches.
class CubeCountingGenerator {
  static const Uuid _uuid = Uuid();

  /// Verified classic 3×3 fallback figure (14 cubes, 0-occlusion, all 6
  /// painted-side buckets 0..5 represented: `{0:1, 1:2, 2:2, 3:7, 4:1, 5:1}`).
  static const List<List<int>> _fallbackFigure = [
    [4, 2, 1],
    [2, 2, 1],
    [1, 1, 0],
  ];

  /// Generates a single valid, visually unambiguous DAT-style cube stack.
  static List<List<int>> generateFigure({
    required Random rng,
    int? width,
    int? depth,
    int maxHeight = 4,
    int minCubes = 10,
    int maxCubes = 22,
    int minBuckets = 3,
  }) {
    const maxAttempts = 250;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final (w, d) = _pickDimensions(rng, width: width, depth: depth);
      final targetCubes = minCubes + rng.nextInt(max(1, maxCubes - minCubes + 1));
      final capHeight = maxHeight <= 3 ? maxHeight : (rng.nextInt(3) == 0 ? 4 : 3);
      final style = rng.nextInt(3);

      final raw = switch (style) {
        0 => _buildSteppedTower(rng, w, d, capHeight, targetCubes),
        1 => _buildTerracedL(rng, w, d, capHeight, targetCubes),
        _ => _buildClusteredSkyline(rng, w, d, capHeight, targetCubes),
      };

      final candidate = _trimHeights(raw);
      if (candidate.isEmpty) continue;

      final total = _totalCubesOf(candidate);
      if (total < minCubes || total > maxCubes) continue;
      if (!_hasHeightVariety(candidate)) continue;
      if (!_hasReadableFrontSteps(candidate)) continue;
      if (!hasUnambiguousTopVisibility(candidate)) continue;

      final counts = countPaintedSides(candidate);
      final nonZeroBuckets = counts.values.where((c) => c >= 1).length;
      if (nonZeroBuckets < minBuckets) continue;

      return candidate;
    }

    return [for (final row in _fallbackFigure) [...row]];
  }

  /// Generates [count] Cube Counting questions grouped into consecutive
  /// multi-part figures of up to [partsPerFigure] parts each.
  ///
  /// Every part of a figure asks for a distinct `targetSides` whose exact count
  /// is at least `1` (never asking a question whose answer is `0`).
  static List<Question> generateBatch({
    required int count,
    Random? rng,
    int partsPerFigure = 3,
  }) {
    if (count <= 0) return const [];
    final random = rng ?? Random();
    final safeParts = max(1, min(partsPerFigure, 6));

    final questions = <Question>[];
    var figureIndex = 0;

    while (questions.length < count) {
      figureIndex++;
      final remaining = count - questions.length;
      final partsForFigure = min(safeParts, remaining);
      final minBuckets = max(3, partsForFigure);

      final heights = generateFigure(
        rng: random,
        minBuckets: minBuckets,
      );
      final counts = countPaintedSides(heights);
      final totalCubes = _totalCubesOf(heights);

      final eligibleSides = [
        for (var s = 0; s <= 5; s++)
          if (counts[s]! >= 1) s,
      ]..shuffle(random);

      final selectedTargets = eligibleSides.take(partsForFigure).toList();
      final figureId = _uuid.v4();
      final difficulty = totalCubes <= 13
          ? 1
          : totalCubes <= 17
              ? 2
              : 3;

      final tally = [
        for (var s = 0; s <= 5; s++)
          if (counts[s]! > 0)
            '$s ${s == 1 ? 'side' : 'sides'}: ${counts[s]}',
      ].join(', ');

      for (var i = 0; i < selectedTargets.length; i++) {
        final partIndex = i + 1;
        final targetSides = selectedTargets[i];
        final correctCount = counts[targetSides]!;

        final offset = random.nextInt(5);
        final start = max(0, correctCount - offset);
        final choices = [for (var c = 0; c < 5; c++) start + c];
        final correctIndex = choices.indexOf(correctCount);

        final cubeWord = correctCount == 1 ? 'cube has' : 'cubes have';
        final sideWord = targetSides == 1 ? 'painted side' : 'painted sides';
        final explanation =
            '$correctCount $cubeWord $targetSides $sideWord '
            '($totalCubes total cubes). Tally: $tally.';

        questions.add(
          Question(
            id: 'cc-$figureId-p$partIndex',
            type: 'cube_counting',
            difficulty: difficulty,
            tags: const ['cube_counting', 'pat'],
            explanation: explanation,
            payload: CubeCountingPayload(
              heights: [for (final row in heights) [...row]],
              targetSides: targetSides,
              choices: choices,
              correctIndex: correctIndex,
              figureIndex: figureIndex,
              partIndex: partIndex,
              partCount: selectedTargets.length,
              totalCubes: totalCubes,
              countsBySides: Map<int, int>.from(counts),
            ),
          ),
        );
      }
    }

    return questions;
  }

  static (int, int) _pickDimensions(Random rng, {int? width, int? depth}) {
    if (width != null && depth != null) return (width, depth);
    const presets = [(3, 3), (3, 4), (4, 3), (4, 4)];
    final (pw, pd) = presets[rng.nextInt(presets.length)];
    return (width ?? pw, depth ?? pd);
  }

  /// Back-weighted stepped tower / terrace with optional lone 5-painted peak.
  static List<List<int>> _buildSteppedTower(
    Random rng,
    int w,
    int d,
    int maxHeight,
    int targetCubes,
  ) {
    final cells = _growConnectedFootprint(
      rng,
      w,
      d,
      minCells: max(5, (w * d * 0.55).round()),
      maxCells: max(6, w * d - 2),
      seedBackCorner: true,
    );
    final grid = _emptyGrid(w, d);
    var total = 0;
    for (final (x, y) in cells) {
      grid[x][y] = 1;
      total++;
    }

    final backCandidates = [...cells]
      ..sort((a, b) => (a.$1 + a.$2).compareTo(b.$1 + b.$2));

    var guard = 0;
    while (total < targetCubes && guard < 120) {
      guard++;
      final limit = max(1, (backCandidates.length * 0.7).ceil());
      final idx = rng.nextInt(rng.nextBool() ? limit : backCandidates.length);
      final (x, y) = backCandidates[idx];
      if (grid[x][y] >= maxHeight) continue;
      // Avoid creating tall walls in front of empty-topped shorter neighbors.
      if (x > 0 && grid[x - 1][y] > 0 && grid[x][y] + 1 > grid[x - 1][y] + 1) {
        continue;
      }
      if (y > 0 && grid[x][y - 1] > 0 && grid[x][y] + 1 > grid[x][y - 1] + 1) {
        continue;
      }
      grid[x][y]++;
      total++;
    }
    return grid;
  }

  /// L-shaped or terraced ridge with lower adjacent wings.
  static List<List<int>> _buildTerracedL(
    Random rng,
    int w,
    int d,
    int maxHeight,
    int targetCubes,
  ) {
    final grid = _emptyGrid(w, d);
    final ridgeX = rng.nextBool();
    var total = 0;

    // Seed an L-shaped backbone along the back edges (x == 0 and y == 0).
    for (var x = 0; x < w; x++) {
      grid[x][0] = 1;
      total++;
    }
    for (var y = 1; y < d; y++) {
      grid[0][y] = 1;
      total++;
    }

    // Add a few inner terrace cells connected orthogonally.
    final extras = rng.nextInt(max(1, (w - 1) * (d - 1))) + 1;
    final candidates = <(int, int)>[];
    for (var x = 1; x < w; x++) {
      for (var y = 1; y < d; y++) {
        candidates.add((x, y));
      }
    }
    candidates.shuffle(rng);
    for (final (x, y) in candidates.take(extras)) {
      if (total >= targetCubes) break;
      if ((x > 0 && grid[x - 1][y] > 0) || (y > 0 && grid[x][y - 1] > 0)) {
        grid[x][y] = 1;
        total++;
      }
    }

    // Raise ridge heights.
    final occupied = <(int, int)>[
      for (var x = 0; x < w; x++)
        for (var y = 0; y < d; y++)
          if (grid[x][y] > 0) (x, y),
    ];

    var guard = 0;
    while (total < targetCubes && guard < 120) {
      guard++;
      final (x, y) = occupied[rng.nextInt(occupied.length)];
      final onRidge = ridgeX ? x == 0 : y == 0;
      if (!onRidge && rng.nextInt(3) != 0) continue;
      if (grid[x][y] >= maxHeight) continue;
      if (x > 0 && grid[x - 1][y] > 0 && grid[x][y] + 1 > grid[x - 1][y] + 1) {
        continue;
      }
      if (y > 0 && grid[x][y - 1] > 0 && grid[x][y] + 1 > grid[x][y - 1] + 1) {
        continue;
      }
      grid[x][y]++;
      total++;
    }
    return grid;
  }

  /// Random connected footprint raised into varied towers and plateaus.
  static List<List<int>> _buildClusteredSkyline(
    Random rng,
    int w,
    int d,
    int maxHeight,
    int targetCubes,
  ) {
    final cells = _growConnectedFootprint(
      rng,
      w,
      d,
      minCells: max(5, (w * d * 0.5).round()),
      maxCells: max(6, w * d - 1),
      seedBackCorner: false,
    );
    final grid = _emptyGrid(w, d);
    var total = 0;
    for (final (x, y) in cells) {
      grid[x][y] = 1;
      total++;
    }

    var guard = 0;
    while (total < targetCubes && guard < 150) {
      guard++;
      final (x, y) = cells[rng.nextInt(cells.length)];
      if (grid[x][y] >= maxHeight) continue;
      // Favor raising cells without making front neighbors overly tall.
      if (x > 0 && grid[x - 1][y] > 0 && grid[x][y] + 1 > grid[x - 1][y] + 1) {
        continue;
      }
      if (y > 0 && grid[x][y - 1] > 0 && grid[x][y] + 1 > grid[x][y - 1] + 1) {
        continue;
      }
      grid[x][y]++;
      total++;
    }
    return grid;
  }

  static List<(int, int)> _growConnectedFootprint(
    Random rng,
    int w,
    int d, {
    required int minCells,
    required int maxCells,
    required bool seedBackCorner,
  }) {
    final desired = minCells + rng.nextInt(max(1, maxCells - minCells + 1));
    final startX = seedBackCorner ? 0 : rng.nextInt(min(2, w));
    final startY = seedBackCorner ? 0 : rng.nextInt(min(2, d));

    final selected = <(int, int)>{(startX, startY)};
    final frontier = <(int, int)>[];

    void addNeighbors(int x, int y) {
      const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];
      for (final (dx, dy) in dirs) {
        final nx = x + dx;
        final ny = y + dy;
        if (nx < 0 || nx >= w || ny < 0 || ny >= d) continue;
        final p = (nx, ny);
        if (!selected.contains(p) && !frontier.contains(p)) {
          frontier.add(p);
        }
      }
    }

    addNeighbors(startX, startY);
    while (selected.length < desired && frontier.isNotEmpty) {
      final idx = rng.nextInt(frontier.length);
      final next = frontier.removeAt(idx);
      selected.add(next);
      addNeighbors(next.$1, next.$2);
    }
    return selected.toList();
  }

  static List<List<int>> _emptyGrid(int w, int d) =>
      List.generate(w, (_) => List.filled(d, 0));

  static List<List<int>> _trimHeights(List<List<int>> grid) {
    if (grid.isEmpty) return const [];
    final w = grid.length;
    final d = grid[0].length;
    var minX = w, maxX = -1, minY = d, maxY = -1;

    for (var x = 0; x < w; x++) {
      for (var y = 0; y < d; y++) {
        if (grid[x][y] > 0) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < minX || maxY < minY) return const [];

    return [
      for (var x = minX; x <= maxX; x++)
        [for (var y = minY; y <= maxY; y++) grid[x][y]],
    ];
  }

  static int _totalCubesOf(List<List<int>> heights) {
    var total = 0;
    for (final col in heights) {
      for (final h in col) {
        total += h;
      }
    }
    return total;
  }

  static bool _hasHeightVariety(List<List<int>> heights) {
    final distinctHeights = <int>{};
    var maxH = 0;
    for (final col in heights) {
      for (final h in col) {
        if (h > 0) {
          distinctHeights.add(h);
          if (h > maxH) maxH = h;
        }
      }
    }
    return maxH >= 2 && distinctHeights.length >= 2;
  }

  /// Extra visual readability filter for generated figures: ensures no front
  /// neighbor rises 2+ cubes above an immediately adjacent cell behind it.
  static bool _hasReadableFrontSteps(List<List<int>> heights) {
    final w = heights.length;
    for (var x = 0; x < w; x++) {
      for (var y = 0; y < heights[x].length; y++) {
        final h = heights[x][y];
        if (h <= 0) continue;
        if (x + 1 < w && y < heights[x + 1].length && heights[x + 1][y] > h + 1) {
          return false;
        }
        if (y + 1 < heights[x].length && heights[x][y + 1] > h + 1) {
          return false;
        }
      }
    }
    return true;
  }
}
