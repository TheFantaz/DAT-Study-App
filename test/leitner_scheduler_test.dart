import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/logic/leitner_scheduler.dart';
import 'package:dat_study_app/models/progress_entry.dart';

void main() {
  final now = DateTime(2026, 8, 13, 14, 30);

  test('correct answer moves up one box and schedules the box interval', () {
    final entry = ProgressEntry.newQuestion('q1', now: now);
    final result = LeitnerScheduler.apply(entry, true, now);
    expect(result.box, 2);
    expect(result.nextReviewDate, now.add(const Duration(days: 2)));
    expect(result.timesSeen, 1);
    expect(result.timesCorrect, 1);
  });

  test('wrong answer resets to box 1', () {
    final entry = ProgressEntry(
      questionId: 'q1',
      box: 4,
      nextReviewDate: now,
      timesSeen: 3,
      timesCorrect: 2,
    );
    final result = LeitnerScheduler.apply(entry, false, now);
    expect(result.box, 1);
    expect(result.nextReviewDate, now.add(const Duration(days: 1)));
    expect(result.timesSeen, 4);
    expect(result.timesCorrect, 2);
  });

  test('correct at max box stays at max box', () {
    final entry = ProgressEntry(
      questionId: 'q1',
      box: 5,
      nextReviewDate: now,
      timesSeen: 5,
      timesCorrect: 5,
    );
    final result = LeitnerScheduler.apply(entry, true, now);
    expect(result.box, 5);
    expect(result.nextReviewDate, now.add(const Duration(days: 14)));
  });

  test('isDue compares date-only', () {
    final dueToday = ProgressEntry(
      questionId: 'q1',
      box: 2,
      nextReviewDate: DateTime(2026, 8, 13),
      timesSeen: 1,
      timesCorrect: 1,
    );
    expect(LeitnerScheduler.isDue(dueToday, now), isTrue);

    final dueFuture = ProgressEntry(
      questionId: 'q2',
      box: 2,
      nextReviewDate: DateTime(2026, 8, 14),
      timesSeen: 1,
      timesCorrect: 1,
    );
    expect(LeitnerScheduler.isDue(dueFuture, now), isFalse);
  });
}
