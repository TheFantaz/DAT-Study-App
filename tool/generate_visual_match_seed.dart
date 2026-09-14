// Standalone Dart script that generates the Visual Matching seed set.
//
// Run from the project root:
//   dart run tool/generate_visual_match_seed.dart
//
// It programmatically applies the distractor rules from the spec so the
// geometry is guaranteed:
//   - the correct choice is the base figure under a 90-degree-multiple
//     lattice rotation (a true reorientation, not just a different camera
//     angle), plus its own display rotation;
//   - one mirror distractor (negate an axis);
//   - one subtraction distractor (remove a cube);
//   - one shift distractor (move a cube to a new, non-equivalent position);
//   - exactly one choice has is_correct == true, and all four are distinct;
//   - every display rotation (prompt and choices) is chosen so that every
//     cube of every figure is fully visible — an occluded cube would make the
//     image ambiguous.
//
// Output is deterministic for a given seed (fixed seed = reproducible bank).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dat_study_app/models/geometry.dart';
import 'package:dat_study_app/models/question.dart';

void main() {
  final rand = Random(20260813);
  final rotations = allLatticeRotations();
  final baseShapes = _baseShapes();

  // A base figure must be chiral: none of its mirror images (single-axis
  // negations) may be a lattice rotation of itself, otherwise the "mirror"
  // distractor would also be a valid answer.
  final achiral = <int>[];
  for (var i = 0; i < baseShapes.length; i++) {
    final b = baseShapes[i];
    final mirrorIsRotation = [0, 1, 2].any((axis) {
      final mirrored = [for (final c in b) _negate(c, axis)];
      return isLatticeRotationOf(b, mirrored);
    });
    if (mirrorIsRotation) achiral.add(i + 1);
  }
  if (achiral.isNotEmpty) {
    throw StateError('Achiral base figures (mirror == a rotation): $achiral');
  }

  // No two base figures may be the same shape (up to rotation + translation),
  // otherwise the bank would contain duplicate questions.
  for (var i = 0; i < baseShapes.length; i++) {
    for (var j = i + 1; j < baseShapes.length; j++) {
      if (isLatticeRotationOf(baseShapes[i], baseShapes[j])) {
        throw StateError('Base figures ${i + 1} and ${j + 1} are the same shape');
      }
    }
  }

  final questions = <Map<String, dynamic>>[];
  for (var i = 0; i < baseShapes.length; i++) {
    final q = _buildQuestion(
      index: i,
      base: baseShapes[i],
      rand: rand,
      rotations: rotations,
    );
    questions.add(q);
  }

  // Final guard: no figure (prompt or choice) may hide a cube under its
  // display rotation, otherwise the image is ambiguous. The rotation pickers
  // above already guarantee this; the check here protects future edits.
  for (final q in questions) {
    final payload = q['payload'] as Map<String, dynamic>;
    final base = (payload['base_cubes'] as List<dynamic>)
        .map((e) => Cube.fromJson(e as List<dynamic>))
        .toList();
    final promptRotation =
        Rotation.fromJson(payload['prompt_rotation'] as Map<String, dynamic>);
    final promptHidden = hiddenCubes(base, promptRotation);
    if (promptHidden.isNotEmpty) {
      throw StateError(
          '${q['id']}: prompt hides ${promptHidden.length} cube(s)');
    }
    for (final choice in payload['choices'] as List<dynamic>) {
      final cubes = (choice['cubes'] as List<dynamic>)
          .map((e) => Cube.fromJson(e as List<dynamic>))
          .toList();
      final rotation =
          Rotation.fromJson(choice['rotation'] as Map<String, dynamic>);
      final hidden = hiddenCubes(cubes, rotation);
      if (hidden.isNotEmpty) {
        throw StateError(
            '${q['id']}: choice ${choice['id']} hides ${hidden.length} '
            'cube(s)');
      }
    }
  }

  final encoder = JsonEncoder.withIndent('  ');
  final out = File('assets/questions/visual_match_v1.json');
  out.writeAsStringSync('${encoder.convert(questions)}\n');
  stdout.writeln(
      'Wrote ${questions.length} visual_match questions to ${out.path}');
}

Map<String, dynamic> _buildQuestion({
  required int index,
  required List<Cube> base,
  required Random rand,
  required List<List<List<int>>> rotations,
}) {
  final id = 'vm-${(index + 1).toString().padLeft(4, '0')}';

  assert(isFaceConnected(base), 'base figure $id is not face-connected');

  // --- Correct answer: a true lattice rotation of the base figure. ---
  final nonIdentity = rotations.where((m) => !isIdentity(m)).toList();
  final correct = _pickDistinctRotation(base, nonIdentity, rand);
  assert(!sameShape(correct, base), '$id: correct rotation maps to itself');

  // --- Distractors, each validated against everything already produced. ---
  final mirror = _mirrorDistractor(base, [base, correct], rand);
  final subtract = _subtractDistractor(base, rand);
  final shift = _shiftDistractor(base, [correct, mirror], rand);

  final allSets = [correct, mirror, subtract, shift];
  for (var i = 0; i < allSets.length; i++) {
    for (var j = i + 1; j < allSets.length; j++) {
      assert(!sameShape(allSets[i], allSets[j]),
          '$id: choices $i and $j are the same shape');
    }
  }

  // Exactly one choice may be a rotation of the base figure.
  final rotationMatches =
      allSets.where((s) => isLatticeRotationOf(base, s)).length;
  assert(rotationMatches == 1,
      '$id: expected exactly 1 rotation match, got $rotationMatches');

  // --- Build choices, assign letter ids, shuffle order. ---
  // The display rotations are chosen so every cube of every figure is fully
  // visible: an occluded cube would make the image ambiguous (the prompt
  // could be interpreted as a different shape), which is a correctness bug
  // for a view-recognition task.
  final choiceRotation =
      _choiceRotationFor(index, [correct, mirror, subtract, shift]);
  final labeled = <Map<String, dynamic>>[
    _choiceJson(ChoiceAlgorithm.rotation, correct, choiceRotation, true),
    _choiceJson(ChoiceAlgorithm.mirror, mirror, choiceRotation, false),
    _choiceJson(ChoiceAlgorithm.subtraction, subtract, choiceRotation, false),
    _choiceJson(ChoiceAlgorithm.shift, shift, choiceRotation, false),
  ];
  labeled.shuffle(rand);

  final letters = ['A', 'B', 'C', 'D'];
  final choices = <VisualChoice>[];
  for (var i = 0; i < labeled.length; i++) {
    final e = labeled[i];
    choices.add(VisualChoice(
      id: letters[i],
      cubes: (e['cubes'] as List<Cube>),
      rotation: e['rotation'] as Rotation,
      isCorrect: e['is_correct'] as bool,
      algorithm: e['algorithm'] as ChoiceAlgorithm,
    ));
  }

  final promptRotation = _promptRotationFor(index, base);
  final explanation = _explanationFor(choices);

  return Question(
    id: id,
    type: 'visual_match',
    difficulty: _difficultyFor(base.length),
    tags: ['rotation', 'cubes'],
    explanation: explanation,
    payload: VisualMatchPayload(
      baseCubes: base,
      promptRotation: promptRotation,
      choices: choices,
    ),
  ).toJson();
}

Map<String, dynamic> _choiceJson(
  ChoiceAlgorithm algorithm,
  List<Cube> cubes,
  Rotation rotation,
  bool isCorrect,
) =>
    {
      'algorithm': algorithm,
      'cubes': cubes,
      'rotation': rotation,
      'is_correct': isCorrect,
    };

/// Deterministically picks a display rotation under which every cube of [base]
/// is visible, so the prompt figure cannot be misread.
///
/// Prefers the rotation the question already had (stable output), then the
/// themed list, then generic oblique views. Throws if none works, so a future
/// base figure that cannot be shown unambiguously fails loudly at generation
/// time instead of shipping an ambiguous prompt.
Rotation _promptRotationFor(int index, List<Cube> base) {
  final preferred = _promptRotations[index % _promptRotations.length];
  for (final r in _displayRotationCandidates(
      [preferred, ..._promptRotations, ..._fallbackDisplayRotations])) {
    if (hiddenCubes(base, r).isEmpty) return r;
  }
  throw StateError(
      'No display rotation shows every cube of question ${index + 1}');
}

/// Deterministically picks a display rotation under which every cube of every
/// [choiceSets] is visible (all four choices share one rotation per question).
Rotation _choiceRotationFor(int index, List<List<Cube>> choiceSets) {
  final preferred = _choiceRotations[index % _choiceRotations.length];
  for (final r in _displayRotationCandidates(
      [preferred, ..._choiceRotations, ..._fallbackDisplayRotations])) {
    if (choiceSets.every((s) => hiddenCubes(s, r).isEmpty)) return r;
  }
  throw StateError(
      'No display rotation shows every cube of every choice of question '
      '${index + 1}');
}

/// Deduplicates rotations by value and returns them in order.
List<Rotation> _displayRotationCandidates(List<Rotation> input) {
  final seen = <String>{};
  return [
    for (final r in input)
      if (seen.add('${r.x},${r.y},${r.z}')) r,
  ];
}

/// Returns a rotated version of [base] that differs from the base set. Tries
/// candidate rotations in random order so the same base can yield varied
/// answers if desired.
List<Cube> _pickDistinctRotation(
  List<Cube> base,
  List<List<List<int>>> candidates,
  Random rand,
) {
  final shuffled = List.of(candidates)..shuffle(rand);
  for (final m in shuffled) {
    final rotated = rotateCubes(base, m);
    if (!sameShape(rotated, base)) return rotated;
  }
  // Base is rotationally symmetric under every rotation (shouldn't happen for
  // the asymmetric shapes in _baseShapes); fall back to identity-in-result.
  return rotateCubes(base, shuffled.first);
}

Cube _negate(Cube c, int axis) {
  switch (axis) {
    case 0:
      return Cube(-c.x, c.y, c.z);
    case 1:
      return Cube(c.x, -c.y, c.z);
    default:
      return Cube(c.x, c.y, -c.z);
  }
}

List<Cube> _mirrorDistractor(
  List<Cube> base,
  List<List<Cube>> excluded,
  Random rand,
) {
  final axes = [0, 1, 2]..shuffle(rand);
  for (final axis in axes) {
    final mirrored = [for (final c in base) _negate(c, axis)];
    // A mirror that is itself a rotation (or a mere translation) of the base
    // would be a second correct answer; skip it.
    if (isLatticeRotationOf(base, mirrored)) continue;
    if (excluded.every((e) => !sameShape(mirrored, e))) return mirrored;
  }
  throw StateError(
      'base figure is achiral: every mirror image is a rotation of itself');
}

List<Cube> _subtractDistractor(List<Cube> base, Random rand) {
  final set = base.toSet();
  final tips = base.where((c) => faceDegree(c, set) == 1).toList();
  final candidates = tips.isEmpty ? List.of(base) : tips;
  candidates.shuffle(rand);
  for (final c in candidates) {
    final remaining = base.where((o) => o != c).toList();
    if (isFaceConnected(remaining)) return remaining;
  }
  return base.sublist(1);
}

List<Cube> _shiftDistractor(
  List<Cube> base,
  List<List<Cube>> excluded,
  Random rand,
) {
  final set = base.toSet();
  final tips = base.where((c) => faceDegree(c, set) == 1).toList();
  final movable = (tips.isEmpty ? List.of(base) : tips)..shuffle(rand);

  final deltas = <Cube>[
    const Cube(1, 0, 0),
    const Cube(-1, 0, 0),
    const Cube(0, 1, 0),
    const Cube(0, -1, 0),
    const Cube(0, 0, 1),
    const Cube(0, 0, -1),
    const Cube(1, 1, 0),
    const Cube(-1, 1, 0),
    const Cube(1, 0, 1),
    const Cube(0, 1, 1),
    const Cube(-1, -1, 0),
    const Cube(0, -1, -1),
  ]..shuffle(rand);

  for (final c in movable) {
    final without = base.where((o) => o != c).toList();
    for (final d in deltas) {
      final moved = c + d;
      if (set.contains(moved)) continue;
      final candidate = [...without, moved];
      if (!isFaceConnected(candidate)) continue;
      if (isLatticeRotationOf(base, candidate)) continue;
      if (excluded.any((e) => sameShape(candidate, e))) continue;
      return candidate;
    }
  }

  // Fallback (extremely unlikely): shift the first cube one step along +x.
  final moved = base.first + const Cube(1, 0, 0);
  return [...base.sublist(1), moved];
}

String _explanationFor(List<VisualChoice> choices) {
  final correct = choices.firstWhere((c) => c.isCorrect).id;
  return 'Rotate the base figure mentally and match its shape. '
      'Choice $correct is the same figure reoriented; the other choices are '
      'structurally different (mirrored, missing a cube, or with a cube moved).';
}

int _difficultyFor(int cubeCount) {
  if (cubeCount <= 3) return 1;
  if (cubeCount == 4) return 2;
  return 3;
}

const List<Rotation> _promptRotations = [
  Rotation(x: 20, y: -30, z: 0),
  Rotation(x: -20, y: 30, z: 0),
  Rotation(x: 25, y: -45, z: 0),
  Rotation(x: -25, y: 45, z: 0),
  Rotation(x: 15, y: -20, z: 10),
  Rotation(x: 20, y: 35, z: 0),
];

const List<Rotation> _choiceRotations = [
  Rotation(x: 20, y: 60, z: 0),
  Rotation(x: -20, y: -60, z: 0),
  Rotation(x: 20, y: 60, z: 15),
  Rotation(x: 25, y: 30, z: 0),
  Rotation(x: -15, y: 55, z: 0),
  Rotation(x: 20, y: -70, z: 0),
];

/// Generic oblique views used when the themed rotations hide a cube. Oblique
/// angles (away from the principal axes) expose the concavities of a figure,
/// so at least one of these works for any face-connected polycube in the bank.
const List<Rotation> _fallbackDisplayRotations = [
  Rotation(x: 15, y: -30, z: 0),
  Rotation(x: 20, y: -20, z: 10),
  Rotation(x: 30, y: -40, z: 0),
  Rotation(x: 10, y: -35, z: 5),
  Rotation(x: 25, y: -25, z: 0),
  Rotation(x: 15, y: -45, z: 10),
  Rotation(x: 35, y: -30, z: 0),
  Rotation(x: 20, y: -50, z: 5),
  Rotation(x: 12, y: -22, z: 8),
  Rotation(x: 28, y: -35, z: 0),
  Rotation(x: 18, y: -15, z: 12),
  Rotation(x: 22, y: -60, z: 0),
];

/// A catalog of face-connected, chiral polycube base figures (4-6 cubes each).
///
/// Every figure MUST be chiral (no mirror image is a rotation of itself),
/// otherwise the mirror distractor would be a second valid answer. The
/// generator validates this and throws if any figure is achiral.
List<List<Cube>> _baseShapes() => [
      // L-tetromino (4).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(1, 1, 1)],
      // Tall L (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(1, 1, 1), const Cube(1, 2, 1)],
      // Bent riser (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 0, 1), const Cube(1, 1, 1), const Cube(2, 1, 1)],
      // Zigzag (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(2, 1, 0), const Cube(2, 1, 1)],
      // Zigzag with top step (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(2, 1, 0), const Cube(1, 1, 1)],
      // S-shape (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(1, 1, 1), const Cube(2, 1, 1)],
      // Square plus diagonal arm (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(0, 1, 0), const Cube(1, 1, 0), const Cube(1, 1, 1), const Cube(2, 1, 1)],
      // Ladder corner (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(2, 0, 0), const Cube(1, 0, 1), const Cube(1, 1, 1), const Cube(2, 1, 1)],
      // Branch with vertical rise (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 0, 1), const Cube(2, 0, 1), const Cube(1, 1, 0)],
      // Corner with top (4).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(0, 1, 0), const Cube(0, 1, 1)],
      // S with tail (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(1, 1, 1), const Cube(2, 1, 1), const Cube(0, 0, 1)],
      // Elongated corner (5).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(2, 0, 0), const Cube(2, 0, 1), const Cube(2, 1, 1)],
      // S with tall tail (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(1, 1, 1), const Cube(2, 1, 1), const Cube(2, 2, 1)],
      // Rising zigzag (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(2, 1, 0), const Cube(2, 1, 1), const Cube(2, 2, 1)],
      // Elbow with bar (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(2, 0, 0), const Cube(2, 0, 1), const Cube(2, 1, 1), const Cube(1, 1, 1)],
      // Offset square arm (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(0, 1, 0), const Cube(1, 1, 0), const Cube(2, 1, 0), const Cube(2, 1, 1)],
      // Tall folded arm (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(1, 1, 1), const Cube(0, 1, 1), const Cube(1, 2, 1)],
      // Zigzag with outrigger (6).
      [const Cube(0, 0, 0), const Cube(1, 0, 0), const Cube(1, 1, 0), const Cube(2, 1, 0), const Cube(2, 1, 1), const Cube(2, 0, 1)],
    ];
