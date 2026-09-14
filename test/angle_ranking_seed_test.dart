import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/models/question.dart';

bool _isValidPermutation(String s) {
  final parts = s.split('-');
  if (parts.length != 4) return false;
  final seen = <int>{};
  for (final p in parts) {
    final n = int.tryParse(p);
    if (n == null || n < 1 || n > 4 || !seen.add(n)) return false;
  }
  return true;
}

/// The ranking of the angles implied by their measures (smallest -> largest).
String _expectedRanking(List<double> angles) {
  final order = List.generate(angles.length, (i) => i)
    ..sort((a, b) => angles[a].compareTo(angles[b]));
  return order.map((i) => '${i + 1}').join('-');
}

void main() {
  late List<Question> questions;

  setUpAll(() {
    final file = File('assets/questions/angle_ranking_v1.json');
    final raw = file.readAsStringSync();
    final decoded = jsonDecode(raw) as List<dynamic>;
    questions = decoded
        .map((e) => Question.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  test('seed contains 15-25 questions', () {
    expect(questions.length, greaterThanOrEqualTo(15));
    expect(questions.length, lessThanOrEqualTo(25));
  });

  test('every question has four distinct in-range angles', () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      expect(payload.angles.length, 4, reason: '${q.id} needs 4 angles');
      expect(payload.angles.toSet().length, 4,
          reason: '${q.id}: angles are not distinct');
      expect(payload.angles.every((a) => a >= 10), isTrue,
          reason: '${q.id}: angle below 10°');
      expect(payload.angles.every((a) => a < 180), isTrue,
          reason: '${q.id}: angle must be strictly under 180°');
    }
  });

  test('at least two wedges per question are randomly rotated', () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      expect(payload.rotations.length, 4,
          reason: '${q.id}: expected one rotation per angle');
      expect(payload.rotations.every((r) => r >= 0 && r < 360), isTrue,
          reason: '${q.id}: rotation out of range');
      expect(payload.rotations.where((r) => r != 0).length,
          greaterThanOrEqualTo(2),
          reason: '${q.id}: fewer than 2 wedges rotated');
    }
  });

  test('every question has exactly one correct choice among valid '
      'permutations', () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      expect(payload.choices.length, 4, reason: '${q.id}: needs 4 choices');
      expect(payload.choices.toSet().length, 4,
          reason: '${q.id}: duplicate choices');
      expect(payload.choices.every(_isValidPermutation), isTrue,
          reason: '${q.id}: malformed permutation');
      final correctIndices = [
        for (var i = 0; i < payload.choiceCount; i++)
          if (payload.isCorrectAnswer(i)) i,
      ];
      expect(correctIndices.length, 1, reason: '${q.id}: not exactly one correct');
      expect(payload.correctAnswerIndex, correctIndices.single);
    }
  });

  test('the correct choice is the true smallest-to-largest ranking', () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      expect(
        payload.correctRanking,
        _expectedRanking(payload.angles),
        reason: '${q.id}: correct answer does not rank the angles',
      );
    }
  });

  test('angles are evenly spaced: one uniform gap of 3-5 degrees per question',
      () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      final sorted = [...payload.angles]..sort();
      final gaps = [
        for (var i = 1; i < sorted.length; i++) sorted[i] - sorted[i - 1],
      ];
      expect(gaps.toSet().length, 1,
          reason: '${q.id}: gaps must be equal (DAT-style ladder), got $gaps');
      expect(gaps.first, inInclusiveRange(3, 5),
          reason: '${q.id}: uniform gap ${gaps.first} out of 3-5°');
    }
  });

  test('both shared-line and separate layouts are represented', () {
    final shared = questions
        .where((q) => (q.payload as AngleRankingPayload).sharedLines)
        .length;
    expect(shared, greaterThan(0));
    expect(shared, lessThan(questions.length));
  });

  test('explanation states the correct ranking', () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      expect(q.explanation, contains(payload.correctRanking),
          reason: '${q.id}: explanation missing the correct ranking');
    }
  });

  test('payload round-trips through JSON serialization', () {
    final original =
        (questions.first.payload as AngleRankingPayload);
    final roundTripped = AngleRankingPayload.fromJson(original.toJson());
    expect(roundTripped.angles, original.angles);
    expect(roundTripped.sharedLines, original.sharedLines);
    expect(roundTripped.rotations, original.rotations);
    expect(roundTripped.choices, original.choices);
    expect(roundTripped.correctIndex, original.correctIndex);
    expect(roundTripped.correctRanking, original.correctRanking);
  });

  // Always prints a per-question breakdown so any problem can be pinpointed.
  test('diagnostic: print every question and its ranking', () {
    for (final q in questions) {
      final payload = q.payload as AngleRankingPayload;
      final flag = payload.correctRanking;
      // ignore: avoid_print
      print(
          '${q.id} ${payload.sharedLines ? 'shared ' : 'separate'} '
          'angles=${payload.angles.join(',')} correct=$flag '
          'choices=${payload.choices.join(' ')}');
    }
  });
}
