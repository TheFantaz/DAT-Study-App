import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../logic/generators/angle_ranking_generator.dart';
import '../../models/question.dart';
import 'angle_figure_view.dart';
import 'answer_choice_button.dart';
import 'cube_counting_view.dart';
import 'cube_figure_view.dart';
import 'hole_punching_view.dart';
import 'keyhole_view.dart';

/// Renders the prompt portion of a question, dispatching on payload type.
Widget questionPromptView(
  BuildContext context,
  Question question, {
  double size = 220,
  bool highlightAnswer = false,
}) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    return CubeFigureView(
      cubes: payload.baseCubes,
      rotation: payload.promptRotation,
      size: size,
    );
  }
  if (payload is AngleRankingPayload) {
    return _angleRankingPrompt(context, payload, size);
  }
  if (payload is CubeCountingPayload) {
    return CubeCountingFigureView(
      heights: payload.heights,
      size: size,
      highlightedCubes:
          highlightAnswer ? payload.cubesWithSides(payload.targetSides) : null,
    );
  }
  if (payload is HolePunchingPayload) {
    return HolePunchingPromptView(
      folds: payload.folds,
      punches: payload.punches,
      size: math.max(size, 300),
      highlightAnswer: highlightAnswer,
      answerHoles:
          highlightAnswer ? payload.choices[payload.correctIndex] : const [],
    );
  }
  if (payload is KeyholePayload) {
    return KeyholeObjectView(
      sizeX: payload.sizeX,
      sizeY: payload.sizeY,
      sizeZ: payload.sizeZ,
      voxels: payload.voxels,
      size: size,
      highlightAxis: highlightAnswer ? payload.targetAxis : null,
    );
  }
  // Math (Phase 6) renders a text prompt here.
  return const SizedBox.shrink();
}

/// Renders a single answer choice (0-based [index]), dispatching on type.
Widget questionChoiceView(
  BuildContext context,
  Question question,
  int index, {
  double size = 150,
}) {
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    final choice = payload.choices[index];
    return CubeFigureView(
      cubes: choice.cubes,
      rotation: choice.rotation,
      size: size,
    );
  }
  if (payload is AngleRankingPayload) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          payload.choices[index],
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
      ),
    );
  }
  if (payload is CubeCountingPayload) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${payload.choices[index]}',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
        ),
      ),
    );
  }
  if (payload is HolePunchingPayload) {
    return HolePunchingChoiceView(
      holes: payload.choices[index],
      size: size,
    );
  }
  if (payload is KeyholePayload) {
    return KeyholeChoiceView(
      silhouette: payload.choices[index],
      maxDim: payload.maxDim,
      choiceScale: payload.scaleAt(index),
      size: size,
    );
  }
  // Math (Phase 6) renders a text choice here.
  return const SizedBox.shrink();
}

/// Letter label for a choice index (A, B, C, D, ...).
String choiceLabel(int index) => String.fromCharCode(65 + index);

/// The instruction shown above the answer grid, per question type.
String questionPromptInstruction(Question question) {
  final payload = question.payload;
  if (payload is CubeCountingPayload) {
    final sideWord = payload.targetSides == 1 ? 'side' : 'sides';
    return 'Figure ${payload.figureIndex} · Part ${payload.partIndex} of ${payload.partCount}\n'
        'How many cubes have ${payload.targetSides} painted $sideWord?';
  }
  switch (question.type) {
    case 'visual_match':
      return 'Which figure matches the prompt, just rotated?';
    case 'angle_ranking':
      return 'Rank the four angles from smallest to largest.';
    case 'hole_punching':
      return 'Which unfolded paper matches the fold and punch sequence?';
    case 'keyhole':
      return 'Which opening lets the 3D object pass straight through?';
    default:
      return '';
  }
}

/// Debug-only caption for the choice at [index]: which algorithm produced it
/// (e.g. "rotate", "flip", "remove", "shift").
///
/// Returns null in release builds (showing "rotate" on the correct box would
/// leak the answer to test takers) and for non-visual question types.
String? choiceAlgorithmCaption(Question question, int index) {
  if (!kDebugMode) return null;
  final payload = question.payload;
  if (payload is VisualMatchPayload) {
    return payload.choices[index].algorithm.label;
  }
  return null;
}

// --- Angle Ranking ----------------------------------------------------------

Widget _angleRankingPrompt(BuildContext context, AngleRankingPayload payload,
    double size) {
  final theme = Theme.of(context);

  // Four plain wedges in a 2x2 grid with consistent spacing (capped on wide
  // screens so angles stay close enough to compare easily).
  final figure = LayoutBuilder(
    builder: (context, constraints) {
      const spacing = 16.0;
      final available =
          ((constraints.maxWidth - spacing) / 2).clamp(0.0, size).toDouble();
      final perWedge = available;
      Widget cell(int index) {
        final label = index + 1;
        final (r1, r2) = payload.rayLengthsFor(label);
        return Semantics(
          label: 'Angle $label',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AngleWedgeView(
                measure: payload.angles[index],
                rotation: payload.sharedLines ? 0 : payload.rotationFor(label),
                ray1Scale: r1,
                ray2Scale: r2,
                size: perWedge,
              ),
              const SizedBox(height: 4),
              Text(
                '$label',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              cell(0),
              const SizedBox(width: spacing),
              cell(1),
            ],
          ),
          const SizedBox(height: spacing),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              cell(2),
              const SizedBox(width: spacing),
              cell(3),
            ],
          ),
        ],
      );
    },
  );

  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      figure,
      if (kDebugMode) _angleRankingDebug(payload),
    ],
  );
}

/// Debug-only answers for Angle Ranking: every angle's measure and the correct
/// ranking, rendered small and rotated 180° as a single block so turning the
/// device upside down reads cleanly in order without spoiling a glance.
Widget _angleRankingDebug(AngleRankingPayload payload) {
  const style = TextStyle(fontSize: 9, color: Colors.grey);
  final lines = <String>[
    for (var i = 0; i < payload.angles.length; i++)
      '${i + 1}: ${AngleRankingGenerator.formatAngleDegrees(payload.angles[i])}',
    'ANSWER: ${payload.correctRanking}',
  ];
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Transform.rotate(
      angle: math.pi,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final line in lines) Text(line, style: style),
        ],
      ),
    ),
  );
}

/// The answer grid for a question.
///
/// Angle Ranking gets four compact tiles in a row — its answers are short
/// number permutations, so huge figure cells would waste the screen — Hole
/// Punching and Keyhole use a centered 3 + 2 grid for their 5 visual choices,
/// and other figure-based types keep the large 2x2 grid.
class QuestionAnswerGrid extends StatelessWidget {
  final Question question;
  final bool enabled;
  final ChoiceVisualState Function(int index) stateFor;
  final ValueChanged<int> onAnswer;

  /// Display size of the figure inside each cell (visual-match only).
  final double figureSize;

  const QuestionAnswerGrid({
    super.key,
    required this.question,
    required this.enabled,
    required this.stateFor,
    required this.onAnswer,
    this.figureSize = 140,
  });

  @override
  Widget build(BuildContext context) {
    if (question.payload is CubeCountingPayload) {
      final count = question.choiceCount;
      return Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: SizedBox(height: 76, child: _choiceButton(context, i)),
            ),
          ],
        ],
      );
    }
    if (question.payload is AngleRankingPayload) {
      // Equal-width 2x2 grid keeps permutation text large and readable on
      // narrow phones, with identical sizing across all choices.
      final count = question.choiceCount;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var row = 0; row < count; row += 2) ...[
            if (row > 0) const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SizedBox(height: 64, child: _choiceButton(context, row)),
                ),
                const SizedBox(width: 8),
                if (row + 1 < count)
                  Expanded(
                    child: SizedBox(
                        height: 64, child: _choiceButton(context, row + 1)),
                  )
                else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ],
      );
    }
    if (question.payload is HolePunchingPayload ||
        question.payload is KeyholePayload) {
      // Responsive 3 + 2 centered grid keeps 5 visual choices square and crisp
      // even on 360px phones while keeping the A–E badge clear of the figure.
      return LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 10.0;
          final maxTileWidth = (constraints.maxWidth - spacing * 2) / 3;
          final tileWidth = maxTileWidth.clamp(0.0, 148.0).toDouble();
          final tileHeight = tileWidth + 10.0;
          final choiceSize =
              math.max(0.0, tileWidth - 26.0).clamp(0.0, 120.0).toDouble();
          final count = question.choiceCount;
          final firstRowCount = math.min(3, count);
          final secondRowCount = math.max(0, count - firstRowCount);

          Widget buildTile(int index) => SizedBox(
                width: tileWidth,
                height: tileHeight,
                child: AnswerChoiceButton(
                  label: choiceLabel(index),
                  caption: choiceAlgorithmCaption(question, index),
                  state: stateFor(index),
                  enabled: enabled,
                  onTap: () => onAnswer(index),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: questionChoiceView(
                      context,
                      question,
                      index,
                      size: choiceSize,
                    ),
                  ),
                ),
              );

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < firstRowCount; i++) ...[
                    if (i > 0) const SizedBox(width: spacing),
                    buildTile(i),
                  ],
                ],
              ),
              if (secondRowCount > 0) ...[
                const SizedBox(height: spacing),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < secondRowCount; i++) ...[
                      if (i > 0) const SizedBox(width: spacing),
                      buildTile(firstRowCount + i),
                    ],
                  ],
                ),
              ],
            ],
          );
        },
      );
    }
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.05,
      children: [
        for (var i = 0; i < question.choiceCount; i++) _choiceButton(context, i),
      ],
    );
  }

  Widget _choiceButton(BuildContext context, int index) => AnswerChoiceButton(
        label: choiceLabel(index),
        caption: choiceAlgorithmCaption(question, index),
        state: stateFor(index),
        enabled: enabled,
        onTap: () => onAnswer(index),
        child: questionChoiceView(context, question, index, size: figureSize),
      );
}
