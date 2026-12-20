import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/question.dart';
import '../models/session_result.dart';

/// Configuration for a timed session, passed from the setup screen.
class SessionConfig {
  final String type;
  final int seconds;

  const SessionConfig({required this.type, required this.seconds});
}

enum SessionStatus { idle, running, finished }

@immutable
class SessionState {
  final SessionStatus status;
  final String type;
  final int targetSeconds;
  final int remainingSeconds;
  final List<Question> queue;
  final int currentIndex;
  final int answeredCount;
  final int correctCount;
  final Set<String> missedQuestionIds;
  final int? selectedIndex;
  final bool lastAnswerCorrect;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  const SessionState({
    this.status = SessionStatus.idle,
    this.type = 'visual_match',
    this.targetSeconds = 0,
    this.remainingSeconds = 0,
    this.queue = const [],
    this.currentIndex = 0,
    this.answeredCount = 0,
    this.correctCount = 0,
    this.missedQuestionIds = const {},
    this.selectedIndex,
    this.lastAnswerCorrect = false,
    this.startedAt,
    this.finishedAt,
  });

  Question? get currentQuestion =>
      currentIndex < queue.length ? queue[currentIndex] : null;

  int get totalAnswered => answeredCount;

  double get accuracy => totalAnswered == 0 ? 0 : correctCount / totalAnswered;

  List<Question> get missedQuestions =>
      queue.where((q) => missedQuestionIds.contains(q.id)).toList();

  SessionState copyWith({
    SessionStatus? status,
    String? type,
    int? targetSeconds,
    int? remainingSeconds,
    List<Question>? queue,
    int? currentIndex,
    int? answeredCount,
    int? correctCount,
    Set<String>? missedQuestionIds,
    int? selectedIndex,
    bool? lastAnswerCorrect,
    DateTime? startedAt,
    DateTime? finishedAt,
    bool clearSelected = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      type: type ?? this.type,
      targetSeconds: targetSeconds ?? this.targetSeconds,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      queue: queue ?? this.queue,
      currentIndex: currentIndex ?? this.currentIndex,
      answeredCount: answeredCount ?? this.answeredCount,
      correctCount: correctCount ?? this.correctCount,
      missedQuestionIds: missedQuestionIds ?? this.missedQuestionIds,
      selectedIndex: clearSelected ? null : (selectedIndex ?? this.selectedIndex),
      lastAnswerCorrect: lastAnswerCorrect ?? this.lastAnswerCorrect,
      startedAt: startedAt ?? this.startedAt,
      finishedAt: finishedAt ?? this.finishedAt,
    );
  }
}

/// Drives a single timed session: countdown timer, question streaming, and
/// missed-question tracking. Type-agnostic (operates on [Question] indices).
class SessionController extends Notifier<SessionState> {
  static const _flashDuration = Duration(milliseconds: 350);

  Timer? _countdownTimer;
  Timer? _advanceTimer;

  @override
  SessionState build() {
    ref.onDispose(() {
      _countdownTimer?.cancel();
      _advanceTimer?.cancel();
    });
    return const SessionState();
  }

  void start({
    required String type,
    required int seconds,
    required List<Question> pool,
    bool shuffle = true,
  }) {
    final queue = List<Question>.of(pool);
    if (shuffle) queue.shuffle(Random());
    state = SessionState(
      status: SessionStatus.running,
      type: type,
      targetSeconds: seconds,
      remainingSeconds: seconds,
      queue: queue,
      currentIndex: 0,
      correctCount: 0,
      missedQuestionIds: {},
      startedAt: DateTime.now(),
    );
    _startCountdown();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.status != SessionStatus.running) return;
      if (state.remainingSeconds <= 1) {
        finish();
      } else {
        state = state.copyWith(remainingSeconds: state.remainingSeconds - 1);
      }
    });
  }

  void answer(int index) {
    if (state.status != SessionStatus.running) return;
    final q = state.currentQuestion;
    if (q == null || state.selectedIndex != null) return;

    final correct = q.isCorrectAnswer(index);
    final missed = Set<String>.of(state.missedQuestionIds);
    if (!correct) missed.add(q.id);

    state = state.copyWith(
      selectedIndex: index,
      lastAnswerCorrect: correct,
      answeredCount: state.answeredCount + 1,
      correctCount: state.correctCount + (correct ? 1 : 0),
      missedQuestionIds: missed,
    );

    // Brief flash, then auto-advance (mirrors real test conditions: no
    // answer key mid-session).
    _advanceTimer?.cancel();
    _advanceTimer = Timer(_flashDuration, () {
      if (state.status != SessionStatus.running) return;
      if (state.currentIndex + 1 >= state.queue.length) {
        finish();
      } else {
        state = state.copyWith(
          currentIndex: state.currentIndex + 1,
          clearSelected: true,
        );
      }
    });
  }

  void finish() {
    if (state.status == SessionStatus.finished) return;
    _countdownTimer?.cancel();
    _advanceTimer?.cancel();
    state = state.copyWith(status: SessionStatus.finished, finishedAt: DateTime.now());
  }

  /// Abandons the session (e.g. the user backs out mid-session) without
  /// recording a result.
  void cancel() {
    _countdownTimer?.cancel();
    _advanceTimer?.cancel();
    state = const SessionState();
  }

  SessionResult? buildResult() {
    final started = state.startedAt;
    if (started == null) return null;
    return SessionResult(
      id: const Uuid().v4(),
      type: state.type,
      mode: 'timed',
      startedAt: started,
      targetDuration: Duration(seconds: state.targetSeconds),
      totalAnswered: state.totalAnswered,
      correctCount: state.correctCount,
      missedQuestionIds: state.missedQuestionIds.toList(),
    );
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);
