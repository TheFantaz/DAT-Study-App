import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/question.dart';

/// Untimed review session: answer a question, reveal the correct answer and
/// explanation, then advance. Used for both post-session "review missed" and
/// the spaced-repetition "review due" queue.
@immutable
class ReviewState {
  final List<Question> questions;
  final int currentIndex;
  final int? selectedIndex;
  final List<bool> results;

  const ReviewState({
    this.questions = const [],
    this.currentIndex = 0,
    this.selectedIndex,
    this.results = const [],
  });

  Question? get currentQuestion =>
      currentIndex < questions.length ? questions[currentIndex] : null;

  bool get isRevealed => selectedIndex != null;

  bool get isDone => questions.isNotEmpty && currentIndex >= questions.length;

  bool get isLastQuestion => currentIndex == questions.length - 1;

  ReviewState copyWith({
    List<Question>? questions,
    int? currentIndex,
    int? selectedIndex,
    List<bool>? results,
    bool clearSelected = false,
  }) {
    return ReviewState(
      questions: questions ?? this.questions,
      currentIndex: currentIndex ?? this.currentIndex,
      selectedIndex: clearSelected ? null : (selectedIndex ?? this.selectedIndex),
      results: results ?? this.results,
    );
  }
}

class ReviewController extends Notifier<ReviewState> {
  @override
  ReviewState build() => const ReviewState();

  void start(List<Question> questions) {
    state = ReviewState(questions: questions, currentIndex: 0, selectedIndex: null);
  }

  void answer(int index) {
    if (state.isRevealed) return;
    final q = state.currentQuestion;
    final correct = q == null ? false : q.isCorrectAnswer(index);
    state = state.copyWith(
      selectedIndex: index,
      results: [...state.results, correct],
    );
  }

  void next() {
    if (state.currentIndex + 1 >= state.questions.length) {
      state = state.copyWith(currentIndex: state.currentIndex + 1);
    } else {
      state = state.copyWith(
        currentIndex: state.currentIndex + 1,
        clearSelected: true,
      );
    }
  }
}

final reviewControllerProvider =
    NotifierProvider<ReviewController, ReviewState>(ReviewController.new);
