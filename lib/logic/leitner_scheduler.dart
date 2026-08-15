import '../models/progress_entry.dart';
import 'date_utils.dart';

/// Leitner-box spaced-repetition scheduler.
///
/// Every question lives in a box (1-5). Correct → move up one box; wrong →
/// reset to box 1. Next review date is `now + interval[box]`.
class LeitnerScheduler {
  static const int maxBox = 5;

  static const Map<int, int> _intervals = {1: 1, 2: 2, 3: 4, 4: 7, 5: 14};

  static int intervalDays(int box) => _intervals[box.clamp(1, maxBox)]!;

  static ProgressEntry apply(ProgressEntry entry, bool correct, DateTime now) {
    final newBox = correct
        ? (entry.box >= maxBox ? maxBox : entry.box + 1)
        : ProgressEntry.initialBox;
    return ProgressEntry(
      questionId: entry.questionId,
      box: newBox,
      nextReviewDate: now.add(Duration(days: intervalDays(newBox))),
      timesSeen: entry.timesSeen + 1,
      timesCorrect: entry.timesCorrect + (correct ? 1 : 0),
    );
  }

  static bool isDue(ProgressEntry entry, DateTime now) {
    final due = dateOnly(entry.nextReviewDate);
    final today = dateOnly(now);
    return due.isBefore(today) || due.isAtSameMomentAs(today);
  }
}
