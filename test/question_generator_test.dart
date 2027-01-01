import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/angle_ranking_generator.dart';
import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/logic/generators/visual_match_generator.dart';
import 'package:dat_study_app/models/geometry.dart';
import 'package:dat_study_app/models/question.dart';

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

String _expectedRanking(List<double> angles) {
  final order = List.generate(angles.length, (i) => i)
    ..sort((a, b) => angles[a].compareTo(angles[b]));
  return order.map((i) => '${i + 1}').join('-');
}

void main() {
  test('AngleRankingGenerator produces fresh valid DAT-style questions', () {
    final batch1 = AngleRankingGenerator.generateBatch(20);
    final batch2 = AngleRankingGenerator.generateBatch(20);

    // Distinct IDs across batches (not shuffling a fixed pool).
    final ids1 = batch1.map((q) => q.id).toSet();
    final ids2 = batch2.map((q) => q.id).toSet();
    expect(ids1.length, 20);
    expect(ids1.intersection(ids2), isEmpty);

    for (final q in [...batch1, ...batch2]) {
      final p = q.payload as AngleRankingPayload;
      expect(p.angles.length, 4);
      expect(p.angles.toSet().length, 4);
      expect(p.angles.every((a) => a >= 15 && a <= 165), isTrue);

      final sorted = [...p.angles]..sort();
      for (var i = 1; i < sorted.length; i++) {
        expect(sorted[i] - sorted[i - 1], inInclusiveRange(3, 5));
      }

      // Asymmetric varying ray lengths in [0.55, 1.0].
      expect(p.rayLengths.length, 4);
      for (final pair in p.rayLengths) {
        expect(pair.length, 2);
        expect(pair[0], inInclusiveRange(0.55, 1.0));
        expect(pair[1], inInclusiveRange(0.55, 1.0));
      }

      // Valid unique permutations and correct answer matches true ranking.
      expect(p.choices.length, 4);
      expect(p.choices.toSet().length, 4);
      expect(p.choices.every(_isValidPermutation), isTrue);
      final expected = _expectedRanking(p.angles);
      expect(p.correctRanking, expected);
      expect(q.explanation, contains(expected));

      // DAT-style distractor symmetry: no WRONG smallest/largest appears 3+ times.
      final trueSmallest = expected.split('-').first;
      final trueLargest = expected.split('-').last;
      final firstCounts = <String, int>{};
      final lastCounts = <String, int>{};
      for (final c in p.choices) {
        final parts = c.split('-');
        firstCounts[parts.first] = (firstCounts[parts.first] ?? 0) + 1;
        lastCounts[parts.last] = (lastCounts[parts.last] ?? 0) + 1;
      }
      for (final e in firstCounts.entries) {
        if (e.key != trueSmallest) {
          expect(e.value, lessThan(3),
              reason: 'wrong smallest ${e.key} dominates choices: ${p.choices}');
        }
      }
      for (final e in lastCounts.entries) {
        if (e.key != trueLargest) {
          expect(e.value, lessThan(3),
              reason: 'wrong largest ${e.key} dominates choices: ${p.choices}');
        }
      }
    }
  });

  test('VisualMatchGenerator produces fresh valid chiral questions', () {
    final batch1 = VisualMatchGenerator.generateBatch(10, rand: Random(1));
    final batch2 = VisualMatchGenerator.generateBatch(10, rand: Random(2));

    expect(batch1.map((q) => q.id).toSet().length, 10);
    expect(batch1.map((q) => q.id).toSet().intersection(batch2.map((q) => q.id).toSet()),
        isEmpty);

    for (final q in [...batch1, ...batch2]) {
      final p = q.payload as VisualMatchPayload;
      expect(isFaceConnected(p.baseCubes), isTrue);
      expect(hiddenCubes(p.baseCubes, p.promptRotation), isEmpty);

      final matches =
          p.choices.where((c) => isLatticeRotationOf(p.baseCubes, c.cubes)).toList();
      expect(matches.length, 1);
      expect(matches.single.isCorrect, isTrue);

      for (var i = 0; i < p.choices.length; i++) {
        expect(hiddenCubes(p.choices[i].cubes, p.choices[i].rotation), isEmpty);
        for (var j = i + 1; j < p.choices.length; j++) {
          expect(isLatticeRotationOf(p.choices[i].cubes, p.choices[j].cubes), isFalse);
        }
      }

      expect(p.choices.map((c) => c.algorithm).toSet(), {
        ChoiceAlgorithm.rotation,
        ChoiceAlgorithm.mirror,
        ChoiceAlgorithm.subtraction,
        ChoiceAlgorithm.shift,
      });
    }
  });

  test('VisualMatchGenerator choices are pairwise non-congruent under SO(3) (regression for seeds 26, 52, 72, 81)', () {
    for (final seed in [26, 52, 72, 81]) {
      final q = VisualMatchGenerator.generateOne(
        rand: Random(seed),
        id: 'vm-reg-$seed',
      );
      final p = q.payload as VisualMatchPayload;
      for (var i = 0; i < p.choices.length; i++) {
        for (var j = i + 1; j < p.choices.length; j++) {
          expect(
            isLatticeRotationOf(p.choices[i].cubes, p.choices[j].cubes),
            isFalse,
            reason:
                'seed=$seed: ${p.choices[i].id}(${p.choices[i].algorithm.name}) '
                'is a 3D rotation of ${p.choices[j].id}(${p.choices[j].algorithm.name})',
          );
        }
      }
    }
  });

  test('SessionQuestionGenerator dispatches fresh queues per type', () {
    const gen = SessionQuestionGenerator();
    final angles = gen.generateSession(type: 'angle_ranking', seconds: 300);
    final cubes = gen.generateSession(type: 'visual_match', seconds: 300);
    expect(angles.length, greaterThanOrEqualTo(20));
    expect(cubes.length, greaterThanOrEqualTo(20));
    expect(angles.every((q) => q.type == 'angle_ranking'), isTrue);
    expect(cubes.every((q) => q.type == 'visual_match'), isTrue);
  });
}
