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

  const VisualChoice({
    required this.id,
    required this.cubes,
    required this.rotation,
    required this.isCorrect,
  });

  factory VisualChoice.fromJson(Map<String, dynamic> json) => VisualChoice(
        id: json['id'] as String,
        cubes: (json['cubes'] as List<dynamic>)
            .map((e) => Cube.fromJson(e as List<dynamic>))
            .toList(),
        rotation:
            Rotation.fromJson((json['rotation'] as Map<String, dynamic>?) ?? const {}),
        isCorrect: json['is_correct'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cubes': [for (final c in cubes) c.toJson()],
        'rotation': rotation.toJson(),
        'is_correct': isCorrect,
      };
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
