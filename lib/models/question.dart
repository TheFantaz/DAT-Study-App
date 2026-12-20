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
