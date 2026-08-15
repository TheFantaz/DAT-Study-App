import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/progress_repository.dart';
import '../models/question.dart';
import 'leitner_scheduler.dart';
import 'providers.dart';
import 'streak_service.dart';

final progressRepositoryProvider =
    Provider<ProgressRepository>((ref) => ProgressRepository());

/// Bumped after any progress write so derived providers recompute. Hive is not
/// reactive by itself; this is the explicit refresh signal.
final progressVersionProvider = StateProvider<int>((ref) => 0);

final streakMetaProvider = Provider<StreakMeta>((ref) {
  ref.watch(progressVersionProvider);
  return ref.watch(progressRepositoryProvider).getMeta();
});

/// Streak to display (accounts for an un-broken streak from yesterday).
final currentStreakProvider = Provider<int>((ref) {
  final meta = ref.watch(streakMetaProvider);
  return StreakService.currentStreakForDisplay(meta, DateTime.now());
});

/// Questions currently due for review: those with no progress entry yet
/// (new/never-seen) plus those whose next review date has arrived.
final dueQuestionsProvider = FutureProvider<List<Question>>((ref) async {
  ref.watch(progressVersionProvider);
  final questions = await ref.watch(questionsProvider.future);
  final repo = ref.watch(progressRepositoryProvider);
  final now = DateTime.now();
  final progress = {for (final e in repo.allProgress()) e.questionId: e};
  return questions.where((q) {
    final entry = progress[q.id];
    return entry == null || LeitnerScheduler.isDue(entry, now);
  }).toList();
});

/// (timesSeen, timesCorrect) across all progress entries.
final lifetimeStatsProvider = Provider<(int, int)>((ref) {
  ref.watch(progressVersionProvider);
  var seen = 0;
  var correct = 0;
  for (final e in ref.watch(progressRepositoryProvider).allProgress()) {
    seen += e.timesSeen;
    correct += e.timesCorrect;
  }
  return (seen, correct);
});
