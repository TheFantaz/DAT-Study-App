import 'dart:math';

import 'package:dat_study_app/logic/generators/hole_punching_generator.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:flutter_test/flutter_test.dart';

String _key(List<GridCell> cells) =>
    cells.map((c) => '${c.row},${c.col}').join(';');

bool _isSortedRowMajor(List<GridCell> cells) {
  for (var i = 1; i < cells.length; i++) {
    final prev = cells[i - 1];
    final curr = cells[i];
    if (curr.row < prev.row) return false;
    if (curr.row == prev.row && curr.col <= prev.col) return false;
  }
  return true;
}

void main() {
  group('Exact fold reflection & unfolding math', () {
    test('half-vertical + half-horizontal + corner punch yields 4 corners', () {
      const folds = [
        FoldStep(type: 'vertical', offset: 2, fromNegative: true),
        FoldStep(type: 'horizontal', offset: 2, fromNegative: true),
      ];
      const punches = [GridCell(row: 3, col: 3)];

      expect(isValidFoldSequence(folds), isTrue);
      expect(validPunchCells(folds), contains(const GridCell(row: 3, col: 3)));
      expect(
        unfoldHolePunching(folds, punches),
        equals(const [
          GridCell(row: 0, col: 0),
          GridCell(row: 0, col: 3),
          GridCell(row: 3, col: 0),
          GridCell(row: 3, col: 3),
        ]),
      );
    });

    test('diagonal y = x fold + off-diagonal punch yields mirrored pair', () {
      const folds = [
        FoldStep(type: 'diag_main', offset: 0, fromNegative: true),
      ];
      const punches = [GridCell(row: 2, col: 0)];

      expect(isValidFoldSequence(folds), isTrue);
      expect(validPunchCells(folds), contains(const GridCell(row: 2, col: 0)));
      // Diagonal cells are bisected and must NOT be valid punch sites.
      for (var i = 0; i < 4; i++) {
        expect(validPunchCells(folds), isNot(contains(GridCell(row: i, col: i))));
      }
      expect(
        unfoldHolePunching(folds, punches),
        equals(const [
          GridCell(row: 0, col: 2),
          GridCell(row: 2, col: 0),
        ]),
      );
    });

    test('quarter-fold x = 1 + adjacent punch yields 2 adjacent holes', () {
      const folds = [
        FoldStep(type: 'vertical', offset: 1, fromNegative: true),
      ];
      const punches = [GridCell(row: 1, col: 1)];

      expect(isValidFoldSequence(folds), isTrue);
      expect(validPunchCells(folds), contains(const GridCell(row: 1, col: 1)));
      // Leftmost column is now empty (0 layers) and must be excluded.
      expect(validPunchCells(folds), isNot(contains(const GridCell(row: 1, col: 0))));
      expect(
        unfoldHolePunching(folds, punches),
        equals(const [
          GridCell(row: 1, col: 0),
          GridCell(row: 1, col: 1),
        ]),
      );
    });

    test('3-fold double + punch yields 8 holes', () {
      const folds = [
        FoldStep(type: 'vertical', offset: 2, fromNegative: true),
        FoldStep(type: 'horizontal', offset: 2, fromNegative: true),
        FoldStep(type: 'vertical', offset: 3, fromNegative: false),
      ];
      const punches = [GridCell(row: 3, col: 2)];

      expect(isValidFoldSequence(folds), isTrue);
      expect(validPunchCells(folds), contains(const GridCell(row: 3, col: 2)));
      expect(
        unfoldHolePunching(folds, punches),
        equals(const [
          GridCell(row: 0, col: 0),
          GridCell(row: 0, col: 1),
          GridCell(row: 0, col: 2),
          GridCell(row: 0, col: 3),
          GridCell(row: 3, col: 0),
          GridCell(row: 3, col: 1),
          GridCell(row: 3, col: 2),
          GridCell(row: 3, col: 3),
        ]),
      );
    });

    test('corner triangle diag_anti offset 2 + punch yields corner pair', () {
      const folds = [
        FoldStep(type: 'diag_anti', offset: 2, fromNegative: true),
      ];
      const punches = [GridCell(row: 1, col: 1)];

      expect(isValidFoldSequence(folds), isTrue);
      // Corner (0,0) moved onto (1,1); (0,1) and (1,0) are bisected.
      expect(validPunchCells(folds), isNot(contains(const GridCell(row: 0, col: 0))));
      expect(validPunchCells(folds), isNot(contains(const GridCell(row: 0, col: 1))));
      expect(validPunchCells(folds), isNot(contains(const GridCell(row: 1, col: 0))));
      expect(validPunchCells(folds), contains(const GridCell(row: 1, col: 1)));
      expect(
        unfoldHolePunching(folds, punches),
        equals(const [
          GridCell(row: 0, col: 0),
          GridCell(row: 1, col: 1),
        ]),
      );
    });

    test('rejects folds that go out of bounds or fold empty air', () {
      // Folding x > 1 left sends x = 3..4 to negative coordinates.
      expect(
        isValidFoldSequence(const [
          FoldStep(type: 'vertical', offset: 1, fromNegative: false),
        ]),
        isFalse,
      );
      // Folding left half right, then trying to fold empty left corner.
      expect(
        isValidFoldSequence(const [
          FoldStep(type: 'vertical', offset: 2, fromNegative: true),
          FoldStep(type: 'diag_anti', offset: 2, fromNegative: true),
        ]),
        isFalse,
      );
      // Folding the large side of diag_anti offset 2 goes out of bounds.
      expect(
        isValidFoldSequence(const [
          FoldStep(type: 'diag_anti', offset: 2, fromNegative: false),
        ]),
        isFalse,
      );
    });
  });

  group('HolePunchingGenerator 200-seed audit', () {
    test('all 200 seeds produce valid, unambiguous, round-trippable questions', () {
      final seenFoldTypes = <String>{};
      final seenHoleCounts = <int>{};
      final seenFoldCounts = <int>{};
      var diagonalQuestions = 0;

      for (var seed = 0; seed < 200; seed++) {
        final q = HolePunchingGenerator.generate(rng: Random(seed));
        expect(q.id, startsWith('hp-'));
        expect(q.type, equals('hole_punching'));
        expect(q.explanation, isNotEmpty);
        expect(q.payload, isA<HolePunchingPayload>());

        final payload = q.payload as HolePunchingPayload;
        expect(payload.folds.length, inInclusiveRange(2, 3));
        expect(payload.punches.length, inInclusiveRange(1, 2));
        expect(payload.punches.toSet().length, equals(payload.punches.length));
        expect(payload.choices.length, equals(5));
        expect(payload.correctIndex, inInclusiveRange(0, 4));
        expect(isValidFoldSequence(payload.folds), isTrue, reason: 'seed $seed');

        seenFoldCounts.add(payload.folds.length);
        var hasDiag = false;
        for (final fold in payload.folds) {
          seenFoldTypes.add(fold.type);
          if (fold.type == 'diag_main' || fold.type == 'diag_anti') {
            hasDiag = true;
          }
        }
        if (hasDiag) diagonalQuestions++;

        // Every punch must land on a valid non-bisected, >=1-layer cell >=0.4
        // away from every crease.
        final validCells = validPunchCells(payload.folds).toSet();
        for (final punch in payload.punches) {
          expect(
            validCells,
            contains(punch),
            reason: 'seed $seed punch $punch not in validPunchCells',
          );
          final px = punch.col + 0.5;
          final py = punch.row + 0.5;
          for (final fold in payload.folds) {
            expect(
              perpendicularFoldDistance(fold, px, py),
              greaterThanOrEqualTo(0.4),
              reason: 'seed $seed punch $punch too close to $fold',
            );
          }
        }

        // Exact unfolded answer must match choices[correctIndex].
        final expected = unfoldHolePunching(payload.folds, payload.punches);
        expect(expected.length, inInclusiveRange(2, 8), reason: 'seed $seed');
        seenHoleCounts.add(expected.length);
        expect(
          payload.choices[payload.correctIndex],
          equals(expected),
          reason: 'seed $seed answer mismatch',
        );

        // All 5 choices must be unique, sorted row-major, and inside 0..3.
        final choiceKeys = <String>{};
        for (final choice in payload.choices) {
          expect(choice, isNotEmpty, reason: 'seed $seed empty choice');
          expect(_isSortedRowMajor(choice), isTrue, reason: 'seed $seed unsorted');
          for (final cell in choice) {
            expect(cell.row, inInclusiveRange(0, 3));
            expect(cell.col, inInclusiveRange(0, 3));
          }
          expect(
            choiceKeys.add(_key(choice)),
            isTrue,
            reason: 'seed $seed duplicate choice',
          );
        }

        // Verify JSON round-trip via Question.toJson / Question.fromJson.
        final decoded = Question.fromJson(q.toJson());
        expect(decoded.id, equals(q.id));
        expect(decoded.type, equals(q.type));
        expect(decoded.difficulty, equals(q.difficulty));
        expect(decoded.tags, equals(q.tags));
        expect(decoded.explanation, equals(q.explanation));

        final dp = decoded.payload as HolePunchingPayload;
        expect(dp.folds, equals(payload.folds));
        expect(dp.punches, equals(payload.punches));
        expect(dp.correctIndex, equals(payload.correctIndex));
        expect(dp.choices, equals(payload.choices));
      }

      // Diversity checks across 200 seeds.
      expect(
        seenFoldTypes,
        containsAll(const ['vertical', 'horizontal', 'diag_main', 'diag_anti']),
      );
      expect(seenFoldCounts, containsAll(const [2, 3]));
      expect(seenHoleCounts.length, greaterThanOrEqualTo(4));
      expect(diagonalQuestions, greaterThanOrEqualTo(100));
    });

    test('generateBatch produces requested count with varied signatures', () {
      final batch = HolePunchingGenerator.generateBatch(
        count: 15,
        rng: Random(42),
      );
      expect(batch.length, equals(15));
      for (final q in batch) {
        expect(q.type, equals('hole_punching'));
        final p = q.payload as HolePunchingPayload;
        expect(p.choices.length, equals(5));
        expect(
          p.choices[p.correctIndex],
          equals(unfoldHolePunching(p.folds, p.punches)),
        );
      }
      final ids = batch.map((q) => q.id).toSet();
      expect(ids.length, equals(15));
    });
  });
}
