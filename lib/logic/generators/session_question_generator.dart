import 'dart:math';

import '../../models/question.dart';
import 'angle_ranking_generator.dart';
import 'cube_counting_generator.dart';
import 'hole_punching_generator.dart';
import 'keyhole_generator.dart';
import 'visual_match_generator.dart';

/// Generates fresh question batches on demand for new practice sessions.
class SessionQuestionGenerator {
  final Random? rand;

  const SessionQuestionGenerator({this.rand});

  /// Generates a brand-new queue of questions for a timed session of [type]
  /// lasting [seconds].
  List<Question> generateSession({
    required String type,
    required int seconds,
    int? count,
  }) {
    final targetCount = count ?? defaultCountFor(type: type, seconds: seconds);
    switch (type) {
      case 'visual_match':
        return VisualMatchGenerator.generateBatch(targetCount, rand: rand);
      case 'angle_ranking':
        return AngleRankingGenerator.generateBatch(targetCount, rand: rand);
      case 'cube_counting':
        return CubeCountingGenerator.generateBatch(
          count: targetCount,
          rng: rand,
        );
      case 'hole_punching':
        return HolePunchingGenerator.generateBatch(
          count: targetCount,
          rng: rand,
        );
      case 'keyhole':
        return KeyholeGenerator.generateBatch(
          count: targetCount,
          rng: rand,
        );
      default:
        return const [];
    }
  }

  /// Picks a generous session question count based on category and duration so
  /// fast practice rarely runs out before the timer finishes while keeping
  /// startup snappy.
  static int defaultCountFor({required String type, required int seconds}) {
    switch (type) {
      case 'angle_ranking':
        return (seconds / 12).ceil().clamp(20, 100);
      case 'visual_match':
        return (seconds / 15).ceil().clamp(20, 45);
      case 'cube_counting':
        return (seconds / 60).ceil().clamp(1, 15) * 3;
      case 'hole_punching':
      case 'keyhole':
        return (seconds / 20).ceil().clamp(10, 30);
      default:
        return 0;
    }
  }
}
