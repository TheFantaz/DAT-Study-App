import 'dart:collection';
import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../models/question.dart';

/// Tightly trims empty (`0`) outer rows and columns from a binary 2D [grid].
///
/// Returns an empty list if [grid] has no occupied (`!= 0`) cells.
List<List<int>> trimGrid(List<List<int>> grid) {
  if (grid.isEmpty) return const [];

  var minRow = grid.length;
  var maxRow = -1;
  var minCol = -1;
  var maxCol = -1;

  for (var r = 0; r < grid.length; r++) {
    final row = grid[r];
    for (var c = 0; c < row.length; c++) {
      if (row[c] != 0) {
        if (r < minRow) minRow = r;
        if (r > maxRow) maxRow = r;
        if (minCol == -1 || c < minCol) minCol = c;
        if (c > maxCol) maxCol = c;
      }
    }
  }

  if (maxRow < minRow || minCol < 0) return const [];

  return [
    for (var r = minRow; r <= maxRow; r++)
      [
        for (var c = minCol; c <= maxCol; c++)
          c < grid[r].length && grid[r][c] != 0 ? 1 : 0,
      ],
  ];
}

/// Projects [voxels] orthographically along [axis] (`'x'`, `'y'`, or `'z'`),
/// returning a tightly trimmed binary (`0`/`1`) 2D silhouette grid.
///
/// Axis conventions match the isometric viewer:
/// - `'x'`: rows = `z` (high `z` at row `0`), cols = `y` (`1` iff `∃ x`).
/// - `'y'`: rows = `z` (high `z` at row `0`), cols = `x` (`1` iff `∃ y`).
/// - `'z'`: rows = `y` (low `y` at row `0`), cols = `x` (`1` iff `∃ z`).
List<List<int>> projectSilhouette(List<List<int>> voxels, String axis) {
  if (axis != 'x' && axis != 'y' && axis != 'z') {
    throw ArgumentError.value(axis, 'axis', "Must be 'x', 'y', or 'z'");
  }
  if (voxels.isEmpty) return const [];

  var minX = voxels.first[0];
  var maxX = minX;
  var minY = voxels.first[1];
  var maxY = minY;
  var minZ = voxels.first[2];
  var maxZ = minZ;

  for (final v in voxels) {
    if (v[0] < minX) minX = v[0];
    if (v[0] > maxX) maxX = v[0];
    if (v[1] < minY) minY = v[1];
    if (v[1] > maxY) maxY = v[1];
    if (v[2] < minZ) minZ = v[2];
    if (v[2] > maxZ) maxZ = v[2];
  }

  final int rows;
  final int cols;
  switch (axis) {
    case 'x':
      rows = maxZ - minZ + 1;
      cols = maxY - minY + 1;
    case 'y':
      rows = maxZ - minZ + 1;
      cols = maxX - minX + 1;
    default:
      rows = maxY - minY + 1;
      cols = maxX - minX + 1;
  }

  final grid = List.generate(rows, (_) => List<int>.filled(cols, 0));
  for (final v in voxels) {
    final x = v[0];
    final y = v[1];
    final z = v[2];
    switch (axis) {
      case 'x':
        grid[maxZ - z][y - minY] = 1;
      case 'y':
        grid[maxZ - z][x - minX] = 1;
      default:
        grid[y - minY][x - minX] = 1;
    }
  }

  return trimGrid(grid);
}

/// Encodes a trimmed binary 2D grid as an unambiguous string key.
String silhouetteKey(List<List<int>> grid) {
  final trimmed = trimGrid(grid);
  if (trimmed.isEmpty) return '';
  final buf = StringBuffer();
  for (var r = 0; r < trimmed.length; r++) {
    if (r > 0) buf.write('/');
    final row = trimmed[r];
    for (var c = 0; c < row.length; c++) {
      buf.write(row[c] != 0 ? '1' : '0');
    }
  }
  return buf.toString();
}

/// Rotates a 2D grid 90° clockwise.
List<List<int>> rotateGridCW(List<List<int>> grid) {
  if (grid.isEmpty || grid.first.isEmpty) return const [];
  final rows = grid.length;
  final cols = grid.first.length;
  return [
    for (var c = 0; c < cols; c++)
      [
        for (var r = rows - 1; r >= 0; r--) grid[r][c],
      ],
  ];
}

/// Horizontally mirrors a 2D grid (left ↔ right).
List<List<int>> flipGridHorizontal(List<List<int>> grid) {
  if (grid.isEmpty) return const [];
  return [
    for (final row in grid) [for (var c = row.length - 1; c >= 0; c--) row[c]],
  ];
}

/// Returns the 8 `D4` dihedral symmetries (4 rotations × original/mirrored)
/// of tightly trimmed [grid].
List<List<List<int>>> d4Transforms(List<List<int>> grid) {
  final base = trimGrid(grid);
  if (base.isEmpty) return const [];

  final results = <List<List<int>>>[];
  var current = base;
  for (var i = 0; i < 4; i++) {
    results.add(current);
    results.add(flipGridHorizontal(current));
    current = rotateGridCW(current);
  }
  return results;
}

/// Canonical `D4`-invariant string key for [grid] (lexicographically smallest
/// encoding across all 8 rotations/reflections).
String canonicalSilhouetteKey(List<List<int>> grid) {
  final transforms = d4Transforms(grid);
  if (transforms.isEmpty) return '';
  var best = silhouetteKey(transforms.first);
  for (var i = 1; i < transforms.length; i++) {
    final k = silhouetteKey(transforms[i]);
    if (k.compareTo(best) < 0) best = k;
  }
  return best;
}

/// Returns the set of valid silhouette keys for ALL 6 faces × 4 in-plane
/// rotations (all 8 `D4` symmetries of each of the 3 principal axis
/// projections `'x'`, `'y'`, `'z'`).
///
/// Works with both [silhouetteKey] and [canonicalSilhouetteKey].
Set<String> allValidSilhouetteKeys(List<List<int>> voxels) {
  final keys = <String>{};
  if (voxels.isEmpty) return keys;
  for (final axis in const ['x', 'y', 'z']) {
    final proj = projectSilhouette(voxels, axis);
    for (final t in d4Transforms(proj)) {
      keys.add(silhouetteKey(t));
    }
  }
  return keys;
}

/// Returns `true` iff [grid] is non-empty, rectangular, binary (`0`/`1`), has
/// a single 4-connected foreground (`1`) component, and has no enclosed
/// background (`0`) holes (every `0` reaches the outer padded boundary via a
/// 4-connected `0` path).
bool isConnectedAndHoleFree(List<List<int>> grid) {
  if (grid.isEmpty) return false;
  final rows = grid.length;
  final cols = grid.first.length;
  if (cols == 0) return false;

  var fgCount = 0;
  (int, int)? fgStart;

  for (var r = 0; r < rows; r++) {
    final row = grid[r];
    if (row.length != cols) return false;
    for (var c = 0; c < cols; c++) {
      final v = row[c];
      if (v != 0 && v != 1) return false;
      if (v == 1) {
        fgCount++;
        fgStart ??= (r, c);
      }
    }
  }

  if (fgCount == 0 || fgStart == null) return false;

  const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];

  // 1. Check 4-connectivity of foreground (1s).
  final fgVisited = <int>{fgStart.$1 * cols + fgStart.$2};
  final fgQueue = Queue<(int, int)>()..add(fgStart);
  while (fgQueue.isNotEmpty) {
    final (r, c) = fgQueue.removeFirst();
    for (final (dr, dc) in dirs) {
      final nr = r + dr;
      final nc = c + dc;
      if (nr < 0 || nr >= rows || nc < 0 || nc >= cols) continue;
      if (grid[nr][nc] != 1) continue;
      final key = nr * cols + nc;
      if (fgVisited.add(key)) {
        fgQueue.add((nr, nc));
      }
    }
  }
  if (fgVisited.length != fgCount) return false;

  // 2. Flood-fill background (0s) on a 1-cell padded grid from (0, 0).
  final pRows = rows + 2;
  final pCols = cols + 2;
  final bgTotal = pRows * pCols - fgCount;
  final bgVisited = <int>{0};
  final bgQueue = Queue<(int, int)>()..add((0, 0));
  while (bgQueue.isNotEmpty) {
    final (pr, pc) = bgQueue.removeFirst();
    for (final (dr, dc) in dirs) {
      final npr = pr + dr;
      final npc = pc + dc;
      if (npr < 0 || npr >= pRows || npc < 0 || npc >= pCols) continue;
      final gr = npr - 1;
      final gc = npc - 1;
      final isForeground =
          gr >= 0 && gr < rows && gc >= 0 && gc < cols && grid[gr][gc] == 1;
      if (isForeground) continue;
      final key = npr * pCols + npc;
      if (bgVisited.add(key)) {
        bgQueue.add((npr, npc));
      }
    }
  }

  return bgVisited.length == bgTotal;
}

/// Returns `true` iff [grid] is non-empty and every cell of its trimmed
/// bounding box is `1`.
bool isRectangularSilhouette(List<List<int>> grid) {
  final trimmed = trimGrid(grid);
  if (trimmed.isEmpty) return false;
  for (final row in trimmed) {
    for (final cell in row) {
      if (cell == 0) return false;
    }
  }
  return true;
}

/// Fraction of cells set to `1` inside tightly trimmed [grid] (`0.0` if empty).
double silhouetteFillRatio(List<List<int>> grid) {
  final trimmed = trimGrid(grid);
  if (trimmed.isEmpty) return 0.0;
  final total = trimmed.length * trimmed.first.length;
  var ones = 0;
  for (final row in trimmed) {
    for (final cell in row) {
      if (cell != 0) ones++;
    }
  }
  return ones / total;
}

/// Counts the orthogonal boundary corners of the foreground polygon of [grid].
///
/// A plain filled rectangle has `4` corners, an L-shape has `6`, and stepped
/// or notched profiles have `8` or more.
int silhouetteCornerCount(List<List<int>> grid) {
  final trimmed = trimGrid(grid);
  if (trimmed.isEmpty) return 0;
  final rows = trimmed.length;
  final cols = trimmed.first.length;

  int cellAt(int r, int c) {
    if (r < 0 || r >= rows || c < 0 || c >= cols) return 0;
    return trimmed[r][c] != 0 ? 1 : 0;
  }

  var corners = 0;
  for (var vr = 0; vr <= rows; vr++) {
    for (var vc = 0; vc <= cols; vc++) {
      final tl = cellAt(vr - 1, vc - 1);
      final tr = cellAt(vr - 1, vc);
      final bl = cellAt(vr, vc - 1);
      final br = cellAt(vr, vc);
      final sum = tl + tr + bl + br;
      if (sum == 1 || sum == 3) {
        corners++;
      } else if (sum == 2 && ((tl == 1 && br == 1) || (tr == 1 && bl == 1))) {
        corners += 2;
      }
    }
  }
  return corners;
}

/// Returns `true` iff [voxels] is a non-empty list of unique `[x, y, z]`
/// integer triples forming a single 6-connected orthogonal component.
bool isSingleComponent6Connected(List<List<int>> voxels) {
  if (voxels.isEmpty) return false;

  final set = <(int, int, int)>{};
  for (final v in voxels) {
    if (v.length != 3) return false;
    if (!set.add((v[0], v[1], v[2]))) return false;
  }

  final start = set.first;
  final visited = <(int, int, int)>{start};
  final queue = Queue<(int, int, int)>()..add(start);
  const dirs = [
    (1, 0, 0),
    (-1, 0, 0),
    (0, 1, 0),
    (0, -1, 0),
    (0, 0, 1),
    (0, 0, -1),
  ];

  while (queue.isNotEmpty) {
    final (x, y, z) = queue.removeFirst();
    for (final (dx, dy, dz) in dirs) {
      final n = (x + dx, y + dy, z + dz);
      if (set.contains(n) && visited.add(n)) {
        queue.add(n);
      }
    }
  }

  return visited.length == set.length;
}

/// Verifies that a solid inside `[0, sizeX) × [0, sizeY) × [0, sizeZ)` has no
/// ambiguous hidden back pocket or invisible cave when viewed orthographically
/// from `(+1, +1, +1)` toward `(0, 0, 0)`.
///
/// Rejects any empty voxel `(x, y, z)` inside the bounding box if:
/// 1. All 3 visible-side neighbors `(x + 1, y, z)`, `(x, y + 1, z)`, and
///    `(x, y, z + 1)` are occupied (completely occluded corner/internal cave).
/// 2. Its `(+1, +1, +1)` camera ray hits an occupied voxel `(x + t, y + t, z + t)`
///    for some integer `t >= 1` AND filling `(x, y, z)` would change any of the
///    3 principal axis silhouettes (`'x'`, `'y'`, or `'z'`).
bool hasNoHiddenBackPocket(
  List<List<int>> voxels,
  int sizeX,
  int sizeY,
  int sizeZ,
) {
  if (voxels.isEmpty || sizeX <= 0 || sizeY <= 0 || sizeZ <= 0) return false;

  final occupied = <(int, int, int)>{};
  final hasLineYZ = List.generate(
    sizeY,
    (_) => List<bool>.filled(sizeZ, false),
  );
  final hasLineXZ = List.generate(
    sizeX,
    (_) => List<bool>.filled(sizeZ, false),
  );
  final hasLineXY = List.generate(
    sizeX,
    (_) => List<bool>.filled(sizeY, false),
  );

  for (final v in voxels) {
    if (v.length != 3) return false;
    final x = v[0];
    final y = v[1];
    final z = v[2];
    if (x < 0 || x >= sizeX || y < 0 || y >= sizeY || z < 0 || z >= sizeZ) {
      return false;
    }
    occupied.add((x, y, z));
    hasLineYZ[y][z] = true;
    hasLineXZ[x][z] = true;
    hasLineXY[x][y] = true;
  }

  for (var x = 0; x < sizeX; x++) {
    for (var y = 0; y < sizeY; y++) {
      for (var z = 0; z < sizeZ; z++) {
        if (occupied.contains((x, y, z))) continue;

        // 1. Sealed on all 3 camera-facing sides.
        if (occupied.contains((x + 1, y, z)) &&
            occupied.contains((x, y + 1, z)) &&
            occupied.contains((x, y, z + 1))) {
          return false;
        }

        // 2. Occluded along (+1, +1, +1) ray AND affects at least one axis silhouette.
        var rayBlocked = false;
        for (var t = 1; x + t < sizeX && y + t < sizeY && z + t < sizeZ; t++) {
          if (occupied.contains((x + t, y + t, z + t))) {
            rayBlocked = true;
            break;
          }
        }
        if (rayBlocked) {
          final changesSilhouette =
              !hasLineYZ[y][z] || !hasLineXZ[x][z] || !hasLineXY[x][y];
          if (changesSilhouette) return false;
        }
      }
    }
  }

  return true;
}

/// Procedurally generates authentic, PATBooster-complexity DAT PAT Keyhole
/// (Apertures) questions, including occasional proportional scale-trap
/// distractors via [KeyholePayload.choiceScales].
class KeyholeGenerator {
  static const Uuid _uuid = Uuid();
  static const int _maxDistractorDim = 7;
  static const int _maxAttempts = 300;
  static const List<double> _trapScales = [0.68, 0.70, 0.72, 0.74];

  /// Verified complex `5 × 4 × 3` stepped/notched fallback solid (30 voxels):
  /// zero hidden pockets, crisp multi-step silhouettes on all 3 axes (`'x'`:
  /// 6 corners, `'y'`: 10 corners, `'z'`: 8 corners).
  static const List<List<int>> _fallbackVoxels = [
    // z = 0 notched base plate (17 voxels)
    [0, 0, 0],
    [0, 1, 0],
    [0, 2, 0],
    [0, 3, 0],
    [1, 0, 0],
    [1, 1, 0],
    [1, 2, 0],
    [1, 3, 0],
    [2, 0, 0],
    [2, 1, 0],
    [2, 2, 0],
    [2, 3, 0],
    [3, 0, 0],
    [3, 1, 0],
    [3, 2, 0],
    [4, 0, 0],
    [4, 1, 0],
    // z = 1 asymmetric stepped riser + offset front-right step (10 voxels)
    [0, 0, 1],
    [0, 1, 1],
    [0, 2, 1],
    [0, 3, 1],
    [1, 0, 1],
    [1, 1, 1],
    [1, 2, 1],
    [2, 0, 1],
    [2, 1, 1],
    [4, 0, 1],
    // z = 2 upper back-corner tower (3 voxels)
    [0, 0, 2],
    [0, 1, 2],
    [1, 0, 2],
  ];

  /// Generates a single valid, unambiguous DAT Keyhole question.
  static Question generate({required Random rng, String? id}) {
    final questionId = id ?? 'kh-${_uuid.v4()}';
    final wantScaleTrap = rng.nextDouble() < 0.38;

    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      final family = rng.nextInt(4);
      final raw = switch (family) {
        0 => _buildNotchedPlateWithSuperstructure(rng),
        1 => _buildChanneledBaseWithRidge(rng),
        2 => _buildSerratedBracketWithSpine(rng),
        _ => _buildTripleTierTerrace(rng),
      };

      final normalized = _normalizeVoxels(raw);
      if (normalized == null) continue;
      final (voxels, sizeX, sizeY, sizeZ) = normalized;

      final question = _tryBuildQuestion(
        questionId: questionId,
        voxels: voxels,
        sizeX: sizeX,
        sizeY: sizeY,
        sizeZ: sizeZ,
        rng: rng,
        wantScaleTrap: wantScaleTrap,
        difficulty: _difficultyFor(family, voxels.length, wantScaleTrap),
      );
      if (question != null) return question;
    }

    // Guaranteed verified complex 5×4×3 fallback.
    final fallbackNorm = _normalizeVoxels(_fallbackVoxels)!;
    return _tryBuildQuestion(
      questionId: questionId,
      voxels: fallbackNorm.$1,
      sizeX: fallbackNorm.$2,
      sizeY: fallbackNorm.$3,
      sizeZ: fallbackNorm.$4,
      rng: rng,
      wantScaleTrap: wantScaleTrap,
      difficulty: 2,
    )!;
  }

  /// Generates [count] Keyhole questions, avoiding identical voxel solids
  /// back-to-back where possible.
  static List<Question> generateBatch({required int count, Random? rng}) {
    final random = rng ?? Random();
    final questions = <Question>[];
    String? prevSig;

    for (var i = 0; i < count; i++) {
      Question? q;
      String sig = '';
      for (var tries = 0; tries < 8; tries++) {
        final candidate = generate(rng: random);
        final payload = candidate.payload as KeyholePayload;
        sig = '${payload.sizeX}x${payload.sizeY}x${payload.sizeZ}:'
            '${payload.voxels.map((v) => '${v[0]}${v[1]}${v[2]}').join(',')}';
        q = candidate;
        if (sig != prevSig) break;
      }
      prevSig = sig;
      questions.add(q!);
    }

    return questions;
  }

  static Question? _tryBuildQuestion({
    required String questionId,
    required List<List<int>> voxels,
    required int sizeX,
    required int sizeY,
    required int sizeZ,
    required Random rng,
    required bool wantScaleTrap,
    required int difficulty,
  }) {
    if (sizeX < 4 || sizeX > 6 || sizeY < 4 || sizeY > 6 || sizeZ < 3 || sizeZ > 4) {
      return null;
    }
    if (voxels.length < 18 || voxels.length > 55) return null;
    if (sizeX == sizeY && sizeY == sizeZ) return null;
    if (!isSingleComponent6Connected(voxels)) return null;
    if (!hasNoHiddenBackPocket(voxels, sizeX, sizeY, sizeZ)) return null;

    final projections = <String, List<List<int>>>{};
    final richAxes = <String>[];
    final validNonRectAxes = <String>[];

    for (final axis in const ['x', 'y', 'z']) {
      final proj = projectSilhouette(voxels, axis);
      if (!isConnectedAndHoleFree(proj)) return null;
      projections[axis] = proj;

      final corners = silhouetteCornerCount(proj);
      final fill = silhouetteFillRatio(proj);
      if (corners >= 6 && fill < 0.90) {
        validNonRectAxes.add(axis);
        if (corners >= 8) {
          richAxes.add(axis);
        }
      }
    }
    if (validNonRectAxes.isEmpty) return null;

    final targetPool = richAxes.isNotEmpty ? richAxes : validNonRectAxes;
    final targetAxis = targetPool[rng.nextInt(targetPool.length)];
    final baseCorrect = projections[targetAxis]!;
    final validKeys = allValidSilhouetteKeys(voxels);

    // Apply random D4 rotation/mirror to the correct choice.
    final correctTransforms = d4Transforms(baseCorrect);
    final chosenTransformIndex = rng.nextInt(correctTransforms.length);
    final correctChoice = correctTransforms[chosenTransformIndex];

    // Optionally craft 1 proportional scale-trap distractor.
    _ScaleTrap? trap;
    if (wantScaleTrap) {
      trap = _pickScaleTrap(
        targetAxis: targetAxis,
        baseCorrect: baseCorrect,
        projections: projections,
        rng: rng,
      );
    }

    final normalTargetCount = trap != null ? 3 : 4;
    final normalDistractors = _buildDistractors(
      baseCorrect: baseCorrect,
      projections: projections,
      targetAxis: targetAxis,
      validKeys: validKeys,
      count: normalTargetCount,
      rng: rng,
    );
    if (normalDistractors.length != normalTargetCount) return null;

    // Guarantee a 1.0× visual ruler choice exists >= trap's max extent.
    if (trap != null) {
      final trapMax = max(trap.grid.length, trap.grid.first.length);
      var hasRuler = max(correctChoice.length, correctChoice.first.length) >= trapMax;
      if (!hasRuler) {
        for (final d in normalDistractors) {
          if (max(d.length, d.first.length) >= trapMax) {
            hasRuler = true;
            break;
          }
        }
      }
      if (!hasRuler) {
        // Drop the trap and top up with a 4th normal 1.0× distractor.
        trap = null;
        final extra = _buildDistractors(
          baseCorrect: baseCorrect,
          projections: projections,
          targetAxis: targetAxis,
          validKeys: validKeys,
          count: 4,
          rng: rng,
        );
        if (extra.length != 4) return null;
        normalDistractors
          ..clear()
          ..addAll(extra);
      }
    }

    // Build tagged entries so shuffle keeps exact grid/scale/role mapping.
    final entries = <({List<List<int>> grid, double scale, bool isCorrect, bool isTrap})>[
      (grid: correctChoice, scale: 1.0, isCorrect: true, isTrap: false),
      for (final d in normalDistractors)
        (grid: d, scale: 1.0, isCorrect: false, isTrap: false),
      if (trap != null)
        (grid: trap.grid, scale: trap.scale, isCorrect: false, isTrap: true),
    ]..shuffle(rng);

    final choices = [for (final e in entries) e.grid];
    final correctIndex = entries.indexWhere((e) => e.isCorrect);
    final trapIndex = entries.indexWhere((e) => e.isTrap);
    final choiceScales = trap != null ? [for (final e in entries) e.scale] : null;

    final label = String.fromCharCode(65 + correctIndex);
    final trapLabel = trapIndex >= 0 ? String.fromCharCode(65 + trapIndex) : null;
    final explanation = _buildExplanation(
      label: label,
      targetAxis: targetAxis,
      sizeX: sizeX,
      sizeY: sizeY,
      sizeZ: sizeZ,
      rows: correctChoice.length,
      cols: correctChoice.first.length,
      transformed: chosenTransformIndex != 0,
      trapLabel: trapLabel,
      trapAxis: trap?.axis,
      trapScale: trap?.scale,
      trapIsRect: trap?.isRectangular ?? false,
    );

    return Question(
      id: questionId,
      type: 'keyhole',
      difficulty: difficulty,
      tags: [
        'keyhole',
        'apertures',
        'spatial',
        if (trap != null) 'scale_trap',
      ],
      explanation: explanation,
      payload: KeyholePayload(
        sizeX: sizeX,
        sizeY: sizeY,
        sizeZ: sizeZ,
        voxels: voxels,
        targetAxis: targetAxis,
        choices: choices,
        correctIndex: correctIndex,
        choiceScales: choiceScales,
      ),
    );
  }

  static _ScaleTrap? _pickScaleTrap({
    required String targetAxis,
    required List<List<int>> baseCorrect,
    required Map<String, List<List<int>>> projections,
    required Random rng,
  }) {
    final otherAxes = [
      for (final a in const ['x', 'y', 'z'])
        if (a != targetAxis) a,
    ]..shuffle(rng);

    final targetCanon = canonicalSilhouetteKey(baseCorrect);

    // 1. Prefer a clean rectangular/square valid silhouette from another axis.
    for (final a in otherAxes) {
      final proj = projections[a]!;
      if (isRectangularSilhouette(proj)) {
        final transforms = d4Transforms(proj);
        return _ScaleTrap(
          axis: a,
          grid: transforms[rng.nextInt(transforms.length)],
          scale: _trapScales[rng.nextInt(_trapScales.length)],
          isRectangular: true,
        );
      }
    }

    // 2. Otherwise pick another valid axis with a distinct silhouette.
    for (final a in otherAxes) {
      final proj = projections[a]!;
      if (canonicalSilhouetteKey(proj) != targetCanon) {
        final transforms = d4Transforms(proj);
        return _ScaleTrap(
          axis: a,
          grid: transforms[rng.nextInt(transforms.length)],
          scale: _trapScales[rng.nextInt(_trapScales.length)],
          isRectangular: false,
        );
      }
    }

    // 3. Fallback: targetAxis itself at reduced scale.
    final transforms = d4Transforms(baseCorrect);
    return _ScaleTrap(
      axis: targetAxis,
      grid: transforms[rng.nextInt(transforms.length)],
      scale: _trapScales[rng.nextInt(_trapScales.length)],
      isRectangular: false,
    );
  }

  static int _difficultyFor(int family, int voxelCount, bool hasScaleTrap) {
    if (hasScaleTrap && voxelCount >= 26) return 3;
    if (family == 3 && voxelCount <= 28) return 2;
    if (voxelCount >= 32 || family == 1) return 3;
    return 2;
  }

  static String _axisLabel(String axis) => switch (axis) {
        'x' => 'right-front (x-axis)',
        'y' => 'left-front (y-axis)',
        _ => 'top-down (z-axis)',
      };

  static String _buildExplanation({
    required String label,
    required String targetAxis,
    required int sizeX,
    required int sizeY,
    required int sizeZ,
    required int rows,
    required int cols,
    required bool transformed,
    String? trapLabel,
    String? trapAxis,
    double? trapScale,
    bool trapIsRect = false,
  }) {
    final planeDesc = switch (targetAxis) {
      'x' => 'depth × height = $sizeY × $sizeZ',
      'y' => 'width × height = $sizeX × $sizeZ',
      _ => 'width × depth = $sizeX × $sizeY',
    };
    final rotNote = transformed
        ? ' after rotating or flipping it for entry from the opposite face'
        : '';
    final trapNote = (trapLabel != null && trapAxis != null && trapScale != null)
        ? ' Note: Choice $trapLabel matches the '
            '${trapIsRect ? 'rectangular ' : ''}${_axisLabel(trapAxis)} shape, '
            'but it is scaled down to ~${(trapScale * 100).round()}% of the true '
            'size—too small to fit compared to the full-scale options.'
        : '';
    return 'Looking straight along the ${_axisLabel(targetAxis)} ($planeDesc), '
        'the outer silhouette matches choice $label ($rows×$cols)$rotNote. '
        'Every other option differs in proportion, step placement, tab/notch '
        'shape, or scale.$trapNote';
  }

  // ---------------------------------------------------------------------------
  // Complex PATBooster-Style Shape Families (4–6 × 4–6 × 3–4, 18–55 voxels)
  // ---------------------------------------------------------------------------

  static (int, int, int) _pickDims(
    Random rng, {
    int minX = 4,
    int maxX = 6,
    int minY = 4,
    int maxY = 6,
    int minZ = 3,
    int maxZ = 4,
  }) {
    final sx = minX + rng.nextInt(maxX - minX + 1);
    final sy = minY + rng.nextInt(maxY - minY + 1);
    final sz = minZ + rng.nextInt(maxZ - minZ + 1);
    return (sx, sy, sz);
  }

  /// Family 0: Height-1 complex notched/tabbed base plate + 1–2 distinct
  /// asymmetric stepped blocks/towers rising to height `2..sz`.
  static Set<(int, int, int)> _buildNotchedPlateWithSuperstructure(Random rng) {
    final (sx, sy, sz) = _pickDims(rng);
    final voxels = <(int, int, int)>{};

    // Start with a full base plate on z = 0.
    for (var x = 0; x < sx; x++) {
      for (var y = 0; y < sy; y++) {
        voxels.add((x, y, 0));
      }
    }

    // Carve 3–5 edge notches along visible outer edges of the z = 0 plate
    // (avoiding deep back-corner pockets behind tall blocks).
    final notchCount = 3 + rng.nextInt(3);
    for (var i = 0; i < notchCount; i++) {
      final edge = rng.nextInt(4);
      switch (edge) {
        case 0: // front +x edge
          final y = rng.nextInt(sy);
          voxels.remove((sx - 1, y, 0));
        case 1: // front +y edge
          final x = rng.nextInt(sx);
          voxels.remove((x, sy - 1, 0));
        case 2: // front-right corner bite
          final bx = sx - 1 - (rng.nextBool() ? 1 : 0);
          final by = sy - 1 - (rng.nextBool() ? 1 : 0);
          voxels.remove((bx, by, 0));
        default: // mid-edge notch on +x or +y
          if (rng.nextBool() && sy >= 4) {
            final y = 1 + rng.nextInt(sy - 2);
            voxels.remove((sx - 1, y, 0));
          } else if (sx >= 4) {
            final x = 1 + rng.nextInt(sx - 2);
            voxels.remove((x, sy - 1, 0));
          }
      }
    }

    // Block A: back-corner stepped riser anchored flush at (0, 0).
    final aW = 1 + rng.nextInt(min(3, sx - 1));
    final aD = 1 + rng.nextInt(min(3, sy - 1));
    final aH = 2 + rng.nextInt(sz - 1); // 2..sz
    for (var x = 0; x < aW; x++) {
      for (var y = 0; y < aD; y++) {
        voxels.add((x, y, 0));
        final colH = (x == 0 && y == 0)
            ? aH
            : max(2, aH - (x + y >= 2 ? 1 : 0));
        for (var z = 1; z < colH; z++) {
          voxels.add((x, y, z));
        }
      }
    }

    // Block B: second distinct smaller stepped block or ridge along one flank.
    final onXEdge = rng.nextBool();
    final bH = max(2, min(sz, 2 + rng.nextInt(sz - 1)));
    if (onXEdge) {
      final bx = max(aW + (rng.nextBool() ? 1 : 0), sx - 2).clamp(1, sx - 1);
      final by = rng.nextInt(max(1, sy - 2));
      for (var z = 0; z < bH; z++) {
        voxels.add((bx, by, z));
      }
      if (bx + 1 < sx && rng.nextBool()) {
        voxels.add((bx + 1, by, 0));
        voxels.add((bx + 1, by, 1));
      }
      if (by + 1 < sy && bH >= 3) {
        voxels.add((bx, by + 1, 0));
        voxels.add((bx, by + 1, 1));
      }
    } else {
      final by = max(aD + (rng.nextBool() ? 1 : 0), sy - 2).clamp(1, sy - 1);
      final bx = rng.nextInt(max(1, sx - 2));
      for (var z = 0; z < bH; z++) {
        voxels.add((bx, by, z));
      }
      if (by + 1 < sy && rng.nextBool()) {
        voxels.add((bx, by + 1, 0));
        voxels.add((bx, by + 1, 1));
      }
      if (bx + 1 < sx && bH >= 3) {
        voxels.add((bx + 1, by, 0));
        voxels.add((bx + 1, by, 1));
      }
    }

    // Ensure full z height is reached.
    if (!voxels.any((v) => v.$3 == sz - 1)) {
      for (var z = 0; z < sz; z++) {
        voxels.add((0, 0, z));
      }
    }

    return voxels;
  }

  /// Family 1: Wide rectangular/square base plate with a clean bottom
  /// overhang/channel opening on the visible `+x` or `+y` front face, plus an
  /// offset asymmetric stepped L-wall or double-ridge superstructure on top.
  static Set<(int, int, int)> _buildChanneledBaseWithRidge(Random rng) {
    final useSquare = rng.nextBool();
    final (rawX, rawY, sz) = _pickDims(rng);
    final sx = rawX;
    final sy = useSquare ? rawX : rawY;
    final voxels = <(int, int, int)>{};

    // Base slab spanning full footprint on z = 0 and z = 1 (some cells recessed).
    for (var x = 0; x < sx; x++) {
      for (var y = 0; y < sy; y++) {
        voxels.add((x, y, 0));
      }
    }

    // Clean open-bottom channel/step on the visible front +x or +y face.
    // Leaving z=0 empty under a z=1 lip creates a sharp PATBooster channel
    // silhouette while staying completely visible from (+1, +1, +1).
    final channelOnX = rng.nextBool();
    final lipDepth = (sx >= 5 && channelOnX || sy >= 5 && !channelOnX) && rng.nextBool()
        ? 2
        : 1;
    if (channelOnX) {
      for (var x = sx - lipDepth; x < sx; x++) {
        for (var y = 0; y < sy; y++) {
          voxels.remove((x, y, 0));
          voxels.add((x, y, 1));
        }
      }
      // Solid support wall right behind the lip so the block is 6-connected.
      for (var y = 0; y < sy; y++) {
        voxels.add((sx - lipDepth - 1, y, 1));
      }
      // Optional front notch on the lip so top silhouette is interesting too.
      if (rng.nextBool() && sy >= 4) {
        final ny = 1 + rng.nextInt(sy - 2);
        voxels.remove((sx - 1, ny, 1));
      }
    } else {
      for (var y = sy - lipDepth; y < sy; y++) {
        for (var x = 0; x < sx; x++) {
          voxels.remove((x, y, 0));
          voxels.add((x, y, 1));
        }
      }
      for (var x = 0; x < sx; x++) {
        voxels.add((x, sy - lipDepth - 1, 1));
      }
      if (rng.nextBool() && sx >= 4) {
        final nx = 1 + rng.nextInt(sx - 2);
        voxels.remove((nx, sy - 1, 1));
      }
    }

    // Offset asymmetric L-wall or double ridge on top (z = 1..sz-1).
    final ridgeX = 1 + rng.nextInt(min(3, sx - 2));
    final ridgeY = 1 + rng.nextInt(min(3, sy - 2));
    for (var x = 0; x < ridgeX; x++) {
      for (var y = 0; y < ridgeY; y++) {
        voxels.add((x, y, 1));
      }
    }
    // Raise an asymmetric back L-wall reaching sz - 1.
    final wallLenX = max(2, sx - 1 - rng.nextInt(2));
    final wallLenY = max(2, sy - 1 - rng.nextInt(2));
    for (var x = 0; x < wallLenX; x++) {
      voxels.add((x, 0, 1));
      if (sz >= 3 && (x < wallLenX - 1 || rng.nextBool())) {
        voxels.add((x, 0, 2));
      }
      if (sz >= 4 && x < 2) {
        voxels.add((x, 0, 3));
      }
    }
    for (var y = 0; y < wallLenY; y++) {
      voxels.add((0, y, 1));
      if (sz >= 3 && y < wallLenY - 1) {
        voxels.add((0, y, 2));
      }
      if (sz >= 4 && y == 0) {
        voxels.add((0, y, 3));
      }
    }

    // Add a stepped front tab at z = 1 (or z = 2) on one side for extra contour.
    if (rng.nextBool() && channelOnX && sy >= 4) {
      final tabY = rng.nextBool() ? 0 : sy - 1;
      for (var x = 0; x < sx; x++) {
        voxels.add((x, tabY, 1));
      }
    } else if (rng.nextBool() && !channelOnX && sx >= 4) {
      final tabX = rng.nextBool() ? 0 : sx - 1;
      for (var y = 0; y < sy; y++) {
        voxels.add((tabX, y, 1));
      }
    }

    return voxels;
  }

  /// Family 2: Asymmetric cross / H / U / T bracket with unequal-width arms
  /// plus a raised stepped spine along the central rib.
  static Set<(int, int, int)> _buildSerratedBracketWithSpine(Random rng) {
    final (sx, sy, sz) = _pickDims(rng);
    final voxels = <(int, int, int)>{};
    final alongX = rng.nextBool();
    final kind = rng.nextInt(3); // 0 = H/cross, 1 = asymmetric T/F, 2 = U-wing

    if (alongX) {
      // Central spine running full X length.
      final spineY = 1 + rng.nextInt(max(1, sy - 2));
      final spineW = (sy >= 5 && rng.nextBool()) ? 2 : 1;
      final sY0 = spineY.clamp(0, sy - spineW);
      for (var x = 0; x < sx; x++) {
        for (var y = sY0; y < sY0 + spineW; y++) {
          voxels.add((x, y, 0));
        }
      }

      // Cross arms with unequal widths/extents.
      final arm1X = 0;
      final arm1W = (sx >= 5 && rng.nextBool()) ? 2 : 1;
      for (var x = arm1X; x < arm1X + arm1W; x++) {
        for (var y = 0; y < sy; y++) {
          voxels.add((x, y, 0));
        }
      }

      if (kind == 0) {
        // Second unequal arm at front/mid.
        final arm2X = min(sx - 1, arm1W + 1 + rng.nextInt(max(1, sx - arm1W - 1)));
        final arm2Start = rng.nextBool() ? 0 : 1;
        final arm2End = arm2Start == 0 ? max(sY0 + spineW, sy - 1) : sy;
        for (var y = arm2Start; y < arm2End; y++) {
          voxels.add((arm2X, y, 0));
        }
        // Tip spur so max X is reached cleanly.
        for (var y = max(0, sY0 - 1); y < min(sy, sY0 + spineW); y++) {
          voxels.add((sx - 1, y, 0));
        }
      } else if (kind == 1) {
        // F / double-flange extending toward +y.
        final midX = (sx ~/ 2).clamp(arm1W, sx - 1);
        for (var y = 0; y < sy; y++) {
          voxels.add((midX, y, 0));
        }
        // Front short tab.
        for (var y = sY0; y < sy; y++) {
          voxels.add((sx - 1, y, 0));
        }
      } else {
        // U-bracket with front arm.
        for (var y = 0; y < sy; y++) {
          voxels.add((sx - 1, y, 0));
        }
        // Extra protruding step near back side.
        if (sx >= 5) {
          voxels.add((2, sy - 1, 0));
        }
      }

      // Stepped raised spine rising to sz - 1 (tallest near x = 0 so visible!).
      for (var x = 0; x < sx; x++) {
        final colH = max(1, sz - ((x * (sz - 1)) ~/ max(1, sx - 1)));
        final adjustedH = (x == sx - 1 && colH == 1 && rng.nextBool()) ? 2 : colH;
        for (var z = 1; z < min(sz, adjustedH); z++) {
          voxels.add((x, sY0, z));
        }
      }
      // Raised back-arm flank for richer 'x' silhouette.
      for (var y = 0; y < min(sy, sY0 + 2); y++) {
        if (y != sy - 1 || rng.nextBool()) {
          voxels.add((0, y, 1));
        }
      }
    } else {
      final spineX = 1 + rng.nextInt(max(1, sx - 2));
      final spineW = (sx >= 5 && rng.nextBool()) ? 2 : 1;
      final sX0 = spineX.clamp(0, sx - spineW);
      for (var y = 0; y < sy; y++) {
        for (var x = sX0; x < sX0 + spineW; x++) {
          voxels.add((x, y, 0));
        }
      }

      final arm1W = (sy >= 5 && rng.nextBool()) ? 2 : 1;
      for (var y = 0; y < arm1W; y++) {
        for (var x = 0; x < sx; x++) {
          voxels.add((x, y, 0));
        }
      }

      if (kind == 0) {
        final arm2Y = min(sy - 1, arm1W + 1 + rng.nextInt(max(1, sy - arm1W - 1)));
        final arm2Start = rng.nextBool() ? 0 : 1;
        final arm2End = arm2Start == 0 ? max(sX0 + spineW, sx - 1) : sx;
        for (var x = arm2Start; x < arm2End; x++) {
          voxels.add((x, arm2Y, 0));
        }
        for (var x = max(0, sX0 - 1); x < min(sx, sX0 + spineW); x++) {
          voxels.add((x, sy - 1, 0));
        }
      } else if (kind == 1) {
        final midY = (sy ~/ 2).clamp(arm1W, sy - 1);
        for (var x = 0; x < sx; x++) {
          voxels.add((x, midY, 0));
        }
        for (var x = sX0; x < sx; x++) {
          voxels.add((x, sy - 1, 0));
        }
      } else {
        for (var x = 0; x < sx; x++) {
          voxels.add((x, sy - 1, 0));
        }
        if (sy >= 5) {
          voxels.add((sx - 1, 2, 0));
        }
      }

      for (var y = 0; y < sy; y++) {
        final colH = max(1, sz - ((y * (sz - 1)) ~/ max(1, sy - 1)));
        final adjustedH = (y == sy - 1 && colH == 1 && rng.nextBool()) ? 2 : colH;
        for (var z = 1; z < min(sz, adjustedH); z++) {
          voxels.add((sX0, y, z));
        }
      }
      for (var x = 0; x < min(sx, sX0 + 2); x++) {
        if (x != sx - 1 || rng.nextBool()) {
          voxels.add((x, 0, 1));
        }
      }
    }

    return voxels;
  }

  /// Family 3: Triple-tier (or 4-tier) terraced solid with distinct notched
  /// footprints on every layer so all 3 axis projections step cleanly.
  static Set<(int, int, int)> _buildTripleTierTerrace(Random rng) {
    final (sx, sy, sz) = _pickDims(rng);
    final voxels = <(int, int, int)>{};

    // Tier 0 (z = 0): full plate with stepped front-right corner cut.
    final cut0X = 1 + rng.nextInt(2);
    final cut0Y = 1 + rng.nextInt(2);
    for (var x = 0; x < sx; x++) {
      for (var y = 0; y < sy; y++) {
        if (x >= sx - cut0X && y >= sy - cut0Y) continue;
        voxels.add((x, y, 0));
      }
    }
    // Optional second notch on +x or +y edge of tier 0.
    if (rng.nextBool() && sx >= 5) {
      voxels.remove((2, sy - 1, 0));
    } else if (sy >= 5) {
      voxels.remove((sx - 1, 2, 0));
    }

    // Tier 1 (z = 1): strictly smaller L/stepped footprint flush with (0, 0).
    final t1X = (sx - 1).clamp(3, sx);
    final t1Y = (sy - 1).clamp(3, sy);
    for (var x = 0; x < t1X; x++) {
      for (var y = 0; y < t1Y; y++) {
        if (!voxels.contains((x, y, 0))) continue;
        if (x == t1X - 1 && y == t1Y - 1) continue;
        voxels.add((x, y, 1));
      }
    }
    // Optional isolated front step sitting on base plate.
    if (rng.nextBool() && voxels.contains((sx - 1, 0, 0))) {
      voxels.add((sx - 1, 0, 1));
    } else if (voxels.contains((0, sy - 1, 0))) {
      voxels.add((0, sy - 1, 1));
    }

    // Tier 2 (z = 2): narrower asymmetric ridge flush with (0, 0).
    final t2X = 1 + rng.nextInt(max(1, t1X - 1));
    final t2Y = 1 + rng.nextInt(max(1, t1Y - 1));
    for (var x = 0; x < t2X; x++) {
      for (var y = 0; y < t2Y; y++) {
        if (voxels.contains((x, y, 1))) {
          voxels.add((x, y, 2));
        }
      }
    }
    // Make sure tier 2 has an L-arm rather than a plain block.
    if (rng.nextBool() && voxels.contains((t2X, 0, 1))) {
      voxels.add((t2X, 0, 2));
    } else if (voxels.contains((0, t2Y, 1))) {
      voxels.add((0, t2Y, 2));
    }

    // Tier 3 (z = 3 when sz == 4): crisp corner cap tower flush at (0, 0).
    if (sz >= 4) {
      voxels.add((0, 0, 3));
      if (rng.nextBool() && voxels.contains((1, 0, 2))) {
        voxels.add((1, 0, 3));
      }
      if (rng.nextBool() && voxels.contains((0, 1, 2))) {
        voxels.add((0, 1, 3));
      }
    }

    return voxels;
  }

  /// Shifts voxels to start at `(0, 0, 0)`, deduplicates, sorts lexicographically,
  /// and returns `(sortedVoxels, sizeX, sizeY, sizeZ)`.
  static (List<List<int>>, int, int, int)? _normalizeVoxels(
    Iterable<Object> raw,
  ) {
    final pts = <(int, int, int)>{};
    for (final item in raw) {
      if (item is (int, int, int)) {
        pts.add(item);
      } else if (item is List<int> && item.length == 3) {
        pts.add((item[0], item[1], item[2]));
      }
    }
    if (pts.isEmpty) return null;

    var minX = pts.first.$1;
    var maxX = minX;
    var minY = pts.first.$2;
    var maxY = minY;
    var minZ = pts.first.$3;
    var maxZ = minZ;
    for (final (x, y, z) in pts) {
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      if (z < minZ) minZ = z;
      if (z > maxZ) maxZ = z;
    }

    final sorted = [
      for (final (x, y, z) in pts) [x - minX, y - minY, z - minZ],
    ]..sort((a, b) {
        final dx = a[0].compareTo(b[0]);
        if (dx != 0) return dx;
        final dy = a[1].compareTo(b[1]);
        if (dy != 0) return dy;
        return a[2].compareTo(b[2]);
      });

    return (
      sorted,
      maxX - minX + 1,
      maxY - minY + 1,
      maxZ - minZ + 1,
    );
  }

  // ---------------------------------------------------------------------------
  // Distractor Generation
  // ---------------------------------------------------------------------------

  static List<List<List<int>>> _buildDistractors({
    required List<List<int>> baseCorrect,
    required Map<String, List<List<int>>> projections,
    required String targetAxis,
    required Set<String> validKeys,
    required int count,
    required Random rng,
  }) {
    final result = <List<List<int>>>[];
    final usedCanonical = <String>{canonicalSilhouetteKey(baseCorrect)};

    bool tryAdd(List<List<int>>? raw, {bool allowRect = false}) {
      if (raw == null || raw.isEmpty) return false;
      final g = trimGrid(raw);
      if (g.isEmpty) return false;
      if (g.length > _maxDistractorDim || g.first.length > _maxDistractorDim) {
        return false;
      }
      if (!allowRect && isRectangularSilhouette(g)) return false;
      if (!isConnectedAndHoleFree(g)) return false;
      final canon = canonicalSilhouetteKey(g);
      if (validKeys.contains(canon)) return false;
      if (usedCanonical.contains(canon)) return false;

      final transforms = d4Transforms(g);
      final oriented = transforms[rng.nextInt(transforms.length)];
      usedCanonical.add(canon);
      result.add(oriented);
      return true;
    }

    final otherAxes = [
      for (final a in const ['x', 'y', 'z'])
        if (a != targetAxis) a,
    ]..shuffle(rng);

    // Strategy 1: Wrong proportion (duplicate/drop row or col).
    for (var i = 0; i < 20 && result.isEmpty && result.length < count; i++) {
      tryAdd(_mutateProportion(baseCorrect, rng));
    }

    // Strategy 2: Missing/extra notch or tab (flip 1-2 boundary cells).
    for (var i = 0; i < 24 && result.length < min(2, count); i++) {
      tryAdd(_mutateBoundary(baseCorrect, rng, flips: i < 12 ? 1 : 2));
    }

    // Strategy 3: Shifted arm/step.
    for (var i = 0; i < 20 && result.length < min(3, count); i++) {
      tryAdd(_mutateShiftArm(baseCorrect, rng));
    }

    // Strategy 4: Wrong axis mix / morph silhouette toward another axis.
    for (var i = 0; i < 24 && result.length < count; i++) {
      final otherProj = projections[otherAxes[i % otherAxes.length]]!;
      if (i % 2 == 0) {
        tryAdd(_mutateBoundary(otherProj, rng, flips: 1));
      } else {
        tryAdd(_mutateProportion(otherProj, rng));
      }
    }

    // Randomized retry pass mixing all mutation styles.
    for (var i = 0; i < 80 && result.length < count; i++) {
      final source = i % 3 == 0
          ? projections[otherAxes[rng.nextInt(otherAxes.length)]]!
          : baseCorrect;
      final candidate = switch (rng.nextInt(4)) {
        0 => _mutateProportion(source, rng),
        1 => _mutateBoundary(source, rng, flips: 1),
        2 => _mutateBoundary(source, rng, flips: 2),
        _ => _mutateShiftArm(source, rng),
      };
      tryAdd(candidate);
    }

    // Deterministic exhaustive fallback (non-rectangular first, then allowRect).
    for (final allowRect in const [false, true]) {
      if (result.length >= count) break;
      final sources = [
        baseCorrect,
        for (final a in otherAxes) projections[a]!,
      ];
      for (final src in sources) {
        if (result.length >= count) break;
        for (final cand in _deterministicMutations(src)) {
          if (tryAdd(cand, allowRect: allowRect) && result.length >= count) break;
        }
      }
    }

    return result;
  }

  static List<List<int>> _copyGrid(List<List<int>> g) => [
        for (final row in g) [...row],
      ];

  static List<List<int>> _padGrid(List<List<int>> g, int pad) {
    final rows = g.length;
    final cols = g.first.length;
    return [
      for (var r = 0; r < rows + 2 * pad; r++)
        [
          for (var c = 0; c < cols + 2 * pad; c++)
            (r >= pad &&
                    r < rows + pad &&
                    c >= pad &&
                    c < cols + pad &&
                    g[r - pad][c - pad] != 0)
                ? 1
                : 0,
        ],
    ];
  }

  static List<List<int>>? _mutateProportion(List<List<int>> g, Random rng) {
    final rows = g.length;
    final cols = g.first.length;
    final duplicate = rng.nextBool();
    final onRows = rng.nextBool();

    if (onRows) {
      if (duplicate) {
        if (rows >= _maxDistractorDim) return null;
        final idx = rng.nextInt(rows);
        return [
          for (var r = 0; r < rows; r++) ...[
            [...g[r]],
            if (r == idx) [...g[r]],
          ],
        ];
      } else {
        if (rows <= 2) return null;
        final idx = rng.nextInt(rows);
        return [
          for (var r = 0; r < rows; r++)
            if (r != idx) [...g[r]],
        ];
      }
    } else {
      if (duplicate) {
        if (cols >= _maxDistractorDim) return null;
        final idx = rng.nextInt(cols);
        return [
          for (var r = 0; r < rows; r++)
            [
              for (var c = 0; c < cols; c++) ...[
                g[r][c],
                if (c == idx) g[r][c],
              ],
            ],
        ];
      } else {
        if (cols <= 2) return null;
        final idx = rng.nextInt(cols);
        return [
          for (var r = 0; r < rows; r++)
            [
              for (var c = 0; c < cols; c++)
                if (c != idx) g[r][c],
            ],
        ];
      }
    }
  }

  static List<List<int>>? _mutateBoundary(
    List<List<int>> g,
    Random rng, {
    required int flips,
  }) {
    final padded = _padGrid(g, 1);
    final pRows = padded.length;
    final pCols = padded.first.length;
    const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];

    for (var f = 0; f < flips; f++) {
      final candidates = <(int, int)>[];
      for (var r = 0; r < pRows; r++) {
        for (var c = 0; c < pCols; c++) {
          final v = padded[r][c];
          var touchesOpposite = false;
          for (final (dr, dc) in dirs) {
            final nr = r + dr;
            final nc = c + dc;
            final nv = (nr >= 0 && nr < pRows && nc >= 0 && nc < pCols)
                ? padded[nr][nc]
                : 0;
            if (nv != v) {
              touchesOpposite = true;
              break;
            }
          }
          if (touchesOpposite) {
            candidates.add((r, c));
          }
        }
      }
      if (candidates.isEmpty) return null;
      final (fr, fc) = candidates[rng.nextInt(candidates.length)];
      padded[fr][fc] = padded[fr][fc] == 1 ? 0 : 1;
    }

    return trimGrid(padded);
  }

  static List<List<int>>? _mutateShiftArm(List<List<int>> g, Random rng) {
    final onRows = rng.nextBool();
    final work = onRows ? _copyGrid(g) : rotateGridCW(g);
    final rows = work.length;
    final cols = work.first.length;
    if (rows < 2 || cols < 2) return null;

    final partialRows = <int>[];
    for (var r = 0; r < rows; r++) {
      final count = work[r].where((v) => v == 1).length;
      if (count > 0 && count < cols) partialRows.add(r);
    }
    if (partialRows.isEmpty) return null;

    final r = partialRows[rng.nextInt(partialRows.length)];
    final dir = rng.nextBool() ? 1 : -1;
    final shifted = List<int>.filled(cols, 0);
    var placed = false;
    for (var c = 0; c < cols; c++) {
      if (work[r][c] == 1) {
        final nc = c + dir;
        if (nc >= 0 && nc < cols) {
          shifted[nc] = 1;
          placed = true;
        }
      }
    }
    if (!placed) return null;
    work[r] = shifted;

    return onRows
        ? trimGrid(work)
        : trimGrid(rotateGridCW(rotateGridCW(rotateGridCW(work))));
  }

  static List<List<List<int>>> _deterministicMutations(List<List<int>> g) {
    final out = <List<List<int>>>[];
    final rows = g.length;
    final cols = g.first.length;

    if (rows < _maxDistractorDim) {
      for (var r = 0; r < rows; r++) {
        out.add([
          for (var i = 0; i < rows; i++) ...[
            [...g[i]],
            if (i == r) [...g[i]],
          ],
        ]);
      }
    }
    if (cols < _maxDistractorDim) {
      for (var c = 0; c < cols; c++) {
        out.add([
          for (var r = 0; r < rows; r++)
            [
              for (var j = 0; j < cols; j++) ...[
                g[r][j],
                if (j == c) g[r][j],
              ],
            ],
        ]);
      }
    }
    if (rows > 2) {
      for (var r = 0; r < rows; r++) {
        out.add([
          for (var i = 0; i < rows; i++)
            if (i != r) [...g[i]],
        ]);
      }
    }
    if (cols > 2) {
      for (var c = 0; c < cols; c++) {
        out.add([
          for (var r = 0; r < rows; r++)
            [
              for (var j = 0; j < cols; j++)
                if (j != c) g[r][j],
            ],
        ]);
      }
    }

    final padded = _padGrid(g, 1);
    for (var r = 0; r < padded.length; r++) {
      for (var c = 0; c < padded.first.length; c++) {
        final copy = _copyGrid(padded);
        copy[r][c] = copy[r][c] == 1 ? 0 : 1;
        out.add(trimGrid(copy));
      }
    }

    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (c + 1 < cols) {
          final copy = _copyGrid(g);
          copy[r][c] = copy[r][c] == 1 ? 0 : 1;
          copy[r][c + 1] = copy[r][c + 1] == 1 ? 0 : 1;
          out.add(trimGrid(copy));
        }
      }
    }

    return out;
  }
}

class _ScaleTrap {
  final String axis;
  final List<List<int>> grid;
  final double scale;
  final bool isRectangular;

  const _ScaleTrap({
    required this.axis,
    required this.grid,
    required this.scale,
    required this.isRectangular,
  });
}
