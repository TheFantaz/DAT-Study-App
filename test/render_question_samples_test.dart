import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dat_study_app/logic/generators/angle_ranking_generator.dart';
import 'package:dat_study_app/logic/generators/cube_counting_generator.dart';
import 'package:dat_study_app/logic/generators/hole_punching_generator.dart';
import 'package:dat_study_app/logic/generators/keyhole_generator.dart';
import 'package:dat_study_app/logic/generators/visual_match_generator.dart';
import 'package:dat_study_app/models/question.dart';
import 'package:dat_study_app/ui/widgets/angle_figure_view.dart';
import 'package:dat_study_app/ui/widgets/answer_choice_button.dart';
import 'package:dat_study_app/ui/widgets/cube_counting_view.dart';
import 'package:dat_study_app/ui/widgets/cube_figure_view.dart';
import 'package:dat_study_app/ui/widgets/hole_punching_view.dart';
import 'package:dat_study_app/ui/widgets/keyhole_view.dart';
import 'package:dat_study_app/ui/widgets/question_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const String _envCount = String.fromEnvironment('SAMPLE_COUNT');
const String _envSeed = String.fromEnvironment('SAMPLE_SEED');
const String _envType = String.fromEnvironment('SAMPLE_TYPE');
const String _envOut = String.fromEnvironment('SAMPLE_OUT');
const String _envFlutterRoot = String.fromEnvironment('FLUTTER_ROOT');

const Set<String> _forbiddenManifestKeys = {
  'correctIndex',
  'correct_index',
  'correctAnswer',
  'correctCount',
  'correctRanking',
  'isCorrect',
  'is_correct',
  'algorithm',
  'choiceAlgorithms',
  'countsBySides',
  'counts_by_sides',
  'angles',
  'rotations',
  'rayLengths',
  'ray_lengths',
  'explanation',
  'baseCubes',
  'base_cubes',
  'heights',
  'totalCubes',
  'total_cubes',
  'targetSides',
  'target_sides',
  'folds',
  'punches',
  'expectedHoles',
  'expected_holes',
  'holePositions',
  'hole_positions',
  'voxels',
  'correctAxis',
  'correct_axis',
  'correctSilhouette',
  'correct_silhouette',
  'targetAxis',
  'target_axis',
  'sizeX',
  'sizeY',
  'sizeZ',
  'size_x',
  'size_y',
  'size_z',
  'choiceScales',
  'choice_scales',
};

const List<String> _supportedTypes = [
  'visual_match',
  'angle_ranking',
  'cube_counting',
  'hole_punching',
  'keyhole',
];

String _configValue(String dartDefine, String envKey, String fallback) {
  if (dartDefine.trim().isNotEmpty) return dartDefine.trim();
  final fromEnv = Platform.environment[envKey];
  if (fromEnv != null && fromEnv.trim().isNotEmpty) return fromEnv.trim();
  return fallback;
}

int _parsePositiveInt(String raw, String name, {int minValue = 1}) {
  final value = int.tryParse(raw);
  if (value == null || value < minValue) {
    throw ArgumentError('Invalid $name="$raw" (expected integer >= $minValue)');
  }
  return value;
}

String _normalizeDir(String dir) {
  var out = dir.trim().replaceAll('\\', '/');
  while (out.length > 1 && out.endsWith('/')) {
    out = out.substring(0, out.length - 1);
  }
  return out;
}

/// Attempts to load real sans-serif fonts (preferring Flutter SDK's bundled
/// Roboto so labels never render as Ahem test boxes).
Future<String?> _loadRealFontFamily() async {
  final flutterRoots = <String>{
    if (_envFlutterRoot.trim().isNotEmpty) _envFlutterRoot.trim(),
    if ((Platform.environment['FLUTTER_ROOT'] ?? '').trim().isNotEmpty)
      Platform.environment['FLUTTER_ROOT']!.trim(),
    '/opt/homebrew/Caskroom/flutter/3.29.3/flutter',
  };

  // Derive Flutter root from Platform.resolvedExecutable when running via flutter test.
  final execPath = Platform.resolvedExecutable;
  final binMarker = '${Platform.pathSeparator}bin${Platform.pathSeparator}';
  final binIdx = execPath.indexOf(binMarker);
  if (binIdx > 0) {
    flutterRoots.add(execPath.substring(0, binIdx));
  }

  final robotoCandidates = <({String? regular, String? medium, String? bold})>[
    for (final root in flutterRoots)
      (
        regular: '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
        medium: '$root/bin/cache/artifacts/material_fonts/Roboto-Medium.ttf',
        bold: '$root/bin/cache/artifacts/material_fonts/Roboto-Bold.ttf',
      ),
  ];

  for (final pair in robotoCandidates) {
    final files = [pair.regular, pair.medium, pair.bold]
        .whereType<String>()
        .map(File.new)
        .where((f) => f.existsSync())
        .toList();
    if (files.isEmpty) continue;

    final loader = FontLoader('SampleRoboto');
    for (final f in files) {
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    return 'SampleRoboto';
  }

  // Fallback to common system sans-serif TTF fonts.
  const systemCandidates = [
    '/System/Library/Fonts/Supplemental/Arial.ttf',
    '/System/Library/Fonts/Supplemental/Arial Bold.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf',
  ];
  final existing = systemCandidates.map(File.new).where((f) => f.existsSync()).toList();
  if (existing.isNotEmpty) {
    final loader = FontLoader('SampleSans');
    for (final f in existing) {
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    return 'SampleSans';
  }

  return null;
}

void _assertNoForbiddenKeys(Object? node, String path) {
  if (node is Map) {
    for (final entry in node.entries) {
      final key = entry.key.toString();
      if (_forbiddenManifestKeys.contains(key)) {
        fail('Answer-leak key "$key" found in manifest at $path.$key');
      }
      _assertNoForbiddenKeys(entry.value, '$path.$key');
    }
  } else if (node is List) {
    for (var i = 0; i < node.length; i++) {
      _assertNoForbiddenKeys(node[i], '$path[$i]');
    }
  }
}

Question _generateQuestion(String type, int seed) {
  final rng = math.Random(seed);
  switch (type) {
    case 'visual_match':
      return VisualMatchGenerator.generateOne(
        rand: rng,
        id: 'vm-seed-$seed',
      );
    case 'angle_ranking':
      return AngleRankingGenerator.generateOne(
        rand: rng,
        id: 'ar-seed-$seed',
      );
    case 'cube_counting':
      return CubeCountingGenerator.generateBatch(
        count: 1,
        rng: rng,
        partsPerFigure: 1,
      ).first;
    case 'hole_punching':
      return HolePunchingGenerator.generate(
        rng: rng,
        id: 'hp-seed-$seed',
      );
    case 'keyhole':
      return KeyholeGenerator.generate(
        rng: rng,
        id: 'kh-seed-$seed',
      );
    default:
      throw ArgumentError('Unsupported question type: $type');
  }
}

({Size size, double pixelRatio}) _canvasSpecFor(String type) {
  switch (type) {
    case 'visual_match':
      return (size: const Size(760, 920), pixelRatio: 2.0);
    case 'angle_ranking':
      return (size: const Size(780, 820), pixelRatio: 2.0);
    case 'cube_counting':
      return (size: const Size(760, 760), pixelRatio: 2.0);
    case 'hole_punching':
      return (size: const Size(880, 840), pixelRatio: 2.0);
    case 'keyhole':
      return (size: const Size(860, 920), pixelRatio: 2.0);
    default:
      return (size: const Size(760, 840), pixelRatio: 2.0);
  }
}

ThemeData _buildTheme(String? fontFamily) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF3949AB),
    brightness: Brightness.light,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    fontFamily: fontFamily,
  );
  return base.copyWith(
    textTheme: fontFamily != null
        ? base.textTheme.apply(fontFamily: fontFamily)
        : base.textTheme,
  );
}

/// Builds a blind-safe, full-question card using the app's REAL painter/view
/// widgets while intentionally omitting all `kDebugMode` answer overlays
/// (no algorithm chips on Visual Match, no upside-down degree key on Angle
/// Ranking, no yellow highlight overlay on Cube Counting).
Widget _buildBlindQuestionWidget({
  required BuildContext context,
  required Question question,
  required String sampleId,
  required ThemeData theme,
}) {
  final title = switch (question.type) {
    'visual_match' => 'Visual Matching',
    'angle_ranking' => 'Angle Ranking',
    'cube_counting' => 'Cube Counting',
    'hole_punching' => 'Hole Punching',
    'keyhole' => 'Keyhole',
    _ => question.type,
  };
  final rawInstruction = questionPromptInstruction(question);
  final instruction = rawInstruction.isNotEmpty
      ? rawInstruction
      : switch (question.type) {
          'hole_punching' =>
            'Which pattern shows the holes after unfolding the paper?',
          'keyhole' =>
            'Which opening matches the exact outline of the object?',
          _ => rawInstruction,
        };
  final payload = question.payload;

  Widget body;
  if (payload is VisualMatchPayload) {
    body = _buildVisualMatchBody(context, payload, theme);
  } else if (payload is AngleRankingPayload) {
    body = _buildAngleRankingBody(payload, theme);
  } else if (payload is CubeCountingPayload) {
    body = _buildCubeCountingBody(payload, theme);
  } else if (payload is HolePunchingPayload) {
    body = _buildHolePunchingBody(payload, theme);
  } else if (payload is KeyholePayload) {
    body = _buildKeyholeBody(payload, theme);
  } else {
    body = const SizedBox.shrink();
  }

  return Container(
    color: Colors.white,
    padding: const EdgeInsets.fromLTRB(28, 22, 28, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A237E),
              ),
            ),
            Text(
              sampleId,
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF6B7280),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          instruction,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: const Color(0xFF111827),
            height: 1.3,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(child: body),
      ],
    ),
  );
}

Widget _buildVisualMatchBody(
  BuildContext context,
  VisualMatchPayload payload,
  ThemeData theme,
) {
  return Column(
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              'PROMPT',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 4),
            CubeFigureView(
              cubes: payload.baseCubes,
              rotation: payload.promptRotation,
              size: 235,
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Expanded(
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _visualChoiceTile(payload, 0)),
                  const SizedBox(width: 14),
                  Expanded(child: _visualChoiceTile(payload, 1)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                children: [
                  Expanded(child: _visualChoiceTile(payload, 2)),
                  const SizedBox(width: 14),
                  Expanded(child: _visualChoiceTile(payload, 3)),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _visualChoiceTile(VisualMatchPayload payload, int index) {
  final choice = payload.choices[index];
  return AnswerChoiceButton(
    label: choiceLabel(index),
    caption: null, // Intentionally omit debug algorithm chip for blind review.
    state: ChoiceVisualState.normal,
    enabled: false,
    child: CubeFigureView(
      cubes: choice.cubes,
      rotation: choice.rotation,
      size: 205,
    ),
  );
}

Widget _buildAngleRankingBody(
  AngleRankingPayload payload,
  ThemeData theme,
) {
  Widget wedgeCell(int index) {
    final label = index + 1;
    final (r1, r2) = payload.rayLengthsFor(label);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: const Color(0xFFFCFDFF),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AngleWedgeView(
              measure: payload.angles[index],
              rotation: payload.sharedLines ? 0 : payload.rotationFor(label),
              ray1Scale: r1,
              ray2Scale: r2,
              size: 195,
            ),
            const SizedBox(height: 4),
            Text(
              '$label',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF111827),
              ),
            ),
          ],
        ),
      ),
    );
  }

  return Column(
    children: [
      Expanded(
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  wedgeCell(0),
                  const SizedBox(width: 14),
                  wedgeCell(1),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                children: [
                  wedgeCell(2),
                  const SizedBox(width: 14),
                  wedgeCell(3),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Column(
        children: [
          Row(
            children: [
              Expanded(child: _angleChoiceTile(payload, 0, theme)),
              const SizedBox(width: 12),
              Expanded(child: _angleChoiceTile(payload, 1, theme)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _angleChoiceTile(payload, 2, theme)),
              const SizedBox(width: 12),
              Expanded(child: _angleChoiceTile(payload, 3, theme)),
            ],
          ),
        ],
      ),
    ],
  );
}

Widget _angleChoiceTile(
  AngleRankingPayload payload,
  int index,
  ThemeData theme,
) {
  return SizedBox(
    height: 68,
    child: AnswerChoiceButton(
      label: choiceLabel(index),
      caption: null,
      state: ChoiceVisualState.normal,
      enabled: false,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            payload.choices[index],
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 1.5,
              color: const Color(0xFF111827),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildCubeCountingBody(
  CubeCountingPayload payload,
  ThemeData theme,
) {
  return Column(
    children: [
      Expanded(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            child: CubeCountingFigureView(
              heights: payload.heights,
              size: 460,
              highlightedCubes: null, // Never highlight answers for blind review.
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          for (var i = 0; i < payload.choices.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: 82,
                child: AnswerChoiceButton(
                  label: choiceLabel(i),
                  caption: null,
                  state: ChoiceVisualState.normal,
                  enabled: false,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${payload.choices[i]}',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF111827),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ],
  );
}

List<String> _blindChoicesFor(Question question) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    return [for (var i = 0; i < payload.choices.length; i++) choiceLabel(i)];
  }
  if (payload is AngleRankingPayload) {
    return [
      for (var i = 0; i < payload.choices.length; i++)
        '${choiceLabel(i)}: ${payload.choices[i]}',
    ];
  }
  if (payload is CubeCountingPayload) {
    return [
      for (var i = 0; i < payload.choices.length; i++)
        '${choiceLabel(i)}: ${payload.choices[i]}',
    ];
  }
  if (payload is HolePunchingPayload) {
    return [for (var i = 0; i < payload.choices.length; i++) choiceLabel(i)];
  }
  if (payload is KeyholePayload) {
    return [for (var i = 0; i < payload.choices.length; i++) choiceLabel(i)];
  }
  return const [];
}

Widget _buildHolePunchingBody(
  HolePunchingPayload payload,
  ThemeData theme,
) {
  Widget choiceTile(int index) => AnswerChoiceButton(
        label: choiceLabel(index),
        caption: null, // Never leak answer hints in blind review.
        state: ChoiceVisualState.normal,
        enabled: false,
        child: Center(
          child: HolePunchingChoiceView(
            holes: payload.choices[index],
            size: 148,
          ),
        ),
      );

  return Column(
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              'FOLD & PUNCH SEQUENCE',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 165,
              child: Center(
                child: HolePunchingPromptView(
                  folds: payload.folds,
                  punches: payload.punches,
                  size: 760,
                  highlightAnswer: false, // Strictly blind.
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Expanded(
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: choiceTile(0)),
                  const SizedBox(width: 14),
                  Expanded(child: choiceTile(1)),
                  const SizedBox(width: 14),
                  Expanded(child: choiceTile(2)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                children: [
                  const Expanded(flex: 1, child: SizedBox.shrink()),
                  Expanded(flex: 2, child: choiceTile(3)),
                  const SizedBox(width: 14),
                  Expanded(flex: 2, child: choiceTile(4)),
                  const Expanded(flex: 1, child: SizedBox.shrink()),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Widget _buildKeyholeBody(
  KeyholePayload payload,
  ThemeData theme,
) {
  final sharedMaxDim = payload.maxDim;

  Widget choiceTile(int index) => AnswerChoiceButton(
        label: choiceLabel(index),
        caption: null, // Never leak answer hints in blind review.
        state: ChoiceVisualState.normal,
        enabled: false,
        child: Center(
          child: KeyholeChoiceView(
            silhouette: payload.choices[index],
            maxDim: sharedMaxDim,
            choiceScale: payload.scaleAt(index),
            size: 156,
          ),
        ),
      );

  return Column(
    children: [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              'PROMPT',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 4),
            KeyholeObjectView(
              sizeX: payload.sizeX,
              sizeY: payload.sizeY,
              sizeZ: payload.sizeZ,
              voxels: payload.voxels,
              size: 310,
              highlightAxis: null, // Strictly blind.
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Expanded(
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: choiceTile(0)),
                  const SizedBox(width: 14),
                  Expanded(child: choiceTile(1)),
                  const SizedBox(width: 14),
                  Expanded(child: choiceTile(2)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                children: [
                  const Expanded(flex: 1, child: SizedBox.shrink()),
                  Expanded(flex: 2, child: choiceTile(3)),
                  const SizedBox(width: 14),
                  Expanded(flex: 2, child: choiceTile(4)),
                  const Expanded(flex: 1, child: SizedBox.shrink()),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

Map<String, dynamic> _answerRecordFor(Question question, int seed) {
  final payload = question.payload;
  final correctIdx = question.correctAnswerIndex;
  final correctLbl = choiceLabel(correctIdx);

  if (payload is VisualMatchPayload) {
    return {
      'correctIndex': correctIdx,
      'correctAnswer': correctLbl,
      'explanation': question.explanation,
      'metadata': {
        'type': question.type,
        'seed': seed,
        'questionId': question.id,
        'baseCubes': [for (final c in payload.baseCubes) c.toJson()],
        'promptRotation': payload.promptRotation.toJson(),
        'choiceAlgorithms': [
          for (final c in payload.choices) c.algorithm.name,
        ],
        'choiceCubes': [
          for (final c in payload.choices)
            [for (final cube in c.cubes) cube.toJson()],
        ],
        'choiceRotations': [
          for (final c in payload.choices) c.rotation.toJson(),
        ],
      },
    };
  }
  if (payload is AngleRankingPayload) {
    final ranking = payload.choices[correctIdx];
    return {
      'correctIndex': correctIdx,
      'correctAnswer': '$correctLbl ($ranking)',
      'explanation': question.explanation,
      'metadata': {
        'type': question.type,
        'seed': seed,
        'questionId': question.id,
        'angles': payload.angles,
        'rotations': payload.rotations,
        'rayLengths': payload.rayLengths,
        'sharedLines': payload.sharedLines,
        'choices': payload.choices,
        'correctRanking': ranking,
      },
    };
  }
  if (payload is CubeCountingPayload) {
    final count = payload.choices[correctIdx];
    return {
      'correctIndex': correctIdx,
      'correctAnswer': '$correctLbl ($count)',
      'explanation': question.explanation,
      'metadata': {
        'type': question.type,
        'seed': seed,
        'questionId': question.id,
        'heights': payload.heights,
        'targetSides': payload.targetSides,
        'totalCubes': payload.totalCubes,
        'countsBySides': {
          for (var s = 0; s <= 5; s++) '$s': payload.countsBySides[s] ?? 0,
        },
        'choices': payload.choices,
      },
    };
  }
  if (payload is HolePunchingPayload) {
    final expected = payload.choices[correctIdx];
    return {
      'correctIndex': correctIdx,
      'correctAnswer': correctLbl,
      'explanation': question.explanation,
      'metadata': {
        'type': question.type,
        'seed': seed,
        'questionId': question.id,
        'folds': [for (final f in payload.folds) f.toJson()],
        'punches': [for (final p in payload.punches) p.toJson()],
        'expectedHoles': [for (final h in expected) h.toJson()],
        'choices': [
          for (final choice in payload.choices)
            [for (final h in choice) h.toJson()],
        ],
      },
    };
  }
  if (payload is KeyholePayload) {
    return {
      'correctIndex': correctIdx,
      'correctAnswer': correctLbl,
      'explanation': question.explanation,
      'metadata': {
        'type': question.type,
        'seed': seed,
        'questionId': question.id,
        'sizeX': payload.sizeX,
        'sizeY': payload.sizeY,
        'sizeZ': payload.sizeZ,
        'voxels': payload.voxels,
        'targetAxis': payload.targetAxis,
        'maxDim': payload.maxDim,
        'choiceScales': payload.choiceScales,
        'correctSilhouette': payload.choices[correctIdx],
        'choices': payload.choices,
      },
    };
  }
  return {
    'correctIndex': correctIdx,
    'correctAnswer': correctLbl,
    'explanation': question.explanation,
    'metadata': {'type': question.type, 'seed': seed, 'questionId': question.id},
  };
}

void main() {
  testWidgets(
    'renders blind question sample PNGs with separate manifest and answer key',
    (tester) async {
      final count = _parsePositiveInt(
        _configValue(_envCount, 'SAMPLE_COUNT', '5'),
        'SAMPLE_COUNT',
      );
      final startSeed = _parsePositiveInt(
        _configValue(_envSeed, 'SAMPLE_SEED', '1'),
        'SAMPLE_SEED',
        minValue: 0,
      );
      final requestedType = _configValue(_envType, 'SAMPLE_TYPE', 'all');
      final outDir = _normalizeDir(
        _configValue(_envOut, 'SAMPLE_OUT', 'build/verification'),
      );

      final types = requestedType == 'all'
          ? _supportedTypes
          : _supportedTypes.contains(requestedType)
              ? [requestedType]
              : throw ArgumentError(
                  'Unsupported SAMPLE_TYPE="$requestedType". '
                  'Expected one of: all, ${_supportedTypes.join(', ')}',
                );

      final fontFamily = await tester.runAsync(_loadRealFontFamily);
      expect(
        fontFamily,
        isNotNull,
        reason: 'Could not find a real sans-serif font (Roboto/Arial/DejaVu) '
            'to avoid Ahem box rendering in PNGs.',
      );
      final theme = _buildTheme(fontFamily);

      final imagesDir = Directory('$outDir/images');
      await tester.runAsync(() async {
        await imagesDir.create(recursive: true);
      });

      final manifestEntries = <Map<String, dynamic>>[];
      final answersMap = <String, dynamic>{};

      for (final type in types) {
        final spec = _canvasSpecFor(type);
        tester.view.devicePixelRatio = spec.pixelRatio;
        tester.view.physicalSize = Size(
          spec.size.width * spec.pixelRatio,
          spec.size.height * spec.pixelRatio,
        );
        await tester.binding.setSurfaceSize(spec.size);

        for (var i = 0; i < count; i++) {
          final seed = startSeed + i;
          final sampleId = '${type}_seed$seed';
          final imagePath = '$outDir/images/$sampleId.png';
          final question = _generateQuestion(type, seed);
          final boundaryKey = GlobalKey();

          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme,
              home: Scaffold(
                backgroundColor: Colors.white,
                body: RepaintBoundary(
                  key: boundaryKey,
                  child: SizedBox(
                    width: spec.size.width,
                    height: spec.size.height,
                    child: Builder(
                      builder: (context) => _buildBlindQuestionWidget(
                        context: context,
                        question: question,
                        sampleId: sampleId,
                        theme: theme,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();

          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final byteLen = await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: spec.pixelRatio);
            try {
              final data =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              if (data == null) {
                throw StateError('Failed to encode PNG for $sampleId');
              }
              final bytes = data.buffer.asUint8List();
              await File(imagePath).writeAsBytes(bytes, flush: true);
              return bytes.length;
            } finally {
              image.dispose();
            }
          });
          expect(
            byteLen,
            greaterThan(1024),
            reason: 'Rendered PNG for $sampleId is unexpectedly small',
          );

          final rawPrompt = questionPromptInstruction(question);
          final promptText = rawPrompt.isNotEmpty
              ? rawPrompt
              : switch (question.type) {
                  'hole_punching' =>
                    'Which pattern shows the holes after unfolding the paper?',
                  'keyhole' =>
                    'Which opening matches the exact outline of the object?',
                  _ => rawPrompt,
                };
          manifestEntries.add({
            'id': sampleId,
            'type': type,
            'seed': seed,
            'imagePath': imagePath,
            'promptText': promptText,
            'choices': _blindChoicesFor(question),
          });
          answersMap[sampleId] = _answerRecordFor(question, seed);
        }
      }

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final manifestFile = File('$outDir/manifest.json');
      final answersFile = File('$outDir/answers.json');
      const encoder = JsonEncoder.withIndent('  ');

      await tester.runAsync(() async {
        await manifestFile.writeAsString(
          '${encoder.convert(manifestEntries)}\n',
          flush: true,
        );
        await answersFile.writeAsString(
          '${encoder.convert(answersMap)}\n',
          flush: true,
        );
      });

      // Verify blind contract immediately on the serialized manifest.
      final parsedManifest = jsonDecode(
        await tester.runAsync(manifestFile.readAsString) ?? '[]',
      );
      _assertNoForbiddenKeys(parsedManifest, 'manifest');
      expect(manifestEntries.length, types.length * count);
      expect(answersMap.length, types.length * count);

      // Print a crisp summary line for shell callers.
      // ignore: avoid_print
      print(
        'Rendered ${manifestEntries.length} sample PNGs '
        '(types=${types.join(',')}, count=$count, seedStart=$startSeed, font=$fontFamily) '
        '-> $outDir',
      );
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
