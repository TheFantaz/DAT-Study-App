/// Spaced-repetition state for a single question, keyed by question id in the
/// `box_progress` Hive box.
class ProgressEntry {
  final String questionId;
  final int box; // 1..5 Leitner box
  final DateTime nextReviewDate;
  final int timesSeen;
  final int timesCorrect;

  const ProgressEntry({
    required this.questionId,
    required this.box,
    required this.nextReviewDate,
    required this.timesSeen,
    required this.timesCorrect,
  });

  static const int initialBox = 1;

  factory ProgressEntry.newQuestion(String questionId, {DateTime? now}) =>
      ProgressEntry(
        questionId: questionId,
        box: initialBox,
        nextReviewDate: now ?? DateTime.now(),
        timesSeen: 0,
        timesCorrect: 0,
      );

  Map<String, dynamic> toJson() => {
        'question_id': questionId,
        'box': box,
        'next_review_date': nextReviewDate.toIso8601String(),
        'times_seen': timesSeen,
        'times_correct': timesCorrect,
      };

  factory ProgressEntry.fromJson(Map<String, dynamic> json) => ProgressEntry(
        questionId: json['question_id'] as String,
        box: (json['box'] as num?)?.toInt() ?? initialBox,
        nextReviewDate: DateTime.parse(json['next_review_date'] as String),
        timesSeen: (json['times_seen'] as num?)?.toInt() ?? 0,
        timesCorrect: (json['times_correct'] as num?)?.toInt() ?? 0,
      );
}
