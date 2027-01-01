import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../models/geometry.dart';
import '../../models/question.dart';

/// Procedurally generates PAT-style Visual Matching (`visual_match`) questions.
///
/// Every generated question guarantees:
/// - a face-connected, chiral polycube base figure (4–6 cubes) so none of its
///   mirror images is a lattice rotation of itself;
/// - one correct choice that is a non-identity lattice rotation of the base;
/// - one mirror distractor (single-axis reflection);
/// - one subtraction distractor (one cube removed, still face-connected);
/// - one shift distractor (one cube moved to a new cell, still face-connected
///   and not congruent to the base or any other choice);
/// - all four choices are distinct shapes and exactly one matches the base
///   under a lattice rotation;
/// - display rotations for both the prompt and all four choices leave every
///   cube visible (no occluded cubes).
class VisualMatchGenerator {
  static final List<List<List<int>>> _rotations = allLatticeRotations();
  static final List<List<List<int>>> _nonIdentityRotations =
      _rotations.where((m) => !isIdentity(m)).toList();
  static const Uuid _uuid = Uuid();

  /// Generates a single fresh question with a random chiral polycube shape.
  ///
  /// Pass [id] to override the generated UUID (used by the offline seed tool).
  /// Pass [baseShape] to build from a specific chiral shape instead of growing
  /// a random one.
  /// Pass [shapeIndex] to prefer a themed display rotation slot.
  static Question generateOne({
    Random? rand,
    String? id,
    List<Cube>? baseShape,
    int? shapeIndex,
  }) {
    final rng = rand ?? Random();
    final questionId = id ?? 'vm-${_uuid.v4()}';

    if (baseShape != null) {
      return _buildQuestion(
        id: questionId,
        base: baseShape,
        rand: rng,
        preferredSlot: shapeIndex ?? rng.nextInt(_promptRotations.length),
      );
    }

    // Grow random face-connected chiral polycubes until one satisfies all
    // invariants and has unobstructed prompt & choice display rotations.
    for (var attempt = 0; attempt < 200; attempt++) {
      final cubeCount = 4 + rng.nextInt(3); // 4..6 cubes
      final candidate = _growRandomPolycube(cubeCount, rng);
      if (!_isChiral(candidate)) continue;

      final question = _tryBuildQuestion(
        id: questionId,
        base: candidate,
        rand: rng,
        preferredSlot: rng.nextInt(_promptRotations.length),
        randomizeDisplayOrder: true,
      );
      if (question != null) return question;
    }

    // Fallback to a proven chiral catalog shape (guarantees termination).
    final catalog = chiralBaseShapes();
    final fallbackBase = catalog[rng.nextInt(catalog.length)];
    return _buildQuestion(
      id: questionId,
      base: fallbackBase,
      rand: rng,
      preferredSlot: rng.nextInt(_promptRotations.length),
      randomizeDisplayOrder: true,
    );
  }

  /// Generates [count] fresh questions whose base shapes are mutually distinct
  /// (up to lattice rotation + translation) within the batch.
  static List<Question> generateBatch(int count, {Random? rand}) {
    final rng = rand ?? Random();
    final questions = <Question>[];
    final seenShapes = <List<Cube>>[];

    for (var i = 0; i < count; i++) {
      Question? chosen;
      for (var attempt = 0; attempt < 80; attempt++) {
        final q = generateOne(rand: rng);
        final base = (q.payload as VisualMatchPayload).baseCubes;
        if (seenShapes.any((s) => _isRotationOf(s, base))) continue;
        chosen = q;
        seenShapes.add(base);
        break;
      }
      questions.add(chosen ?? generateOne(rand: rng));
    }
    return questions;
  }

  /// The proven catalog of 18 chiral, face-connected polycubes (4–6 cubes),
  /// preserved for deterministic seed generation and as a fallback.
  static List<List<Cube>> chiralBaseShapes() => [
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

  static bool _isRotationOf(List<Cube> a, List<Cube> b) =>
      a.length == b.length &&
      _rotations.any((m) => sameShape(rotateCubes(a, m), b));

  static bool _isChiral(List<Cube> base) => ![0, 1, 2].any((axis) {
        final mirrored = [for (final c in base) _negate(c, axis)];
        return _isRotationOf(base, mirrored);
      });

  static List<Cube> _growRandomPolycube(int cubeCount, Random rand) {
    final occupied = <Cube>{const Cube(0, 0, 0)};
    final frontier = <Cube>{...faceNeighbors(const Cube(0, 0, 0))};

    while (occupied.length < cubeCount) {
      // Slightly prefer expanding into all 3 axes (compact, 3D, chiral).
      final options = frontier.toList();
      final next = options[rand.nextInt(options.length)];
      frontier.remove(next);
      occupied.add(next);
      for (final n in faceNeighbors(next)) {
        if (!occupied.contains(n)) frontier.add(n);
      }
    }
    return canonicalize(occupied.toList());
  }

  static Question _buildQuestion({
    required String id,
    required List<Cube> base,
    required Random rand,
    required int preferredSlot,
    bool randomizeDisplayOrder = false,
  }) {
    final q = _tryBuildQuestion(
      id: id,
      base: base,
      rand: rand,
      preferredSlot: preferredSlot,
      randomizeDisplayOrder: randomizeDisplayOrder,
    );
    if (q == null) {
      throw StateError('Failed to build visual_match question $id for base $base');
    }
    return q;
  }

  static Question? _tryBuildQuestion({
    required String id,
    required List<Cube> base,
    required Random rand,
    required int preferredSlot,
    bool randomizeDisplayOrder = false,
  }) {
    if (!isFaceConnected(base) || !_isChiral(base)) return null;

    final correct = _pickDistinctRotation(base, _nonIdentityRotations, rand);
    final mirror = _mirrorDistractor(base, [base, correct], rand);
    if (mirror == null) return null;

    final subtract = _subtractDistractor(base, rand);
    final shift = _shiftDistractor(base, [correct, mirror], rand);
    if (shift == null) return null;

    final allSets = [correct, mirror, subtract, shift];
    for (var i = 0; i < allSets.length; i++) {
      for (var j = i + 1; j < allSets.length; j++) {
        if (_isRotationOf(allSets[i], allSets[j])) return null;
      }
    }

    final rotationMatches =
        allSets.where((s) => _isRotationOf(base, s)).length;
    if (rotationMatches != 1) return null;

    final promptRotation = _pickPromptRotation(
      preferredSlot,
      base,
      rand: randomizeDisplayOrder ? rand : null,
    );
    final choiceRotation = _pickChoiceRotation(
      preferredSlot,
      allSets,
      rand: randomizeDisplayOrder ? rand : null,
    );
    if (promptRotation == null || choiceRotation == null) return null;

    final labeled = <({ChoiceAlgorithm algorithm, List<Cube> cubes, Rotation rotation, bool isCorrect})>[
      (algorithm: ChoiceAlgorithm.rotation, cubes: correct, rotation: choiceRotation, isCorrect: true),
      (algorithm: ChoiceAlgorithm.mirror, cubes: mirror, rotation: choiceRotation, isCorrect: false),
      (algorithm: ChoiceAlgorithm.subtraction, cubes: subtract, rotation: choiceRotation, isCorrect: false),
      (algorithm: ChoiceAlgorithm.shift, cubes: shift, rotation: choiceRotation, isCorrect: false),
    ]..shuffle(rand);

    const letters = ['A', 'B', 'C', 'D'];
    final choices = [
      for (var i = 0; i < labeled.length; i++)
        VisualChoice(
          id: letters[i],
          cubes: labeled[i].cubes,
          rotation: labeled[i].rotation,
          isCorrect: labeled[i].isCorrect,
          algorithm: labeled[i].algorithm,
        ),
    ];

    final correctId = choices.firstWhere((c) => c.isCorrect).id;
    final explanation = 'Rotate the base figure mentally and match its shape. '
        'Choice $correctId is the same figure reoriented; the other choices are '
        'structurally different (mirrored, missing a cube, or with a cube moved).';

    return Question(
      id: id,
      type: 'visual_match',
      difficulty: _difficultyFor(base.length),
      tags: const ['rotation', 'cubes'],
      explanation: explanation,
      payload: VisualMatchPayload(
        baseCubes: base,
        promptRotation: promptRotation,
        choices: choices,
      ),
    );
  }

  static Rotation? _pickPromptRotation(
    int preferredSlot,
    List<Cube> base, {
    Random? rand,
  }) {
    final ordered = rand != null
        ? ([..._promptRotations]..shuffle(rand))
        : [_promptRotations[preferredSlot % _promptRotations.length], ..._promptRotations];
    for (final r in _displayRotationCandidates(
        [...ordered, ..._fallbackDisplayRotations])) {
      if (hiddenCubes(base, r).isEmpty) return r;
    }
    return null;
  }

  static Rotation? _pickChoiceRotation(
    int preferredSlot,
    List<List<Cube>> choiceSets, {
    Random? rand,
  }) {
    final ordered = rand != null
        ? ([..._choiceRotations]..shuffle(rand))
        : [_choiceRotations[preferredSlot % _choiceRotations.length], ..._choiceRotations];
    for (final r in _displayRotationCandidates(
        [...ordered, ..._fallbackDisplayRotations])) {
      if (choiceSets.every((s) => hiddenCubes(s, r).isEmpty)) return r;
    }
    return null;
  }

  static List<Rotation> _displayRotationCandidates(List<Rotation> input) {
    final seen = <String>{};
    return [
      for (final r in input)
        if (seen.add('${r.x},${r.y},${r.z}')) r,
    ];
  }

  static List<Cube> _pickDistinctRotation(
    List<Cube> base,
    List<List<List<int>>> candidates,
    Random rand,
  ) {
    final shuffled = List.of(candidates)..shuffle(rand);
    for (final m in shuffled) {
      final rotated = rotateCubes(base, m);
      if (!sameShape(rotated, base)) return rotated;
    }
    return rotateCubes(base, shuffled.first);
  }

  static Cube _negate(Cube c, int axis) => switch (axis) {
        0 => Cube(-c.x, c.y, c.z),
        1 => Cube(c.x, -c.y, c.z),
        _ => Cube(c.x, c.y, -c.z),
      };

  static List<Cube>? _mirrorDistractor(
    List<Cube> base,
    List<List<Cube>> excluded,
    Random rand,
  ) {
    final axes = [0, 1, 2]..shuffle(rand);
    for (final axis in axes) {
      final mirrored = [for (final c in base) _negate(c, axis)];
      if (_isRotationOf(base, mirrored)) continue;
      if (excluded.every((e) => !_isRotationOf(mirrored, e))) return mirrored;
    }
    return null;
  }

  static List<Cube> _subtractDistractor(List<Cube> base, Random rand) {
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

  static List<Cube>? _shiftDistractor(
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
        if (_isRotationOf(base, candidate)) continue;
        if (excluded.any((e) => _isRotationOf(candidate, e))) continue;
        return candidate;
      }
    }
    return null;
  }

  static int _difficultyFor(int cubeCount) {
    if (cubeCount <= 3) return 1;
    if (cubeCount == 4) return 2;
    return 3;
  }

  static const List<Rotation> _promptRotations = [
    Rotation(x: 20, y: -30, z: 0),
    Rotation(x: -20, y: 30, z: 0),
    Rotation(x: 25, y: -45, z: 0),
    Rotation(x: -25, y: 45, z: 0),
    Rotation(x: 15, y: -20, z: 10),
    Rotation(x: 20, y: 35, z: 0),
  ];

  static const List<Rotation> _choiceRotations = [
    Rotation(x: 20, y: 60, z: 0),
    Rotation(x: -20, y: -60, z: 0),
    Rotation(x: 20, y: 60, z: 15),
    Rotation(x: 25, y: 30, z: 0),
    Rotation(x: -15, y: 55, z: 0),
    Rotation(x: 20, y: -70, z: 0),
  ];

  static const List<Rotation> _fallbackDisplayRotations = [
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
}
