/// Summary of a completed timed or review session, persisted into the
/// `box_sessions` Hive box for future stats/history views.
class SessionResult {
  final String id;
  final String type;
  final String mode; // 'timed' or 'review'
  final DateTime startedAt;
  final Duration targetDuration; // for timed sessions; Duration.zero for review
  final int totalAnswered;
  final int correctCount;
  final List<String> missedQuestionIds;

  const SessionResult({
    required this.id,
    required this.type,
    required this.mode,
    required this.startedAt,
    required this.targetDuration,
    required this.totalAnswered,
    required this.correctCount,
    required this.missedQuestionIds,
  });

  double get accuracy => totalAnswered == 0 ? 0 : correctCount / totalAnswered;

  /// Answered questions per minute (0 if the session was effectively instant).
  double questionsPerMinute({DateTime? endedAt}) {
    final minutes = actualDuration(endedAt: endedAt).inSeconds / 60.0;
    if (minutes <= 0) return 0;
    return totalAnswered / minutes;
  }

  Duration actualDuration({DateTime? endedAt}) =>
      (endedAt ?? startedAt).difference(startedAt);

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'mode': mode,
        'started_at': startedAt.toIso8601String(),
        'target_duration_ms': targetDuration.inMilliseconds,
        'total_answered': totalAnswered,
        'correct_count': correctCount,
        'missed_question_ids': missedQuestionIds,
      };

  factory SessionResult.fromJson(Map<String, dynamic> json) => SessionResult(
        id: json['id'] as String,
        type: json['type'] as String? ?? 'visual_match',
        mode: json['mode'] as String? ?? 'timed',
        startedAt: DateTime.parse(json['started_at'] as String),
        targetDuration:
            Duration(milliseconds: (json['target_duration_ms'] as num?)?.toInt() ?? 0),
        totalAnswered: (json['total_answered'] as num?)?.toInt() ?? 0,
        correctCount: (json['correct_count'] as num?)?.toInt() ?? 0,
        missedQuestionIds: (json['missed_question_ids'] as List<dynamic>?)
                ?.cast<String>() ??
            const [],
      );
}
