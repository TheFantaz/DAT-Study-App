// Standalone Dart script that generates the Angle Ranking seed set.
//
// Run from the project root:
//   dart run tool/generate_angle_ranking_seed.dart
//
// Follows the DAT PAT Angle Ranking format:
//   - four angles labeled 1-4, drawn as wedges (sometimes sharing a common
//     base ray so size differences are easier to compare, sometimes not);
//   - the task is to rank the angles from smallest to largest;
//   - the four answer choices are permutations of "1-2-3-4", exactly one of
//     which is the correct ranking;
//   - the four angles are evenly spaced: a single uniform gap of 3-5 degrees
//     (e.g. 30, 35, 40, 45 or 130, 135, 140, 145), all measures below 180,
//     like the real test;
//   - at least two of the four wedges are randomly rotated about their own
//     center (so the figures stay in place), up to all four, so the set does
//     not share one obvious orientation.
//
// Output is deterministic for a given seed (fixed seed = reproducible bank).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dat_study_app/models/question.dart';

void main() {
  final rand = Random(20260814);
  final questions = <Map<String, dynamic>>[];
  for (var i = 0; i < 20; i++) {
    questions.add(_buildQuestion(index: i, rand: rand));
  }

  final encoder = JsonEncoder.withIndent('  ');
  final out = File('assets/questions/angle_ranking_v1.json');
  out.writeAsStringSync('${encoder.convert(questions)}\n');
  stdout.writeln(
      'Wrote ${questions.length} angle_ranking questions to ${out.path}');
}

Map<String, dynamic> _buildQuestion({required int index, required Random rand}) {
  final id = 'ar-${(index + 1).toString().padLeft(4, '0')}';

  // --- Four evenly spaced measures: one uniform gap per question (3-5°). ---
  // Real DAT angle sets are arithmetic progressions (e.g. 30-35-40-45), so the
  // four openings read as a consistent ladder; mixing a 1° gap with a 4° gap
  // in the same question would look broken.
  final gap = 3 + rand.nextInt(3); // 3..5 degrees
  final start = 20 + rand.nextInt(121); // 20..140
  final sorted = [for (var i = 0; i < 4; i++) (start + gap * i).toDouble()];

  // --- Assign measures to labels 1-4 in random order. ---
  final labels = [1, 2, 3, 4]..shuffle(rand);
  final angles = List<double>.filled(4, 0);
  for (var i = 0; i < 4; i++) {
    angles[labels[i] - 1] = sorted[i];
  }

  // --- Randomly rotate at least 2 (up to all 4) wedges about their center. ---
  // Rotation only changes the on-screen orientation, never the measure; each
  // wedge is drawn with the same ray length and centered in its cell, so the
  // comparison stays fair. Angles are measured under 180 by construction
  // (start + 3*gap <= 155) and validated below.
  final rotations = List<double>.filled(4, 0);
  final rotateCount = 2 + rand.nextInt(3); // 2..4 wedges rotated
  final targets = [0, 1, 2, 3]..shuffle(rand);
  for (var j = 0; j < rotateCount; j++) {
    // Any orientation in [5°, 355°) — clearly rotated, never ~0.
    rotations[targets[j]] = 5 + 350 * rand.nextDouble();
  }

  // --- Correct ranking: labels in increasing measure order. ---
  final order = List.generate(4, (i) => i)
    ..sort((a, b) => sorted[a].compareTo(sorted[b]));
  final correct = order.map((i) => labels[i]).join('-');

  // --- Choices: the correct permutation plus three distinct wrong ones. ---
  final wrong = <String>{};
  while (wrong.length < 3) {
    final p = ([1, 2, 3, 4]..shuffle(rand)).join('-');
    if (p != correct) wrong.add(p);
  }
  final choices = [correct, ...wrong]..shuffle(rand);
  final correctIndex = choices.indexOf(correct);

  assert(angles.toSet().length == 4, '$id: angles are not distinct');
  assert(angles.every((a) => a >= 10 && a < 180), '$id: angle out of range');
  assert(angles.every((a) => a < 180), '$id: angle must be under 180');
  final rotatedCount = rotations.where((r) => r != 0).length;
  assert(rotatedCount >= 2, '$id: fewer than 2 wedges rotated');
  assert(rotations.every((r) => r >= 0 && r < 360),
      '$id: rotation out of range');
  assert(choices.length == 4, '$id: expected 4 choices');
  assert(choices.toSet().length == 4, '$id: duplicate choices');
  assert(choices.every(_isValidPermutation), '$id: malformed permutation');
  assert(correctIndex >= 0 && correctIndex < 4, '$id: correct missing');

  final explanation = 'Rank the four angles from smallest to largest. '
      'Correct order: $correct — ${order.map((i) => 'angle ${labels[i]} '
          'is ${sorted[i].round()}°').join(', ')}.';

  return Question(
    id: id,
    type: 'angle_ranking',
    difficulty: _difficultyFor(gap),
    tags: const ['angles', 'ranking'],
    explanation: explanation,
    payload: AngleRankingPayload(
      angles: angles,
      sharedLines: index.isEven,
      rotations: rotations,
      choices: choices,
      correctIndex: correctIndex,
    ),
  ).toJson();
}

bool _isValidPermutation(String s) {
  final parts = s.split('-');
  if (parts.length != 4) return false;
  final seen = <int>{};
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 1 || n > 4 || !seen.add(n)) return false;
  }
  return true;
}

int _difficultyFor(int gap) {
  if (gap <= 3) return 3;
  if (gap == 4) return 2;
  return 1;
}
