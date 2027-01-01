import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../models/question.dart';

const double _eps = 1e-6;
const double _minCreaseClearance = 0.4;
const int _gridSize = 4;

/// Unnormalized signed line value for [fold] at `(x, y)`.
///
/// Matches the crease equations documented on [FoldStep]:
/// - `'vertical'`: `x - offset`
/// - `'horizontal'`: `y - offset`
/// - `'diag_main'`: `(y - x) - offset`
/// - `'diag_anti'`: `(x + y) - offset`
double signedFoldDistance(FoldStep fold, double x, double y) {
  switch (fold.type) {
    case 'vertical':
      return x - fold.offset;
    case 'horizontal':
      return y - fold.offset;
    case 'diag_main':
      return (y - x) - fold.offset;
    case 'diag_anti':
      return (x + y) - fold.offset;
    default:
      throw ArgumentError.value(fold.type, 'fold.type', 'Unsupported fold type');
  }
}

/// Perpendicular Euclidean distance from `(x, y)` to the crease line of [fold].
double perpendicularFoldDistance(FoldStep fold, double x, double y) {
  final raw = signedFoldDistance(fold, x, y).abs();
  switch (fold.type) {
    case 'vertical':
    case 'horizontal':
      return raw;
    case 'diag_main':
    case 'diag_anti':
      return raw / sqrt2;
    default:
      throw ArgumentError.value(fold.type, 'fold.type', 'Unsupported fold type');
  }
}

/// Reflects `(x, y)` across the crease line of [fold].
(double, double) reflectPointAcrossFold(FoldStep fold, double x, double y) {
  switch (fold.type) {
    case 'vertical':
      return (2.0 * fold.offset - x, y);
    case 'horizontal':
      return (x, 2.0 * fold.offset - y);
    case 'diag_main':
      return (y - fold.offset, x + fold.offset);
    case 'diag_anti':
      return (fold.offset - y, fold.offset - x);
    default:
      throw ArgumentError.value(fold.type, 'fold.type', 'Unsupported fold type');
  }
}

class _TrackedCell {
  final int origRow;
  final int origCol;
  double cx;
  double cy;
  bool bisected = false;

  _TrackedCell({
    required this.origRow,
    required this.origCol,
  })  : cx = origCol + 0.5,
        cy = origRow + 0.5;

  bool isAt(double px, double py) =>
      (cx - px).abs() < _eps && (cy - py).abs() < _eps;
}

List<_TrackedCell> _initialCells() => [
      for (var r = 0; r < _gridSize; r++)
        for (var c = 0; c < _gridSize; c++)
          _TrackedCell(origRow: r, origCol: c),
    ];

bool _hasValidOffset(FoldStep fold) {
  switch (fold.type) {
    case 'vertical':
    case 'horizontal':
      return fold.offset == 1 || fold.offset == 2 || fold.offset == 3;
    case 'diag_main':
      return fold.offset == -2 || fold.offset == 0 || fold.offset == 2;
    case 'diag_anti':
      return fold.offset == 2 || fold.offset == 4 || fold.offset == 6;
    default:
      return false;
  }
}

class _FoldApplyResult {
  final bool inBounds;
  final int movedTotal;
  final int movedIntact;

  const _FoldApplyResult({
    required this.inBounds,
    required this.movedTotal,
    required this.movedIntact,
  });
}

_FoldApplyResult _applyFold(List<_TrackedCell> cells, FoldStep fold) {
  var inBounds = true;
  var movedTotal = 0;
  var movedIntact = 0;

  for (final cell in cells) {
    final d = signedFoldDistance(fold, cell.cx, cell.cy);
    if (d.abs() < _eps) {
      cell.bisected = true;
      continue;
    }

    final shouldMove = (fold.fromNegative && d < 0) || (!fold.fromNegative && d > 0);
    if (!shouldMove) continue;

    final (nx, ny) = reflectPointAcrossFold(fold, cell.cx, cell.cy);
    if (nx < -_eps || nx > _gridSize + _eps || ny < -_eps || ny > _gridSize + _eps) {
      inBounds = false;
    }
    cell.cx = nx;
    cell.cy = ny;
    movedTotal++;
    if (!cell.bisected) {
      movedIntact++;
    }
  }

  return _FoldApplyResult(
    inBounds: inBounds,
    movedTotal: movedTotal,
    movedIntact: movedIntact,
  );
}

List<GridCell> _sortCells(Iterable<GridCell> cells) {
  final unique = <GridCell>{...cells}.toList()
    ..sort((a, b) {
      final rowCmp = a.row.compareTo(b.row);
      return rowCmp != 0 ? rowCmp : a.col.compareTo(b.col);
    });
  return unique;
}

/// Returns whether every step in [folds] is well-formed, stays inside
/// `[0, 4] × [0, 4]`, actually moves at least one intact cell (never folding
/// empty air), and leaves at least one valid punch cell.
bool isValidFoldSequence(List<FoldStep> folds) {
  if (folds.isEmpty) return false;
  final cells = _initialCells();
  for (final fold in folds) {
    if (!_hasValidOffset(fold)) return false;
    final res = _applyFold(cells, fold);
    if (!res.inBounds || res.movedIntact < 1) return false;
  }
  return _validPunchCellsFromState(cells, folds).isNotEmpty;
}

List<GridCell> _validPunchCellsFromState(
  List<_TrackedCell> cells,
  List<FoldStep> folds,
) {
  final valid = <GridCell>[];
  for (var r = 0; r < _gridSize; r++) {
    for (var c = 0; c < _gridSize; c++) {
      final px = c + 0.5;
      final py = r + 0.5;

      var intactCount = 0;
      var hasBisected = false;
      for (final cell in cells) {
        if (!cell.isAt(px, py)) continue;
        if (cell.bisected) {
          hasBisected = true;
          break;
        }
        intactCount++;
      }
      if (intactCount < 1 || hasBisected) continue;

      var clearOfCreases = true;
      for (final fold in folds) {
        if (perpendicularFoldDistance(fold, px, py) < _minCreaseClearance) {
          clearOfCreases = false;
          break;
        }
      }
      if (clearOfCreases) {
        valid.add(GridCell(row: r, col: c));
      }
    }
  }
  return valid;
}

/// Returns all 4×4 cell coordinates that are valid, unambiguous punch sites
/// after applying [folds]:
/// 1. At least 1 intact (non-bisected) original cell sits at `(col + 0.5, row + 0.5)`.
/// 2. No bisected cell sits at `(col + 0.5, row + 0.5)`.
/// 3. The cell center is at distance `>= 0.4` from every fold crease line.
List<GridCell> validPunchCells(List<FoldStep> folds) {
  final cells = _initialCells();
  for (final fold in folds) {
    if (!_hasValidOffset(fold)) return const [];
    final res = _applyFold(cells, fold);
    if (!res.inBounds) return const [];
  }
  return _validPunchCellsFromState(cells, folds);
}

/// Exact layer-tracking simulation returning the sorted row-major list of
/// original 4×4 cells punched when [punches] are made after [folds].
List<GridCell> unfoldHolePunching(
  List<FoldStep> folds,
  List<GridCell> punches,
) {
  final cells = _initialCells();
  for (final fold in folds) {
    _applyFold(cells, fold);
  }

  final holes = <GridCell>{};
  for (final punch in punches) {
    final px = punch.col + 0.5;
    final py = punch.row + 0.5;
    for (final cell in cells) {
      if (cell.isAt(px, py)) {
        holes.add(GridCell(row: cell.origRow, col: cell.origCol));
      }
    }
  }
  return _sortCells(holes);
}

/// Procedurally generates DAT PAT-style Hole Punching (`hole_punching`)
/// questions on a 4×4 square sheet (`row, col ∈ 0..3`).
class HolePunchingGenerator {
  static const Uuid _uuid = Uuid();

  static const int _minHoles = 2;
  static const int _maxHoles = 8;
  static const int _choiceCount = 5;
  static const int _maxAttempts = 250;

  static const List<FoldStep> _axisFoldPool = [
    FoldStep(type: 'vertical', offset: 1, fromNegative: true),
    FoldStep(type: 'vertical', offset: 2, fromNegative: true),
    FoldStep(type: 'vertical', offset: 2, fromNegative: false),
    FoldStep(type: 'vertical', offset: 3, fromNegative: false),
    FoldStep(type: 'horizontal', offset: 1, fromNegative: true),
    FoldStep(type: 'horizontal', offset: 2, fromNegative: true),
    FoldStep(type: 'horizontal', offset: 2, fromNegative: false),
    FoldStep(type: 'horizontal', offset: 3, fromNegative: false),
  ];

  static const List<FoldStep> _diagFoldPool = [
    FoldStep(type: 'diag_main', offset: -2, fromNegative: true),
    FoldStep(type: 'diag_main', offset: 0, fromNegative: true),
    FoldStep(type: 'diag_main', offset: 0, fromNegative: false),
    FoldStep(type: 'diag_main', offset: 2, fromNegative: false),
    FoldStep(type: 'diag_anti', offset: 2, fromNegative: true),
    FoldStep(type: 'diag_anti', offset: 4, fromNegative: true),
    FoldStep(type: 'diag_anti', offset: 4, fromNegative: false),
    FoldStep(type: 'diag_anti', offset: 6, fromNegative: false),
  ];

  /// Generates a single valid Hole Punching question using [rng].
  static Question generate({required Random rng, String? id}) {
    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      final candidate = _tryGenerate(rng: rng, id: id);
      if (candidate != null) return candidate;
    }
    return _buildFallback(rng: rng, id: id);
  }

  /// Generates [count] Hole Punching questions, avoiding identical
  /// `(folds, punches)` signatures back-to-back within the batch.
  static List<Question> generateBatch({required int count, Random? rng}) {
    final random = rng ?? Random();
    final questions = <Question>[];
    String? prevSignature;

    for (var i = 0; i < count; i++) {
      Question q;
      String sig;
      var retries = 0;
      do {
        q = generate(rng: random);
        final payload = q.payload as HolePunchingPayload;
        sig = '${payload.folds.join(',')}|${payload.punches.join(',')}';
        retries++;
      } while (sig == prevSignature && retries < 8);
      prevSignature = sig;
      questions.add(q);
    }
    return questions;
  }

  static Question? _tryGenerate({required Random rng, String? id}) {
    // Mix 2-fold (~45%) and 3-fold (~55%) sequences, with ~65% targeting at
    // least one diagonal fold for rich DAT-style diversity.
    final foldCount = rng.nextDouble() < 0.45 ? 2 : 3;
    final wantDiagonal = rng.nextDouble() < 0.65;

    final folds = _pickFoldSequence(
      rng: rng,
      foldCount: foldCount,
      requireDiagonal: wantDiagonal,
    );
    if (folds == null) return null;

    final candidates = validPunchCells(folds);
    if (candidates.isEmpty) return null;

    final punches = _pickPunches(
      rng: rng,
      folds: folds,
      validCandidates: candidates,
    );
    if (punches == null) return null;

    final answer = unfoldHolePunching(folds, punches);
    if (answer.length < _minHoles || answer.length > _maxHoles) return null;

    return _buildQuestion(
      rng: rng,
      folds: folds,
      punches: punches,
      answer: answer,
      id: id,
    );
  }

  static List<FoldStep>? _pickFoldSequence({
    required Random rng,
    required int foldCount,
    required bool requireDiagonal,
  }) {
    final cells = _initialCells();
    final folds = <FoldStep>[];
    final usedLines = <String>{};
    var hasDiagonal = false;

    for (var step = 0; step < foldCount; step++) {
      final mustPickDiag = requireDiagonal && !hasDiagonal && step == foldCount - 1;
      final preferDiag =
          mustPickDiag || (requireDiagonal && !hasDiagonal && rng.nextDouble() < 0.55);

      final pool = _candidateFoldsForStep(
        cells: cells,
        priorFolds: folds,
        usedLines: usedLines,
        onlyDiagonal: mustPickDiag,
        preferDiagonal: preferDiag,
        rng: rng,
      );
      if (pool.isEmpty) return null;

      final chosen = pool[rng.nextInt(pool.length)];
      final res = _applyFold(cells, chosen);
      if (!res.inBounds || res.movedIntact < 1) return null;
      if (_validPunchCellsFromState(cells, [...folds, chosen]).isEmpty) {
        return null;
      }

      folds.add(chosen);
      usedLines.add('${chosen.type}:${chosen.offset}');
      if (_isDiagonal(chosen)) hasDiagonal = true;
    }

    if (requireDiagonal && !hasDiagonal) return null;
    return folds;
  }

  static List<FoldStep> _candidateFoldsForStep({
    required List<_TrackedCell> cells,
    required List<FoldStep> priorFolds,
    required Set<String> usedLines,
    required bool onlyDiagonal,
    required bool preferDiagonal,
    required Random rng,
  }) {
    final rawPool = <FoldStep>[];
    if (onlyDiagonal) {
      rawPool.addAll(_diagFoldPool);
    } else if (preferDiagonal) {
      rawPool.addAll(_diagFoldPool);
      if (rng.nextDouble() < 0.35) rawPool.addAll(_axisFoldPool);
    } else {
      rawPool.addAll(_axisFoldPool);
      if (rng.nextDouble() < 0.30) rawPool.addAll(_diagFoldPool);
    }

    final valid = <FoldStep>[];
    for (final fold in rawPool) {
      final lineKey = '${fold.type}:${fold.offset}';
      if (usedLines.contains(lineKey)) continue;

      final snapshot = [
        for (final c in cells)
          _TrackedCell(origRow: c.origRow, origCol: c.origCol)
            ..cx = c.cx
            ..cy = c.cy
            ..bisected = c.bisected,
      ];
      final res = _applyFold(snapshot, fold);
      if (!res.inBounds || res.movedIntact < 1) continue;
      if (_validPunchCellsFromState(snapshot, [...priorFolds, fold]).isEmpty) {
        continue;
      }
      valid.add(fold);
    }

    // If diagonal-preferred pool yielded nothing, fall back to the full pool.
    if (valid.isEmpty && !onlyDiagonal) {
      for (final fold in [..._axisFoldPool, ..._diagFoldPool]) {
        final lineKey = '${fold.type}:${fold.offset}';
        if (usedLines.contains(lineKey)) continue;

        final snapshot = [
          for (final c in cells)
            _TrackedCell(origRow: c.origRow, origCol: c.origCol)
              ..cx = c.cx
              ..cy = c.cy
              ..bisected = c.bisected,
        ];
        final res = _applyFold(snapshot, fold);
        if (!res.inBounds || res.movedIntact < 1) continue;
        if (_validPunchCellsFromState(snapshot, [...priorFolds, fold]).isEmpty) {
          continue;
        }
        valid.add(fold);
      }
    }

    return valid;
  }

  static List<GridCell>? _pickPunches({
    required Random rng,
    required List<FoldStep> folds,
    required List<GridCell> validCandidates,
  }) {
    final shuffled = [...validCandidates]..shuffle(rng);
    final wantTwo = shuffled.length >= 2 && rng.nextDouble() < 0.42;

    if (wantTwo) {
      for (var i = 0; i < shuffled.length; i++) {
        for (var j = i + 1; j < shuffled.length; j++) {
          final pair = _sortCells([shuffled[i], shuffled[j]]);
          final unfolded = unfoldHolePunching(folds, pair);
          if (unfolded.length >= _minHoles && unfolded.length <= _maxHoles) {
            return pair;
          }
        }
      }
    }

    for (final single in shuffled) {
      final list = [single];
      final unfolded = unfoldHolePunching(folds, list);
      if (unfolded.length >= _minHoles && unfolded.length <= _maxHoles) {
        return list;
      }
    }

    // If no single punch hits >= 2 holes, try a pair as a last chance.
    if (shuffled.length >= 2) {
      for (var i = 0; i < shuffled.length; i++) {
        for (var j = i + 1; j < shuffled.length; j++) {
          final pair = _sortCells([shuffled[i], shuffled[j]]);
          final unfolded = unfoldHolePunching(folds, pair);
          if (unfolded.length >= _minHoles && unfolded.length <= _maxHoles) {
            return pair;
          }
        }
      }
    }

    return null;
  }

  static Question _buildQuestion({
    required Random rng,
    required List<FoldStep> folds,
    required List<GridCell> punches,
    required List<GridCell> answer,
    String? id,
  }) {
    final sortedAnswer = _sortCells(answer);
    final sortedPunches = _sortCells(punches);
    final choices = _buildChoices(
      rng: rng,
      folds: folds,
      punches: sortedPunches,
      answer: sortedAnswer,
    );
    choices.shuffle(rng);

    final answerKey = _patternKey(sortedAnswer);
    final correctIndex = choices.indexWhere((c) => _patternKey(c) == answerKey);

    final hasDiagonal = folds.any(_isDiagonal);
    final difficulty = _computeDifficulty(folds, hasDiagonal, sortedPunches);
    final tags = <String>[
      'hole_punching',
      'pat',
      if (hasDiagonal) 'diagonal',
    ];

    return Question(
      id: id ?? 'hp-${_uuid.v4()}',
      type: 'hole_punching',
      difficulty: difficulty,
      tags: tags,
      explanation: _buildExplanation(folds, sortedPunches, sortedAnswer),
      payload: HolePunchingPayload(
        folds: folds,
        punches: sortedPunches,
        choices: choices,
        correctIndex: correctIndex,
      ),
    );
  }

  static Question _buildFallback({required Random rng, String? id}) {
    const folds = [
      FoldStep(type: 'vertical', offset: 2, fromNegative: true),
      FoldStep(type: 'horizontal', offset: 2, fromNegative: true),
    ];
    const punches = [GridCell(row: 3, col: 3)];
    final answer = unfoldHolePunching(folds, punches);
    return _buildQuestion(
      rng: rng,
      folds: folds,
      punches: punches,
      answer: answer,
      id: id,
    );
  }

  static List<List<GridCell>> _buildChoices({
    required Random rng,
    required List<FoldStep> folds,
    required List<GridCell> punches,
    required List<GridCell> answer,
  }) {
    final seen = <String>{_patternKey(answer)};
    final distractors = <List<GridCell>>[];
    final targetLen = answer.length;

    bool tryAdd(List<GridCell> raw, {int maxLenDiff = 3}) {
      if (distractors.length >= _choiceCount - 1) return false;
      final normalized = _sortCells(raw);
      if (normalized.isEmpty || normalized.length > 10) return false;
      if ((normalized.length - targetLen).abs() > maxLenDiff) return false;
      for (final c in normalized) {
        if (c.row < 0 || c.row >= _gridSize || c.col < 0 || c.col >= _gridSize) {
          return false;
        }
      }
      final key = _patternKey(normalized);
      if (seen.add(key)) {
        distractors.add(normalized);
        return true;
      }
      return false;
    }

    final strategies = <void Function()>[
      // 1. Wrong fold order (reversed or swapped adjacent pair).
      () {
        if (folds.length < 2) return;
        final reversed = folds.reversed.toList();
        tryAdd(unfoldHolePunching(reversed, punches));
        if (distractors.length < _choiceCount - 1 && folds.length >= 3) {
          final swapped = [folds[0], folds[2], folds[1]];
          tryAdd(unfoldHolePunching(swapped, punches));
          final swappedFirst = [folds[1], folds[0], folds[2]];
          tryAdd(unfoldHolePunching(swappedFirst, punches));
        }
      },
      // 2. Dropped fold (skip last fold or skip first fold).
      () {
        if (folds.length < 2) return;
        tryAdd(unfoldHolePunching(folds.sublist(0, folds.length - 1), punches));
        tryAdd(unfoldHolePunching(folds.sublist(1), punches));
      },
      // 3. Wrong reflection axis / flipped fold direction.
      () {
        final idx = rng.nextInt(folds.length);
        for (var i = 0; i < folds.length; i++) {
          final pos = (idx + i) % folds.length;
          final f = folds[pos];
          for (final alt in _alternativeFolds(f)) {
            final modified = [...folds]..[pos] = alt;
            if (tryAdd(unfoldHolePunching(modified, punches))) return;
          }
        }
      },
      // 4. 1-cell shift of one punch before unfolding.
      () {
        const deltas = [(0, 1), (0, -1), (1, 0), (-1, 0)];
        final shuffledDeltas = [...deltas]..shuffle(rng);
        for (var pIdx = 0; pIdx < punches.length; pIdx++) {
          final p = punches[pIdx];
          for (final (dr, dc) in shuffledDeltas) {
            final nr = p.row + dr;
            final nc = p.col + dc;
            if (nr < 0 || nr >= _gridSize || nc < 0 || nc >= _gridSize) continue;
            final shifted = [...punches]..[pIdx] = GridCell(row: nr, col: nc);
            if (tryAdd(unfoldHolePunching(folds, shifted))) return;
          }
        }
      },
      // 5. Add or remove one symmetric / plausible hole.
      () {
        final answerSet = answer.toSet();
        final symmetricCandidates = <GridCell>[];
        for (final h in answer) {
          symmetricCandidates.addAll([
            GridCell(row: h.row, col: _gridSize - 1 - h.col),
            GridCell(row: _gridSize - 1 - h.row, col: h.col),
            GridCell(row: h.col, col: h.row),
            GridCell(row: _gridSize - 1 - h.col, col: _gridSize - 1 - h.row),
          ]);
        }
        symmetricCandidates.shuffle(rng);
        for (final cand in symmetricCandidates) {
          if (!answerSet.contains(cand)) {
            if (tryAdd([...answer, cand], maxLenDiff: 2)) return;
          }
        }
        if (answer.length >= 2) {
          final idx = rng.nextInt(answer.length);
          final removed = [...answer]..removeAt(idx);
          tryAdd(removed, maxLenDiff: 2);
        }
      },
      // 6. Translate the whole pattern by 1 cell.
      () {
        const deltas = [(0, 1), (0, -1), (1, 0), (-1, 0)];
        final shuffledDeltas = [...deltas]..shuffle(rng);
        for (final (dr, dc) in shuffledDeltas) {
          final shifted = [
            for (final h in answer) GridCell(row: h.row + dr, col: h.col + dc),
          ];
          if (tryAdd(shifted, maxLenDiff: 0)) return;
        }
      },
    ];

    strategies.shuffle(rng);
    for (final strategy in strategies) {
      if (distractors.length >= _choiceCount - 1) break;
      strategy();
    }

    // Relax length diff if we still need distractors.
    if (distractors.length < _choiceCount - 1) {
      for (var i = 0; i < answer.length; i++) {
        if (distractors.length >= _choiceCount - 1) break;
        const deltas = [(0, 1), (0, -1), (1, 0), (-1, 0)];
        for (final (dr, dc) in deltas) {
          final nr = answer[i].row + dr;
          final nc = answer[i].col + dc;
          if (nr < 0 || nr >= _gridSize || nc < 0 || nc >= _gridSize) continue;
          final modified = [...answer]..[i] = GridCell(row: nr, col: nc);
          if (tryAdd(modified, maxLenDiff: 10)) break;
        }
      }
    }

    // Guaranteed deterministic fallback: toggle single cells on the 4×4 grid.
    final answerSet = answer.toSet();
    for (var r = 0; r < _gridSize && distractors.length < _choiceCount - 1; r++) {
      for (var c = 0; c < _gridSize && distractors.length < _choiceCount - 1; c++) {
        final cell = GridCell(row: r, col: c);
        if (answerSet.contains(cell) && answer.length >= 2) {
          tryAdd(answer.where((h) => h != cell).toList(), maxLenDiff: 10);
        } else if (!answerSet.contains(cell)) {
          tryAdd([...answer, cell], maxLenDiff: 10);
        }
      }
    }

    return [answer, ...distractors.take(_choiceCount - 1)];
  }

  static List<FoldStep> _alternativeFolds(FoldStep fold) {
    switch (fold.type) {
      case 'vertical':
        return [
          FoldStep(type: 'horizontal', offset: fold.offset, fromNegative: fold.fromNegative),
          FoldStep(type: 'vertical', offset: fold.offset, fromNegative: !fold.fromNegative),
        ];
      case 'horizontal':
        return [
          FoldStep(type: 'vertical', offset: fold.offset, fromNegative: fold.fromNegative),
          FoldStep(type: 'horizontal', offset: fold.offset, fromNegative: !fold.fromNegative),
        ];
      case 'diag_main':
        return [
          FoldStep(type: 'diag_anti', offset: fold.offset + 4, fromNegative: fold.fromNegative),
          FoldStep(type: 'diag_main', offset: fold.offset, fromNegative: !fold.fromNegative),
        ];
      case 'diag_anti':
        return [
          FoldStep(type: 'diag_main', offset: fold.offset - 4, fromNegative: fold.fromNegative),
          FoldStep(type: 'diag_anti', offset: fold.offset, fromNegative: !fold.fromNegative),
        ];
      default:
        return const [];
    }
  }

  static bool _isDiagonal(FoldStep fold) =>
      fold.type == 'diag_main' || fold.type == 'diag_anti';

  static int _computeDifficulty(
    List<FoldStep> folds,
    bool hasDiagonal,
    List<GridCell> punches,
  ) {
    if (folds.length >= 3 && hasDiagonal) return 3;
    if (folds.length >= 3 || hasDiagonal || punches.length >= 2) return 2;
    return 1;
  }

  static String _patternKey(List<GridCell> cells) =>
      cells.map((c) => '${c.row},${c.col}').join(';');

  static String _buildExplanation(
    List<FoldStep> folds,
    List<GridCell> punches,
    List<GridCell> answer,
  ) {
    final buf = StringBuffer();
    for (var i = 0; i < folds.length; i++) {
      buf.write('Fold ${i + 1}: ${_describeFold(folds[i])}. ');
    }

    final punchList =
        punches.map((p) => '(row ${p.row + 1}, col ${p.col + 1})').join(' and ');
    buf.write(
      punches.length == 1
          ? 'Punch at $punchList. '
          : 'Punch holes at $punchList. ',
    );

    final holeList =
        answer.map((h) => '(${h.row + 1}, ${h.col + 1})').join(', ');
    buf.write(
      'Unfolding in reverse order (last fold first) produces '
      '${answer.length} holes at (row, col): $holeList.',
    );
    return buf.toString();
  }

  static String _describeFold(FoldStep fold) {
    switch (fold.type) {
      case 'vertical':
        return fold.fromNegative
            ? 'fold the left section over to the right along vertical line x = ${fold.offset}'
            : 'fold the right section over to the left along vertical line x = ${fold.offset}';
      case 'horizontal':
        return fold.fromNegative
            ? 'fold the top section down along horizontal line y = ${fold.offset}'
            : 'fold the bottom section up along horizontal line y = ${fold.offset}';
      case 'diag_main':
        if (fold.offset == 0) {
          return fold.fromNegative
              ? 'fold the upper-right section down-left across the main diagonal (top-left to bottom-right)'
              : 'fold the lower-left section up-right across the main diagonal (top-left to bottom-right)';
        }
        if (fold.offset == -2) {
          return 'fold the top-right corner down-left across the diagonal from the top midpoint to the right midpoint';
        }
        return 'fold the bottom-left corner up-right across the diagonal from the left midpoint to the bottom midpoint';
      case 'diag_anti':
        if (fold.offset == 4) {
          return fold.fromNegative
              ? 'fold the upper-left section down-right across the anti-diagonal (top-right to bottom-left)'
              : 'fold the lower-right section up-left across the anti-diagonal (top-right to bottom-left)';
        }
        if (fold.offset == 2) {
          return 'fold the top-left corner down-right across the diagonal from the top midpoint to the left midpoint';
        }
        return 'fold the bottom-right corner up-left across the diagonal from the right midpoint to the bottom midpoint';
      default:
        return 'fold the paper along ${fold.type} (${fold.offset})';
    }
  }
}
