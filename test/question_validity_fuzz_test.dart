import 'package:flutter_test/flutter_test.dart';

import '../tool/verify_questions.dart';

void main() {
  group('100-seed independent oracle fuzz', () {
    for (final type in const [
      'visual_match',
      'angle_ranking',
      'cube_counting',
      'hole_punching',
      'keyhole',
    ]) {
      test('$type passes independent oracle across 100 seeds', () {
        final report = runVerificationSuite(
          types: [type],
          seedStart: 1,
          seedCount: 100,
        );

        final summary = report.summaries.single;
        expect(summary.seedCount, 100);
        expect(summary.questionCount, greaterThanOrEqualTo(100));
        expect(
          summary.uniqueFigures,
          greaterThan(20),
          reason: '$type should produce diverse figures across 100 seeds',
        );
        expect(
          summary.failures,
          0,
          reason:
              '$type had ${summary.failures} conflict(s): '
              '${report.conflicts.take(5).map((c) => 'seed=${c.seed} ${c.reason}').join('; ')}',
        );
      });
    }
  });
}
