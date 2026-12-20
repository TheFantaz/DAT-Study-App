import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../models/question.dart';

/// Procedurally generates DAT PAT-style Angle Ranking (`angle_ranking`)
/// questions.
///
/// Matches official DAT conventions:
/// - four distinct angles labeled 1–4, spanning acute, near-right, and obtuse
///   ranges (strictly between 15° and 165°, never near 0° or 180°);
/// - tight, realistic differences between adjacent angles (3°–5°);
/// - arbitrary orientations for all four wedges across `[0°, 360°)`;
/// - intentionally varying and asymmetric ray lengths (`[0.55, 1.0]`) both
///   across angles and between the two rays of a single angle so test-takers
///   cannot cheat by eyeballing endpoint chord distances;
/// - DAT-style structured distractors so elimination strategies work cleanly
///   (no wrong extreme appears in 3+ choices).
class AngleRankingGenerator {
  static const Uuid _uuid = Uuid();

  /// Generates a single fresh Angle Ranking question.
  ///
  /// Pass [id] to override the UUID (e.g. for deterministic seed generation).
  /// Pass [uniformGap] = true to force a constant arithmetic step between all
  /// four angles; when false, the generator mixes uniform ladders and
  /// realistic slightly uneven 3°–5° steps.
  static Question generateOne({
    Random? rand,
    String? id,
    bool uniformGap = false,
    bool? sharedLines,
    bool varyRayLengths = true,
  }) {
    final rng = rand ?? Random();
    final questionId = id ?? 'ar-${_uuid.v4()}';

    // --- Four angles across acute, near-right, and obtuse buckets ---
    final useUniform = uniformGap || rng.nextBool();
    final List<int> gaps;
    if (useUniform) {
      final g = 3 + rng.nextInt(3); // 3..5°
      gaps = [g, g, g];
    } else {
      // Natural DAT mix: adjacent differences of 3°, 4°, or 5°.
      gaps = [for (var i = 0; i < 3; i++) 3 + rng.nextInt(3)];
    }
    final totalSpan = gaps.fold<int>(0, (sum, g) => sum + g);
    final start = _pickStartAngle(rng, totalSpan);
    final sorted = <double>[start.toDouble()];
    var current = start;
    for (final g in gaps) {
      current += g;
      sorted.add(current.toDouble());
    }

    // --- Assign sorted measures to labels 1–4 in random order ---
    final labels = [1, 2, 3, 4]..shuffle(rng);
    final angles = List<double>.filled(4, 0);
    for (var i = 0; i < 4; i++) {
      angles[labels[i] - 1] = sorted[i];
    }

    // --- Random orientation for all 4 wedges across [0°, 360°) ---
    final rotations = [for (var i = 0; i < 4; i++) rng.nextDouble() * 360.0];

    // --- Varying & asymmetric ray lengths (0.55..1.0 of max ray length) ---
    final rayLengths = varyRayLengths
        ? [
            for (var i = 0; i < 4; i++)
              [
                _round2(0.55 + rng.nextDouble() * 0.45),
                _round2(0.55 + rng.nextDouble() * 0.45),
              ],
          ]
        : const <List<double>>[];

    // --- Correct ranking (smallest -> largest) ---
    final order = List.generate(4, (i) => i)
      ..sort((a, b) => sorted[a].compareTo(sorted[b]));
    final rankedLabels = [for (final i in order) labels[i]];
    final correct = rankedLabels.join('-');

    // --- DAT-style structured distractors ---
    final choices = _buildStructuredChoices(rankedLabels, rng);
    final correctIndex = choices.indexOf(correct);

    final minGap = gaps.reduce(min);
    final explanation = 'Rank the four angles from smallest to largest. '
        'Correct order: $correct — ${order.map((i) => 'angle ${labels[i]} '
            'is ${formatAngleDegrees(sorted[i])}').join(', ')}.';

    return Question(
      id: questionId,
      type: 'angle_ranking',
      difficulty: _difficultyFor(minGap),
      tags: const ['angles', 'ranking'],
      explanation: explanation,
      payload: AngleRankingPayload(
        angles: angles,
        sharedLines: sharedLines ?? false,
        rotations: rotations,
        rayLengths: rayLengths,
        choices: choices,
        correctIndex: correctIndex,
      ),
    );
  }

  /// Generates [count] fresh questions, avoiding identical `(angles)` sets
  /// back-to-back within the batch.
  static List<Question> generateBatch(int count, {Random? rand}) {
    final rng = rand ?? Random();
    final questions = <Question>[];
    String? prevSignature;

    for (var i = 0; i < count; i++) {
      Question q;
      String sig;
      var attempts = 0;
      do {
        q = generateOne(rand: rng);
        final sorted = [...(q.payload as AngleRankingPayload).angles]..sort();
        sig = sorted.join(',');
        attempts++;
      } while (sig == prevSignature && attempts < 10);
      prevSignature = sig;
      questions.add(q);
    }
    return questions;
  }

  /// Picks a starting angle so the full 4-angle ladder spans `[15°, 165°]`
  /// with balanced coverage of acute, near-right (~90°), and obtuse sets.
  static int _pickStartAngle(Random rng, int totalSpan) {
    final maxStart = 165 - totalSpan;
    final bucket = rng.nextInt(3);
    return switch (bucket) {
      // Acute (starts 15..70)
      0 => 15 + rng.nextInt((min(70, maxStart) - 15 + 1).clamp(1, 200)),
      // Near-right (centers around 80..95)
      1 => 70 + rng.nextInt((min(100, maxStart) - 70 + 1).clamp(1, 200)),
      // Obtuse (starts 101..maxStart)
      _ => 101 + rng.nextInt((maxStart - 101 + 1).clamp(1, 200)),
    };
  }

  /// Builds 4 unique, shuffled answer permutations following official DAT
  /// distractor symmetry so extremes-first elimination works properly and no
  /// wrong smallest/largest label ever dominates 3 choices.
  static List<String> _buildStructuredChoices(List<int> r, Random rng) {
    final a = r[0];
    final b = r[1];
    final c = r[2];
    final d = r[3];

    final patterns = <List<String>>[
      // Pattern A: 2 start with a, 2 start with b; 2 end with d, 2 end with c.
      [
        '$a-$b-$c-$d',
        '$a-$b-$d-$c',
        '$b-$a-$c-$d',
        '$b-$a-$d-$c',
      ],
      // Pattern B: 2/2 split on both ends, including a middle swap.
      [
        '$a-$b-$c-$d',
        '$a-$c-$b-$d',
        '$b-$a-$d-$c',
        '$b-$c-$a-$d',
      ],
      // Pattern C: true extremes mostly intact; close-pair tiebreakers.
      [
        '$a-$b-$c-$d',
        '$a-$c-$b-$d',
        '$b-$a-$c-$d',
        '$a-$b-$d-$c',
      ],
    ];

    final selected = List<String>.of(patterns[rng.nextInt(patterns.length)]);
    selected.shuffle(rng);
    return selected;
  }

  /// Formats a degree value cleanly without losing fractional precision.
  static String formatAngleDegrees(double value) {
    if ((value - value.roundToDouble()).abs() < 1e-6) {
      return '${value.round()}°';
    }
    return '${value.toStringAsFixed(1)}°';
  }

  static double _round2(double v) => (v * 100).roundToDouble() / 100.0;

  static int _difficultyFor(int minGap) {
    if (minGap <= 3) return 3;
    if (minGap == 4) return 2;
    return 1;
  }
}
