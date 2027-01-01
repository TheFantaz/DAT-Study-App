import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/generators/cube_counting_generator.dart';
import 'package:dat_study_app/logic/generators/session_question_generator.dart';
import 'package:dat_study_app/models/question.dart';

/// Independent brute-force 3D voxel neighbor counter used as a ground-truth
/// oracle against [countPaintedSides] and [cubesWithPaintedSides].
(Map<int, int>, Map<int, Set<(int, int, int)>>) _bruteForcePaintedSides(
  List<List<int>> heights,
) {
  final voxels = <(int, int, int)>{};
  for (var x = 0; x < heights.length; x++) {
    for (var y = 0; y < heights[x].length; y++) {
      for (var z = 0; z < heights[x][y]; z++) {
        voxels.add((x, y, z));
      }
    }
  }

  final counts = <int, int>{for (var s = 0; s <= 5; s++) s: 0};
  final bySides = <int, Set<(int, int, int)>>{
    for (var s = 0; s <= 5; s++) s: <(int, int, int)>{},
  };

  const paintableDirs = [
    (1, 0, 0),
    (-1, 0, 0),
    (0, 1, 0),
    (0, -1, 0),
    (0, 0, 1),
  ];

  for (final v in voxels) {
    var exposed = 0;
    for (final (dx, dy, dz) in paintableDirs) {
      if (!voxels.contains((v.$1 + dx, v.$2 + dy, v.$3 + dz))) {
        exposed++;
      }
    }
    counts[exposed] = counts[exposed]! + 1;
    bySides[exposed]!.add(v);
  }

  return (counts, bySides);
}

bool _isFourConnected(List<List<int>> heights) {
  final occupied = <(int, int)>{};
  for (var x = 0; x < heights.length; x++) {
    for (var y = 0; y < heights[x].length; y++) {
      if (heights[x][y] > 0) occupied.add((x, y));
    }
  }
  if (occupied.isEmpty) return false;

  final start = occupied.first;
  final seen = <(int, int)>{start};
  final queue = Queue<(int, int)>()..add(start);
  while (queue.isNotEmpty) {
    final (x, y) = queue.removeFirst();
    for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final n = (x + dx, y + dy);
      if (occupied.contains(n) && seen.add(n)) {
        queue.add(n);
      }
    }
  }
  return seen.length == occupied.length;
}

int _sumHeights(List<List<int>> heights) {
  var total = 0;
  for (final col in heights) {
    for (final h in col) {
      total += h;
    }
  }
  return total;
}

void main() {
  test('hasUnambiguousTopVisibility catches ray, paired, and invalid stacks', () {
    expect(hasUnambiguousTopVisibility(const []), isFalse);
    expect(hasUnambiguousTopVisibility(const [[0, 0], [0, 0]]), isFalse);
    expect(hasUnambiguousTopVisibility(const [[1, -1]]), isFalse);

    // Disconnected (diagonal only).
    expect(
      hasUnambiguousTopVisibility(const [
        [1, 0],
        [0, 1],
      ]),
      isFalse,
    );

    // Exact diagonal ray occlusion at t = 1: (0,0) h=1 hidden by (1,1) h=2.
    expect(
      hasUnambiguousTopVisibility(const [
        [1, 1],
        [1, 2],
      ]),
      isFalse,
    );

    // Exact diagonal ray occlusion at t = 2: (0,0) h=1 hidden by (2,2) h=3.
    expect(
      hasUnambiguousTopVisibility(const [
        [1, 1, 0],
        [1, 1, 1],
        [0, 1, 3],
      ]),
      isFalse,
    );

    // Paired adjacent occlusion: (0,0) h=1 hidden by (1,0) h=2 AND (0,1) h=2
    // even though (1,1) is empty!
    expect(
      hasUnambiguousTopVisibility(const [
        [1, 2],
        [2, 0],
      ]),
      isFalse,
    );

    // Paired non-adjacent 2D occlusion: (0,0) h=1 hidden by (2,1) h=3 and (1,2) h=3.
    expect(
      hasUnambiguousTopVisibility(const [
        [1, 1, 1],
        [1, 0, 3],
        [1, 3, 0],
      ]),
      isFalse,
    );

    // Single taller front-right neighbor still leaves left 50% top triangle clean.
    expect(
      hasUnambiguousTopVisibility(const [
        [1, 0],
        [2, 0],
      ]),
      isTrue,
    );

    // Classic stepped DAT stack is completely unambiguous.
    expect(
      hasUnambiguousTopVisibility(const [
        [4, 2, 1],
        [2, 2, 1],
        [1, 1, 0],
      ]),
      isTrue,
    );
  });

  test('hasNoAmbiguousHoles rejects blind pockets and accepts open gaps', () {
    // Pixel-identical counterexample A (hole at (1,1)) and B (hidden cube at (1,1))
    // from #28 MUST both be rejected.
    const holeA = [
      [3, 2, 2],
      [2, 0, 2],
      [2, 2, 0],
    ];
    const hiddenB = [
      [3, 2, 2],
      [2, 1, 2],
      [2, 2, 0],
    ];
    expect(hasNoAmbiguousHoles(holeA), isFalse);
    expect(hasUnambiguousTopVisibility(holeA), isFalse);
    expect(hasUnambiguousTopVisibility(hiddenB), isFalse);

    // Front-enclosed height-0 corner behind height-1 neighbors.
    const frontEnclosedCorner = [
      [0, 1],
      [1, 1],
    ];
    expect(hasNoAmbiguousHoles(frontEnclosedCorner), isFalse);
    expect(hasUnambiguousTopVisibility(frontEnclosedCorner), isFalse);

    // Hypothetical h=0 -> 1 ray-occluded empty cell even when NOT front-enclosed.
    const rayOccludedHole = [
      [0, 0, 1],
      [0, 2, 1],
      [1, 1, 1],
    ];
    expect(hasNoAmbiguousHoles(rayOccludedHole), isFalse);
    expect(hasUnambiguousTopVisibility(rayOccludedHole), isFalse);

    // Hypothetical h=0 -> 1 paired 2D-occluded empty cell.
    const nonAdjacentHole = [
      [0, 0, 1],
      [0, 0, 3],
      [1, 3, 1],
    ];
    expect(hasNoAmbiguousHoles(nonAdjacentHole), isFalse);
    expect(hasUnambiguousTopVisibility(nonAdjacentHole), isFalse);

    // Valid open gaps (at least one front neighbor is 0, z=0 floor visible,
    // and raising h=0 -> 1 stays clearly visible) MUST be accepted.
    const openStepGap = [
      [3, 2, 1],
      [2, 1, 0],
      [1, 0, 0],
    ];
    expect(hasNoAmbiguousHoles(openStepGap), isTrue);
    expect(hasUnambiguousTopVisibility(openStepGap), isTrue);

    const openSideNotch = [
      [2, 0, 0],
      [2, 1, 0],
      [2, 2, 1],
    ];
    expect(hasNoAmbiguousHoles(openSideNotch), isTrue);
    expect(hasUnambiguousTopVisibility(openSideNotch), isTrue);
  });

  test('perturbation oracle: no h=0->1 or h->h-1 ambiguity across 250 seeds', () {
    for (var seed = 0; seed < 250; seed++) {
      final heights = CubeCountingGenerator.generateFigure(rng: Random(seed));
      expect(
        hasNoAmbiguousHoles(heights),
        isTrue,
        reason: 'seed $seed has ambiguous hole: $heights',
      );

      for (var x = 0; x < heights.length; x++) {
        for (var y = 0; y < heights[x].length; y++) {
          final h = heights[x][y];
          if (h == 0) {
            // Front floor must not be blocked on both +x and +y.
            final rightFront = (x + 1 < heights.length && y < heights[x + 1].length)
                ? heights[x + 1][y]
                : 0;
            final leftFront = (y + 1 < heights[x].length) ? heights[x][y + 1] : 0;
            expect(
              rightFront >= 1 && leftFront >= 1,
              isFalse,
              reason: 'seed $seed cell ($x,$y) is front-enclosed h=0: $heights',
            );

            // Raising h from 0 -> 1 must have a clearly visible top diamond.
            final raised = [for (final col in heights) [...col]];
            raised[x][y] = 1;
            // Verify diagonal ray from (x,y,1) is clear.
            for (var t = 1;
                x + t < raised.length && y + t < raised[x + t].length;
                t++) {
              expect(
                raised[x + t][y + t],
                lessThan(1 + t),
                reason: 'seed $seed raised ($x,$y) ray-occluded by t=$t: $heights',
              );
            }
          } else {
            // Occupied column top cube must be unobstructed along (+1,+1,+1).
            for (var t = 1;
                x + t < heights.length && y + t < heights[x + t].length;
                t++) {
              expect(
                heights[x + t][y + t],
                lessThan(h + t),
                reason: 'seed $seed cell ($x,$y) h=$h ray-occluded by t=$t: $heights',
              );
            }
          }
        }
      }
    }
  });

  test('generateFigure passes invariants and matches brute-force oracle over 250 seeds', () {
    final signatures = <String>{};
    var sawZeroPainted = false;
    var sawFivePainted = false;

    for (var seed = 0; seed < 250; seed++) {
      final heights = CubeCountingGenerator.generateFigure(rng: Random(seed));
      expect(heights, isNotEmpty);

      for (final col in heights) {
        expect(col, isNotEmpty);
        for (final h in col) {
          expect(h, greaterThanOrEqualTo(0));
        }
      }

      expect(_isFourConnected(heights), isTrue, reason: 'seed $seed disconnected');
      expect(
        hasUnambiguousTopVisibility(heights),
        isTrue,
        reason: 'seed $seed failed top visibility: $heights',
      );

      final total = _sumHeights(heights);
      expect(total, inInclusiveRange(10, 22), reason: 'seed $seed total=$total');

      final counts = countPaintedSides(heights);
      expect(counts.keys.toSet(), {0, 1, 2, 3, 4, 5});

      final (oracleCounts, oracleSets) = _bruteForcePaintedSides(heights);
      expect(counts, equals(oracleCounts), reason: 'seed $seed counts mismatch');
      expect(
        counts.values.fold<int>(0, (a, b) => a + b),
        total,
        reason: 'seed $seed tally sum mismatch',
      );

      final nonZeroBuckets = counts.values.where((c) => c >= 1).length;
      expect(nonZeroBuckets, greaterThanOrEqualTo(3), reason: 'seed $seed');

      for (var s = 0; s <= 5; s++) {
        expect(
          cubesWithPaintedSides(heights, s),
          equals(oracleSets[s]),
          reason: 'seed $seed cubesWithPaintedSides($s) mismatch',
        );
      }

      if (counts[0]! > 0) sawZeroPainted = true;
      if (counts[5]! > 0) sawFivePainted = true;
      signatures.add(jsonEncode(heights));
    }

    expect(signatures.length, greaterThan(100),
        reason: 'Expected rich procedural diversity across 250 seeds');
    expect(sawFivePainted, isTrue,
        reason: 'Expected some generated figures to include 5-painted tops');
    expect(sawZeroPainted, isTrue,
        reason: 'Expected some generated figures to include 0-painted buried cubes');
  });

  test('generateBatch emits valid grouped multi-part questions and enforces zero-answer rule', () {
    expect(CubeCountingGenerator.generateBatch(count: 0, rng: Random(1)), isEmpty);

    for (final count in [1, 3, 7, 15, 30]) {
      final batch = CubeCountingGenerator.generateBatch(
        count: count,
        rng: Random(100 + count),
        partsPerFigure: 3,
      );
      expect(batch.length, count);

      // Unique IDs across the whole batch.
      final ids = batch.map((q) => q.id).toSet();
      expect(ids.length, count);

      // Group by figureIndex and validate consecutive grouping.
      var i = 0;
      var expectedFigIdx = 1;
      while (i < batch.length) {
        final first = batch[i].payload as CubeCountingPayload;
        expect(first.figureIndex, expectedFigIdx);
        final expectedParts = min(3, batch.length - i);
        expect(first.partCount, expectedParts);

        final seenTargets = <int>{};
        final firstHeightsJson = jsonEncode(first.heights);
        final (oracleCounts, oracleSets) = _bruteForcePaintedSides(first.heights);

        for (var p = 0; p < expectedParts; p++) {
          final q = batch[i + p];
          expect(q.type, 'cube_counting');
          expect(q.id, startsWith('cc-'));
          expect(q.id, endsWith('-p${p + 1}'));

          final payload = q.payload as CubeCountingPayload;
          expect(payload.figureIndex, expectedFigIdx);
          expect(payload.partIndex, p + 1);
          expect(payload.partCount, expectedParts);
          expect(jsonEncode(payload.heights), firstHeightsJson);

          // Distinct targetSides per figure, and never answer == 0.
          expect(seenTargets.add(payload.targetSides), isTrue);
          expect(payload.countsBySides, equals(oracleCounts));
          final correct = payload.countsBySides[payload.targetSides]!;
          expect(correct, greaterThanOrEqualTo(1));

          // 5 strictly ascending non-negative choices containing correct.
          expect(payload.choices.length, 5);
          for (var c = 0; c < 5; c++) {
            expect(payload.choices[c], greaterThanOrEqualTo(0));
            if (c > 0) {
              expect(payload.choices[c], greaterThan(payload.choices[c - 1]));
            }
          }
          expect(payload.correctIndex, inInclusiveRange(0, 4));
          expect(payload.choices[payload.correctIndex], correct);
          expect(payload.correctCount, correct);
          expect(q.correctAnswerIndex, payload.correctIndex);
          expect(q.isCorrectAnswer(payload.correctIndex), isTrue);
          expect(q.choiceCount, 5);

          // Highlight helper matches brute-force oracle.
          expect(
            payload.cubesWithSides(payload.targetSides),
            equals(oracleSets[payload.targetSides]),
          );

          // Explanation includes total cubes and exact answer.
          expect(q.explanation, contains('${payload.totalCubes} total cubes'));
          expect(q.explanation, contains('$correct '));
          expect(q.explanation, contains('Tally:'));
        }

        i += expectedParts;
        expectedFigIdx++;
      }
    }
  });

  test('CubeCountingPayload round-trips cleanly through JSON encode/decode', () {
    final original = CubeCountingGenerator.generateBatch(
      count: 3,
      rng: Random(42),
    ).first;

    final rawJson = jsonEncode(original.toJson());
    final decoded = Question.fromJson(
      jsonDecode(rawJson) as Map<String, dynamic>,
    );

    expect(decoded.id, original.id);
    expect(decoded.type, 'cube_counting');
    expect(decoded.difficulty, original.difficulty);
    expect(decoded.tags, original.tags);
    expect(decoded.explanation, original.explanation);

    final op = original.payload as CubeCountingPayload;
    final dp = decoded.payload as CubeCountingPayload;
    expect(dp.heights, equals(op.heights));
    expect(dp.targetSides, op.targetSides);
    expect(dp.choices, equals(op.choices));
    expect(dp.correctIndex, op.correctIndex);
    expect(dp.figureIndex, op.figureIndex);
    expect(dp.partIndex, op.partIndex);
    expect(dp.partCount, op.partCount);
    expect(dp.totalCubes, op.totalCubes);
    expect(dp.countsBySides, equals(op.countsBySides));
    expect(dp.countsBySides.keys.toSet(), {0, 1, 2, 3, 4, 5});
    expect(dp.cubesWithSides(dp.targetSides), equals(op.cubesWithSides(op.targetSides)));
  });

  test('SessionQuestionGenerator supports cube_counting durations and counts', () {
    const gen = SessionQuestionGenerator();

    expect(
      SessionQuestionGenerator.defaultCountFor(type: 'cube_counting', seconds: 60),
      3,
    );
    expect(
      SessionQuestionGenerator.defaultCountFor(type: 'cube_counting', seconds: 300),
      15,
    );
    for (final seconds in [60, 120, 180, 300, 600, 900, 1800]) {
      final n = SessionQuestionGenerator.defaultCountFor(
        type: 'cube_counting',
        seconds: seconds,
      );
      expect(n, greaterThanOrEqualTo(3));
      expect(n % 3, 0);
    }

    final seeded = SessionQuestionGenerator(rand: Random(7));
    final session = seeded.generateSession(
      type: 'cube_counting',
      seconds: 300,
    );
    expect(session.length, 15);
    expect(session.every((q) => q.type == 'cube_counting'), isTrue);

    final explicit = gen.generateSession(
      type: 'cube_counting',
      seconds: 300,
      count: 6,
    );
    expect(explicit.length, 6);
  });
}
