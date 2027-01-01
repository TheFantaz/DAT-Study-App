import 'geometry.dart';

/// Type-agnostic question envelope. [payload] is a typed sub-object keyed off
/// [type], so new question types (e.g. math) can be added without touching the
/// repository / session / review layers.
class Question {
  final String id;
  final String type;
  final int difficulty;
  final List<String> tags;
  final String explanation;
  final QuestionPayload payload;

  const Question({
    required this.id,
    required this.type,
    required this.difficulty,
    required this.tags,
    required this.explanation,
    required this.payload,
  });

  factory Question.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String? ?? 'unknown';
    final payload = (json['payload'] as Map<String, dynamic>?) ?? const {};
    return Question(
      id: json['id'] as String,
      type: type,
      difficulty: (json['difficulty'] as num?)?.toInt() ?? 1,
      tags: (json['tags'] as List<dynamic>?)?.cast<String>() ?? const [],
      explanation: json['explanation'] as String? ?? '',
      payload: QuestionPayload.fromJson(type, payload),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'difficulty': difficulty,
        'tags': tags,
        'explanation': explanation,
        'payload': payload.toJson(),
      };

  bool get isVisualMatch => payload is VisualMatchPayload;

  int get choiceCount => payload.choiceCount;

  /// Whether the choice at [index] (0-based) is the correct answer.
  bool isCorrectAnswer(int index) => payload.isCorrectAnswer(index);

  int get correctAnswerIndex => payload.correctAnswerIndex;
}

/// Sealed payload so the type system stays closed while remaining extensible.
sealed class QuestionPayload {
  const QuestionPayload();

  factory QuestionPayload.fromJson(String type, Map<String, dynamic> json) {
    switch (type) {
      case 'visual_match':
        return VisualMatchPayload.fromJson(json);
      case 'angle_ranking':
        return AngleRankingPayload.fromJson(json);
      case 'cube_counting':
        return CubeCountingPayload.fromJson(json);
      case 'hole_punching':
        return HolePunchingPayload.fromJson(json);
      case 'keyhole':
        return KeyholePayload.fromJson(json);
      case 'math':
        return MathPayload.fromJson(json);
      default:
        throw FormatException('Unknown question type: $type');
    }
  }

  int get choiceCount;

  bool isCorrectAnswer(int index);

  int get correctAnswerIndex;

  Map<String, dynamic> toJson();
}

/// The algorithm that produced a Visual Matching choice from the base figure.
///
/// Persisted per choice in the seed JSON so the UI (debug builds) and tests
/// can show/verify exactly how each box was generated.
enum ChoiceAlgorithm {
  /// Correct answer: a non-identity lattice rotation of the base figure.
  rotation('rotate'),

  /// Mirror distractor: a single-axis reflection (chirality flip).
  mirror('flip'),

  /// Subtraction distractor: one (leaf) cube removed.
  subtraction('remove'),

  /// Shift distractor: one cube moved to an adjacent empty cell.
  shift('shift'),

  /// Legacy or hand-written data that carries no algorithm field.
  unknown('?');

  const ChoiceAlgorithm(this.label);

  /// Short human-readable name used in debug badges.
  final String label;

  static ChoiceAlgorithm fromJson(String? value) => values.firstWhere(
        (a) => a.name == value,
        orElse: () => ChoiceAlgorithm.unknown,
      );
}

/// PAT-style View Recognition figure: a cube set shown at a fixed orientation
/// plus four choices, exactly one of which is the same cube set rotated.
class VisualMatchPayload extends QuestionPayload {
  final List<Cube> baseCubes;
  final Rotation promptRotation;
  final List<VisualChoice> choices;

  const VisualMatchPayload({
    required this.baseCubes,
    required this.promptRotation,
    required this.choices,
  });

  factory VisualMatchPayload.fromJson(Map<String, dynamic> json) => VisualMatchPayload(
        baseCubes: (json['base_cubes'] as List<dynamic>)
            .map((e) => Cube.fromJson(e as List<dynamic>))
            .toList(),
        promptRotation:
            Rotation.fromJson((json['prompt_rotation'] as Map<String, dynamic>?) ?? const {}),
        choices: (json['choices'] as List<dynamic>)
            .map((e) => VisualChoice.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  @override
  Map<String, dynamic> toJson() => {
        'base_cubes': [for (final c in baseCubes) c.toJson()],
        'prompt_rotation': promptRotation.toJson(),
        'choices': [for (final c in choices) c.toJson()],
      };

  @override
  int get choiceCount => choices.length;

  @override
  bool isCorrectAnswer(int index) => choices[index].isCorrect;

  @override
  int get correctAnswerIndex => choices.indexWhere((c) => c.isCorrect);
}

class VisualChoice {
  final String id;
  final List<Cube> cubes;
  final Rotation rotation;
  final bool isCorrect;

  /// How this choice was generated from the base figure ([ChoiceAlgorithm]).
  final ChoiceAlgorithm algorithm;

  const VisualChoice({
    required this.id,
    required this.cubes,
    required this.rotation,
    required this.isCorrect,
    this.algorithm = ChoiceAlgorithm.unknown,
  });

  factory VisualChoice.fromJson(Map<String, dynamic> json) {
    var algorithm = ChoiceAlgorithm.fromJson(json['algorithm'] as String?);
    // Legacy data without an algorithm field: by spec the correct choice is
    // always a rotation, so fall back to that rather than "?".
    if (algorithm == ChoiceAlgorithm.unknown &&
        (json['is_correct'] as bool? ?? false)) {
      algorithm = ChoiceAlgorithm.rotation;
    }
    return VisualChoice(
      id: json['id'] as String,
      cubes: (json['cubes'] as List<dynamic>)
          .map((e) => Cube.fromJson(e as List<dynamic>))
          .toList(),
      rotation:
          Rotation.fromJson((json['rotation'] as Map<String, dynamic>?) ?? const {}),
      isCorrect: json['is_correct'] as bool? ?? false,
      algorithm: algorithm,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'cubes': [for (final c in cubes) c.toJson()],
        'rotation': rotation.toJson(),
        'is_correct': isCorrect,
        'algorithm': algorithm.name,
      };
}

/// PAT-style Angle Ranking: four angles labeled 1-4 (index i ↔ label i+1);
/// the correct answer is the permutation that ranks them from smallest to
/// largest. The choices are permutations written like "2-1-3-4".
class AngleRankingPayload extends QuestionPayload {
  /// Angle measures in degrees; [angles][i] belongs to the angle labeled i+1.
  /// Every measure is strictly below 180.
  final List<double> angles;

  /// Whether all four wedges share a common base ray (easier to compare).
  final bool sharedLines;

  /// Display orientation of each wedge, in degrees: the whole figure is
  /// rotated about its center. 0 = canonical orientation.
  final List<double> rotations;

  /// Optional per-angle ray length multipliers `[ray1Scale, ray2Scale]` in
  /// `(0, 1]` relative to the maximum ray length. When empty (legacy JSON),
  /// all rays render at full length `1.0`. Official DAT questions intentionally
  /// vary leg lengths both across angles and between the two rays of a single
  /// angle so test-takers cannot rely on endpoint chord distance.
  final List<List<double>> rayLengths;

  /// The four answer permutations, e.g. ["1-2-3-4", "2-1-3-4", ...].
  final List<String> choices;

  /// Index into [choices] of the correct ranking (smallest -> largest).
  final int correctIndex;

  const AngleRankingPayload({
    required this.angles,
    required this.sharedLines,
    required this.choices,
    required this.correctIndex,
    this.rotations = const [],
    this.rayLengths = const [],
  });

  factory AngleRankingPayload.fromJson(Map<String, dynamic> json) =>
      AngleRankingPayload(
        angles: (json['angles'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toDouble())
            .toList(),
        sharedLines: json['shared_lines'] as bool? ?? false,
        rotations: (json['rotations'] as List<dynamic>? ?? const [])
            .map((e) => (e as num).toDouble())
            .toList(),
        rayLengths: (json['ray_lengths'] as List<dynamic>? ?? const [])
            .map((pair) => (pair as List<dynamic>)
                .map((v) => (v as num).toDouble())
                .toList())
            .toList(),
        choices: (json['choices'] as List<dynamic>?)?.cast<String>() ??
            const [],
        correctIndex: (json['correct_index'] as num?)?.toInt() ?? 0,
      );

  @override
  Map<String, dynamic> toJson() => {
        'angles': angles,
        'shared_lines': sharedLines,
        'rotations': rotations,
        if (rayLengths.isNotEmpty) 'ray_lengths': rayLengths,
        'choices': choices,
        'correct_index': correctIndex,
      };

  /// The display rotation of the angle labeled [label] (1-based), 0 if the
  /// payload carries no rotation data (legacy content).
  double rotationFor(int label) =>
      label >= 1 && label <= rotations.length ? rotations[label - 1] : 0;

  /// The `(ray1Scale, ray2Scale)` multipliers for the angle labeled [label]
  /// (1-based), defaulting to `(1.0, 1.0)` when absent.
  (double, double) rayLengthsFor(int label) {
    final idx = label - 1;
    if (idx >= 0 && idx < rayLengths.length && rayLengths[idx].length >= 2) {
      return (rayLengths[idx][0], rayLengths[idx][1]);
    }
    return (1.0, 1.0);
  }

  /// The labels (1-4) in increasing angle order, e.g. "2-1-3-4".
  String get correctRanking => choices[correctIndex];

  @override
  int get choiceCount => choices.length;

  @override
  bool isCorrectAnswer(int index) => index == correctIndex;

  @override
  int get correctAnswerIndex => correctIndex;
}

/// Counts exposed ("painted") faces for cube `(x, y, z)` in [heights].
///
/// The 5 potentially painted faces are `{+x, -x, +y, -y, +z}`; the bottom face
/// (`-z`) is never painted (ground cubes sit on the table, elevated cubes rest
/// on the cube directly beneath them).
int paintedSidesAt(List<List<int>> heights, int x, int y, int z) {
  final width = heights.length;
  final depth = heights[x].length;
  var sides = 0;

  // +x
  if (x + 1 >= width || y >= heights[x + 1].length || z >= heights[x + 1][y]) {
    sides++;
  }
  // -x
  if (x - 1 < 0 || y >= heights[x - 1].length || z >= heights[x - 1][y]) {
    sides++;
  }
  // +y
  if (y + 1 >= depth || z >= heights[x][y + 1]) {
    sides++;
  }
  // -y
  if (y - 1 < 0 || z >= heights[x][y - 1]) {
    sides++;
  }
  // +z (top)
  if (z + 1 >= heights[x][y]) {
    sides++;
  }
  return sides;
}

/// Returns a map containing every key `0..5` mapped to the exact number of
/// cubes in [heights] with that many painted sides.
Map<int, int> countPaintedSides(List<List<int>> heights) {
  final counts = <int, int>{for (var s = 0; s <= 5; s++) s: 0};
  for (var x = 0; x < heights.length; x++) {
    final col = heights[x];
    for (var y = 0; y < col.length; y++) {
      final h = col[y];
      for (var z = 0; z < h; z++) {
        final s = paintedSidesAt(heights, x, y, z);
        counts[s] = counts[s]! + 1;
      }
    }
  }
  return counts;
}

/// Returns the exact set of `(x, y, z)` cube coordinates in [heights] that have
/// [targetSides] painted faces.
Set<(int, int, int)> cubesWithPaintedSides(
  List<List<int>> heights,
  int targetSides,
) {
  final result = <(int, int, int)>{};
  for (var x = 0; x < heights.length; x++) {
    final col = heights[x];
    for (var y = 0; y < col.length; y++) {
      final h = col[y];
      for (var z = 0; z < h; z++) {
        if (paintedSidesAt(heights, x, y, z) == targetSides) {
          result.add((x, y, z));
        }
      }
    }
  }
  return result;
}

/// PAT-style Cube Counting question: a gravity-grounded isometric cube stack
/// represented as a heightmap `heights[x][y] >= 0` (`x` down-right, `y`
/// down-left, `z = 0` ground upward). The learner counts how many cubes have
/// [targetSides] painted sides (bottom face never painted).
class CubeCountingPayload extends QuestionPayload {
  final List<List<int>> heights;
  final int targetSides;
  final List<int> choices;
  final int correctIndex;
  final int figureIndex;
  final int partIndex;
  final int partCount;
  final int totalCubes;
  final Map<int, int> countsBySides;

  const CubeCountingPayload({
    required this.heights,
    required this.targetSides,
    required this.choices,
    required this.correctIndex,
    required this.figureIndex,
    required this.partIndex,
    required this.partCount,
    required this.totalCubes,
    required this.countsBySides,
  });

  factory CubeCountingPayload.fromJson(Map<String, dynamic> json) {
    final heights = (json['heights'] as List<dynamic>? ?? const [])
        .map(
          (row) => (row as List<dynamic>)
              .map((v) => (v as num).toInt())
              .toList(),
        )
        .toList();
    final rawCounts =
        (json['counts_by_sides'] as Map<String, dynamic>?) ?? const {};
    final countsBySides = <int, int>{
      for (var s = 0; s <= 5; s++)
        s: (rawCounts['$s'] as num?)?.toInt() ?? 0,
    };
    return CubeCountingPayload(
      heights: heights,
      targetSides: (json['target_sides'] as num?)?.toInt() ?? 0,
      choices: (json['choices'] as List<dynamic>? ?? const [])
          .map((v) => (v as num).toInt())
          .toList(),
      correctIndex: (json['correct_index'] as num?)?.toInt() ?? 0,
      figureIndex: (json['figure_index'] as num?)?.toInt() ?? 1,
      partIndex: (json['part_index'] as num?)?.toInt() ?? 1,
      partCount: (json['part_count'] as num?)?.toInt() ?? 1,
      totalCubes: (json['total_cubes'] as num?)?.toInt() ?? 0,
      countsBySides: countsBySides,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
        'heights': heights,
        'target_sides': targetSides,
        'choices': choices,
        'correct_index': correctIndex,
        'figure_index': figureIndex,
        'part_index': partIndex,
        'part_count': partCount,
        'total_cubes': totalCubes,
        'counts_by_sides': {
          for (var s = 0; s <= 5; s++) '$s': countsBySides[s] ?? 0,
        },
      };

  /// Exact set of `(x, y, z)` cubes with [sides] painted faces.
  Set<(int, int, int)> cubesWithSides(int sides) =>
      cubesWithPaintedSides(heights, sides);

  /// The integer count corresponding to the correct answer choice.
  int get correctCount => choices[correctIndex];

  @override
  int get choiceCount => choices.length;

  @override
  bool isCorrectAnswer(int index) => index == correctIndex;

  @override
  int get correctAnswerIndex => correctIndex;
}

/// A single fold step on the 4×4 square sheet (`x, y ∈ [0, 4]` with cells
/// indexed `row, col ∈ {0, 1, 2, 3}`).
///
/// Supported [type] values and crease definitions:
/// - `'vertical'`: crease `x = offset`, `offset ∈ {1, 2, 3}`;
///   moving side `x < offset` if [fromNegative], else `x > offset`.
/// - `'horizontal'`: crease `y = offset`, `offset ∈ {1, 2, 3}`;
///   moving side `y < offset` if [fromNegative], else `y > offset`.
/// - `'diag_main'`: crease `y - x = offset`, `offset ∈ {-2, 0, 2}`;
///   moving side `y - x < offset` if [fromNegative], else `y - x > offset`.
/// - `'diag_anti'`: crease `x + y = offset`, `offset ∈ {2, 4, 6}`;
///   moving side `x + y < offset` if [fromNegative], else `x + y > offset`.
class FoldStep {
  /// One of `'vertical' | 'horizontal' | 'diag_main' | 'diag_anti'`.
  final String type;

  /// Crease position parameter (meaning depends on [type]).
  final int offset;

  /// Whether the negative side of the crease folds over onto the positive side.
  final bool fromNegative;

  const FoldStep({
    required this.type,
    required this.offset,
    required this.fromNegative,
  });

  factory FoldStep.fromJson(Map<String, dynamic> json) => FoldStep(
        type: json['type'] as String? ?? '',
        offset: (json['offset'] as num?)?.toInt() ?? 0,
        fromNegative: json['from_negative'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        'offset': offset,
        'from_negative': fromNegative,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FoldStep &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          offset == other.offset &&
          fromNegative == other.fromNegative;

  @override
  int get hashCode => Object.hash(type, offset, fromNegative);

  @override
  String toString() =>
      'FoldStep(type: $type, offset: $offset, fromNegative: $fromNegative)';
}

/// A single cell coordinate in the 4×4 hole-punching sheet (`row, col ∈ 0..3`).
class GridCell {
  final int row;
  final int col;

  const GridCell({
    required this.row,
    required this.col,
  });

  factory GridCell.fromJson(Map<String, dynamic> json) => GridCell(
        row: (json['row'] as num?)?.toInt() ?? 0,
        col: (json['col'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'row': row,
        'col': col,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GridCell &&
          runtimeType == other.runtimeType &&
          row == other.row &&
          col == other.col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => 'GridCell(row: $row, col: $col)';
}

/// PAT-style Hole Punching question: a 4×4 square paper is folded through
/// [folds] (ordered first -> last), punched at [punches] on the folded stack,
/// and unfolded. Five answer patterns A–E are presented in [choices], each
/// sorted row-major.
class HolePunchingPayload extends QuestionPayload {
  /// Sequence of `1..3` folds ordered from first to last.
  final List<FoldStep> folds;

  /// `1..2` final punched cell coordinates in `0..3`.
  final List<GridCell> punches;

  /// 5 answer choices (A–E), each sorted row-major.
  final List<List<GridCell>> choices;

  /// Index into [choices] (`0..4`) of the correct unfolded pattern.
  final int correctIndex;

  const HolePunchingPayload({
    required this.folds,
    required this.punches,
    required this.choices,
    required this.correctIndex,
  });

  factory HolePunchingPayload.fromJson(Map<String, dynamic> json) =>
      HolePunchingPayload(
        folds: (json['folds'] as List<dynamic>? ?? const [])
            .map((e) => FoldStep.fromJson(e as Map<String, dynamic>))
            .toList(),
        punches: (json['punches'] as List<dynamic>? ?? const [])
            .map((e) => GridCell.fromJson(e as Map<String, dynamic>))
            .toList(),
        choices: (json['choices'] as List<dynamic>? ?? const [])
            .map(
              (choice) => (choice as List<dynamic>)
                  .map((e) => GridCell.fromJson(e as Map<String, dynamic>))
                  .toList(),
            )
            .toList(),
        correctIndex: (json['correct_index'] as num?)?.toInt() ?? 0,
      );

  @override
  Map<String, dynamic> toJson() => {
        'folds': [for (final f in folds) f.toJson()],
        'punches': [for (final p in punches) p.toJson()],
        'choices': [
          for (final choice in choices) [for (final c in choice) c.toJson()],
        ],
        'correct_index': correctIndex,
      };

  @override
  int get choiceCount => choices.length;

  @override
  bool isCorrectAnswer(int index) => index == correctIndex;

  @override
  int get correctAnswerIndex => correctIndex;
}

/// PAT-style Keyhole (Apertures) question: a solid voxel figure of tight
/// bounding dimensions `[sizeX] × [sizeY] × [sizeZ]` must pass straight through
/// one of five 2D silhouette apertures in [choices].
class KeyholePayload extends QuestionPayload {
  /// Tight bounding box width along X (`2..6`).
  final int sizeX;

  /// Tight bounding box depth along Y (`2..6`).
  final int sizeY;

  /// Tight bounding box height along Z (`2..6`).
  final int sizeZ;

  /// Sorted `[x, y, z]` voxel triples within `[0..sizeX-1] × [0..sizeY-1] × [0..sizeZ-1]`.
  final List<List<int>> voxels;

  /// Viewing/projection axis for the matching aperture (`'x' | 'y' | 'z'`).
  final String targetAxis;

  /// 5 binary (`0`/`1`) 2D silhouette grids trimmed to tight `rows × cols`
  /// bounding boxes.
  final List<List<List<int>>> choices;

  /// Index into [choices] (`0..4`) of the correct aperture silhouette.
  final int correctIndex;

  /// Optional per-choice proportional scale multipliers (length 5 when
  /// non-null). `1.0` represents true scale; values like `0.72` represent a
  /// too-small scale-trap distractor.
  final List<double>? choiceScales;

  const KeyholePayload({
    required this.sizeX,
    required this.sizeY,
    required this.sizeZ,
    required this.voxels,
    required this.targetAxis,
    required this.choices,
    required this.correctIndex,
    this.choiceScales,
  });

  factory KeyholePayload.fromJson(Map<String, dynamic> json) => KeyholePayload(
        sizeX: (json['size_x'] as num?)?.toInt() ?? 0,
        sizeY: (json['size_y'] as num?)?.toInt() ?? 0,
        sizeZ: (json['size_z'] as num?)?.toInt() ?? 0,
        voxels: (json['voxels'] as List<dynamic>? ?? const [])
            .map(
              (v) => (v as List<dynamic>)
                  .map((c) => (c as num).toInt())
                  .toList(),
            )
            .toList(),
        targetAxis: json['target_axis'] as String? ?? 'z',
        choices: (json['choices'] as List<dynamic>? ?? const [])
            .map(
              (grid) => (grid as List<dynamic>)
                  .map(
                    (row) => (row as List<dynamic>)
                        .map((cell) => (cell as num).toInt())
                        .toList(),
                  )
                  .toList(),
            )
            .toList(),
        correctIndex: (json['correct_index'] as num?)?.toInt() ?? 0,
        choiceScales: (json['choice_scales'] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList(),
      );

  @override
  Map<String, dynamic> toJson() => {
        'size_x': sizeX,
        'size_y': sizeY,
        'size_z': sizeZ,
        'voxels': voxels,
        'target_axis': targetAxis,
        'choices': choices,
        'correct_index': correctIndex,
        if (choiceScales != null) 'choice_scales': choiceScales,
      };

  /// Proportional scale multiplier for choice [index], defaulting to `1.0`
  /// when [choiceScales] is `null`.
  double scaleAt(int index) =>
      choiceScales == null ? 1.0 : choiceScales![index];

  /// Maximum dimension across [sizeX], [sizeY], [sizeZ], and every choice
  /// grid's row/column count, so all choices share a single locked
  /// pixel-per-unit ruler. If [choiceScales] has any value `> 1.0`, that
  /// choice's extent is scaled into [maxDim] using `.ceil()` so nothing clips.
  int get maxDim {
    var m = sizeX;
    if (sizeY > m) m = sizeY;
    if (sizeZ > m) m = sizeZ;
    for (var i = 0; i < choices.length; i++) {
      final grid = choices[i];
      final s = scaleAt(i);
      final scaledRows = s > 1.0 ? (grid.length * s).ceil() : grid.length;
      if (scaledRows > m) m = scaledRows;
      for (final row in grid) {
        final scaledCols = s > 1.0 ? (row.length * s).ceil() : row.length;
        if (scaledCols > m) m = scaledCols;
      }
    }
    return m;
  }

  @override
  int get choiceCount => choices.length;

  @override
  bool isCorrectAnswer(int index) => index == correctIndex;

  @override
  int get correctAnswerIndex => correctIndex;
}

/// Schema-only placeholder for the Math content pack (built in Phase 6). Kept
/// in the type system now so the repository/session layers stay type-agnostic.
class MathPayload extends QuestionPayload {
  final String prompt;
  final List<String> choices;
  final int correctIndex;

  const MathPayload({
    required this.prompt,
    required this.choices,
    required this.correctIndex,
  });

  factory MathPayload.fromJson(Map<String, dynamic> json) => MathPayload(
        prompt: json['prompt'] as String? ?? '',
        choices: (json['choices'] as List<dynamic>?)?.cast<String>() ?? const [],
        correctIndex: (json['correct_index'] as num?)?.toInt() ?? 0,
      );

  @override
  Map<String, dynamic> toJson() => {
        'prompt': prompt,
        'choices': choices,
        'correct_index': correctIndex,
      };

  @override
  int get choiceCount => choices.length;

  @override
  bool isCorrectAnswer(int index) => index == correctIndex;

  @override
  int get correctAnswerIndex => correctIndex;
}
