import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dat_study_app/models/geometry.dart';
import 'package:dat_study_app/models/question.dart';

List<Cube> _negateAxis(List<Cube> cubes, int axis) => [
      for (final c in cubes)
        switch (axis) {
          0 => Cube(-c.x, c.y, c.z),
          1 => Cube(c.x, -c.y, c.z),
          _ => Cube(c.x, c.y, -c.z),
        },
    ];

String _fmt(List<Cube> cubes) =>
    cubes.map((c) => '(${c.x},${c.y},${c.z})').join(' ');

/// Classifies a choice relative to the base figure, for diagnostics.
String _roleOf(List<Cube> base, List<Cube> cubes) {
  if (isLatticeRotationOf(base, cubes)) return 'rotation';
  if (cubes.length < base.length) return 'subtraction';
  for (var axis = 0; axis < 3; axis++) {
    if (sameShape(_negateAxis(base, axis), cubes)) return 'mirror';
  }
  if (cubes.length == base.length) return 'shift';
  return 'unknown';
}

void main() {
  late List<Question> questions;

  setUpAll(() {
    final file = File('assets/questions/visual_match_v1.json');
    final raw = file.readAsStringSync();
    final decoded = jsonDecode(raw) as List<dynamic>;
    questions = decoded
        .map((e) => Question.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  test('seed contains 15-20 questions', () {
    expect(questions.length, greaterThanOrEqualTo(15));
    expect(questions.length, lessThanOrEqualTo(20));
  });

  test('every question has exactly one correct choice', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      final correct = payload.choices.where((c) => c.isCorrect).toList();
      expect(correct.length, 1,
          reason: '${q.id} should have exactly one correct choice');
    }
  });

  test('every question has four distinct cube sets', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      final sets = payload.choices.map((c) => c.cubes).toList();
      for (var i = 0; i < sets.length; i++) {
        for (var j = i + 1; j < sets.length; j++) {
          expect(sameShape(sets[i], sets[j]), isFalse,
              reason: '${q.id}: choices $i and $j are the same shape');
        }
      }
    }
  });

  test('correct choice is a lattice rotation of the base figure', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      final correct = payload.choices.firstWhere((c) => c.isCorrect);
      expect(isLatticeRotationOf(payload.baseCubes, correct.cubes), isTrue,
          reason: '${q.id}: correct choice is not a lattice rotation of base');
    }
  });

  test('exactly one choice is a lattice rotation of the base figure', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      final matches = payload.choices
          .where((c) => isLatticeRotationOf(payload.baseCubes, c.cubes))
          .toList();
      final detail = payload.choices
          .map((c) =>
              '${c.id}=${_roleOf(payload.baseCubes, c.cubes)}[${_fmt(c.cubes)}]')
          .join(' ');
      expect(
        matches.length,
        1,
        reason: '${q.id}: expected 1 valid rotation, got ${matches.length} '
            '(valid: ${matches.map((c) => c.id).join(', ')}) — $detail',
      );
    }
  });

  test('every choice records the algorithm that produced it', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      for (final c in payload.choices) {
        expect(c.algorithm, isNot(ChoiceAlgorithm.unknown),
            reason: '${q.id}: choice ${c.id} has no algorithm recorded');
      }
    }
  });

  test('each question uses exactly one of each algorithm', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      final used = payload.choices.map((c) => c.algorithm).toSet();
      expect(used, {
        ChoiceAlgorithm.rotation,
        ChoiceAlgorithm.mirror,
        ChoiceAlgorithm.subtraction,
        ChoiceAlgorithm.shift,
      }, reason: '${q.id} should contain one rotate/flip/remove/shift choice');
    }
  });

  test('recorded algorithm matches the choice geometry', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      for (final c in payload.choices) {
        final role = _roleOf(payload.baseCubes, c.cubes);
        final base = payload.baseCubes;
        switch (c.algorithm) {
          case ChoiceAlgorithm.rotation:
            expect(c.isCorrect, isTrue,
                reason: '${q.id}: ${c.id} recorded as rotation but not correct');
            expect(role, 'rotation',
                reason: '${q.id}: ${c.id} recorded as rotation but geometry says '
                    '$role');
          case ChoiceAlgorithm.mirror:
            expect(role, 'mirror',
                reason: '${q.id}: ${c.id} recorded as flip but geometry says '
                    '$role');
          case ChoiceAlgorithm.subtraction:
            expect(c.cubes.length, base.length - 1,
                reason: '${q.id}: ${c.id} recorded as remove but has '
                    '${c.cubes.length} cubes (base has ${base.length})');
          case ChoiceAlgorithm.shift:
            expect(c.cubes.length, base.length,
                reason: '${q.id}: ${c.id} recorded as shift but has '
                    '${c.cubes.length} cubes (base has ${base.length})');
            expect(role == 'shift' || role == 'mirror', isTrue,
                reason: '${q.id}: ${c.id} recorded as shift but geometry says '
                    '$role');
          case ChoiceAlgorithm.unknown:
            fail('${q.id}: ${c.id} has unknown algorithm');
        }
      }
    }
  });

  test('algorithm round-trips through JSON serialization', () {
    final payload = (questions.first.payload as VisualMatchPayload);
    final original = payload.choices.first;
    final roundTripped = VisualChoice.fromJson(original.toJson());
    expect(roundTripped.algorithm, original.algorithm);
    expect(roundTripped.isCorrect, original.isCorrect);
    expect(roundTripped.id, original.id);

    // Legacy JSON without an algorithm field: correct -> rotation, others -> ?.
    final legacy = Map<String, dynamic>.of(original.toJson())..remove('algorithm');
    final legacyCorrect =
        VisualChoice.fromJson({...legacy, 'is_correct': true});
    final legacyWrong = VisualChoice.fromJson({...legacy, 'is_correct': false});
    expect(legacyCorrect.algorithm, ChoiceAlgorithm.rotation);
    expect(legacyWrong.algorithm, ChoiceAlgorithm.unknown);
  });

  // Always prints a per-choice breakdown so any problem can be pinpointed to a
  // specific choice letter, distractor type, and cube set.
  test('diagnostic: print every question and choice role', () {
    for (final q in questions) {
      final payload = q.payload as VisualMatchPayload;
      final lines = [
        '${q.id} base(${payload.baseCubes.length}) ${_fmt(payload.baseCubes)}',
      ];
      for (final c in payload.choices) {
        final flag = c.isCorrect ? 'CORRECT' : 'wrong  ';
        lines.add(
            '  ${c.id} $flag ${_roleOf(payload.baseCubes, c.cubes).padRight(11)} '
            '${_fmt(c.cubes)}');
      }
      // ignore: avoid_print
      print(lines.join('\n'));
    }
  });
}
