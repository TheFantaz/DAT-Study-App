import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/progress_entry.dart';
import '../../models/question.dart';
import '../../logic/leitner_scheduler.dart';
import '../../logic/progress_providers.dart';
import '../../logic/review_controller.dart';
import '../../logic/session_controller.dart';
import '../../logic/streak_service.dart';

/// Invisible widget that watches for session/review completion and persists
/// progress (Leitner box transitions, streak activity, session history).
class ProgressSync extends ConsumerWidget {
  final Widget child;

  const ProgressSync({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(sessionControllerProvider, (prev, next) {
      if (next.status == SessionStatus.finished &&
          prev?.status != SessionStatus.finished) {
        _finalizeTimedSession(ref, next);
      }
    });

    ref.listen(reviewControllerProvider, (prev, next) {
      if (next.isDone && !(prev?.isDone ?? false)) {
        _finalizeReview(ref, next);
      }
    });

    return child;
  }

  void _finalizeTimedSession(WidgetRef ref, SessionState session) {
    final now = DateTime.now();
    final answered = session.queue.take(session.totalAnswered).toList();
    final results = [
      for (final q in answered)
        (q, !session.missedQuestionIds.contains(q.id)),
    ];
    _apply(ref, results, now);
    final result = ref.read(sessionControllerProvider.notifier).buildResult();
    if (result != null) {
      ref.read(progressRepositoryProvider).addSession(result);
    }
  }

  void _finalizeReview(WidgetRef ref, ReviewState review) {
    final now = DateTime.now();
    final results = [
      for (var i = 0; i < review.questions.length; i++)
        (review.questions[i], review.results[i]),
    ];
    _apply(ref, results, now);
  }

  void _apply(
    WidgetRef ref,
    List<(Question, bool)> results,
    DateTime now,
  ) {
    final repo = ref.read(progressRepositoryProvider);
    for (final (q, correct) in results) {
      final existing =
          repo.getProgress(q.id) ?? ProgressEntry.newQuestion(q.id, now: now);
      repo.putProgress(LeitnerScheduler.apply(existing, correct, now));
    }
    repo.putMeta(StreakService.recordActivity(repo.getMeta(), now));
    ref.read(progressVersionProvider.notifier).state++;
  }
}
