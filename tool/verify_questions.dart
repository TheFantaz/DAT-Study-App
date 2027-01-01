// Standalone deterministic multi-seed verifier with independent ground-truth
// oracles for `visual_match`, `angle_ranking`, `cube_counting`,
// `hole_punching`, and `keyhole`.
//
// Run from the project root:
//   dart run tool/verify_questions.dart [options]
//
// Options:
//   --seeds=<N>        Number of seeds per question type (default: 100)
//   --seed-start=<S>   Starting integer seed (default: 1)
//   --type=<T>         all | visual_match | angle_ranking | cube_counting | hole_punching | keyhole (default: all)
//   --out=<path.json>  Optional path to write a JSON report of conflicts/failures
//   --help             Print this usage message
//
// Exits 0 if every checked question passes every invariant, non-zero otherwise.
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dat_study_app/logic/generators/angle_ranking_generator.dart';
import 'package:dat_study_app/logic/generators/cube_counting_generator.dart';
import 'package:dat_study_app/logic/generators/hole_punching_generator.dart';
import 'package:dat_study_app/logic/generators/keyhole_generator.dart';
import 'package:dat_study_app/logic/generators/visual_match_generator.dart';
import 'package:dat_study_app/models/question.dart';

const List<String> _supportedTypes = [
  'visual_match',
  'angle_ranking',
  'cube_counting',
  'hole_punching',
  'keyhole',
];

void main(List<String> args) {
  final config = _parseArgs(args);
  if (config == null) {
    exitCode = 2;
    return;
  }
  if (config.showHelp) {
    _printUsage();
    return;
  }

  final types = config.type == 'all' ? _supportedTypes : [config.type];
  final report = runVerificationSuite(
    types: types,
    seedStart: config.seedStart,
    seedCount: config.seeds,
  );

  for (final s in report.summaries) {
    final status = s.failures == 0 ? 'PASS' : 'FAIL';
    stdout.writeln(
      '[$status] ${s.type.padRight(14)} '
      'seeds=${s.seedCount} questions=${s.questionCount} '
      'uniqueFigures=${s.uniqueFigures} failures=${s.failures} '
      'elapsed=${s.elapsedMs}ms',
    );
  }

  if (report.conflicts.isNotEmpty) {
    stderr.writeln('\nFirst conflicts:');
    for (final c in report.conflicts.take(10)) {
      stderr.writeln(
        '  - [${c.type}] seed=${c.seed} id=${c.questionId}: ${c.reason}',
      );
    }
    if (report.conflicts.length > 10) {
      stderr.writeln('  ... (${report.conflicts.length - 10} more)');
    }
  }

  if (config.outPath != null) {
    final file = File(config.outPath!);
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync(encoder.convert(report.toJson()));
    stdout.writeln('Report written to ${config.outPath}');
  }

  final totalStatus = report.totalFailures == 0 ? 'OK' : 'FAIL';
  stdout.writeln(
    '$totalStatus: ${report.totalQuestions} question(s) verified across '
    '${types.length} type(s), ${report.totalFailures} failure(s), '
    '${report.totalElapsedMs}ms total.',
  );

  if (report.totalFailures > 0) {
    exitCode = 1;
  }
}

class _CliConfig {
  final int seeds;
  final int seedStart;
  final String type;
  final String? outPath;
  final bool showHelp;

  const _CliConfig({
    required this.seeds,
    required this.seedStart,
    required this.type,
    required this.outPath,
    required this.showHelp,
  });
}

void _printUsage() {
  stdout.writeln('''
Usage: dart run tool/verify_questions.dart [options]

Options:
  --seeds=<N>        Number of seeds per question type (default: 100)
  --seed-start=<S>   Starting integer seed (default: 1)
  --type=<T>         all | visual_match | angle_ranking | cube_counting | hole_punching | keyhole (default: all)
  --out=<path.json>  Optional path to write JSON conflict report
  --help             Show this help message
''');
}

_CliConfig? _parseArgs(List<String> args) {
  var seeds = 100;
  var seedStart = 1;
  var type = 'all';
  String? outPath;
  var showHelp = false;

  for (final arg in args) {
    if (arg == '--help' || arg == '-h') {
      showHelp = true;
    } else if (arg.startsWith('--seeds=')) {
      final parsed = int.tryParse(arg.substring('--seeds='.length));
      if (parsed == null || parsed <= 0) {
        stderr.writeln('Invalid --seeds value: $arg (expected positive integer)');
        return null;
      }
      seeds = parsed;
    } else if (arg.startsWith('--seed-start=')) {
      final parsed = int.tryParse(arg.substring('--seed-start='.length));
      if (parsed == null) {
        stderr.writeln('Invalid --seed-start value: $arg (expected integer)');
        return null;
      }
      seedStart = parsed;
    } else if (arg.startsWith('--type=')) {
      final value = arg.substring('--type='.length);
      if (value != 'all' && !_supportedTypes.contains(value)) {
        stderr.writeln(
          'Invalid --type value: $value (expected all|${_supportedTypes.join('|')})',
        );
        return null;
      }
      type = value;
    } else if (arg.startsWith('--out=')) {
      final value = arg.substring('--out='.length);
      if (value.isEmpty) {
        stderr.writeln('Invalid --out value: path cannot be empty');
        return null;
      }
      outPath = value;
    } else {
      stderr.writeln('Unknown argument: $arg');
      _printUsage();
      return null;
    }
  }

  return _CliConfig(
    seeds: seeds,
    seedStart: seedStart,
    type: type,
    outPath: outPath,
    showHelp: showHelp,
  );
}

// =============================================================================
// Report Models
// =============================================================================

class ConflictRecord {
  final int seed;
  final String type;
  final String questionId;
  final String reason;
  final Map<String, dynamic> oracleResult;
  final Map<String, dynamic> appResult;
  final Map<String, dynamic> question;

  const ConflictRecord({
    required this.seed,
    required this.type,
    required this.questionId,
    required this.reason,
    required this.oracleResult,
    required this.appResult,
    required this.question,
  });

  Map<String, dynamic> toJson() => {
        'seed': seed,
        'type': type,
        'questionId': questionId,
        'reason': reason,
        'oracleResult': oracleResult,
        'appResult': appResult,
        'question': question,
      };
}

class TypeVerificationSummary {
  final String type;
  final int seedCount;
  final int questionCount;
  final int uniqueFigures;
  final int failures;
  final int elapsedMs;

  const TypeVerificationSummary({
    required this.type,
    required this.seedCount,
    required this.questionCount,
    required this.uniqueFigures,
    required this.failures,
    required this.elapsedMs,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'seedCount': seedCount,
        'questionCount': questionCount,
        'uniqueFigures': uniqueFigures,
        'failures': failures,
        'elapsedMs': elapsedMs,
      };
}

class VerificationReport {
  final int seedStart;
  final int seedCount;
  final List<TypeVerificationSummary> summaries;
  final List<ConflictRecord> conflicts;
  final int totalElapsedMs;

  const VerificationReport({
    required this.seedStart,
    required this.seedCount,
    required this.summaries,
    required this.conflicts,
    required this.totalElapsedMs,
  });

  int get totalQuestions =>
      summaries.fold<int>(0, (sum, s) => sum + s.questionCount);

  int get totalFailures => conflicts.length;

  Map<String, dynamic> toJson() => {
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'seedStart': seedStart,
        'seedsPerType': seedCount,
        'totalQuestions': totalQuestions,
        'totalFailures': totalFailures,
        'totalElapsedMs': totalElapsedMs,
        'summaries': [for (final s in summaries) s.toJson()],
        'conflicts': [for (final c in conflicts) c.toJson()],
      };
}

// =============================================================================
// Suite Runner
// =============================================================================

VerificationReport runVerificationSuite({
  List<String> types = _supportedTypes,
  int seedStart = 1,
  int seedCount = 100,
}) {
  final totalWatch = Stopwatch()..start();
  final summaries = <TypeVerificationSummary>[];
  final conflicts = <ConflictRecord>[];

  for (final type in types) {
    final watch = Stopwatch()..start();
    final (summary, typeConflicts) = switch (type) {
      'visual_match' => _verifyVisualMatchRange(seedStart, seedCount),
      'angle_ranking' => _verifyAngleRankingRange(seedStart, seedCount),
      'cube_counting' => _verifyCubeCountingRange(seedStart, seedCount),
      'hole_punching' => _verifyHolePunchingRange(seedStart, seedCount),
      'keyhole' => _verifyKeyholeRange(seedStart, seedCount),
      _ => throw ArgumentError('Unsupported question type: $type'),
    };
    watch.stop();
    summaries.add(
      TypeVerificationSummary(
        type: summary.type,
        seedCount: summary.seedCount,
        questionCount: summary.questionCount,
        uniqueFigures: summary.uniqueFigures,
        failures: typeConflicts.length,
        elapsedMs: watch.elapsedMilliseconds,
      ),
    );
    conflicts.addAll(typeConflicts);
  }

  totalWatch.stop();
  return VerificationReport(
    seedStart: seedStart,
    seedCount: seedCount,
    summaries: summaries,
    conflicts: conflicts,
    totalElapsedMs: totalWatch.elapsedMilliseconds,
  );
}

(TypeVerificationSummary, List<ConflictRecord>) _verifyVisualMatchRange(
  int seedStart,
  int seedCount,
) {
  final conflicts = <ConflictRecord>[];
  final uniqueSignatures = <String>{};
  var questionCount = 0;

  for (var i = 0; i < seedCount; i++) {
    final seed = seedStart + i;
    final q = VisualMatchGenerator.generateOne(rand: math.Random(seed));
    questionCount++;
    final issues = verifyVisualMatchQuestion(q, seed: seed);
    conflicts.addAll(issues);

    if (q.payload is VisualMatchPayload) {
      final p = q.payload as VisualMatchPayload;
      uniqueSignatures.add(
        _oracleVisualSignature([for (final c in p.baseCubes) (c.x, c.y, c.z)]),
      );
    }
  }

  return (
    TypeVerificationSummary(
      type: 'visual_match',
      seedCount: seedCount,
      questionCount: questionCount,
      uniqueFigures: uniqueSignatures.length,
      failures: conflicts.length,
      elapsedMs: 0,
    ),
    conflicts,
  );
}

(TypeVerificationSummary, List<ConflictRecord>) _verifyAngleRankingRange(
  int seedStart,
  int seedCount,
) {
  final conflicts = <ConflictRecord>[];
  final uniqueSignatures = <String>{};
  var questionCount = 0;

  for (var i = 0; i < seedCount; i++) {
    final seed = seedStart + i;
    final q = AngleRankingGenerator.generateOne(rand: math.Random(seed));
    questionCount++;
    final issues = verifyAngleRankingQuestion(q, seed: seed);
    conflicts.addAll(issues);

    if (q.payload is AngleRankingPayload) {
      final p = q.payload as AngleRankingPayload;
      final sorted = [...p.angles]..sort();
      uniqueSignatures.add(sorted.map((v) => v.toStringAsFixed(3)).join(','));
    }
  }

  return (
    TypeVerificationSummary(
      type: 'angle_ranking',
      seedCount: seedCount,
      questionCount: questionCount,
      uniqueFigures: uniqueSignatures.length,
      failures: conflicts.length,
      elapsedMs: 0,
    ),
    conflicts,
  );
}

(TypeVerificationSummary, List<ConflictRecord>) _verifyCubeCountingRange(
  int seedStart,
  int seedCount,
) {
  final conflicts = <ConflictRecord>[];
  final uniqueSignatures = <String>{};
  var questionCount = 0;

  for (var i = 0; i < seedCount; i++) {
    final seed = seedStart + i;
    // Generate a full 3-part figure per seed to verify both per-question and
    // multi-part grouping invariants.
    final batch = CubeCountingGenerator.generateBatch(
      count: 3,
      rng: math.Random(seed),
      partsPerFigure: 3,
    );
    questionCount += batch.length;

    if (batch.length != 3) {
      conflicts.add(
        ConflictRecord(
          seed: seed,
          type: 'cube_counting',
          questionId: batch.isEmpty ? 'none' : batch.first.id,
          reason: 'Expected 3 parts per figure batch, got ${batch.length}',
          oracleResult: const {'expectedParts': 3},
          appResult: {'actualParts': batch.length},
          question: batch.isEmpty ? const {} : batch.first.toJson(),
        ),
      );
    }

    final seenTargets = <int>{};
    String? firstHeightsJson;
    for (var partIdx = 0; partIdx < batch.length; partIdx++) {
      final q = batch[partIdx];
      conflicts.addAll(verifyCubeCountingQuestion(q, seed: seed));

      if (q.payload is CubeCountingPayload) {
        final p = q.payload as CubeCountingPayload;
        final heightsJson = jsonEncode(p.heights);
        if (partIdx == 0) {
          firstHeightsJson = heightsJson;
          uniqueSignatures.add(heightsJson);
        } else if (heightsJson != firstHeightsJson) {
          conflicts.add(
            ConflictRecord(
              seed: seed,
              type: 'cube_counting',
              questionId: q.id,
              reason: 'Part ${partIdx + 1} heightmap differs from part 1',
              oracleResult: {'expectedHeights': firstHeightsJson},
              appResult: {'actualHeights': heightsJson},
              question: q.toJson(),
            ),
          );
        }
        if (!seenTargets.add(p.targetSides)) {
          conflicts.add(
            ConflictRecord(
              seed: seed,
              type: 'cube_counting',
              questionId: q.id,
              reason: 'Duplicate targetSides=${p.targetSides} within same figure',
              oracleResult: {'uniqueTargetSides': true},
              appResult: {'duplicateTargetSides': p.targetSides},
              question: q.toJson(),
            ),
          );
        }
        if (p.partIndex != partIdx + 1 || p.partCount != batch.length) {
          conflicts.add(
            ConflictRecord(
              seed: seed,
              type: 'cube_counting',
              questionId: q.id,
              reason:
                  'Invalid part metadata: partIndex=${p.partIndex}, partCount=${p.partCount} (expected ${partIdx + 1}/${batch.length})',
              oracleResult: {
                'partIndex': partIdx + 1,
                'partCount': batch.length,
              },
              appResult: {'partIndex': p.partIndex, 'partCount': p.partCount},
              question: q.toJson(),
            ),
          );
        }
      }
    }
  }

  return (
    TypeVerificationSummary(
      type: 'cube_counting',
      seedCount: seedCount,
      questionCount: questionCount,
      uniqueFigures: uniqueSignatures.length,
      failures: conflicts.length,
      elapsedMs: 0,
    ),
    conflicts,
  );
}

(TypeVerificationSummary, List<ConflictRecord>) _verifyHolePunchingRange(
  int seedStart,
  int seedCount,
) {
  final conflicts = <ConflictRecord>[];
  final uniqueSignatures = <String>{};
  var questionCount = 0;

  for (var i = 0; i < seedCount; i++) {
    final seed = seedStart + i;
    final q = HolePunchingGenerator.generate(rng: math.Random(seed));
    questionCount++;
    conflicts.addAll(verifyHolePunchingQuestion(q, seed: seed));

    if (q.payload is HolePunchingPayload) {
      final p = q.payload as HolePunchingPayload;
      uniqueSignatures.add(
        '${p.folds.map((f) => '${f.type}:${f.offset}:${f.fromNegative}').join(',')}'
        '|${p.punches.map((c) => '${c.row},${c.col}').join(',')}',
      );
    }
  }

  return (
    TypeVerificationSummary(
      type: 'hole_punching',
      seedCount: seedCount,
      questionCount: questionCount,
      uniqueFigures: uniqueSignatures.length,
      failures: conflicts.length,
      elapsedMs: 0,
    ),
    conflicts,
  );
}

(TypeVerificationSummary, List<ConflictRecord>) _verifyKeyholeRange(
  int seedStart,
  int seedCount,
) {
  final conflicts = <ConflictRecord>[];
  final uniqueSignatures = <String>{};
  var questionCount = 0;

  for (var i = 0; i < seedCount; i++) {
    final seed = seedStart + i;
    final q = KeyholeGenerator.generate(rng: math.Random(seed));
    questionCount++;
    conflicts.addAll(verifyKeyholeQuestion(q, seed: seed));

    if (q.payload is KeyholePayload) {
      final p = q.payload as KeyholePayload;
      final sorted = [
        for (final v in p.voxels)
          if (v.length >= 3) '${v[0]},${v[1]},${v[2]}',
      ]..sort();
      uniqueSignatures.add('${p.sizeX}x${p.sizeY}x${p.sizeZ}|${sorted.join(';')}');
    }
  }

  return (
    TypeVerificationSummary(
      type: 'keyhole',
      seedCount: seedCount,
      questionCount: questionCount,
      uniqueFigures: uniqueSignatures.length,
      failures: conflicts.length,
      elapsedMs: 0,
    ),
    conflicts,
  );
}

// =============================================================================
// 1. Visual Match Independent Oracle
// =============================================================================

typedef _Int3 = (int, int, int);
typedef _DVec3 = (double, double, double);
typedef _Mat3 = List<List<int>>;

final List<_Mat3> _oracleProperRotations = _buildSignedPermMatrices(det: 1);
final List<_Mat3> _oracleImproperRotations = _buildSignedPermMatrices(det: -1);

List<_Mat3> _buildSignedPermMatrices({required int det}) {
  final perms = <List<int>>[
    [0, 1, 2],
    [0, 2, 1],
    [1, 0, 2],
    [1, 2, 0],
    [2, 0, 1],
    [2, 1, 0],
  ];
  final result = <_Mat3>[];
  for (final p in perms) {
    for (var s0 = -1; s0 <= 1; s0 += 2) {
      for (var s1 = -1; s1 <= 1; s1 += 2) {
        for (var s2 = -1; s2 <= 1; s2 += 2) {
          final signs = [s0, s1, s2];
          final m = [
            [0, 0, 0],
            [0, 0, 0],
            [0, 0, 0],
          ];
          for (var row = 0; row < 3; row++) {
            m[row][p[row]] = signs[row];
          }
          final d = m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) -
              m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) +
              m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
          if (d == det) {
            result.add(m);
          }
        }
      }
    }
  }
  return result;
}

List<_Int3> _oracleNormalize(_Int3List pts) {
  if (pts.isEmpty) return const [];
  var minX = pts.first.$1;
  var minY = pts.first.$2;
  var minZ = pts.first.$3;
  for (final p in pts) {
    if (p.$1 < minX) minX = p.$1;
    if (p.$2 < minY) minY = p.$2;
    if (p.$3 < minZ) minZ = p.$3;
  }
  final shifted = [for (final p in pts) (p.$1 - minX, p.$2 - minY, p.$3 - minZ)];
  shifted.sort((a, b) {
    if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
    if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
    return a.$3.compareTo(b.$3);
  });
  return shifted;
}

typedef _Int3List = List<_Int3>;

List<_Int3> _oracleTransform(_Int3List pts, _Mat3 m) => [
      for (final p in pts)
        (
          m[0][0] * p.$1 + m[0][1] * p.$2 + m[0][2] * p.$3,
          m[1][0] * p.$1 + m[1][1] * p.$2 + m[1][2] * p.$3,
          m[2][0] * p.$1 + m[2][1] * p.$2 + m[2][2] * p.$3,
        ),
    ];

bool _oracleSameUpToTranslation(_Int3List a, _Int3List b) {
  if (a.length != b.length) return false;
  final na = _oracleNormalize(a);
  final nb = _oracleNormalize(b);
  for (var i = 0; i < na.length; i++) {
    if (na[i] != nb[i]) return false;
  }
  return true;
}

bool _oracleIsProperRotation(_Int3List a, _Int3List b) {
  if (a.length != b.length) return false;
  final nb = _oracleNormalize(b);
  for (final m in _oracleProperRotations) {
    final rot = _oracleNormalize(_oracleTransform(a, m));
    var match = true;
    for (var i = 0; i < nb.length; i++) {
      if (rot[i] != nb[i]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}

bool _oracleIsImproperRotation(_Int3List a, _Int3List b) {
  if (a.length != b.length) return false;
  final nb = _oracleNormalize(b);
  for (final m in _oracleImproperRotations) {
    final ref = _oracleNormalize(_oracleTransform(a, m));
    var match = true;
    for (var i = 0; i < nb.length; i++) {
      if (ref[i] != nb[i]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}

String _oracleVisualSignature(_Int3List pts) {
  String? best;
  for (final m in _oracleProperRotations) {
    final norm = _oracleNormalize(_oracleTransform(pts, m));
    final key = norm.map((p) => '${p.$1},${p.$2},${p.$3}').join(';');
    if (best == null || key.compareTo(best) < 0) {
      best = key;
    }
  }
  return best ?? '';
}

bool _oraclePolycubeConnected(_Int3List pts) {
  if (pts.isEmpty) return false;
  final set = pts.toSet();
  final visited = <_Int3>{set.first};
  final queue = Queue<_Int3>()..add(set.first);
  const dirs = [
    (1, 0, 0),
    (-1, 0, 0),
    (0, 1, 0),
    (0, -1, 0),
    (0, 0, 1),
    (0, 0, -1),
  ];
  while (queue.isNotEmpty) {
    final (x, y, z) = queue.removeFirst();
    for (final (dx, dy, dz) in dirs) {
      final n = (x + dx, y + dy, z + dz);
      if (set.contains(n) && visited.add(n)) {
        queue.add(n);
      }
    }
  }
  return visited.length == set.length;
}

_DVec3 _oracleRotateDisplay(_DVec3 v, double degX, double degY, double degZ) {
  final ax = degX * math.pi / 180.0;
  final ay = degY * math.pi / 180.0;
  final az = degZ * math.pi / 180.0;

  final cx = math.cos(ax), sx = math.sin(ax);
  final cy = math.cos(ay), sy = math.sin(ay);
  final cz = math.cos(az), sz = math.sin(az);

  // R = Rz * Ry * Rx
  final y1 = cx * v.$2 - sx * v.$3;
  final z1 = sx * v.$2 + cx * v.$3;
  final x1 = v.$1;

  final x2 = cy * x1 + sy * z1;
  final z2 = -sy * x1 + cy * z1;
  final y2 = y1;

  final x3 = cz * x2 - sz * y2;
  final y3 = sz * x2 + cz * y2;
  return (x3, y3, z2);
}

bool _oraclePointInConvexQuad(double px, double py, List<_DVec3> q) {
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final a = q[i];
    final b = q[(i + 1) % 4];
    final cross = (b.$1 - a.$1) * (py - a.$2) - (b.$2 - a.$2) * (px - a.$1);
    if (cross.abs() < 1e-9) continue;
    final s = cross > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (s != sign) {
      return false;
    }
  }
  return true;
}

/// Independent occlusion oracle matching `CubeFigurePainter` orthographic
/// projection (`R = Rz * Ry * Rx`, +z camera, back-face cull `nz <= 0`,
/// painter's order by average face `z`). Uses a dense 13x13 interior sample
/// grid per front-facing quad.
List<_Int3> _oracleHiddenCubesInDisplay(
  _Int3List cubes,
  double degX,
  double degY,
  double degZ,
) {
  if (cubes.isEmpty) return const [];
  final faces = <({_Int3 cube, List<_DVec3> pts, double depth})>[];

  for (final c in cubes) {
    final x = c.$1.toDouble();
    final y = c.$2.toDouble();
    final z = c.$3.toDouble();
    final corners = [
      (x - 0.5, y - 0.5, z - 0.5),
      (x + 0.5, y - 0.5, z - 0.5),
      (x + 0.5, y + 0.5, z - 0.5),
      (x - 0.5, y + 0.5, z - 0.5),
      (x - 0.5, y - 0.5, z + 0.5),
      (x + 0.5, y - 0.5, z + 0.5),
      (x + 0.5, y + 0.5, z + 0.5),
      (x - 0.5, y + 0.5, z + 0.5),
    ];
    final defs = [
      ([corners[0], corners[1], corners[2], corners[3]], (0.0, 0.0, -1.0)),
      ([corners[4], corners[5], corners[6], corners[7]], (0.0, 0.0, 1.0)),
      ([corners[0], corners[1], corners[5], corners[4]], (0.0, -1.0, 0.0)),
      ([corners[3], corners[2], corners[6], corners[7]], (0.0, 1.0, 0.0)),
      ([corners[0], corners[3], corners[7], corners[4]], (-1.0, 0.0, 0.0)),
      ([corners[1], corners[2], corners[6], corners[5]], (1.0, 0.0, 0.0)),
    ];
    for (final (verts, normal) in defs) {
      final rn = _oracleRotateDisplay(normal, degX, degY, degZ);
      if (rn.$3 <= 0) continue;
      final rpts = [
        for (final v in verts) _oracleRotateDisplay(v, degX, degY, degZ),
      ];
      final avgZ = (rpts[0].$3 + rpts[1].$3 + rpts[2].$3 + rpts[3].$3) / 4.0;
      faces.add((cube: c, pts: rpts, depth: avgZ));
    }
  }
  faces.sort((a, b) => a.depth.compareTo(b.depth));

  const gridN = 13;
  final hidden = <_Int3>[];
  for (final cube in cubes) {
    var anyVisible = false;
    for (var i = 0; i < faces.length && !anyVisible; i++) {
      final f = faces[i];
      if (f.cube != cube) continue;
      final q = f.pts;
      for (var uIdx = 0; uIdx < gridN && !anyVisible; uIdx++) {
        final u = (uIdx + 0.5) / gridN;
        final ax = q[0].$1 + (q[1].$1 - q[0].$1) * u;
        final ay = q[0].$2 + (q[1].$2 - q[0].$2) * u;
        final bx = q[3].$1 + (q[2].$1 - q[3].$1) * u;
        final by = q[3].$2 + (q[2].$2 - q[3].$2) * u;
        for (var vIdx = 0; vIdx < gridN && !anyVisible; vIdx++) {
          final v = (vIdx + 0.5) / gridN;
          final px = ax + (bx - ax) * v;
          final py = ay + (by - ay) * v;
          var covered = false;
          for (var j = i + 1; j < faces.length; j++) {
            final later = faces[j];
            if (later.depth <= f.depth) continue;
            if (_oraclePointInConvexQuad(px, py, later.pts)) {
              covered = true;
              break;
            }
          }
          if (!covered) anyVisible = true;
        }
      }
    }
    if (!anyVisible) hidden.add(cube);
  }
  return hidden;
}

List<ConflictRecord> verifyVisualMatchQuestion(
  Question q, {
  required int seed,
}) {
  final conflicts = <ConflictRecord>[];
  final qJson = q.toJson();

  void fail(
    String reason, {
    Map<String, dynamic> oracleResult = const {},
    Map<String, dynamic> appResult = const {},
  }) {
    conflicts.add(
      ConflictRecord(
        seed: seed,
        type: 'visual_match',
        questionId: q.id,
        reason: reason,
        oracleResult: oracleResult,
        appResult: appResult,
        question: qJson,
      ),
    );
  }

  if (q.type != 'visual_match' || q.payload is! VisualMatchPayload) {
    fail(
      'Unexpected type/payload: ${q.type} / ${q.payload.runtimeType}',
      oracleResult: const {'type': 'visual_match'},
      appResult: {'type': q.type},
    );
    return conflicts;
  }

  // JSON round-trip check
  try {
    final encoded = jsonEncode(qJson);
    final decoded = Question.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    final reEncoded = jsonEncode(decoded.toJson());
    if (reEncoded != encoded) {
      fail(
        'JSON round-trip mismatch',
        oracleResult: {'encodedLength': encoded.length},
        appResult: {'reEncodedLength': reEncoded.length},
      );
    }
  } catch (e) {
    fail('JSON round-trip threw exception: $e');
  }

  final p = q.payload as VisualMatchPayload;
  final basePts = [for (final c in p.baseCubes) (c.x, c.y, c.z)];

  if (basePts.isEmpty) {
    fail('baseCubes is empty');
    return conflicts;
  }
  if (basePts.toSet().length != basePts.length) {
    fail('baseCubes contains duplicate cube coordinates');
  }
  if (!_oraclePolycubeConnected(basePts)) {
    fail('baseCubes is not 6-neighbor face-connected');
  }
  if (_oracleIsImproperRotation(basePts, basePts)) {
    fail(
      'baseCubes is achiral (self-congruent under an improper reflection)',
      oracleResult: const {'chiral': true},
      appResult: {'chiral': false},
    );
  }

  if (p.choices.length != 4) {
    fail(
      'Expected exactly 4 choices, got ${p.choices.length}',
      oracleResult: const {'choiceCount': 4},
      appResult: {'choiceCount': p.choices.length},
    );
  }

  final ids = p.choices.map((c) => c.id).toSet();
  if (ids.length != p.choices.length) {
    fail('Duplicate choice IDs: ${p.choices.map((c) => c.id).toList()}');
  }

  final correctIndices = [
    for (var i = 0; i < p.choices.length; i++)
      if (p.choices[i].isCorrect) i,
  ];
  if (correctIndices.length != 1) {
    fail(
      'Expected exactly 1 correct choice, got ${correctIndices.length}',
      oracleResult: const {'correctCount': 1},
      appResult: {'correctIndices': correctIndices},
    );
  } else if (q.correctAnswerIndex != correctIndices.single ||
      !q.isCorrectAnswer(correctIndices.single)) {
    fail(
      'Question.correctAnswerIndex/isCorrectAnswer disagrees with choice.isCorrect',
      oracleResult: {'correctIndex': correctIndices.single},
      appResult: {'correctAnswerIndex': q.correctAnswerIndex},
    );
  }

  final choicePtsList = <_Int3List>[];
  final rotationMatchIndices = <int>[];
  for (var i = 0; i < p.choices.length; i++) {
    final c = p.choices[i];
    final pts = [for (final cube in c.cubes) (cube.x, cube.y, cube.z)];
    choicePtsList.add(pts);

    if (pts.isEmpty) {
      fail('Choice ${c.id} has empty cubes');
      continue;
    }
    if (pts.toSet().length != pts.length) {
      fail('Choice ${c.id} contains duplicate cube coordinates');
    }
    if (!_oraclePolycubeConnected(pts)) {
      fail('Choice ${c.id} is not 6-neighbor face-connected');
    }

    final isProperRot = _oracleIsProperRotation(basePts, pts);
    if (isProperRot) rotationMatchIndices.add(i);

    if (c.isCorrect && !isProperRot) {
      fail(
        'Correct choice ${c.id} is NOT a proper SO(3) rotation of baseCubes',
        oracleResult: const {'isProperRotation': true},
        appResult: {'isCorrect': true, 'isProperRotation': false},
      );
    }
    if (!c.isCorrect && isProperRot) {
      fail(
        'Distractor choice ${c.id} (${c.algorithm.name}) IS a proper SO(3) rotation of baseCubes',
        oracleResult: const {'isProperRotation': false},
        appResult: {
          'isCorrect': false,
          'algorithm': c.algorithm.name,
          'isProperRotation': true,
        },
      );
    }

    // Check recorded algorithm matches independent geometry classification
    switch (c.algorithm) {
      case ChoiceAlgorithm.rotation:
        if (!c.isCorrect || !isProperRot) {
          fail('Choice ${c.id} marked rotation but isCorrect=${c.isCorrect}, isProperRot=$isProperRot');
        }
      case ChoiceAlgorithm.mirror:
        if (!_oracleIsImproperRotation(basePts, pts)) {
          fail('Choice ${c.id} marked mirror but is not an improper reflection of baseCubes');
        }
      case ChoiceAlgorithm.subtraction:
        if (pts.length != basePts.length - 1) {
          fail('Choice ${c.id} marked subtraction but has ${pts.length} cubes (base has ${basePts.length})');
        }
      case ChoiceAlgorithm.shift:
        if (pts.length != basePts.length || isProperRot) {
          fail('Choice ${c.id} marked shift but length=${pts.length} (base=${basePts.length}), isProperRot=$isProperRot');
        }
      case ChoiceAlgorithm.unknown:
        fail('Choice ${c.id} has unknown algorithm');
    }

    // Occlusion check for choice
    final hidden = _oracleHiddenCubesInDisplay(
      pts,
      c.rotation.x,
      c.rotation.y,
      c.rotation.z,
    );
    if (hidden.isNotEmpty) {
      fail(
        'Choice ${c.id} hides ${hidden.length} cube(s) under rotation (${c.rotation.x},${c.rotation.y},${c.rotation.z}): $hidden',
        oracleResult: const {'hiddenCubes': 0},
        appResult: {'hiddenCubes': hidden.map((e) => e.toString()).toList()},
      );
    }
  }

  if (rotationMatchIndices.length != 1) {
    fail(
      'Independent SO(3) oracle found ${rotationMatchIndices.length} proper-rotation matches (expected 1)',
      oracleResult: const {'rotationMatchCount': 1},
      appResult: {'rotationMatchIndices': rotationMatchIndices},
    );
  }

  // Pairwise uniqueness under translation AND under proper SO(3) rotation
  for (var i = 0; i < choicePtsList.length; i++) {
    for (var j = i + 1; j < choicePtsList.length; j++) {
      if (_oracleSameUpToTranslation(choicePtsList[i], choicePtsList[j])) {
        fail(
          'Choices ${p.choices[i].id} and ${p.choices[j].id} are identical up to translation',
        );
      } else if (_oracleIsProperRotation(choicePtsList[i], choicePtsList[j])) {
        fail(
          'Choices ${p.choices[i].id} and ${p.choices[j].id} are equivalent under proper 3D rotation',
        );
      }
    }
  }

  // Prompt occlusion check
  final promptHidden = _oracleHiddenCubesInDisplay(
    basePts,
    p.promptRotation.x,
    p.promptRotation.y,
    p.promptRotation.z,
  );
  if (promptHidden.isNotEmpty) {
    fail(
      'Prompt hides ${promptHidden.length} cube(s) under rotation (${p.promptRotation.x},${p.promptRotation.y},${p.promptRotation.z}): $promptHidden',
      oracleResult: const {'hiddenCubes': 0},
      appResult: {'hiddenCubes': promptHidden.map((e) => e.toString()).toList()},
    );
  }

  return conflicts;
}

// =============================================================================
// 2. Angle Ranking Independent Oracle
// =============================================================================

List<ConflictRecord> verifyAngleRankingQuestion(
  Question q, {
  required int seed,
}) {
  final conflicts = <ConflictRecord>[];
  final qJson = q.toJson();

  void fail(
    String reason, {
    Map<String, dynamic> oracleResult = const {},
    Map<String, dynamic> appResult = const {},
  }) {
    conflicts.add(
      ConflictRecord(
        seed: seed,
        type: 'angle_ranking',
        questionId: q.id,
        reason: reason,
        oracleResult: oracleResult,
        appResult: appResult,
        question: qJson,
      ),
    );
  }

  if (q.type != 'angle_ranking' || q.payload is! AngleRankingPayload) {
    fail('Unexpected type/payload: ${q.type} / ${q.payload.runtimeType}');
    return conflicts;
  }

  // JSON round-trip check
  try {
    final encoded = jsonEncode(qJson);
    final decoded = Question.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    final reEncoded = jsonEncode(decoded.toJson());
    if (reEncoded != encoded) {
      fail(
        'JSON round-trip mismatch',
        oracleResult: {'encodedLength': encoded.length},
        appResult: {'reEncodedLength': reEncoded.length},
      );
    }
  } catch (e) {
    fail('JSON round-trip threw exception: $e');
  }

  final p = q.payload as AngleRankingPayload;

  if (p.angles.length != 4) {
    fail(
      'Expected 4 angles, got ${p.angles.length}',
      oracleResult: const {'angleCount': 4},
      appResult: {'angleCount': p.angles.length},
    );
    return conflicts;
  }

  for (var i = 0; i < p.angles.length; i++) {
    final a = p.angles[i];
    if (!a.isFinite || a <= 0.0 || a >= 180.0) {
      fail(
        'Angle ${i + 1} out of strictly open range (0, 180): $a',
        oracleResult: const {'range': '(0, 180)'},
        appResult: {'label': i + 1, 'angle': a},
      );
    }
  }

  // Verify angles are distinct enough to rank unambiguously (minimum gap >= 1.0 deg)
  final sortedPairs = [
    for (var i = 0; i < 4; i++) (label: i + 1, deg: p.angles[i]),
  ]..sort((a, b) => a.deg.compareTo(b.deg));

  for (var i = 1; i < sortedPairs.length; i++) {
    final gap = sortedPairs[i].deg - sortedPairs[i - 1].deg;
    if (gap <= 0) {
      fail(
        'Angles ${sortedPairs[i - 1].label} and ${sortedPairs[i].label} are tied (${sortedPairs[i].deg}°)',
        oracleResult: const {'strictlyAscending': true},
        appResult: {'gap': gap},
      );
    } else if (gap < 1.0) {
      fail(
        'Angles ${sortedPairs[i - 1].label} and ${sortedPairs[i].label} differ by only ${gap.toStringAsFixed(3)}° (< 1°)',
        oracleResult: const {'minGap': '>= 1.0'},
        appResult: {'gap': gap},
      );
    }
  }

  // Rotations check
  if (p.rotations.length != 4) {
    fail('Expected 4 rotations, got ${p.rotations.length}');
  } else {
    for (var i = 0; i < 4; i++) {
      final r = p.rotations[i];
      if (!r.isFinite || r < 0.0 || r >= 360.0) {
        fail('Rotation ${i + 1} out of [0, 360): $r');
      }
    }
  }

  // Ray length multipliers check
  if (p.rayLengths.isNotEmpty) {
    if (p.rayLengths.length != 4) {
      fail('Expected 4 rayLengths entries, got ${p.rayLengths.length}');
    } else {
      for (var i = 0; i < 4; i++) {
        final pair = p.rayLengths[i];
        if (pair.length != 2) {
          fail('rayLengths[$i] expected length 2, got ${pair.length}');
          continue;
        }
        for (var r = 0; r < 2; r++) {
          final v = pair[r];
          if (!v.isFinite || v <= 0.0 || v > 1.0) {
            fail(
              'rayLengths[$i][$r] out of (0, 1]: $v',
              oracleResult: const {'range': '(0, 1]'},
              appResult: {'value': v},
            );
          }
        }
      }
    }
  }

  // Choices & permutation validity
  if (p.choices.length != 4) {
    fail('Expected 4 choices, got ${p.choices.length}');
  }
  if (p.choices.toSet().length != p.choices.length) {
    fail('Duplicate answer choices: ${p.choices}');
  }

  final permRegex = RegExp(r'^[1-4]-[1-4]-[1-4]-[1-4]$');
  for (final c in p.choices) {
    if (!permRegex.hasMatch(c)) {
      fail('Malformed choice permutation: "$c"');
      continue;
    }
    final digits = c.split('-').toSet();
    if (digits.length != 4) {
      fail('Choice permutation "$c" repeats a label');
    }
  }

  if (p.correctIndex < 0 || p.correctIndex >= p.choices.length) {
    fail('correctIndex ${p.correctIndex} out of bounds');
    return conflicts;
  }

  // Independent sort oracle
  final expectedRanking = sortedPairs.map((e) => '${e.label}').join('-');
  final actualRanking = p.choices[p.correctIndex];
  if (actualRanking != expectedRanking) {
    fail(
      'Choice at correctIndex=${p.correctIndex} is "$actualRanking" but oracle sort gives "$expectedRanking"',
      oracleResult: {
        'expectedRanking': expectedRanking,
        'sortedAngles': [
          for (final e in sortedPairs) {'label': e.label, 'deg': e.deg},
        ],
      },
      appResult: {
        'actualRanking': actualRanking,
        'correctIndex': p.correctIndex,
      },
    );
  }

  if (q.correctAnswerIndex != p.correctIndex ||
      !q.isCorrectAnswer(p.correctIndex)) {
    fail('Question.correctAnswerIndex/isCorrectAnswer disagrees with payload');
  }
  for (var i = 0; i < p.choices.length; i++) {
    if (i != p.correctIndex && q.isCorrectAnswer(i)) {
      fail('Question.isCorrectAnswer($i) returned true for non-correct choice');
    }
  }

  if (!q.explanation.contains(expectedRanking)) {
    fail('Explanation does not contain expected ranking "$expectedRanking"');
  }

  return conflicts;
}

// =============================================================================
// 3. Cube Counting Independent Oracle
// =============================================================================

const double _isoSqrt3 = 1.7320508075688772;
const double _isoCos30 = _isoSqrt3 / 2.0;

(double, double) _isoProject(double x, double y, double z) =>
    ((x - y) * _isoCos30, (x + y) * 0.5 - z);

/// Independent strict-interior test against the 6-vertex outer silhouette
/// hexagon formed by the 3 visible faces rendered by `CubeCountingPainter`
/// for unit cube `(cx, cy, cz)`.
///
/// Uses a general convex-polygon edge cross-product test (strictly same sign
/// with tolerance `eps = 1e-6`) so points lying exactly on a shared seam edge
/// between two adjacent cubes are NOT falsely treated as occluded, while any
/// point strictly inside the silhouette IS caught.
bool _pointStrictlyInsideCubeSilhouette(
  double px,
  double py,
  int cx,
  int cy,
  int cz,
) {
  final xd = cx.toDouble();
  final yd = cy.toDouble();
  final zd = cz.toDouble();
  // Outer silhouette corners of [cx,cx+1] x [cy,cy+1] x [cz,cz+1] in CCW order.
  final hull = [
    _isoProject(xd, yd, zd + 1), // top-back
    _isoProject(xd, yd + 1, zd + 1), // top-left
    _isoProject(xd, yd + 1, zd), // bottom-left
    _isoProject(xd + 1, yd + 1, zd), // bottom-front
    _isoProject(xd + 1, yd, zd), // bottom-right
    _isoProject(xd + 1, yd, zd + 1), // top-right
  ];
  const eps = 1e-6;
  var sign = 0;
  for (var i = 0; i < hull.length; i++) {
    final a = hull[i];
    final b = hull[(i + 1) % hull.length];
    final edgeLen = math.sqrt(
      (b.$1 - a.$1) * (b.$1 - a.$1) + (b.$2 - a.$2) * (b.$2 - a.$2),
    );
    final cross = (b.$1 - a.$1) * (py - a.$2) - (b.$2 - a.$2) * (px - a.$1);
    final signedDist = cross / edgeLen;
    if (signedDist.abs() <= eps) return false; // on boundary seam
    final s = signedDist > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (s != sign) {
      return false;
    }
  }
  return true;
}

int _heightAtSafe(List<List<int>> heights, int x, int y) {
  if (x < 0 || x >= heights.length) return 0;
  final col = heights[x];
  if (y < 0 || y >= col.length) return 0;
  return col[y];
}

bool _oracleTopFaceVisible(
  List<List<int>> heights,
  int x,
  int y,
  int effectiveHeight,
) {
  final width = heights.length;
  var maxDepth = 0;
  for (final col in heights) {
    if (col.length > maxDepth) maxDepth = col.length;
  }

  // Exact (+1, +1, +1) camera ray check
  for (var t = 1; x + t < width && y + t < maxDepth; t++) {
    if (_heightAtSafe(heights, x + t, y + t) >= effectiveHeight + t) {
      return false;
    }
  }

  final topZ = effectiveHeight.toDouble();
  final center = _isoProject(x + 0.5, y + 0.5, topZ);
  final leftSamples = [
    _isoProject(x + 0.25, y + 0.65, topZ),
    _isoProject(x + 0.35, y + 0.75, topZ),
  ];
  final rightSamples = [
    _isoProject(x + 0.65, y + 0.25, topZ),
    _isoProject(x + 0.75, y + 0.35, topZ),
  ];

  var centerBlocked = false;
  final leftBlocked = [false, false];
  final rightBlocked = [false, false];
  final topCubeZ = effectiveHeight - 1;

  for (var cx = 0; cx < width; cx++) {
    for (var cy = 0; cy < heights[cx].length; cy++) {
      final ch = heights[cx][cy];
      if (ch <= 0 || (cx == x && cy == y)) continue;
      final diagDiff = (cx + cy) - (x + y);
      if (diagDiff < 0) continue;
      final startZ = diagDiff == 0 ? topCubeZ + 1 : 0;
      for (var cz = startZ; cz < ch; cz++) {
        if (!centerBlocked &&
            _pointStrictlyInsideCubeSilhouette(center.$1, center.$2, cx, cy, cz)) {
          centerBlocked = true;
        }
        for (var i = 0; i < leftSamples.length; i++) {
          if (!leftBlocked[i] &&
              _pointStrictlyInsideCubeSilhouette(
                leftSamples[i].$1,
                leftSamples[i].$2,
                cx,
                cy,
                cz,
              )) {
            leftBlocked[i] = true;
          }
        }
        for (var i = 0; i < rightSamples.length; i++) {
          if (!rightBlocked[i] &&
              _pointStrictlyInsideCubeSilhouette(
                rightSamples[i].$1,
                rightSamples[i].$2,
                cx,
                cy,
                cz,
              )) {
            rightBlocked[i] = true;
          }
        }
      }
    }
  }

  if (centerBlocked) return false;
  final leftVisible = !leftBlocked[0] && !leftBlocked[1];
  final rightVisible = !rightBlocked[0] && !rightBlocked[1];
  return leftVisible || rightVisible;
}

bool _oracleHeightmapFourConnected(List<List<int>> heights) {
  final occupied = <(int, int)>{};
  for (var x = 0; x < heights.length; x++) {
    for (var y = 0; y < heights[x].length; y++) {
      if (heights[x][y] > 0) occupied.add((x, y));
    }
  }
  if (occupied.isEmpty) return false;

  final start = occupied.first;
  final visited = <(int, int)>{start};
  final queue = Queue<(int, int)>()..add(start);
  while (queue.isNotEmpty) {
    final (x, y) = queue.removeFirst();
    for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final n = (x + dx, y + dy);
      if (occupied.contains(n) && visited.add(n)) {
        queue.add(n);
      }
    }
  }
  return visited.length == occupied.length;
}

List<ConflictRecord> verifyCubeCountingQuestion(
  Question q, {
  required int seed,
}) {
  final conflicts = <ConflictRecord>[];
  final qJson = q.toJson();

  void fail(
    String reason, {
    Map<String, dynamic> oracleResult = const {},
    Map<String, dynamic> appResult = const {},
  }) {
    conflicts.add(
      ConflictRecord(
        seed: seed,
        type: 'cube_counting',
        questionId: q.id,
        reason: reason,
        oracleResult: oracleResult,
        appResult: appResult,
        question: qJson,
      ),
    );
  }

  if (q.type != 'cube_counting' || q.payload is! CubeCountingPayload) {
    fail('Unexpected type/payload: ${q.type} / ${q.payload.runtimeType}');
    return conflicts;
  }

  // JSON round-trip check
  try {
    final encoded = jsonEncode(qJson);
    final decoded = Question.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    final reEncoded = jsonEncode(decoded.toJson());
    if (reEncoded != encoded) {
      fail(
        'JSON round-trip mismatch',
        oracleResult: {'encodedLength': encoded.length},
        appResult: {'reEncodedLength': reEncoded.length},
      );
    }
  } catch (e) {
    fail('JSON round-trip threw exception: $e');
  }

  final p = q.payload as CubeCountingPayload;
  if (p.heights.isEmpty) {
    fail('heights is empty');
    return conflicts;
  }

  for (var x = 0; x < p.heights.length; x++) {
    if (p.heights[x].isEmpty) {
      fail('heights[$x] is empty');
      return conflicts;
    }
    for (var y = 0; y < p.heights[x].length; y++) {
      if (p.heights[x][y] < 0) {
        fail('Negative height at ($x,$y): ${p.heights[x][y]}');
        return conflicts;
      }
    }
  }

  if (!_oracleHeightmapFourConnected(p.heights)) {
    fail('Heightmap occupied cells are not 4-connected');
  }

  // Independent brute-force 3D voxel neighbor counter
  final voxels = <_Int3>{};
  for (var x = 0; x < p.heights.length; x++) {
    for (var y = 0; y < p.heights[x].length; y++) {
      for (var z = 0; z < p.heights[x][y]; z++) {
        voxels.add((x, y, z));
      }
    }
  }

  if (voxels.isEmpty) {
    fail('Heightmap has 0 total cubes');
    return conflicts;
  }

  if (p.totalCubes != voxels.length) {
    fail(
      'totalCubes mismatch: app=${p.totalCubes}, oracle=${voxels.length}',
      oracleResult: {'totalCubes': voxels.length},
      appResult: {'totalCubes': p.totalCubes},
    );
  }

  final oracleCounts = <int, int>{for (var s = 0; s <= 5; s++) s: 0};
  const paintableDirs = [
    (1, 0, 0),
    (-1, 0, 0),
    (0, 1, 0),
    (0, -1, 0),
    (0, 0, 1),
  ];
  for (final v in voxels) {
    var sides = 0;
    for (final (dx, dy, dz) in paintableDirs) {
      if (!voxels.contains((v.$1 + dx, v.$2 + dy, v.$3 + dz))) {
        sides++;
      }
    }
    oracleCounts[sides] = oracleCounts[sides]! + 1;
  }

  final expectedKeys = {0, 1, 2, 3, 4, 5};
  if (p.countsBySides.keys.length != 6 ||
      !p.countsBySides.keys.toSet().containsAll(expectedKeys)) {
    fail('countsBySides keys mismatch: ${p.countsBySides.keys.toList()}');
  }

  for (var s = 0; s <= 5; s++) {
    final appVal = p.countsBySides[s];
    final oracleVal = oracleCounts[s];
    if (appVal != oracleVal) {
      fail(
        'countsBySides[$s] mismatch: app=$appVal, oracle=$oracleVal',
        oracleResult: {
          'countsBySides': {for (var k = 0; k <= 5; k++) '$k': oracleCounts[k]},
        },
        appResult: {
          'countsBySides': {for (var k = 0; k <= 5; k++) '$k': p.countsBySides[k]},
        },
      );
    }
  }

  // Target & choices invariants
  if (p.targetSides < 0 || p.targetSides > 5) {
    fail('targetSides out of range 0..5: ${p.targetSides}');
  } else {
    final expectedAnswer = oracleCounts[p.targetSides]!;
    if (expectedAnswer < 1) {
      fail(
        'targetSides=${p.targetSides} has count 0 (should never ask for 0-cube target)',
        oracleResult: {'count': expectedAnswer},
        appResult: {'targetSides': p.targetSides},
      );
    }

    if (p.choices.length != 5) {
      fail('Expected 5 choices, got ${p.choices.length}');
    }
    if (p.choices.toSet().length != p.choices.length) {
      fail('Duplicate choices: ${p.choices}');
    }
    for (final c in p.choices) {
      if (c < 0) {
        fail('Negative choice value: $c');
      }
    }

    if (p.correctIndex < 0 || p.correctIndex >= p.choices.length) {
      fail('correctIndex ${p.correctIndex} out of bounds');
    } else if (p.choices[p.correctIndex] != expectedAnswer) {
      fail(
        'choices[correctIndex] mismatch: app=${p.choices[p.correctIndex]}, oracle=$expectedAnswer',
        oracleResult: {'expectedCount': expectedAnswer},
        appResult: {
          'actualCount': p.choices[p.correctIndex],
          'correctIndex': p.correctIndex,
          'choices': p.choices,
        },
      );
    }
    if (q.correctAnswerIndex != p.correctIndex ||
        !q.isCorrectAnswer(p.correctIndex)) {
      fail('Question.correctAnswerIndex/isCorrectAnswer disagrees with payload');
    }
    if (!q.explanation.contains('${voxels.length} total cubes')) {
      fail('Explanation missing total cube count "${voxels.length} total cubes"');
    }
  }

  // Unambiguous column top visibility and empty-cell hole ambiguity checks
  for (var x = 0; x < p.heights.length; x++) {
    for (var y = 0; y < p.heights[x].length; y++) {
      final h = p.heights[x][y];
      if (h > 0) {
        if (!_oracleTopFaceVisible(p.heights, x, y, h)) {
          fail(
            'Occupied column ($x,$y) height=$h has occluded/ambiguous top face',
            oracleResult: const {'topFaceVisible': true},
            appResult: {'column': [x, y], 'height': h, 'heights': p.heights},
          );
        }
      } else {
        final rightFront = _heightAtSafe(p.heights, x + 1, y);
        final leftFront = _heightAtSafe(p.heights, x, y + 1);
        if (rightFront >= 1 && leftFront >= 1) {
          fail(
            'Empty cell ($x,$y) is a front-enclosed blind pocket (right=$rightFront, left=$leftFront)',
            oracleResult: const {'frontEnclosed': false},
            appResult: {
              'cell': [x, y],
              'rightFront': rightFront,
              'leftFront': leftFront,
            },
          );
        }
        if (!_oracleTopFaceVisible(p.heights, x, y, 1)) {
          fail(
            'Empty cell ($x,$y) is indistinguishable from h=1 (hypothetical top face occluded)',
            oracleResult: const {'hypotheticalH1Visible': true},
            appResult: {'cell': [x, y], 'heights': p.heights},
          );
        }
      }
    }
  }

  return conflicts;
}

// =============================================================================
// 4. Hole Punching Independent Oracle (Sutherland-Hodgman + Inverse 2x3 Affine)
// =============================================================================

typedef _Pt2 = (double, double);

/// Row-major 2x3 affine matrix mapping folded `(x, y)` -> original `(ox, oy)`:
/// `ox = m.$1 * x + m.$2 * y + m.$3`, `oy = m.$4 * x + m.$5 * y + m.$6`.
typedef _Aff2 = (double, double, double, double, double, double);

const _Aff2 _hpIdentity = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0);

class _HpLayer {
  final List<_Pt2> poly;
  final _Aff2 inv;

  const _HpLayer(this.poly, this.inv);
}

_Pt2 _hpApply(_Aff2 m, _Pt2 p) => (
      m.$1 * p.$1 + m.$2 * p.$2 + m.$3,
      m.$4 * p.$1 + m.$5 * p.$2 + m.$6,
    );

/// Composes `a ∘ b`: first applies [b], then [a].
_Aff2 _hpCompose(_Aff2 a, _Aff2 b) => (
      a.$1 * b.$1 + a.$2 * b.$4,
      a.$1 * b.$2 + a.$2 * b.$5,
      a.$1 * b.$3 + a.$2 * b.$6 + a.$3,
      a.$4 * b.$1 + a.$5 * b.$4,
      a.$4 * b.$2 + a.$5 * b.$5,
      a.$4 * b.$3 + a.$5 * b.$6 + a.$6,
    );

bool _hpValidFoldParam(FoldStep f) {
  switch (f.type) {
    case 'vertical':
    case 'horizontal':
      return f.offset == 1 || f.offset == 2 || f.offset == 3;
    case 'diag_main':
      return f.offset == -2 || f.offset == 0 || f.offset == 2;
    case 'diag_anti':
      return f.offset == 2 || f.offset == 4 || f.offset == 6;
    default:
      return false;
  }
}

/// Unnormalized signed crease value `f(x, y)`.
double _hpLineValue(FoldStep f, _Pt2 p) {
  final o = f.offset.toDouble();
  return switch (f.type) {
    'vertical' => p.$1 - o,
    'horizontal' => p.$2 - o,
    'diag_main' => (p.$2 - p.$1) - o,
    'diag_anti' => (p.$1 + p.$2) - o,
    _ => throw ArgumentError('Unsupported fold type: ${f.type}'),
  };
}

/// Reflection involution matrix `R` across the crease line of [f].
/// Because `R = R^{-1}`, reflecting a layer updates its inverse map as
/// `inv_new = inv_old ∘ R`.
_Aff2 _hpReflectionMatrix(FoldStep f) {
  final o = f.offset.toDouble();
  return switch (f.type) {
    'vertical' => (-1.0, 0.0, 2.0 * o, 0.0, 1.0, 0.0),
    'horizontal' => (1.0, 0.0, 0.0, 0.0, -1.0, 2.0 * o),
    'diag_main' => (0.0, 1.0, -o, 1.0, 0.0, o),
    'diag_anti' => (0.0, -1.0, o, -1.0, 0.0, o),
    _ => throw ArgumentError('Unsupported fold type: ${f.type}'),
  };
}

/// Clips [poly] with Sutherland-Hodgman to the half-plane `evalSigned(p) >= 0`.
List<_Pt2> _hpClipHalfPlane(
  List<_Pt2> poly,
  double Function(_Pt2) evalSigned,
) {
  if (poly.isEmpty) return const [];
  const eps = 1e-9;
  final out = <_Pt2>[];
  var prev = poly.last;
  var prevD = evalSigned(prev);

  for (final curr in poly) {
    final currD = evalSigned(curr);
    final prevIn = prevD >= -eps;
    final currIn = currD >= -eps;

    if (currIn) {
      if (!prevIn) {
        final denom = prevD - currD;
        if (denom.abs() > 1e-12) {
          final t = prevD / denom;
          out.add((prev.$1 + t * (curr.$1 - prev.$1), prev.$2 + t * (curr.$2 - prev.$2)));
        }
      }
      out.add(curr);
    } else if (prevIn) {
      final denom = prevD - currD;
      if (denom.abs() > 1e-12) {
        final t = prevD / denom;
        out.add((prev.$1 + t * (curr.$1 - prev.$1), prev.$2 + t * (curr.$2 - prev.$2)));
      }
    }

    prev = curr;
    prevD = currD;
  }

  return out;
}

double _hpPolygonArea(List<_Pt2> poly) {
  if (poly.length < 3) return 0.0;
  var sum = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i];
    final b = poly[(i + 1) % poly.length];
    sum += a.$1 * b.$2 - b.$1 * a.$2;
  }
  return sum.abs() * 0.5;
}

double _hpPointToSegmentDistance(_Pt2 p, _Pt2 a, _Pt2 b) {
  final dx = b.$1 - a.$1;
  final dy = b.$2 - a.$2;
  final lenSq = dx * dx + dy * dy;
  if (lenSq < 1e-18) {
    return math.sqrt((p.$1 - a.$1) * (p.$1 - a.$1) + (p.$2 - a.$2) * (p.$2 - a.$2));
  }
  final t = (((p.$1 - a.$1) * dx + (p.$2 - a.$2) * dy) / lenSq).clamp(0.0, 1.0);
  final projX = a.$1 + t * dx;
  final projY = a.$2 + t * dy;
  return math.sqrt((p.$1 - projX) * (p.$1 - projX) + (p.$2 - projY) * (p.$2 - projY));
}

double _hpMinEdgeDistance(_Pt2 p, List<_Pt2> poly) {
  var best = double.infinity;
  for (var i = 0; i < poly.length; i++) {
    final d = _hpPointToSegmentDistance(p, poly[i], poly[(i + 1) % poly.length]);
    if (d < best) best = d;
  }
  return best;
}

/// Ray-casting point-in-polygon check (caller verifies edge clearance first).
bool _hpPointInPolygon(_Pt2 p, List<_Pt2> poly) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final xi = poly[i].$1, yi = poly[i].$2;
    final xj = poly[j].$1, yj = poly[j].$2;
    final intersects = ((yi > p.$2) != (yj > p.$2)) &&
        (p.$1 < (xj - xi) * (p.$2 - yi) / (yj - yi) + xi);
    if (intersects) inside = !inside;
  }
  return inside;
}

List<ConflictRecord> verifyHolePunchingQuestion(
  Question q, {
  required int seed,
}) {
  final conflicts = <ConflictRecord>[];
  final qJson = q.toJson();

  void fail(
    String reason, {
    Map<String, dynamic> oracleResult = const {},
    Map<String, dynamic> appResult = const {},
  }) {
    conflicts.add(
      ConflictRecord(
        seed: seed,
        type: 'hole_punching',
        questionId: q.id,
        reason: reason,
        oracleResult: oracleResult,
        appResult: appResult,
        question: qJson,
      ),
    );
  }

  if (q.type != 'hole_punching' || q.payload is! HolePunchingPayload) {
    fail('Unexpected type/payload: ${q.type} / ${q.payload.runtimeType}');
    return conflicts;
  }

  // JSON round-trip check
  try {
    final encoded = jsonEncode(qJson);
    final decoded = Question.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    final reEncoded = jsonEncode(decoded.toJson());
    if (reEncoded != encoded) {
      fail(
        'JSON round-trip mismatch',
        oracleResult: {'encodedLength': encoded.length},
        appResult: {'reEncodedLength': reEncoded.length},
      );
    }
  } catch (e) {
    fail('JSON round-trip threw exception: $e');
  }

  final p = q.payload as HolePunchingPayload;
  if (p.folds.isEmpty) {
    fail('folds list is empty');
    return conflicts;
  }
  if (p.punches.isEmpty) {
    fail('punches list is empty');
    return conflicts;
  }

  // Fold simulation via Sutherland-Hodgman + per-layer inverse 2x3 affine matrix.
  var layers = <_HpLayer>[
    const _HpLayer(
      [(0.0, 0.0), (4.0, 0.0), (4.0, 4.0), (0.0, 4.0)],
      _hpIdentity,
    ),
  ];

  const areaEps = 1e-4;
  const boundsEps = 1e-6;

  for (var fi = 0; fi < p.folds.length; fi++) {
    final fold = p.folds[fi];
    if (!_hpValidFoldParam(fold)) {
      fail(
        'Invalid FoldStep at index $fi: $fold',
        appResult: {'fold': fold.toJson()},
      );
      return conflicts;
    }

    final reflect = _hpReflectionMatrix(fold);
    final nextLayers = <_HpLayer>[];
    var movingAreaTotal = 0.0;

    for (final layer in layers) {
      final stayPoly = _hpClipHalfPlane(
        layer.poly,
        (pt) => fold.fromNegative ? _hpLineValue(fold, pt) : -_hpLineValue(fold, pt),
      );
      final movePoly = _hpClipHalfPlane(
        layer.poly,
        (pt) => fold.fromNegative ? -_hpLineValue(fold, pt) : _hpLineValue(fold, pt),
      );

      if (_hpPolygonArea(stayPoly) > areaEps) {
        nextLayers.add(_HpLayer(stayPoly, layer.inv));
      }

      final moveArea = _hpPolygonArea(movePoly);
      if (moveArea > areaEps) {
        movingAreaTotal += moveArea;
        final reflected = [for (final v in movePoly.reversed) _hpApply(reflect, v)];
        for (final v in reflected) {
          if (v.$1 < -boundsEps ||
              v.$1 > 4.0 + boundsEps ||
              v.$2 < -boundsEps ||
              v.$2 > 4.0 + boundsEps) {
            fail(
              'Fold $fi ($fold) moves paper outside [0,4]x[0,4]: vertex (${v.$1.toStringAsFixed(4)}, ${v.$2.toStringAsFixed(4)})',
              oracleResult: const {'bounds': '[0,4]x[0,4]'},
              appResult: {'vertex': [v.$1, v.$2], 'foldIndex': fi},
            );
          }
        }
        nextLayers.add(_HpLayer(reflected, _hpCompose(layer.inv, reflect)));
      }
    }

    if (movingAreaTotal <= areaEps) {
      fail(
        'Fold $fi ($fold) has non-positive moving area ($movingAreaTotal)',
        oracleResult: const {'movingArea': '> 1e-4'},
        appResult: {'movingArea': movingAreaTotal, 'foldIndex': fi},
      );
      return conflicts;
    }

    layers = nextLayers;
  }

  // Validate punches and map back through every containing layer's inverse transform.
  final seenPunches = <(int, int)>{};
  final expectedSet = <(int, int)>{};

  for (var pi = 0; pi < p.punches.length; pi++) {
    final punch = p.punches[pi];
    if (punch.row < 0 || punch.row > 3 || punch.col < 0 || punch.col > 3) {
      fail('Punch $pi out of 0..3 bounds: $punch');
      continue;
    }
    if (!seenPunches.add((punch.row, punch.col))) {
      fail('Duplicate punch coordinate: $punch');
    }

    final pt = (punch.col + 0.5, punch.row + 0.5);
    var containingCount = 0;

    for (var li = 0; li < layers.length; li++) {
      final layer = layers[li];
      final edgeDist = _hpMinEdgeDistance(pt, layer.poly);
      if (edgeDist < 0.2) {
        fail(
          'Punch $punch lies too close to edge of final layer $li (dist=${edgeDist.toStringAsFixed(4)} < 0.2)',
          oracleResult: const {'minEdgeDistance': '>= 0.2'},
          appResult: {'distance': edgeDist, 'punch': punch.toJson(), 'layerIndex': li},
        );
        continue;
      }

      if (_hpPointInPolygon(pt, layer.poly)) {
        containingCount++;
        final orig = _hpApply(layer.inv, pt);
        if (orig.$1 < -boundsEps ||
            orig.$1 > 4.0 + boundsEps ||
            orig.$2 < -boundsEps ||
            orig.$2 > 4.0 + boundsEps) {
          fail(
            'Inverse transform of punch $punch via layer $li landed out of bounds: (${orig.$1}, ${orig.$2})',
          );
          continue;
        }
        final origCol = orig.$1.floor();
        final origRow = orig.$2.floor();
        if (origRow < 0 ||
            origRow > 3 ||
            origCol < 0 ||
            origCol > 3 ||
            (orig.$1 - (origCol + 0.5)).abs() > 1e-4 ||
            (orig.$2 - (origRow + 0.5)).abs() > 1e-4) {
          fail(
            'Inverse transform of punch $punch via layer $li did not land on a cell center: (${orig.$1}, ${orig.$2})',
          );
          continue;
        }
        expectedSet.add((origRow, origCol));
      }
    }

    if (containingCount < 1) {
      fail(
        'Punch $punch does not lie strictly inside any folded paper layer',
        oracleResult: const {'containingLayers': '>= 1'},
        appResult: {'containingLayers': 0, 'punch': punch.toJson()},
      );
    }
  }

  final expectedList = expectedSet.toList()
    ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));

  if (expectedList.isEmpty) {
    fail(
      'Oracle unfolded 0 holes (expected >= 1)',
      oracleResult: const {'holeCount': '>= 1'},
      appResult: const {'holeCount': 0},
    );
  }

  // Choice invariants.
  if (p.choices.length != 5) {
    fail(
      'Expected 5 choices, got ${p.choices.length}',
      oracleResult: const {'choiceCount': 5},
      appResult: {'choiceCount': p.choices.length},
    );
  }

  final choiceKeys = <String>{};
  for (var i = 0; i < p.choices.length; i++) {
    final choice = p.choices[i];
    final seenInChoice = <(int, int)>{};
    for (var j = 0; j < choice.length; j++) {
      final c = choice[j];
      if (c.row < 0 || c.row > 3 || c.col < 0 || c.col > 3) {
        fail('Choice $i cell $j out of 0..3 bounds: $c');
      }
      if (!seenInChoice.add((c.row, c.col))) {
        fail('Choice $i contains duplicate cell: $c');
      }
      if (j > 0) {
        final prev = choice[j - 1];
        if (prev.row > c.row || (prev.row == c.row && prev.col >= c.col)) {
          fail('Choice $i is not strictly sorted row-major at index $j: $prev before $c');
        }
      }
    }
    final key = choice.map((c) => '${c.row},${c.col}').join(';');
    if (!choiceKeys.add(key)) {
      fail('Duplicate choice pattern at index $i: "$key"');
    }
  }

  if (p.correctIndex < 0 || p.correctIndex >= p.choices.length) {
    fail('correctIndex ${p.correctIndex} out of bounds');
    return conflicts;
  }

  final expectedKey = expectedList.map((e) => '${e.$1},${e.$2}').join(';');
  final actualChoice = p.choices[p.correctIndex];
  final actualKey = actualChoice.map((c) => '${c.row},${c.col}').join(';');
  if (actualKey != expectedKey) {
    fail(
      'choices[correctIndex=${p.correctIndex}] does not match Sutherland-Hodgman inverse-affine oracle',
      oracleResult: {'expectedHoles': expectedKey},
      appResult: {'actualHoles': actualKey},
    );
  }

  if (q.correctAnswerIndex != p.correctIndex ||
      !q.isCorrectAnswer(p.correctIndex)) {
    fail('Question.correctAnswerIndex/isCorrectAnswer disagrees with payload');
  }
  for (var i = 0; i < p.choices.length; i++) {
    if (i != p.correctIndex && q.isCorrectAnswer(i)) {
      fail('Question.isCorrectAnswer($i) returned true for non-correct choice');
    }
  }

  return conflicts;
}

// =============================================================================
// 5. Keyhole Independent Oracle (Zero Generator Helper Reuse)
// =============================================================================

List<List<int>> _khTrim(List<List<int>> grid) {
  if (grid.isEmpty) return const [];
  var minR = grid.length;
  var maxR = -1;
  var minC = -1;
  var maxC = -1;
  for (var r = 0; r < grid.length; r++) {
    for (var c = 0; c < grid[r].length; c++) {
      if (grid[r][c] != 0) {
        if (r < minR) minR = r;
        if (r > maxR) maxR = r;
        if (minC == -1 || c < minC) minC = c;
        if (c > maxC) maxC = c;
      }
    }
  }
  if (maxR < minR || minC < 0) return const [];
  return [
    for (var r = minR; r <= maxR; r++)
      [for (var c = minC; c <= maxC; c++) grid[r][c] != 0 ? 1 : 0],
  ];
}

List<List<int>> _khProjectAxis(
  Set<_Int3> voxels,
  int sizeX,
  int sizeY,
  int sizeZ,
  String axis,
) {
  final int rows;
  final int cols;
  switch (axis) {
    case 'x':
      rows = sizeZ;
      cols = sizeY;
    case 'y':
      rows = sizeZ;
      cols = sizeX;
    case 'z':
      rows = sizeY;
      cols = sizeX;
    default:
      throw ArgumentError('Unsupported axis: $axis');
  }
  final grid = List.generate(rows, (_) => List<int>.filled(cols, 0));
  for (final (x, y, z) in voxels) {
    switch (axis) {
      case 'x':
        grid[sizeZ - 1 - z][y] = 1;
      case 'y':
        grid[sizeZ - 1 - z][x] = 1;
      case 'z':
        grid[y][x] = 1;
    }
  }
  return _khTrim(grid);
}

List<List<int>> _khRotCW(List<List<int>> g) {
  if (g.isEmpty || g.first.isEmpty) return const [];
  final rows = g.length;
  final cols = g.first.length;
  return [
    for (var c = 0; c < cols; c++)
      [for (var r = rows - 1; r >= 0; r--) g[r][c]],
  ];
}

List<List<int>> _khFlipH(List<List<int>> g) => [
      for (final row in g) [for (var c = row.length - 1; c >= 0; c--) row[c]],
    ];

String _khEncodeGrid(List<List<int>> g) =>
    g.map((row) => row.join('')).join('/');

/// All 8 D4 dihedral transforms of [grid] (4 rotations × 2 mirror flips).
List<List<List<int>>> _khD4All(List<List<int>> grid) {
  final out = <List<List<int>>>[];
  var cur = _khTrim(grid);
  for (var i = 0; i < 4; i++) {
    out.add(cur);
    out.add(_khFlipH(cur));
    cur = _khRotCW(cur);
  }
  return out;
}

String _khCanonicalD4(List<List<int>> grid) {
  final keys = [for (final t in _khD4All(grid)) _khEncodeGrid(t)]..sort();
  return keys.first;
}

/// Checks 4-connected foreground and hole-free interior via padded-border BFS.
(bool valid, String reason) _khCheckSilhouette(List<List<int>> grid) {
  if (grid.isEmpty) return (false, 'empty grid');
  final rows = grid.length;
  final cols = grid.first.length;
  if (cols == 0) return (false, 'empty row');

  var fgCount = 0;
  (int, int)? firstFg;
  for (var r = 0; r < rows; r++) {
    if (grid[r].length != cols) return (false, 'ragged row lengths');
    for (var c = 0; c < cols; c++) {
      final v = grid[r][c];
      if (v != 0 && v != 1) return (false, 'non-binary cell value $v at ($r,$c)');
      if (v == 1) {
        fgCount++;
        firstFg ??= (r, c);
      }
    }
  }
  if (firstFg == null) return (false, 'no filled cells');

  // Verify tightly trimmed (no all-zero outer row or column).
  final trimmed = _khTrim(grid);
  if (trimmed.length != rows || trimmed.first.length != cols) {
    return (false, 'silhouette is not tightly trimmed');
  }

  // 4-connected foreground BFS.
  final visitedFg = <(int, int)>{firstFg};
  final qFg = Queue<(int, int)>()..add(firstFg);
  const dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)];
  while (qFg.isNotEmpty) {
    final (r, c) = qFg.removeFirst();
    for (final (dr, dc) in dirs) {
      final nr = r + dr;
      final nc = c + dc;
      if (nr >= 0 &&
          nr < rows &&
          nc >= 0 &&
          nc < cols &&
          grid[nr][nc] == 1 &&
          visitedFg.add((nr, nc))) {
        qFg.add((nr, nc));
      }
    }
  }
  if (visitedFg.length != fgCount) {
    return (false, 'foreground is not 4-connected (${visitedFg.length}/$fgCount)');
  }

  // Flood fill background from padded border (-1..rows, -1..cols).
  final visitedBg = <(int, int)>{(-1, -1)};
  final qBg = Queue<(int, int)>()..add((-1, -1));
  while (qBg.isNotEmpty) {
    final (r, c) = qBg.removeFirst();
    for (final (dr, dc) in dirs) {
      final nr = r + dr;
      final nc = c + dc;
      if (nr < -1 || nr > rows || nc < -1 || nc > cols) continue;
      final isInside = nr >= 0 && nr < rows && nc >= 0 && nc < cols;
      if (isInside && grid[nr][nc] == 1) continue;
      if (visitedBg.add((nr, nc))) {
        qBg.add((nr, nc));
      }
    }
  }
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      if (grid[r][c] == 0 && !visitedBg.contains((r, c))) {
        return (false, 'contains enclosed interior hole at ($r,$c)');
      }
    }
  }

  return (true, 'ok');
}

List<ConflictRecord> verifyKeyholeQuestion(
  Question q, {
  required int seed,
}) {
  final conflicts = <ConflictRecord>[];
  final qJson = q.toJson();

  void fail(
    String reason, {
    Map<String, dynamic> oracleResult = const {},
    Map<String, dynamic> appResult = const {},
  }) {
    conflicts.add(
      ConflictRecord(
        seed: seed,
        type: 'keyhole',
        questionId: q.id,
        reason: reason,
        oracleResult: oracleResult,
        appResult: appResult,
        question: qJson,
      ),
    );
  }

  if (q.type != 'keyhole' || q.payload is! KeyholePayload) {
    fail('Unexpected type/payload: ${q.type} / ${q.payload.runtimeType}');
    return conflicts;
  }

  // JSON round-trip check
  try {
    final encoded = jsonEncode(qJson);
    final decoded = Question.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    final reEncoded = jsonEncode(decoded.toJson());
    if (reEncoded != encoded) {
      fail(
        'JSON round-trip mismatch',
        oracleResult: {'encodedLength': encoded.length},
        appResult: {'reEncodedLength': reEncoded.length},
      );
    }
  } catch (e) {
    fail('JSON round-trip threw exception: $e');
  }

  final p = q.payload as KeyholePayload;
  if (p.sizeX < 2 ||
      p.sizeX > 6 ||
      p.sizeY < 2 ||
      p.sizeY > 6 ||
      p.sizeZ < 2 ||
      p.sizeZ > 5) {
    fail(
      'Dimensions out of [2..6]x[2..6]x[2..5]: ${p.sizeX}x${p.sizeY}x${p.sizeZ}',
      oracleResult: const {'bounds': '2..6 x 2..6 x 2..5'},
      appResult: {'sizeX': p.sizeX, 'sizeY': p.sizeY, 'sizeZ': p.sizeZ},
    );
  }

  if (p.voxels.isEmpty) {
    fail('voxels is empty');
    return conflicts;
  }

  final voxelSet = <_Int3>{};
  var minX = 999, maxX = -999;
  var minY = 999, maxY = -999;
  var minZ = 999, maxZ = -999;

  for (var i = 0; i < p.voxels.length; i++) {
    final v = p.voxels[i];
    if (v.length != 3) {
      fail('Voxel[$i] does not have length 3: $v');
      continue;
    }
    final (x, y, z) = (v[0], v[1], v[2]);
    if (x < 0 ||
        x >= p.sizeX ||
        y < 0 ||
        y >= p.sizeY ||
        z < 0 ||
        z >= p.sizeZ) {
      fail('Voxel[$i] ($x,$y,$z) out of bounds ${p.sizeX}x${p.sizeY}x${p.sizeZ}');
      continue;
    }
    if (!voxelSet.add((x, y, z))) {
      fail('Duplicate voxel coordinate ($x,$y,$z)');
    }
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
    if (z < minZ) minZ = z;
    if (z > maxZ) maxZ = z;
  }

  if (voxelSet.isEmpty) {
    fail('No valid voxels remaining after validation');
    return conflicts;
  }

  // Tight bounding box check.
  if (minX != 0 ||
      maxX != p.sizeX - 1 ||
      minY != 0 ||
      maxY != p.sizeY - 1 ||
      minZ != 0 ||
      maxZ != p.sizeZ - 1) {
    fail(
      'Tight bounding box mismatch: got [$minX..$maxX]x[$minY..$maxY]x[$minZ..$maxZ], expected [0..${p.sizeX - 1}]x[0..${p.sizeY - 1}]x[0..${p.sizeZ - 1}]',
    );
  }

  // 1. Single 6-connected component check.
  final start = voxelSet.first;
  final visited = <_Int3>{start};
  final queue = Queue<_Int3>()..add(start);
  const dirs3 = [
    (1, 0, 0),
    (-1, 0, 0),
    (0, 1, 0),
    (0, -1, 0),
    (0, 0, 1),
    (0, 0, -1),
  ];
  while (queue.isNotEmpty) {
    final (x, y, z) = queue.removeFirst();
    for (final (dx, dy, dz) in dirs3) {
      final n = (x + dx, y + dy, z + dz);
      if (voxelSet.contains(n) && visited.add(n)) {
        queue.add(n);
      }
    }
  }
  if (visited.length != voxelSet.length) {
    fail('Voxels are not a single 6-connected component (${visited.length}/${voxelSet.length})');
  }

  // 2. Occluded back cave & (+1,+1,+1) ray-blocked silhouette-altering cutout check.
  final hasYZ = List.generate(p.sizeY, (_) => List<bool>.filled(p.sizeZ, false));
  final hasXZ = List.generate(p.sizeX, (_) => List<bool>.filled(p.sizeZ, false));
  final hasXY = List.generate(p.sizeX, (_) => List<bool>.filled(p.sizeY, false));
  for (final (x, y, z) in voxelSet) {
    hasYZ[y][z] = true;
    hasXZ[x][z] = true;
    hasXY[x][y] = true;
  }

  for (var x = 0; x < p.sizeX; x++) {
    for (var y = 0; y < p.sizeY; y++) {
      for (var z = 0; z < p.sizeZ; z++) {
        if (voxelSet.contains((x, y, z))) continue;
        if (voxelSet.contains((x + 1, y, z)) &&
            voxelSet.contains((x, y + 1, z)) &&
            voxelSet.contains((x, y, z + 1))) {
          fail('Empty voxel ($x,$y,$z) is a completely occluded back cave');
        }
        var rayBlocked = false;
        for (var t = 1; x + t < p.sizeX && y + t < p.sizeY && z + t < p.sizeZ; t++) {
          if (voxelSet.contains((x + t, y + t, z + t))) {
            rayBlocked = true;
            break;
          }
        }
        if (rayBlocked && (!hasYZ[y][z] || !hasXZ[x][z] || !hasXY[x][y])) {
          fail(
            'Empty voxel ($x,$y,$z) is (+1,+1,+1) ray-blocked and alters an axis silhouette',
          );
        }
      }
    }
  }

  // 3. All 3 axis silhouettes must be 4-connected and hole-free.
  final axisProjections = <String, List<List<int>>>{};
  final all24ValidKeys = <String>{};
  final allValidCanonical = <String>{};
  for (final axis in const ['x', 'y', 'z']) {
    final proj = _khProjectAxis(voxelSet, p.sizeX, p.sizeY, p.sizeZ, axis);
    axisProjections[axis] = proj;
    final (ok, reason) = _khCheckSilhouette(proj);
    if (!ok) {
      fail('Axis "$axis" silhouette invalid: $reason');
    }
    for (final t in _khD4All(proj)) {
      all24ValidKeys.add(_khEncodeGrid(t));
    }
    allValidCanonical.add(_khCanonicalD4(proj));
  }

  if (!axisProjections.containsKey(p.targetAxis)) {
    fail('Invalid targetAxis: "${p.targetAxis}" (expected x, y, or z)');
    return conflicts;
  }

  // 4. Choice invariants, optional choiceScales, & exact D4 uniqueness oracle.
  if (p.choices.length != 5) {
    fail(
      'Expected 5 choices, got ${p.choices.length}',
      oracleResult: const {'choiceCount': 5},
      appResult: {'choiceCount': p.choices.length},
    );
  }
  if (p.correctIndex < 0 || p.correctIndex >= p.choices.length) {
    fail('correctIndex ${p.correctIndex} out of bounds');
    return conflicts;
  }

  final scales = p.choiceScales;
  var validScales = true;
  if (scales != null) {
    if (scales.length != 5) {
      fail(
        'choiceScales length mismatch: expected 5, got ${scales.length}',
        oracleResult: const {'choiceScalesLength': 5},
        appResult: {'choiceScalesLength': scales.length},
      );
      validScales = false;
    } else {
      for (var i = 0; i < scales.length; i++) {
        final s = scales[i];
        if (!s.isFinite || s < 0.5 || s > 1.5) {
          fail(
            'choiceScales[$i] out of [0.5, 1.5]: $s',
            oracleResult: const {'range': '[0.5, 1.5]'},
            appResult: {'index': i, 'scale': s},
          );
          validScales = false;
        }
      }
      if ((p.scaleAt(p.correctIndex) - 1.0).abs() >= 1e-6) {
        fail(
          'Correct choice scaleAt(${p.correctIndex}) must equal 1.0, got ${p.scaleAt(p.correctIndex)}',
          oracleResult: const {'correctScale': 1.0},
          appResult: {'actualScale': p.scaleAt(p.correctIndex)},
        );
      }
    }
  }

  double scaleOf(int i) =>
      (validScales && scales != null && i < scales.length) ? scales[i] : 1.0;

  var maxFullScaleDim = 0;
  for (var i = 0; i < p.choices.length; i++) {
    if ((scaleOf(i) - 1.0).abs() < 1e-6) {
      final choice = p.choices[i];
      if (choice.isNotEmpty && choice.first.isNotEmpty) {
        final dim = math.max(choice.length, choice.first.length);
        if (dim > maxFullScaleDim) maxFullScaleDim = dim;
      }
    }
  }

  final targetCanonical = _khCanonicalD4(axisProjections[p.targetAxis]!);
  final seenByShapeAndScale = <(String, int), int>{};

  for (var i = 0; i < p.choices.length; i++) {
    final choice = p.choices[i];
    final (ok, reason) = _khCheckSilhouette(choice);
    if (!ok) {
      fail('Choice $i silhouette invalid: $reason');
      continue;
    }

    final enc = _khEncodeGrid(choice);
    final canon = _khCanonicalD4(choice);
    final scale = scaleOf(i);
    final roundedScale = (scale * 100).round();
    final pairKey = (canon, roundedScale);
    final prevIdx = seenByShapeAndScale[pairKey];
    if (prevIdx != null) {
      fail(
        'Choices $prevIdx and $i share the same D4 silhouette and scale ($canon @ ${roundedScale / 100.0}x)',
      );
    } else {
      seenByShapeAndScale[pairKey] = i;
    }

    if (i == p.correctIndex) {
      if (canon != targetCanonical) {
        fail(
          'Correct choice $i does not match targetAxis="${p.targetAxis}" under any D4 orientation',
          oracleResult: {'expectedCanonical': targetCanonical},
          appResult: {'actualCanonical': canon},
        );
      }
    } else {
      final matchesValid =
          all24ValidKeys.contains(enc) || allValidCanonical.contains(canon);
      final isFullScale = (scale - 1.0).abs() < 1e-6;
      if (isFullScale) {
        if (matchesValid) {
          fail(
            'Distractor choice $i at 1.0x scale matches a valid projection silhouette across the 24 D4 orientations',
            oracleResult: const {'matchesValidOrientation': false},
            appResult: {'choiceIndex': i, 'canonical': canon, 'scale': scale},
          );
        }
      } else if (matchesValid) {
        if ((scale - 1.0).abs() < 0.20) {
          fail(
            'Scale-trap distractor choice $i matches a valid silhouette with insufficient scale difference (scale=$scale, need |scale-1.0| >= 0.20)',
            oracleResult: const {'minScaleDiff': '>= 0.20'},
            appResult: {'choiceIndex': i, 'scale': scale},
          );
        }
        final trapMaxDim = math.max(choice.length, choice.first.length);
        if (maxFullScaleDim < trapMaxDim) {
          fail(
            'Scale-trap distractor choice $i (maxDim=$trapMaxDim) lacks a 1.0x reference choice with max(rows,cols) >= $trapMaxDim (found $maxFullScaleDim)',
            oracleResult: {'minFullScaleRulerDim': trapMaxDim},
            appResult: {'maxFullScaleDim': maxFullScaleDim, 'choiceIndex': i},
          );
        }
      }
    }
  }

  if (q.correctAnswerIndex != p.correctIndex ||
      !q.isCorrectAnswer(p.correctIndex)) {
    fail('Question.correctAnswerIndex/isCorrectAnswer disagrees with payload');
  }
  for (var i = 0; i < p.choices.length; i++) {
    if (i != p.correctIndex && q.isCorrectAnswer(i)) {
      fail('Question.isCorrectAnswer($i) returned true for non-correct choice');
    }
  }

  return conflicts;
}
