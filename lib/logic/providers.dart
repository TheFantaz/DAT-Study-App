import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/question_repository.dart';
import '../models/question.dart';
import 'generators/session_question_generator.dart';

final questionRepositoryProvider = Provider<QuestionRepository>(
  (ref) => QuestionRepository(),
);

/// Generates fresh questions on demand for each new practice session.
final questionGeneratorProvider = Provider<SessionQuestionGenerator>(
  (ref) => const SessionQuestionGenerator(),
);

/// All bundled questions, loaded once and cached (used for saved/due review).
final questionsProvider = FutureProvider<List<Question>>(
  (ref) => ref.watch(questionRepositoryProvider).loadAll(),
);
